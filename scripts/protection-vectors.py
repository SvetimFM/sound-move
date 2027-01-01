#!/usr/bin/env python3
"""Independent examples for the one-article check. Use decimal money."""
from decimal import Decimal as D, ROUND_CEILING, ROUND_FLOOR
from pathlib import Path
import json
import random

base = dict(route="interstate", kind="weight", one=True, range=False, rate="60", low="25", high="", price="700.00")
rows = []

def dec(text):
    return D(text.strip().replace(",", "."))

def add(state="example", **changes):
    input = {**base, **changes}
    row = dict(input=input, state=state)
    if state == "example":
        a = dec(input["low"])
        b = dec(input["high"]) if input["range"] else a
        r = dec(input["rate"])
        price = int(dec(input["price"]) * 100) if input["price"].strip() else None
        low = int((a*r).to_integral_value(rounding=ROUND_FLOOR))
        high = int((b*r).to_integral_value(rounding=ROUND_CEILING))
        row["example"] = dict(rate=int(r*100), low=int(a*100), high=int(b*100), min=low, max=high, price=price,
            gapMin=None if price is None else max(0,price-high),
            gapMax=None if price is None else max(0,price-low),
            rounded=a*r != low or b*r != high)
    rows.append(row)

add()
assert rows[0]["example"]["min"] == 1500 and rows[0]["example"]["gapMin"] == 68500
for route in ("interstate", "washington", "another", "unsure"):
    for kind in ("unclear", "weight", "replacement", "different"):
        if route == "unsure" or kind != "weight":
            add("guide",route=route,kind=kind)
        else:
            add("checkOne",route=route,one=False)
            add("checkRate",route=route,rate="")
            add(route=route,low="10",range=True,high="20",price="8")
            add(route=route,low="25,25",price="15,15")
            add(route=route,low="10000.00",price="9999999.99")
            add(route=route,low="  7.5 ",high="-1",price="   ")
            add(route=route,low="0.01",price="0.01")
            add(route=route,low="25",price="0.99")
            add(route=route,low="0000025",price="15")
for wrong in ("72", "74", "60.01", "59.99", "600", "1"):
    add("differentRate",rate=wrong)
for wrong in ("", "0", "-1", "1,000", "10000.01", "0.001", "25.", ".5", "1 2", "1e2",
              "$0.60", "5\n", "\t8", "+60", "6\u200b0", "７２", "27lb", "6 × 12", "55.0.0", "5,2.0", "1"*33):
    add("checkRate",rate=wrong,route="washington")
    add("checkLow",low=wrong)
    add("checkHigh",high=wrong,range=True)
    if wrong not in ("","10000.01"):
        add("checkPrice",price=wrong)
add("checkPrice",price="10000000")
add("checkPrice",price=" " * 33)
add("checkPrice",price=" \n")
add("checkLow",low=" " * 33)
add("checkRate",rate="0.60",route="washington")
add("checkHigh",range=True,high="24.99")
add(high="25",range=True,price="")
add(low="25.24",high="25.99",range=True,rate="72.50",route="washington")
add(rate="10000",low="10000",price="9999999.99",route="another")
add(rate="1",low="0.01",price="0.01",route="another")
randomizer = random.Random(42)
def between(n,m):
    return str(D(randomizer.randint(n,m))/100)
for i in range(120):
    add(route="another" if i % 2 == 0 else "washington",
        rate=between(100,999999),low=between(1,499999),range=True,high=between(500000,1000000),
        price=between(1,999999999) if i % 5 else "")
dest = Path(__file__).resolve().parents[1]/"schemas/vectors/one-article.json"
dest.write_text(json.dumps(rows,ensure_ascii=False,indent=2)+"\n")
print(len(rows), "checks including", sum(r["state"]=="example" for r in rows), "worked examples")
