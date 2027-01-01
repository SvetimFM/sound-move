#!/usr/bin/env python3
"""Independent exact arithmetic for a shift, then for the sum of shifts.

Run with --write to replace the shared file. Format it with Biome after.
"""
import argparse
from fractions import Fraction
import json
from math import ceil, floor
from pathlib import Path
from random import Random

OUT = Path(__file__).resolve().parents[1] / "schemas/vectors/hourly-recording.json"
limit = 999_999_999
rates = {}
cases = []


def cents(value):
    return {"currency": "USD", "amountCents": value}


def shift(name, n, extra=0, minimum=60, price=18000, people=None,
          kind="quarter", step=15, top=None, end=None, high=None):
    basis = ("crew" if people is None else "worker") + "_" + kind
    rates[name] = dict(category="labor", part="whole_move", basis=basis,
                       rateLow=cents(price), rateHigh=cents(price if top is None else top),
                       count=people, low=n, high=n if high is None else high,
                       travelLow=extra, travelHigh=extra if end is None else end,
                       minimum=minimum, increment=step,
                       allowance=None, mpgLow=None, mpgHigh=None)
    return name


def amount(rate, upper):
    minutes = rate["high"] + rate["travelHigh"] if upper else rate["low"] + rate["travelLow"]
    nearest = rate["basis"].endswith("_quarter")
    step = rate["increment"]
    groups = Fraction(minutes, step)
    # A whole number of minutes cannot land exactly halfway between quarters.
    duration = max(rate["minimum"], step * (round(groups) if nearest else ceil(groups)))
    assert duration > 0
    price = rate["rateHigh" if upper else "rateLow"]["amountCents"]
    return Fraction(duration * price * (rate["count"] or 1), 60)


def example(name, *lines, invalid=False):
    row = dict(name=name, lines=lines or [name])
    if not invalid:
        low, high = (sum(amount(rates[line], up) for line in row["lines"]) for up in (False, True))
        if high <= limit:
            row.update(low=floor(low), high=ceil(high))
    cases.append(row)


example(shift("nearest", 61))
example(shift("minute", 61, kind="time", step=1))
example(shift("up", 61, kind="time"))
example(shift("combine", 29, 31))
example(shift("alternate", 61, minimum=65))
example(shift("crew-range", 67, high=68))
example(shift("worker-range", 66, 1, people=3, end=2))
example(shift("four-small", 8, minimum=0, price=1))
example("exact sum", *(["four-small"] * 4))
example("alternating", "nearest", "four-small", "minute", "up", "worker-range")
example(shift("extreme", 10080, 10080, minimum=1, people=100, price=29761))
example(shift("too much", 10080, 10080, minimum=1, people=100, price=29762))
for n in range(1, 34):
    example(shift(f"minute {n}", n, minimum=1, price=14281))
rng = Random(261001)
for i in range(60):
    name = f"shift {i}"
    # Sweep each side of the midpoint with optional extra travel.
    total = rng.randint(3, 44) * 15 + 7 + i % 2
    travel = rng.randint(0, min(total - 1, 43))
    price = rng.randint(1, 56678)
    example(shift(name, total-travel, travel, minimum=rng.choice([1, 30, 65, 120, 240]),
                  people=rng.choice([None, 1, 2, 3, 10]), price=price, top=price + i,
                  high=total-travel+rng.randint(0, 30), end=travel+rng.randint(0, 15)))
for i in range(12):
    example(f"multi {i}", *(f"shift {n}" for n in rng.sample(range(60), 10)))
for name, delta in [
    ("zero observed", {"low": 0}), ("round to zero", {"minimum":0, "low":1, "travelLow":1,"travelHigh":1}),
    ("wrong increment", {"increment":10}), ("shift minimum", {"minimum": -1}),
    ("missing workers", {"basis": "worker_quarter"}), ("crew count", {"count": 4}),
    ("excess", {"high": 10081}), ("travel order", {"travelLow":15, "travelHigh":14}),
    ("surcharge hidden", {"mpgHigh": 10}), ("mixed", {"allowance":0}),
]:
    rates[name] = {**rates["nearest"], **delta}
    example(name, invalid=True)
assert [v["low"] for v in cases[:3]] == [18000, 18300, 22500]
data = json.dumps(dict(rates=rates, cases=cases), indent=2)
parser = argparse.ArgumentParser()
parser.add_argument("--write", action="store_true")
if parser.parse_args().write:
    OUT.write_text(data + "\n")
assert json.loads(OUT.read_text()) == json.loads(data)
print(f"Verified {len(cases)} hourly examples")
