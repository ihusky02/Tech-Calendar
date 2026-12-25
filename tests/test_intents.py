#!/usr/bin/env python3
"""Unit tests for Tech-Calendar Stage 1: calendar.draft_event v1, URI, ICS, and inbox."""

import json
import os
import sys
import tempfile
import time
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "python"))
import techcalendar_backend as backend  # noqa: E402


class TestDraftEventValidation(unittest.TestCase):
    def test_valid_fishmessage_draft(self) -> None:
        payload = json.dumps({
            "v": 1,
            "action": "calendar.draft_event",
            "sourceApp": "fishmessage",
            "sourceLabel": "Dr Kowalski\x00\n",
            "title": "Wizyta u dentysty\r\n",
            "startIso": "2026-12-28T10:30:00",
            "endIso": "2026-12-28T11:15:00",
            "location": "ul. Kwiatowa 12",
            "description": "Przypominamy o wizycie.\r\nProsimy przyjść 10 min wcześniej.",
            "sourceRef": {"phone": "+48 600-123-456", "url": "https://klinika.example.pl/wizyta"},
            "reminderMinutes": 30,
        })
        res = backend.validate_draft_event(payload)
        self.assertTrue(res["ok"], res)
        d = res["draft"]
        self.assertEqual(d["sourceApp"], "fishmessage")
        self.assertEqual(d["sourceLabel"], "Dr Kowalski")
        self.assertEqual(d["title"], "Wizyta u dentysty")
        self.assertTrue(d["hasStart"])
        self.assertEqual((d["startYear"], d["startMonth"], d["startDay"], d["startHour"], d["startMinute"]), (2026, 12, 28, 10, 30))
        self.assertEqual((d["endYear"], d["endMonth"], d["endDay"], d["endHour"], d["endMinute"]), (2026, 12, 28, 11, 15))
        self.assertFalse(d["allDay"])
        self.assertEqual(d["reminderSeconds"], 1800)
        self.assertEqual(d["sourcePhone"], "+48 600-123-456")
        self.assertIn("https://klinika.example.pl/wizyta", d["description"])

    def test_rejects_bad_url_scheme_and_bad_version(self) -> None:
        res_ver = backend.validate_draft_event({"v": 2, "title": "Future"})
        self.assertFalse(res_ver["ok"])

        res_url = backend.validate_draft_event({
            "v": 1,
            "title": "Test",
            "sourceRef": {"url": "javascript:alert(1)"},
        })
        self.assertTrue(res_url["ok"])
        self.assertEqual(res_url["draft"]["sourceUrl"], "")
        self.assertNotIn("javascript:", res_url["draft"]["description"])

    def test_date_only_defaults_to_all_day(self) -> None:
        res = backend.validate_draft_event({
            "v": 1,
            "title": "Urlop",
            "startIso": "2027-01-10",
            "endIso": "2027-01-12",
        })
        self.assertTrue(res["ok"])
        d = res["draft"]
        self.assertTrue(d["allDay"])
        self.assertEqual((d["startYear"], d["startMonth"], d["startDay"]), (2027, 1, 10))
        self.assertEqual((d["endYear"], d["endMonth"], d["endDay"]), (2027, 1, 12))

    def test_rejects_empty_and_oversized_payloads(self) -> None:
        self.assertFalse(backend.validate_draft_event({"v": 1})["ok"])
        huge = json.dumps({"v": 1, "title": "x" * 40000})
        self.assertFalse(backend.validate_draft_event(huge)["ok"])


class TestUriAndIcsParsing(unittest.TestCase):
    def test_tech_calendar_uri(self) -> None:
        uri = (
            "tech-calendar://event/new?title=Koncert%20w%20Krakowie"
            "&start=2026-12-30T19:00&location=Tauron%20Arena&source=tech-web"
            "&url=https%3A%2F%2Ftickets.example.com%2F123&reminder=60"
        )
        res = backend.parse_tech_calendar_uri(uri)
        self.assertTrue(res["ok"], res)
        d = res["draft"]
        self.assertEqual(d["sourceApp"], "tech-web")
        self.assertEqual(d["title"], "Koncert w Krakowie")
        self.assertEqual(d["location"], "Tauron Arena")
        self.assertEqual((d["startHour"], d["startMinute"]), (19, 0))
        self.assertEqual((d["endHour"], d["endMinute"]), (20, 0))
        self.assertEqual(d["reminderSeconds"], 3600)

    def test_ics_folded_lines_escapes_and_valarm(self) -> None:
        ics = (
            "BEGIN:VCALENDAR\r\n"
            "VERSION:2.0\r\n"
            "BEGIN:VEVENT\r\n"
            "SUMMARY:Spotkanie\\, projekt\r\n"
            "  TechSuite\r\n"
            "DTSTART:20261229T140000\r\n"
            "DURATION:PT1H30M\r\n"
            "LOCATION:Sala 4\\; piętro 2\r\n"
            "DESCRIPTION:Linia 1\\nLinia 2\r\n"
            "URL:https://meet.example.org/room\r\n"
            "BEGIN:VALARM\r\n"
            "TRIGGER:-PT15M\r\n"
            "ACTION:DISPLAY\r\n"
            "END:VALARM\r\n"
            "END:VEVENT\r\n"
            "BEGIN:VEVENT\r\n"
            "SUMMARY:Drugie wydarzenie\r\n"
            "DTSTART:20261230T100000\r\n"
            "END:VEVENT\r\n"
            "END:VCALENDAR\r\n"
        )
        res = backend.parse_ics_content(ics)
        self.assertTrue(res["ok"], res)
        d = res["draft"]
        self.assertEqual(d["title"], "Spotkanie, projekt TechSuite")
        self.assertEqual(d["location"], "Sala 4; piętro 2")
        self.assertIn("Linia 1\nLinia 2", d["description"])
        self.assertIn("https://meet.example.org/room", d["description"])
        self.assertEqual((d["startHour"], d["startMinute"]), (14, 0))
        self.assertEqual((d["endHour"], d["endMinute"]), (15, 30))
        self.assertEqual(d["reminderSeconds"], 900)
        self.assertEqual(d["totalEvents"], 2)

    def test_ics_all_day_exclusive_dtend(self) -> None:
        ics = (
            "BEGIN:VCALENDAR\n"
            "BEGIN:VEVENT\n"
            "SUMMARY:Nowy Rok\n"
            "DTSTART;VALUE=DATE:20270101\n"
            "DTEND;VALUE=DATE:20270102\n"
            "END:VEVENT\n"
            "END:VCALENDAR\n"
        )
        res = backend.parse_ics_content(ics)
        self.assertTrue(res["ok"], res)
        d = res["draft"]
        self.assertTrue(d["allDay"])
        self.assertEqual((d["startYear"], d["startMonth"], d["startDay"]), (2027, 1, 1))
        self.assertEqual((d["endYear"], d["endMonth"], d["endDay"]), (2027, 1, 1))


class TestInboxHandoff(unittest.TestCase):
    def test_consume_valid_and_single_use(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            inbox_file = Path(td) / "calendar_draft.json"
            orig = backend.INBOX_DRAFT_FILE
            backend.INBOX_DRAFT_FILE = inbox_file
            try:
                payload = {
                    "v": 1,
                    "action": "calendar.draft_event",
                    "sourceApp": "fishmessage",
                    "title": "Odbiór paczki",
                    "startIso": "2026-12-27T12:00:00",
                    "ts": int(time.time()),
                    "ttl": 120,
                }
                inbox_file.write_text(json.dumps(payload), encoding="utf-8")
                res1 = backend.consume_inbox_draft()
                self.assertTrue(res1["ok"])
                self.assertTrue(res1["hasDraft"])
                self.assertEqual(res1["draft"]["title"], "Odbiór paczki")
                self.assertFalse(inbox_file.exists())

                res2 = backend.consume_inbox_draft()
                self.assertTrue(res2["ok"])
                self.assertFalse(res2["hasDraft"])
            finally:
                backend.INBOX_DRAFT_FILE = orig

    def test_rejects_expired_and_symlink(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            inbox_file = Path(td) / "calendar_draft.json"
            real_file = Path(td) / "target.json"
            orig = backend.INBOX_DRAFT_FILE
            backend.INBOX_DRAFT_FILE = inbox_file
            try:
                # Expired payload
                inbox_file.write_text(
                    json.dumps({"v": 1, "title": "Stary", "ts": int(time.time()) - 999, "ttl": 60}),
                    encoding="utf-8",
                )
                res_exp = backend.consume_inbox_draft()
                self.assertFalse(res_exp["hasDraft"])
                self.assertFalse(inbox_file.exists())

                # Symlink must be rejected without following
                real_file.write_text(
                    json.dumps({"v": 1, "title": "Symlink", "ts": int(time.time()), "ttl": 60}),
                    encoding="utf-8",
                )
                os.symlink(str(real_file), str(inbox_file))
                res_sym = backend.consume_inbox_draft()
                self.assertFalse(res_sym["hasDraft"])
                self.assertTrue(real_file.exists())
            finally:
                backend.INBOX_DRAFT_FILE = orig


if __name__ == "__main__":
    unittest.main()
