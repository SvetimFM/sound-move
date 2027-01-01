#!/usr/bin/env python3
"""Reference examples for local time, durations and partial hourly paperwork.

Regenerate with --write, then format with Biome. Neither client is used.
"""
import argparse
from datetime import datetime, timedelta, timezone
from fractions import Fraction
from itertools import product
import json
from math import ceil, floor
from pathlib import Path
from random import Random
from zoneinfo import ZoneInfo

OUT = Path(__file__).resolve().parents[1] / "schemas/vectors/crew-time.json"
pacific = ZoneInfo("America/Los_Angeles")
walls = []
bills = []


def wall(text, city="seattle", fixed=None):
    row = dict(local=text, zone=city)
    walls.append(row)
    try:
        local = datetime.strptime(text, "%Y-%m-%d %H:%M")
    except ValueError:
        return
    if local.strftime("%Y-%m-%d %H:%M") != text:
        return
    if fixed is not None:
        candidates = [local.replace(tzinfo=timezone(timedelta(minutes=fixed)))]
    elif city in ("seattle", "earlier", "later"):
        # UTC round trips eliminate readings inside the spring gap.
        valid = {}
        for fold in [0, 1]:
            aware = local.replace(tzinfo=pacific, fold=fold)
            if datetime.fromtimestamp(aware.timestamp(), pacific).replace(tzinfo=None) == local:
                valid[aware.timestamp()] = aware
        candidates = [valid[t] for t in sorted(valid)]
        if city == "seattle" and len(candidates) != 1:
            return
        if city != "seattle" and len(candidates) != 2:
            return
        if city == "later":
            candidates.reverse()
    else:
        return
    date = candidates[0]
    if 2000 <= date.astimezone(timezone.utc).year <= 2099:
        row.update(minute=int(date.timestamp() / 60), offset=int(date.utcoffset().total_seconds() / 60))


for local in [
    "2027-01-08 09:05", "2027-11-01 00:00", "2027-12-31 23:59",
    "2027-02-29 00:01", "2028-02-29 00:01", "2028-04-31 01:00", "2028-08-01 24:00",
    "2027-00-08 07:07", "2027-13-08 07:07", "2027-01-00 05:00", "2027-02-28 02:60",
    "2027-2-10 04:01", "2027-01-08 7:07", "2027-01-08 07:07:32", "09:05",
    "2000-01-01 00:00", "2099-12-31 23:59", "1999-01-01 00:00", "2100-01-01 00:00",
]:
    wall(local)
for day in ["2027-03-14", "2027-11-07", "2028-03-12", "2028-11-05"]:
    for t, zone in product(["00:55", "01:00", "01:15", "01:59", "02:00", "02:35", "03:00"],
                           ["seattle", "earlier", "later"]):
        wall(f"{day} {t}", zone)
for value, offset in [("-12:00", -720), ("+14:00", 840), ("+05:45", 345), ("+00:00", 0),
                      ("-08:00", -480), ("-07:00", -420), ("-09:30", -570),
                      ("+12:45", 765), ("-00:00", None), ("-13:00", None),
                      ("+14:15", None), ("+01:60", None), ("0545", None),
                      ("+01:23", None), ("5", None), ("", None)]:
    wall("2027-11-07 01:30", value, offset)

durations = [
    dict(text=k, minutes=v) for k, v in [
        ("", None), ("  ", None), ("0", 0), ("0 h", 0), ("1", 1), (" 210 ", 210),
        ("210 min", 210), ("210min", 210), ("03:30", 210), ("3:30", 210),
        ("3.5 h", 210), ("3.500000h", 210), ("3.50 H", 210), ("3.05h", 183),
        ("0.25h", 15), ("1.1 h", 66), ("1:59", 119), ("24:00", 1440),
        ("168h", 10080), ("10080", 10080), ("0:00", 0), ("00:09", 9),
    ]
] + [dict(text=t) for t in [
    "3.5", "3.333 h", "210m", ".5 h", "1:", ":30", "3:5", "3:60", "3:05 h", "00:0",
    "1.59h", "-1", "-0:30", "5.5min", "+5", "21O", "２１０", "5 5", "2h 5m",
    "3:30:00", "0.0000001h", "3,5h", "210 minutes", "1e2", "9999999999", "10081", "168:01",
]]


def price(n):
    return None if n is None else dict(amountCents=n, currency="USD")


def diff(n, interval):
    if n is None or interval is None:
        return None
    low, high = interval
    if n > high:
        return dict(direction="above", delta=[n - high, n - low])
    if n < low:
        return dict(direction="below", delta=[low - n, high - n])
    return dict(direction="within", delta=[0, 0])


def sample(name, work=153, trip=25, stop=15, delay=12, away=0, complete=True,
           recording="nearest", increment=None, minimum=60, outside=0, drive="include",
           wait="unknown", basis="crew", rate=18000, workers=None, varies=False,
           charged=210, amount=63000):
    assert 0 < work and work + trip + stop + delay + away <= 1440
    bill = dict(recording=recording, increment=increment, minimum=minimum, outside=outside,
                drive=drive, wait=wait, basis=basis, rate=price(rate), workers=workers, varies=varies,
                chargedMinutes=charged, chargedAmount=price(amount))
    times = dict(work=work, drive=trip, pause=stop, wait=delay, unseen=away)
    # Exhaust all four inclusion choices before taking extrema.
    choices = {"include": [True], "exclude": [False], "unknown": [False, True]}
    possible = [work + t * trip + d * delay for t, d in product(choices[drive], choices[wait])]
    known = complete and not away and minimum is not None and outside is not None
    minutes, total, cents = None, None, None
    if known and recording != "unknown":
        total = [min(possible) + outside, max(possible) + outside]
        step = {"minute": 1, "nearest": 15, "up": increment}[recording]
        groups = [Fraction(t + outside, step) for t in possible]
        recorded = [max(minimum, step * (round(f) if recording == "nearest" else ceil(f))) for f in groups]
        if min(recorded) > 0:
            minutes = [min(recorded), max(recorded)]
            people = 1 if basis == "crew" else workers if basis == "worker" and not varies else None
            if rate is not None and people:
                values = [Fraction(rate * n * people, 60) for n in recorded]
                cents = [floor(min(values)), ceil(max(values))]
                if cents[1] > 999999999:
                    cents = None
        else:
            total = None
    bills.append(dict(name=name, times=times, complete=complete, bill=bill, total=total,
                      minutes=minutes, cents=cents, timeDiff=diff(charged, minutes),
                      priceDiff=diff(amount, cents)))


sample("ELEVATOR")
sample("PAID LESS", charged=118, amount=41881)
sample("INSIDE", charged=183, amount=54001)
sample("OPEN", complete=False)
sample("LEFT TO RETURN KEYS", away=61)
sample("WHOLE JOB UNCLEAR", basis="unknown")
sample("NO WORKER COUNT", basis="worker")
sample("SHIFT CHANGE", basis="worker", varies=True)
sample("PRICE MISSING", rate=None)
sample("HOW RECORDED", recording="unknown")
sample("MINIMUM MISSING", minimum=None)
sample("TRAVEL MISSING", outside=None)
sample("HOURS ONLY", amount=None, rate=None)
sample("ZERO BILL", amount=0, charged=0)
sample("FREE RATE", rate=0)
sample("MONEY ONLY", charged=None)
sample("ZERO ROUND", work=7, trip=0, delay=10, minimum=0)
sample("QUARTER WITH MINIMUM", work=7, trip=0, delay=0, minimum=4)
sample("OVER LIMIT", work=1440, trip=0, stop=0, delay=0, rate=999999999)
sample("EXTRA TRAVEL", outside=1440, minimum=10080, rate=115)
sample("ONE CENT", work=67, trip=0, stop=0, delay=0, rate=1, basis="worker", workers=3, amount=3)
sample("ONE CENT OVER", work=68, trip=0, stop=0, delay=0, rate=1, basis="worker", workers=3, amount=5)
rng = Random(9305)
for i, (ride, idle, method, group) in enumerate(product(
        ["unknown", "include", "exclude"], ["unknown", "include", "exclude"],
        ["nearest", "minute", "up"], [None, 1, 2, 3, 100])):
    step = rng.choice([2, 3, 6, 15, 20, 30, 60, 90, 240]) if method == "up" else None
    sample(f"MIX {i:03}", work=rng.randint(1, 680), trip=rng.randint(1, 130),
           stop=rng.randint(1, 45), delay=rng.randint(1, 160), drive=ride, wait=idle,
           recording=method, increment=step, outside=rng.randint(0, 100),
           minimum=rng.randint(0, 4) * (step or rng.choice([7, 15, 30, 60])),
           basis="worker" if group else "crew", workers=group, rate=rng.randint(1, 28000),
           charged=rng.randint(0, 880), amount=rng.randint(0, 480000))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args()
    data = dict(walls=walls, durations=durations, bills=bills)
    if args.write:
        OUT.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
    else:
        assert json.loads(OUT.read_text()) == data, "unexpected crew example drift"
    print("Verified", len(walls), "clock readings,", len(durations), "durations,", len(bills), "bill examples")


if __name__ == "__main__":
    main()
