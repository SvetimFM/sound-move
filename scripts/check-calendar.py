#!/usr/bin/env python3
"""Independently check the two synthetic exports against calendar-ranges.json.

Strictly the Homer no-label all-day profile for these fixtures. Does not
import calendars, start another program, or display customer-entered text.
"""
import argparse
import json
import re
from collections import Counter
from datetime import date, datetime, timedelta
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FIELDS = {
    "UID", "DTSTAMP", "DTSTART;VALUE=DATE", "DTEND;VALUE=DATE",
    "CLASS", "TRANSP", "SUMMARY",
}
TITLES = {
    "PRODID:-//Homer//Moving checklist//EN": "Move · Reminder",
    "PRODID:-//Homer//Seattle v1//EN": "Other reminder",
}
STAMP = "20270115T080000Z"


def check(ok, message):
    if not ok:
        raise ValueError(message)


def dates():
    result = Counter()
    for row in json.loads((ROOT / "schemas/vectors/calendar-ranges.json").read_text()):
        first, last, today = (date.fromisoformat(row[k]) for k in ("first", "last", "today"))
        check(first <= last and (last >= today) == row["visible"], "bad fixture range or visibility")
        end = last + timedelta(days=1)
        check(end.strftime("%Y%m%d") == row["dtend"], "bad fixture boundary")
        result[first, end] += 1
    check(sum(result.values()) == 14, "expected 14 synthetic reminders")
    return result


def read_date(text):
    check(re.fullmatch("[0-9]{8}", text), "bad DATE")
    return datetime.strptime(text, "%Y%m%d").date()


def decode(data):
    check(data.endswith(b"\r\n"), "missing final CRLF")
    lines = []
    for raw in data[:-2].split(b"\r\n"):
        check(0 < len(raw) <= 75, "bad content line length")
        text = raw.decode("utf-8")
        check(text.isprintable(), "control character or line break")
        if text.startswith(" "):
            check(lines and text[1:], "bad continuation")
            lines[-1] += text[1:]
        else:
            lines.append(text)

    check(len(lines) >= 5 and lines[:2] == ["BEGIN:VCALENDAR", "VERSION:2.0"], "bad header")
    product = lines[2]
    check(product in TITLES and lines[3] == "CALSCALE:GREGORIAN", "unexpected product or scale")
    check(lines[-1] == "END:VCALENDAR", "bad trailer")
    ids = set()
    seen = Counter()
    current = None
    for line in lines[4:-1]:
        if line == "BEGIN:VEVENT":
            check(current is None, "nested event")
            current = {}
            continue
        check(current is not None, "unexpected calendar property")
        if line != "END:VEVENT":
            name, colon, value = line.partition(":")
            check(colon and name in FIELDS and name not in current, "unexpected or repeated property")
            current[name] = value
            continue
        check(FIELDS == set(current), "missing property")
        uid = current["UID"]
        check(re.fullmatch(r"[0-9a-f]{8}(?:-?[0-9a-f]{4}){3}-?[0-9a-f]{12}@homer\.invalid", uid),
              "bad Homer UID")
        check(uid not in ids, "duplicate event ID")
        ids.add(uid)
        check(current["CLASS"] == "PRIVATE" and current["TRANSP"] == "TRANSPARENT", "privacy or busy flag")
        check(current["SUMMARY"] == TITLES[product], "unexpected reminder title")
        check(current["DTSTAMP"] == STAMP, "wrong UTC stamp")
        start = read_date(current["DTSTART;VALUE=DATE"])
        end = read_date(current["DTEND;VALUE=DATE"])
        check(start < end, "zero length or reversed dates")
        seen[start, end] += 1
        current = None
    check(current is None and seen == dates(), "missing, repeated or shifted date ranges")
    return product


def negative_controls(data):
    first_uid = re.search(rb"UID:[^\r]+", data).group()
    for corrupted in (
        data.replace(b"\r\n", b"\n"),
        data.replace(b"20270316", b"20270315", 1),
        data.replace(b"20280229", b"20280230", 1),
        data.replace(b"CLASS:PRIVATE", b"CLASS:PUBLIC", 1),
        data.replace(b"TRANSP:TRANSPARENT", b"TRANSP:OPAQUE", 1),
        data.replace(b"END:VEVENT", b"ATTENDEE:example\r\nEND:VEVENT", 1),
        data.replace(b"SUMMARY:", b"SUMMARY:Private ", 1),
        data.replace(b"SUMMARY:", b"SUMMARY:" + b"X" * 76, 1),
        re.sub(rb"UID:[^\r]+", first_uid, data),
        data[:data.rfind(b"BEGIN:VEVENT")] + b"END:VCALENDAR\r\n",
    ):
        check(corrupted != data, "unexercised negative control")
        try:
            decode(corrupted)
        except ValueError:
            continue
        raise ValueError("invalid control accepted")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("files", type=Path, nargs="+", help="One synthetic .ics per client")
    args = parser.parse_args()
    products = set()
    for source in args.files:
        raw = source.read_bytes()
        origin = decode(raw)
        check(origin not in products, "same client twice")
        products.add(origin)
        negative_controls(raw)
        print(f"OK {origin} · 14 private all-day reminders and 10 rejected controls")
