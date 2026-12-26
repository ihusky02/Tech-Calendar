#!/usr/bin/env python3
"""techcalendar_backend.py - Lightweight Python 3 backend for Tech-Calendar (Sailfish OS).

Handles non-realtime tasks alongside native org.nemomobile.calendar (mKCal):
1. Persistent user preferences (default view mode, week start, time format)
2. System language & version detection (supporting runtime overrides)
3. Triggering native Sailfish OS Buteo calendar synchronization (Google / CalDAV)
   via D-Bus (com.meego.msyncd)
4. SHA-256-verified auto-updates from GitHub Releases into
   ~/.local/share/harbour-tech-calendar/runtime/

Pure Python 3 standard library only (zero external dependencies).
"""

from __future__ import annotations

import hashlib
import json
import os
import re
import shutil
import stat
import subprocess
import tarfile
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

try:
    import pyotherside  # type: ignore
except ImportError:
    pyotherside = None

# Immutable Tech Suite package identifier — DO NOT CHANGE across releases
TECH_APP_ID = "tech.calendar.com.pl"
APP_NAME = "harbour-tech-calendar"
GITHUB_REPO_STABLE = "ihusky02/Tech-Calendar"
GITHUB_REPO_ALPHA = "ihusky02/Tech-Calendar-alpha"
GITHUB_REPO = GITHUB_REPO_STABLE
ALLOWED_DL_PREFIXES = (
    f"https://github.com/{GITHUB_REPO_STABLE}/",
    f"https://github.com/{GITHUB_REPO_ALPHA}/",
    "https://objects.githubusercontent.com/",
    "https://release-assets.githubusercontent.com/",
)

USER_DATA_DIR = Path.home() / ".local" / "share" / APP_NAME
RUNTIME_DIR = USER_DATA_DIR / "runtime"
SETTINGS_FILE = USER_DATA_DIR / "settings.json"
UPDATE_META_FILE = USER_DATA_DIR / "update_check.json"
UPDATE_CHANNEL_FILE = USER_DATA_DIR / "update_channel"
SYS_APP_DIR = Path("/usr/share") / APP_NAME

# TechSuite Universal Intent (v1) & iCalendar (.ics) constants
INTENT_VERSION = 1
INTENT_ACTION_DRAFT_EVENT = "calendar.draft_event"
ALLOWED_SOURCE_APPS = ("tech-message", "fishmessage", "tech-web", "tech-mail", "ics", "external")
MAX_DRAFT_PAYLOAD_BYTES = 32768
MAX_ICS_BYTES = 524288
INBOX_DIR = Path.home() / "Documents" / ".techsuite"
INBOX_DRAFT_FILE = INBOX_DIR / "calendar_draft.json"
INBOX_TTL_SECONDS = 300

_SUPPORTED_REMINDER_SECONDS = (-1, 0, 300, 900, 1800, 3600, 86400)
_CTRL_SINGLE_RE = re.compile(r"[\x00-\x1f\x7f]+")
_CTRL_MULTI_RE = re.compile(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]+")
_PHONE_CLEAN_RE = re.compile(r"[^0-9+\-\s()]+")
_ISO_DATE_RE = re.compile(r"^(\d{4})-(\d{2})-(\d{2})$")
_ISO_DT_RE = re.compile(
    r"^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2})(?::(\d{2}))?(?:\.\d+)?(Z|[+-]\d{2}:?\d{2})?$"
)
_ICS_DATE_RE = re.compile(r"^(\d{4})(\d{2})(\d{2})$")
_ICS_DT_RE = re.compile(r"^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})?(Z)?$")
_ICS_DURATION_RE = re.compile(
    r"^([+-])?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$",
    re.IGNORECASE,
)

DEFAULT_SETTINGS: Dict[str, Any] = {
    "defaultView": "agenda",        # agenda | month | three_day | week | day
    "firstDayOfWeek": 1,            # 1 = Monday, 0 = Sunday
    "use24HourFormat": True,
    "showWeekNumbers": True,
    "defaultReminderMinutes": 15,   # -1 = none, 0 = at time, 15, 30, 60, 1440
}

_update_lock = threading.Lock()


def _emit(event_name: str, payload: Any) -> None:
    if pyotherside is not None:
        try:
            pyotherside.send(event_name, payload)
        except Exception:
            pass


def _ensure_data_dir() -> None:
    USER_DATA_DIR.mkdir(parents=True, exist_ok=True)


def get_current_version() -> str:
    candidates = [
        RUNTIME_DIR / "VERSION",
        Path(__file__).resolve().parent.parent / "VERSION",
        SYS_APP_DIR / "VERSION",
    ]
    for path in candidates:
        try:
            if path.is_file():
                ver = path.read_text(encoding="utf-8").strip()
                if ver:
                    return ver
        except Exception:
            continue
    return "0.1.0"


def get_system_language() -> str:
    for env_key in ("LC_ALL", "LC_MESSAGES", "LANGUAGE", "LANG"):
        val = os.environ.get(env_key, "").strip()
        if val and val.upper() not in ("C", "POSIX"):
            code = val.split(":")[0].split(".")[0].split("_")[0].lower()
            if len(code) == 2 and code.isalpha():
                return code

    locale_conf = Path.home() / ".config" / "user-dirs.locale"
    try:
        if locale_conf.is_file():
            val = locale_conf.read_text(encoding="utf-8").strip()
            code = val.split("_")[0].lower()
            if len(code) == 2 and code.isalpha():
                return code
    except Exception:
        pass
    return "en"


def load_settings() -> Dict[str, Any]:
    merged = dict(DEFAULT_SETTINGS)
    try:
        if SETTINGS_FILE.is_file():
            raw = json.loads(SETTINGS_FILE.read_text(encoding="utf-8"))
            if isinstance(raw, dict):
                for key, default_val in DEFAULT_SETTINGS.items():
                    if key in raw:
                        merged[key] = raw[key]
    except Exception:
        pass
    return merged


def save_settings(updates: Dict[str, Any]) -> Dict[str, Any]:
    _ensure_data_dir()
    current = load_settings()
    if isinstance(updates, dict):
        for key in DEFAULT_SETTINGS:
            if key in updates:
                current[key] = updates[key]
    tmp_path = SETTINGS_FILE.with_suffix(".json.tmp")
    tmp_path.write_text(json.dumps(current, indent=2, sort_keys=True), encoding="utf-8")
    os.replace(tmp_path, SETTINGS_FILE)
    return {"ok": True, "settings": current}


def _list_buteo_calendar_profiles() -> List[str]:
    """Query msyncd over D-Bus for calendar-capable sync profiles (Google/CalDAV)."""
    profiles: List[str] = []
    if shutil.which("dbus-send") is None:
        return profiles
    try:
        proc = subprocess.run(
            [
                "dbus-send",
                "--session",
                "--print-reply",
                "--dest=com.meego.msyncd",
                "/synchronizer",
                "com.meego.msyncd.allVisibleSyncProfiles",
            ],
            capture_output=True,
            text=True,
            timeout=6,
        )
        if proc.returncode != 0:
            return profiles
        xml_blobs = re.findall(r'string "(<profile[\s\S]*?</profile>)"', proc.stdout)
        for blob in xml_blobs:
            unescaped = blob.replace('\\"', '"')
            name_m = re.search(r'<profile[^>]*\bname="([^"]+)"', unescaped)
            if not name_m:
                continue
            prof_name = name_m.group(1)
            lowered = (prof_name + " " + unescaped).lower()
            if any(tok in lowered for tok in ("caldav", "calendar", "google.calendars", "sync_calendars")):
                if 'enabled="false"' not in unescaped.lower():
                    profiles.append(prof_name)
    except Exception:
        pass
    return profiles


def trigger_buteo_sync() -> Dict[str, Any]:
    """Trigger Sailfish OS Buteo sync for active calendar accounts in a worker thread."""
    def _worker() -> None:
        if shutil.which("dbus-send") is None:
            _emit("syncFinished", {"ok": False, "count": 0, "error": "dbus-send unavailable"})
            return

        profiles = _list_buteo_calendar_profiles()
        if not profiles:
            _emit("syncFinished", {"ok": True, "count": 0, "profiles": []})
            return

        started: List[str] = []
        for prof in profiles:
            try:
                proc = subprocess.run(
                    [
                        "dbus-send",
                        "--session",
                        "--print-reply",
                        "--dest=com.meego.msyncd",
                        "/synchronizer",
                        "com.meego.msyncd.startSync",
                        f"string:{prof}",
                    ],
                    capture_output=True,
                    text=True,
                    timeout=6,
                )
                if proc.returncode == 0:
                    started.append(prof)
            except Exception:
                continue

        _emit("syncFinished", {"ok": True, "count": len(started), "profiles": started})

    threading.Thread(target=_worker, daemon=True).start()
    return {"ok": True, "started": True}


def _parse_semver(ver: str) -> Tuple[int, int, int, int, int]:
    cleaned = re.sub(r"^v", "", (ver or "").strip())
    if "-" in cleaned:
        core, pre_part = cleaned.split("-", 1)
    else:
        core, pre_part = cleaned, ""
    parts: List[int] = []
    for piece in core.split("."):
        try:
            parts.append(int(piece))
        except ValueError:
            parts.append(0)
    while len(parts) < 3:
        parts.append(0)
    if pre_part:
        pre_nums = [int(x) for x in re.findall(r"\d+", pre_part)]
        return (parts[0], parts[1], parts[2], 0, pre_nums[0] if pre_nums else 0)
    return (parts[0], parts[1], parts[2], 1, 0)


def _is_newer_version(latest: str, current: str) -> bool:
    return _parse_semver(latest) > _parse_semver(current)


def get_update_channel() -> Dict[str, str]:
    ch = "alpha" if "-alpha" in get_current_version().lower() else "stable"
    try:
        if UPDATE_CHANNEL_FILE.is_file():
            raw = UPDATE_CHANNEL_FILE.read_text(encoding="utf-8", errors="ignore").strip().lower()
            if raw in ("stable", "alpha"):
                ch = raw
    except OSError:
        pass
    repo = GITHUB_REPO_ALPHA if ch == "alpha" else GITHUB_REPO_STABLE
    return {"channel": ch, "repo": repo}


def set_update_channel(channel: str) -> Dict[str, str]:
    ch = "alpha" if str(channel or "").strip().lower() == "alpha" else "stable"
    _ensure_data_dir()
    UPDATE_CHANNEL_FILE.write_text(ch + "\n", encoding="utf-8")
    try:
        if UPDATE_META_FILE.is_file():
            UPDATE_META_FILE.unlink()
    except OSError:
        pass
    repo = GITHUB_REPO_ALPHA if ch == "alpha" else GITHUB_REPO_STABLE
    return {"ok": True, "channel": ch, "repo": repo}


def check_update(force: bool = False) -> Dict[str, Any]:
    """Check GitHub Releases (Stable or Alpha channel) for newer builds asynchronously."""
    def _worker() -> None:
        current = get_current_version()
        ch_info = get_update_channel()
        channel = ch_info["channel"]
        repo = ch_info["repo"]
        default_html = f"https://github.com/{repo}/releases"

        if not force:
            try:
                if UPDATE_META_FILE.is_file():
                    meta = json.loads(UPDATE_META_FILE.read_text(encoding="utf-8"))
                    if (
                        meta.get("channel") == channel
                        and time.time() - float(meta.get("checkedAt", 0)) < 6 * 3600
                    ):
                        return
            except Exception:
                pass

        api_url = (
            f"https://api.github.com/repos/{repo}/releases?per_page=5"
            if channel == "alpha"
            else f"https://api.github.com/repos/{repo}/releases/latest"
        )
        req = urllib.request.Request(
            api_url,
            headers={
                "Accept": "application/vnd.github+json",
                "User-Agent": f"Tech-Calendar/{current}",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=12) as resp:
                raw_data = json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as exc:
            if exc.code == 404:
                _emit("updateCheckFinished", {
                    "ok": True,
                    "hasUpdate": False,
                    "channel": channel,
                    "repo": repo,
                    "currentVersion": current,
                    "latestVersion": current,
                    "htmlUrl": default_html,
                })
                return
            _emit("updateCheckFinished", {
                "ok": False,
                "channel": channel,
                "repo": repo,
                "currentVersion": current,
                "error": f"HTTP {exc.code}",
            })
            return
        except Exception as exc:
            _emit("updateCheckFinished", {
                "ok": False,
                "channel": channel,
                "repo": repo,
                "currentVersion": current,
                "error": str(exc),
            })
            return

        data: Optional[Dict[str, Any]] = None
        if isinstance(raw_data, list):
            for rel in raw_data:
                if isinstance(rel, dict) and not rel.get("draft"):
                    data = rel
                    break
        elif isinstance(raw_data, dict):
            data = raw_data

        if not data:
            _emit("updateCheckFinished", {
                "ok": True,
                "hasUpdate": False,
                "channel": channel,
                "repo": repo,
                "currentVersion": current,
                "latestVersion": current,
                "htmlUrl": default_html,
            })
            return

        tag = str(data.get("tag_name") or "").strip()
        latest_ver = re.sub(r"^v", "", tag) or current
        html_url = str(data.get("html_url") or default_html)
        notes = str(data.get("body") or "")
        download_url = ""
        sha256_url = ""

        for asset in data.get("assets") or []:
            name = str(asset.get("name") or "")
            url = str(asset.get("browser_download_url") or "")
            if name.endswith(".tar.gz") and APP_NAME in name:
                download_url = url
            elif name.endswith(".sha256") and APP_NAME in name:
                sha256_url = url

        _ensure_data_dir()
        try:
            UPDATE_META_FILE.write_text(
                json.dumps({
                    "checkedAt": time.time(),
                    "channel": channel,
                    "latestVersion": latest_ver,
                }),
                encoding="utf-8",
            )
        except Exception:
            pass

        _emit("updateCheckFinished", {
            "ok": True,
            "hasUpdate": _is_newer_version(latest_ver, current),
            "channel": channel,
            "repo": repo,
            "currentVersion": current,
            "latestVersion": latest_ver,
            "tag": tag,
            "notes": notes,
            "downloadUrl": download_url,
            "sha256Url": sha256_url,
            "htmlUrl": html_url,
        })

    threading.Thread(target=_worker, daemon=True).start()
    return {"ok": True}


def install_update(download_url: str, sha256_url: str, target_version: str) -> Dict[str, Any]:
    """Download, verify SHA-256, and extract a runtime update tarball."""
    def _worker() -> None:
        if not _update_lock.acquire(blocking=False):
            _emit("updateInstallFinished", {"ok": False, "error": "Update already running"})
            return
        tmp_dir: Optional[Path] = None
        try:
            if not download_url.startswith(ALLOWED_DL_PREFIXES):
                raise ValueError("Untrusted download URL")
            if sha256_url and not sha256_url.startswith(ALLOWED_DL_PREFIXES):
                raise ValueError("Untrusted SHA-256 URL")

            _ensure_data_dir()
            tmp_dir = USER_DATA_DIR / f".update_tmp_{int(time.time())}"
            tmp_dir.mkdir(parents=True, exist_ok=True)
            archive_path = tmp_dir / "release.tar.gz"

            _emit("updateInstallProgress", {"stageKey": "downloading"})
            req = urllib.request.Request(download_url, headers={"User-Agent": f"Tech-Calendar/{get_current_version()}"})
            with urllib.request.urlopen(req, timeout=30) as resp, archive_path.open("wb") as out:
                shutil.copyfileobj(resp, out)

            if sha256_url:
                _emit("updateInstallProgress", {"stageKey": "verifying"})
                req_sha = urllib.request.Request(sha256_url, headers={"User-Agent": f"Tech-Calendar/{get_current_version()}"})
                with urllib.request.urlopen(req_sha, timeout=15) as resp:
                    expected_raw = resp.read().decode("utf-8").strip()
                expected = expected_raw.split()[0].lower()
                actual = hashlib.sha256(archive_path.read_bytes()).hexdigest().lower()
                if actual != expected:
                    raise ValueError("SHA-256 checksum mismatch")

            _emit("updateInstallProgress", {"stageKey": "extracting"})
            staging_dir = tmp_dir / "staging"
            staging_dir.mkdir(parents=True, exist_ok=True)
            with tarfile.open(archive_path, "r:gz") as tf:
                for member in tf.getmembers():
                    member_path = (staging_dir / member.name).resolve()
                    if not str(member_path).startswith(str(staging_dir.resolve())):
                        raise ValueError("Unsafe path in archive")
                tf.extractall(staging_dir)

            root = staging_dir
            if not (root / "qml").is_dir():
                subdirs = [p for p in staging_dir.iterdir() if p.is_dir()]
                if len(subdirs) == 1 and (subdirs[0] / "qml").is_dir():
                    root = subdirs[0]

            if not (root / "qml").is_dir():
                raise ValueError("Archive does not contain qml/")

            new_runtime = USER_DATA_DIR / ".runtime_new"
            if new_runtime.exists():
                shutil.rmtree(new_runtime)
            shutil.copytree(root, new_runtime)
            if RUNTIME_DIR.exists():
                shutil.rmtree(RUNTIME_DIR)
            new_runtime.rename(RUNTIME_DIR)

            _emit("updateInstallFinished", {
                "ok": True,
                "installedVersion": target_version or get_current_version(),
            })
        except Exception as exc:
            _emit("updateInstallFinished", {"ok": False, "error": str(exc)})
        finally:
            if tmp_dir and tmp_dir.exists():
                shutil.rmtree(tmp_dir, ignore_errors=True)
            _update_lock.release()

    threading.Thread(target=_worker, daemon=True).start()
    return {"ok": True}


# ============================================================================
# TechSuite Universal Intent (calendar.draft_event v1) & iCalendar (.ics)
# ============================================================================

def _sanitize_single_line(val: Any, max_len: int = 200) -> str:
    if val is None:
        return ""
    s = _CTRL_SINGLE_RE.sub(" ", str(val))
    s = re.sub(r"\s+", " ", s).strip()
    return s[:max_len]


def _sanitize_multiline(val: Any, max_len: int = 4000) -> str:
    if val is None:
        return ""
    s = str(val).replace("\r\n", "\n").replace("\r", "\n")
    s = _CTRL_MULTI_RE.sub("", s).strip()
    return s[:max_len]


def _sanitize_url(val: Any, max_len: int = 1000) -> str:
    s = _sanitize_single_line(val, max_len)
    if not s:
        return ""
    try:
        parsed = urllib.parse.urlparse(s)
        if parsed.scheme.lower() in ("http", "https") and parsed.netloc:
            return s
    except Exception:
        pass
    return ""


def _sanitize_phone(val: Any) -> str:
    if val is None:
        return ""
    cleaned = _PHONE_CLEAN_RE.sub("", str(val)).strip()[:32]
    digits = re.sub(r"\D", "", cleaned)
    return cleaned if len(digits) >= 3 else ""


def _normalize_source_app(val: Any) -> str:
    s = _sanitize_single_line(val, 40).lower()
    if s in ALLOWED_SOURCE_APPS:
        return s
    if s == "tech.message.com.pl" or "fish" in s or "sms" in s or "message" in s:
        return "tech-message"
    if s == "tech.web.com.pl" or "web" in s or "browser" in s:
        return "tech-web"
    if "mail" in s:
        return "tech-mail"
    if "ics" in s or "ical" in s:
        return "ics"
    return "external"


def _parse_iso_datetime(val: Any) -> Tuple[Optional[datetime], bool]:
    """Parse ISO-8601 date or datetime into local naive datetime + is_date_only flag."""
    s = _sanitize_single_line(val, 64)
    if not s:
        return (None, False)

    m_date = _ISO_DATE_RE.fullmatch(s)
    if m_date:
        try:
            dt = datetime(int(m_date.group(1)), int(m_date.group(2)), int(m_date.group(3)))
            return (dt, True)
        except ValueError:
            return (None, False)

    m_dt = _ISO_DT_RE.fullmatch(s)
    if not m_dt:
        return (None, False)

    try:
        year = int(m_dt.group(1))
        month = int(m_dt.group(2))
        day = int(m_dt.group(3))
        hour = int(m_dt.group(4))
        minute = int(m_dt.group(5))
        second = int(m_dt.group(6) or 0)
        tz_str = m_dt.group(7)
        if tz_str:
            if tz_str == "Z":
                tz = timezone.utc
            else:
                sign = 1 if tz_str[0] == "+" else -1
                digits = tz_str[1:].replace(":", "")
                tz_h = int(digits[:2])
                tz_m = int(digits[2:4])
                tz = timezone(timedelta(minutes=sign * (tz_h * 60 + tz_m)))
            aware = datetime(year, month, day, hour, minute, second, tzinfo=tz)
            local_naive = aware.astimezone().replace(tzinfo=None)
            return (local_naive, False)
        return (datetime(year, month, day, hour, minute, second), False)
    except (ValueError, OverflowError):
        return (None, False)


def _map_reminder_seconds(raw_minutes: Any) -> int:
    """Map reminder minutes to nearest supported editor value, or -2 for app default."""
    if raw_minutes is None or raw_minutes == "":
        return -2
    try:
        mins = int(raw_minutes)
    except (TypeError, ValueError):
        return -2
    if mins < 0:
        return -1
    target_sec = mins * 60
    return min(_SUPPORTED_REMINDER_SECONDS[1:], key=lambda s: abs(s - target_sec))


def _coerce_bool(val: Any) -> bool:
    if isinstance(val, bool):
        return val
    if isinstance(val, (int, float)):
        return val != 0
    return str(val or "").strip().lower() in ("1", "true", "yes", "on")


def validate_draft_event(raw_payload: Any) -> Dict[str, Any]:
    """Validate and sanitize a calendar.draft_event (v1) payload from JSON or dict.

    Returns integer date/time components so QML constructs local Date objects
    without JS Date.parse() UTC timezone drift.
    """
    if isinstance(raw_payload, (bytes, bytearray)):
        if len(raw_payload) > MAX_DRAFT_PAYLOAD_BYTES:
            return {"ok": False, "error": "payload_too_large"}
        try:
            raw_payload = raw_payload.decode("utf-8")
        except UnicodeDecodeError:
            return {"ok": False, "error": "invalid_utf8"}

    if isinstance(raw_payload, str):
        if len(raw_payload.encode("utf-8")) > MAX_DRAFT_PAYLOAD_BYTES:
            return {"ok": False, "error": "payload_too_large"}
        try:
            data = json.loads(raw_payload)
        except Exception:
            return {"ok": False, "error": "invalid_json"}
    elif isinstance(raw_payload, dict):
        data = raw_payload
    else:
        return {"ok": False, "error": "unsupported_payload_type"}

    if not isinstance(data, dict):
        return {"ok": False, "error": "payload_must_be_object"}

    version = data.get("v", INTENT_VERSION)
    try:
        if int(version) != INTENT_VERSION:
            return {"ok": False, "error": f"unsupported_version:{version}"}
    except (TypeError, ValueError):
        return {"ok": False, "error": "invalid_version"}

    action = str(data.get("action") or INTENT_ACTION_DRAFT_EVENT).strip()
    if action != INTENT_ACTION_DRAFT_EVENT:
        return {"ok": False, "error": f"unsupported_action:{action}"}

    title = _sanitize_single_line(data.get("title"), 200)
    location = _sanitize_single_line(data.get("location"), 300)
    description = _sanitize_multiline(data.get("description"), 4000)
    source_app = _normalize_source_app(data.get("sourceApp") or data.get("source_app"))
    source_label = _sanitize_single_line(data.get("sourceLabel") or data.get("source_label"), 80)

    source_ref = data.get("sourceRef") if isinstance(data.get("sourceRef"), dict) else {}
    source_url = _sanitize_url(
        source_ref.get("url") or data.get("sourceUrl") or data.get("url")
    )
    source_phone = _sanitize_phone(
        source_ref.get("phone") or data.get("sourcePhone") or data.get("phone")
    )

    # Append validated source URL to notes if not already present so it is preserved on save
    if source_url and source_url not in description:
        if description:
            description = (description + "\n\n" + source_url)[:4000]
        else:
            description = source_url

    start_raw = data.get("startIso") if "startIso" in data else data.get("start_iso")
    end_raw = data.get("endIso") if "endIso" in data else data.get("end_iso")
    start_dt, start_is_date = _parse_iso_datetime(start_raw)
    end_dt, end_is_date = _parse_iso_datetime(end_raw)

    all_day_raw = data.get("allDay") if "allDay" in data else data.get("all_day")
    all_day = _coerce_bool(all_day_raw) if all_day_raw is not None else start_is_date

    if start_dt is not None:
        if all_day:
            start_dt = start_dt.replace(hour=0, minute=0, second=0, microsecond=0)
            if end_dt is None or end_dt.date() < start_dt.date():
                end_dt = start_dt.replace(hour=23, minute=59, second=0, microsecond=0)
            else:
                end_dt = end_dt.replace(hour=23, minute=59, second=0, microsecond=0)
        else:
            if end_dt is None or end_dt <= start_dt:
                end_dt = start_dt + timedelta(hours=1)
    else:
        end_dt = None

    reminder_raw = (
        data.get("reminderMinutes")
        if "reminderMinutes" in data
        else data.get("reminder_minutes")
    )
    reminder_seconds = _map_reminder_seconds(reminder_raw)

    total_events = 1
    try:
        total_events = max(1, int(data.get("totalEvents") or 1))
    except (TypeError, ValueError):
        total_events = 1

    # Require at least one meaningful piece of event data
    if not (title or location or description or start_dt is not None):
        return {"ok": False, "error": "empty_draft"}

    draft: Dict[str, Any] = {
        "v": INTENT_VERSION,
        "action": INTENT_ACTION_DRAFT_EVENT,
        "sourceApp": source_app,
        "sourceLabel": source_label,
        "sourceUrl": source_url,
        "sourcePhone": source_phone,
        "title": title,
        "location": location,
        "description": description,
        "allDay": all_day,
        "hasStart": start_dt is not None,
        "startYear": start_dt.year if start_dt else 0,
        "startMonth": start_dt.month if start_dt else 0,
        "startDay": start_dt.day if start_dt else 0,
        "startHour": start_dt.hour if start_dt else 0,
        "startMinute": start_dt.minute if start_dt else 0,
        "hasEnd": end_dt is not None,
        "endYear": end_dt.year if end_dt else 0,
        "endMonth": end_dt.month if end_dt else 0,
        "endDay": end_dt.day if end_dt else 0,
        "endHour": end_dt.hour if end_dt else 0,
        "endMinute": end_dt.minute if end_dt else 0,
        "reminderSeconds": reminder_seconds,
        "totalEvents": total_events,
    }
    return {"ok": True, "draft": draft}


def _ics_unescape(val: str) -> str:
    """Unescape RFC 5545 TEXT escapes safely."""
    out: List[str] = []
    i = 0
    n = len(val)
    while i < n:
        ch = val[i]
        if ch == "\\" and i + 1 < n:
            nxt = val[i + 1]
            if nxt in ("n", "N"):
                out.append("\n")
            elif nxt in (",", ";", "\\"):
                out.append(nxt)
            else:
                out.append(nxt)
            i += 2
        else:
            out.append(ch)
            i += 1
    return "".join(out)


def _parse_ics_timestamp(raw_val: str, params: Dict[str, str]) -> Tuple[Optional[datetime], bool]:
    val = raw_val.strip()
    if not val:
        return (None, False)

    value_type = params.get("VALUE", "").upper()
    m_date = _ICS_DATE_RE.fullmatch(val)
    if value_type == "DATE" or m_date:
        if not m_date:
            return (None, False)
        try:
            return (datetime(int(m_date.group(1)), int(m_date.group(2)), int(m_date.group(3))), True)
        except ValueError:
            return (None, False)

    m_dt = _ICS_DT_RE.fullmatch(val)
    if not m_dt:
        return (None, False)
    try:
        year = int(m_dt.group(1))
        month = int(m_dt.group(2))
        day = int(m_dt.group(3))
        hour = int(m_dt.group(4))
        minute = int(m_dt.group(5))
        second = int(m_dt.group(6) or 0)
        is_utc = bool(m_dt.group(7))
        if is_utc:
            aware = datetime(year, month, day, hour, minute, second, tzinfo=timezone.utc)
            return (aware.astimezone().replace(tzinfo=None), False)
        return (datetime(year, month, day, hour, minute, second), False)
    except (ValueError, OverflowError):
        return (None, False)


def _parse_ics_duration(raw_val: str) -> Optional[timedelta]:
    m = _ICS_DURATION_RE.fullmatch(raw_val.strip())
    if not m:
        return None
    sign = -1 if m.group(1) == "-" else 1
    weeks = int(m.group(2) or 0)
    days = int(m.group(3) or 0)
    hours = int(m.group(4) or 0)
    minutes = int(m.group(5) or 0)
    seconds = int(m.group(6) or 0)
    delta = timedelta(weeks=weeks, days=days, hours=hours, minutes=minutes, seconds=seconds)
    return delta if sign > 0 else -delta


def _split_ics_line(line: str) -> Tuple[str, Dict[str, str], str]:
    """Split an unfolded iCalendar line into (PROP_NAME, params_dict, value)."""
    colon_idx = -1
    in_quotes = False
    for idx, ch in enumerate(line):
        if ch == '"':
            in_quotes = not in_quotes
        elif ch == ":" and not in_quotes:
            colon_idx = idx
            break
    if colon_idx <= 0:
        return ("", {}, "")
    head = line[:colon_idx]
    val = line[colon_idx + 1:]

    parts: List[str] = []
    buf: List[str] = []
    in_quotes = False
    for ch in head:
        if ch == '"':
            in_quotes = not in_quotes
            buf.append(ch)
        elif ch == ";" and not in_quotes:
            parts.append("".join(buf))
            buf = []
        else:
            buf.append(ch)
    parts.append("".join(buf))

    prop_name = parts[0].strip().upper()
    params: Dict[str, str] = {}
    for p in parts[1:]:
        if "=" in p:
            k, v = p.split("=", 1)
            params[k.strip().upper()] = v.strip().strip('"')
    return (prop_name, params, val)


def parse_ics_content(
    raw_text: str, source_app: str = "ics", source_label: str = ""
) -> Dict[str, Any]:
    """Parse an iCalendar (.ics) string (RFC 5545) into a validated draft_event."""
    if not isinstance(raw_text, str) or not raw_text.strip():
        return {"ok": False, "error": "empty_ics"}
    if len(raw_text.encode("utf-8", errors="ignore")) > MAX_ICS_BYTES:
        return {"ok": False, "error": "ics_too_large"}

    # Unfold folded lines per RFC 5545 section 3.1
    normalized = raw_text.replace("\r\n", "\n").replace("\r", "\n")
    unfolded_lines: List[str] = []
    for raw_line in normalized.split("\n"):
        if raw_line.startswith((" ", "\t")) and unfolded_lines:
            unfolded_lines[-1] += raw_line[1:]
        else:
            unfolded_lines.append(raw_line)

    events: List[Dict[str, Any]] = []
    in_event = False
    in_alarm = False
    cur: Dict[str, Any] = {}

    for line in unfolded_lines:
        stripped = line.strip()
        if not stripped:
            continue
        upper = stripped.upper()
        if upper == "BEGIN:VEVENT":
            in_event = True
            in_alarm = False
            cur = {"alarms": []}
            continue
        if upper == "END:VEVENT":
            if in_event:
                events.append(cur)
            in_event = False
            in_alarm = False
            cur = {}
            continue
        if not in_event:
            continue
        if upper == "BEGIN:VALARM":
            in_alarm = True
            continue
        if upper == "END:VALARM":
            in_alarm = False
            continue

        prop, params, val = _split_ics_line(line)
        if not prop:
            continue
        if in_alarm:
            if prop == "TRIGGER":
                cur["alarms"].append(val)
            continue

        if prop in ("SUMMARY", "LOCATION", "DESCRIPTION", "URL", "DURATION"):
            cur[prop] = val
        elif prop in ("DTSTART", "DTEND"):
            cur[prop] = (val, params)

    if not events:
        return {"ok": False, "error": "no_vevent_found"}

    ev = events[0]
    start_dt: Optional[datetime] = None
    end_dt: Optional[datetime] = None
    all_day = False

    if "DTSTART" in ev:
        start_dt, all_day = _parse_ics_timestamp(ev["DTSTART"][0], ev["DTSTART"][1])
    if "DTEND" in ev:
        end_dt, end_is_date = _parse_ics_timestamp(ev["DTEND"][0], ev["DTEND"][1])
        # RFC 5545: DTEND for DATE all-day events is exclusive (next day)
        if all_day and end_is_date and start_dt and end_dt and end_dt.date() > start_dt.date():
            end_dt = end_dt - timedelta(days=1)
    elif start_dt is not None and "DURATION" in ev:
        dur = _parse_ics_duration(ev["DURATION"])
        if dur and dur.total_seconds() > 0:
            end_dt = start_dt + dur
            if all_day and end_dt.date() > start_dt.date():
                end_dt = end_dt - timedelta(days=1)

    reminder_minutes: Optional[int] = None
    for trig in ev.get("alarms") or []:
        dur = _parse_ics_duration(trig)
        if dur is not None:
            secs = -int(dur.total_seconds())
            if secs >= 0:
                reminder_minutes = secs // 60
                break

    payload: Dict[str, Any] = {
        "v": INTENT_VERSION,
        "action": INTENT_ACTION_DRAFT_EVENT,
        "sourceApp": source_app or "ics",
        "sourceLabel": source_label,
        "title": _ics_unescape(ev.get("SUMMARY", "")),
        "location": _ics_unescape(ev.get("LOCATION", "")),
        "description": _ics_unescape(ev.get("DESCRIPTION", "")),
        "allDay": all_day,
        "totalEvents": len(events),
    }
    if ev.get("URL"):
        payload["sourceRef"] = {"url": ev["URL"].strip()}
    if start_dt is not None:
        payload["startIso"] = (
            start_dt.strftime("%Y-%m-%d") if all_day else start_dt.strftime("%Y-%m-%dT%H:%M:%S")
        )
    if end_dt is not None:
        payload["endIso"] = (
            end_dt.strftime("%Y-%m-%d") if all_day else end_dt.strftime("%Y-%m-%dT%H:%M:%S")
        )
    if reminder_minutes is not None:
        payload["reminderMinutes"] = reminder_minutes

    return validate_draft_event(payload)


def parse_ics_file(file_path: str, source_app: str = "ics") -> Dict[str, Any]:
    """Safely read and parse a local .ics file into a validated draft_event."""
    raw_path = str(file_path or "").strip()
    if not raw_path:
        return {"ok": False, "error": "empty_path"}
    if raw_path.startswith("file://"):
        raw_path = urllib.parse.unquote(urllib.parse.urlparse(raw_path).path)

    try:
        p = Path(raw_path)
        st = os.lstat(str(p))
    except OSError:
        return {"ok": False, "error": "file_not_found"}

    if not stat.S_ISREG(st.st_mode) or stat.S_ISLNK(st.st_mode):
        return {"ok": False, "error": "unsafe_file_type"}
    if st.st_size <= 0 or st.st_size > MAX_ICS_BYTES:
        return {"ok": False, "error": "ics_size_invalid"}

    try:
        content = p.read_bytes().decode("utf-8", errors="replace")
    except OSError:
        return {"ok": False, "error": "file_read_error"}

    return parse_ics_content(content, source_app=source_app, source_label=p.name)


def parse_tech_calendar_uri(uri: str) -> Dict[str, Any]:
    """Parse tech-calendar://event/new?... or file:///.../event.ics into a draft_event."""
    raw = str(uri or "").strip()
    if not raw:
        return {"ok": False, "error": "empty_uri"}

    if raw.startswith("file://") or raw.lower().endswith(".ics"):
        return parse_ics_file(raw)

    try:
        parsed = urllib.parse.urlparse(raw)
    except Exception:
        return {"ok": False, "error": "invalid_uri"}

    if parsed.scheme.lower() != "tech-calendar":
        return {"ok": False, "error": "unsupported_scheme"}

    route = f"{parsed.netloc}{parsed.path}".strip("/").lower()
    if route not in ("event/new", "draft", "new"):
        return {"ok": False, "error": f"unsupported_route:{route}"}

    qs = urllib.parse.parse_qs(parsed.query, keep_blank_values=False)

    def _q(key: str) -> Optional[str]:
        vals = qs.get(key)
        return vals[0] if vals else None

    payload: Dict[str, Any] = {
        "v": INTENT_VERSION,
        "action": INTENT_ACTION_DRAFT_EVENT,
        "sourceApp": _q("source") or _q("sourceApp") or "external",
        "sourceLabel": _q("sourceLabel") or _q("sender") or "",
        "title": _q("title") or "",
        "location": _q("location") or "",
        "description": _q("description") or _q("notes") or "",
        "startIso": _q("start") or _q("startIso") or "",
        "endIso": _q("end") or _q("endIso") or "",
        "sourceRef": {
            "url": _q("url") or "",
            "phone": _q("phone") or "",
        },
    }
    if _q("allDay") is not None:
        payload["allDay"] = _q("allDay")
    if _q("reminder") is not None:
        payload["reminderMinutes"] = _q("reminder")

    return validate_draft_event(payload)


def _unlink_inbox_safely() -> None:
    try:
        if os.path.lexists(str(INBOX_DRAFT_FILE)):
            os.unlink(str(INBOX_DRAFT_FILE))
    except OSError:
        pass


def consume_inbox_draft() -> Dict[str, Any]:
    """Consume a single-use hardened fallback draft from ~/Documents/.techsuite/calendar_draft.json.

    Used when D-Bus TechSuite.permission is not yet installed (e.g. non-root runtime update).
    Rejects symlinks, foreign UIDs, oversized files, and expired TTLs.
    """
    try:
        st = os.lstat(str(INBOX_DRAFT_FILE))
    except OSError:
        return {"ok": True, "hasDraft": False}

    if not stat.S_ISREG(st.st_mode) or stat.S_ISLNK(st.st_mode):
        return {"ok": True, "hasDraft": False}
    if st.st_uid != os.getuid():
        return {"ok": True, "hasDraft": False}
    if st.st_size <= 0 or st.st_size > MAX_DRAFT_PAYLOAD_BYTES:
        _unlink_inbox_safely()
        return {"ok": True, "hasDraft": False}

    try:
        with open(str(INBOX_DRAFT_FILE), "rb") as f:
            raw = f.read(MAX_DRAFT_PAYLOAD_BYTES + 1)
    except OSError:
        return {"ok": True, "hasDraft": False}
    finally:
        _unlink_inbox_safely()

    if len(raw) > MAX_DRAFT_PAYLOAD_BYTES:
        return {"ok": True, "hasDraft": False}

    try:
        data = json.loads(raw.decode("utf-8"))
    except Exception:
        return {"ok": False, "hasDraft": False, "error": "invalid_json"}

    if not isinstance(data, dict):
        return {"ok": False, "hasDraft": False, "error": "invalid_payload"}

    # Enforce freshness TTL for file-based handoff
    try:
        ts = int(data.get("ts") or 0)
        ttl = min(INBOX_TTL_SECONDS, max(10, int(data.get("ttl") or INBOX_TTL_SECONDS)))
    except (TypeError, ValueError):
        return {"ok": True, "hasDraft": False}

    now = int(time.time())
    age = now - ts
    if ts <= 0 or age < -10 or age > ttl:
        return {"ok": True, "hasDraft": False}

    # Support either direct draft_event fields or nested "icsPath"
    if isinstance(data.get("icsPath"), str) and data["icsPath"].strip():
        res = parse_ics_file(
            data["icsPath"],
            source_app=_normalize_source_app(data.get("sourceApp") or "ics"),
        )
    else:
        res = validate_draft_event(data)

    if res.get("ok"):
        return {"ok": True, "hasDraft": True, "draft": res["draft"]}
    return {"ok": False, "hasDraft": False, "error": res.get("error", "invalid_draft")}
