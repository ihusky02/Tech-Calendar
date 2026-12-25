#!/usr/bin/env python3
"""techcalendar_settings_helper.py - Drop-in TechApps Settings plugin helper for Tech-Calendar."""

from __future__ import annotations

import json
import os
from pathlib import Path
from typing import Any, Dict

TC_DATA = Path.home() / ".local" / "share" / "harbour-tech-calendar"
TC_SETTINGS = TC_DATA / "settings.json"
TC_CHANNEL = TC_DATA / "update_channel"
TC_SYS = Path("/usr/share/harbour-tech-calendar")

TC_DEFAULTS: Dict[str, Any] = {
    "defaultView": "agenda",
    "firstDayOfWeek": 1,
    "use24HourFormat": True,
    "showWeekNumbers": True,
    "defaultReminderMinutes": 15,
}


def _read_json(path: Path, default: Any) -> Any:
    try:
        if path.is_file():
            with open(path, "r", encoding="utf-8") as f:
                return json.load(f)
    except Exception:
        pass
    return default


def _write_json(path: Path, data: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
    os.replace(tmp, path)


def _read_ver() -> str:
    for p in (TC_DATA / "runtime" / "VERSION", TC_SYS / "VERSION"):
        try:
            if p.is_file():
                v = p.read_text(encoding="utf-8").strip()
                if v:
                    return v
        except Exception:
            pass
    return "0.1.2"


def _read_channel() -> str:
    try:
        if TC_CHANNEL.is_file():
            v = TC_CHANNEL.read_text(encoding="utf-8").strip().lower()
            if v in ("stable", "alpha"):
                return v
    except Exception:
        pass
    return "stable"


def _write_channel(channel: str) -> str:
    ch = "alpha" if str(channel).strip().lower() == "alpha" else "stable"
    TC_CHANNEL.parent.mkdir(parents=True, exist_ok=True)
    TC_CHANNEL.write_text(ch + "\n", encoding="utf-8")
    return ch


def get_settings() -> Dict[str, Any]:
    raw = _read_json(TC_SETTINGS, {})
    cfg = dict(TC_DEFAULTS)
    if isinstance(raw, dict):
        dv = str(raw.get("defaultView") or "agenda")
        if dv in ("agenda", "month", "three_day", "week", "day"):
            cfg["defaultView"] = dv
        if raw.get("firstDayOfWeek") in (0, 1):
            cfg["firstDayOfWeek"] = int(raw["firstDayOfWeek"])
        if "use24HourFormat" in raw:
            cfg["use24HourFormat"] = bool(raw["use24HourFormat"])
        if "showWeekNumbers" in raw:
            cfg["showWeekNumbers"] = bool(raw["showWeekNumbers"])
        try:
            rem = int(raw.get("defaultReminderMinutes", 15))
            if rem in (-1, 0, 5, 15, 30, 60, 1440):
                cfg["defaultReminderMinutes"] = rem
        except Exception:
            pass
    cfg["updateChannel"] = _read_channel()
    cfg["version"] = _read_ver()
    return cfg


def save_settings(patch: Dict[str, Any]) -> Dict[str, Any]:
    cur = get_settings()
    cur.pop("updateChannel", None)
    cur.pop("version", None)
    if isinstance(patch, dict):
        if "defaultView" in patch and patch["defaultView"] in ("agenda", "month", "three_day", "week", "day"):
            cur["defaultView"] = str(patch["defaultView"])
        if "firstDayOfWeek" in patch and int(patch["firstDayOfWeek"]) in (0, 1):
            cur["firstDayOfWeek"] = int(patch["firstDayOfWeek"])
        if "use24HourFormat" in patch:
            cur["use24HourFormat"] = bool(patch["use24HourFormat"])
        if "showWeekNumbers" in patch:
            cur["showWeekNumbers"] = bool(patch["showWeekNumbers"])
        if "defaultReminderMinutes" in patch:
            rem = int(patch["defaultReminderMinutes"])
            if rem in (-1, 0, 5, 15, 30, 60, 1440):
                cur["defaultReminderMinutes"] = rem
        if "updateChannel" in patch:
            _write_channel(str(patch["updateChannel"]))
    _write_json(TC_SETTINGS, cur)
    return get_settings()


def get_summary() -> Dict[str, str]:
    tc = get_settings()
    view_map = {
        "agenda": "Agenda",
        "month": "Miesiąc",
        "three_day": "3 dni",
        "week": "Tydzień",
        "day": "Dzień",
    }
    return {
        "version": tc["version"],
        "summary": f"{view_map.get(tc['defaultView'], tc['defaultView'])} • {'24h' if tc['use24HourFormat'] else '12h'} • {tc['updateChannel']}",
    }
