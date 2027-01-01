"""Independent calendar examples using Python zoneinfo and both wall clock folds."""

import datetime as dt
import json
from pathlib import Path
from zoneinfo import ZoneInfo

SEATTLE = ZoneInfo("America/Los_Angeles")
OUTPUT = Path(__file__).resolve().parents[1] / "schemas/vectors/seattle-curb.json"
# Columns are unknown, unpaid, paid, restricted and private property.
PATHS = {
    "truck": "needSpace ordinary meter restricted driveway",
    "container": "needBoxSpace unpaidBox paidBox restrictedBox driveway",
    "car": "passenger passenger passenger restricted driveway",
    "trailer": "trailer trailer trailer restricted driveway",
    "unsure": "ask ask ask restricted driveway",
}
TIMES = {
    "2027-01-01": ["00:00", "18:45"],
    "2027-03-14": ["00:00", "01:59", "02:00", "02:30", "02:59", "03:00", "08:00"],
    "2027-03-15": ["00:00", "08:00"],
    "2027-03-17": ["00:00", "07:30"],
    "2027-03-18": ["00:00"],
    "2027-06-17": ["08:00", "17:00", "23:59"],
    "2027-11-07": ["00:59", "01:00", "01:30", "01:59", "02:00", "08:00"],
    "2027-11-08": ["00:00", "08:00"],
    "2028-02-29": ["04:00", "12:00"],
}


def times(day, time):
    wall = dt.datetime.fromisoformat(f"{day}T{time}")
    possible = {
        int(wall.replace(tzinfo=SEATTLE, fold=f).timestamp()) for f in (0, 1)
    }
    return [ts for ts in possible if dt.datetime.fromtimestamp(ts, SEATTLE).replace(tzinfo=None) == wall]


def earlier(epoch, hours):
    return dt.datetime.fromtimestamp(epoch - hours * 3600, SEATTLE).strftime("%Y-%m-%d %H:%M")


def build():
    paths = []
    for city, fallback in [("inside", None), ("outside", "outside"), ("unsure", "unsureCity")]:
        for use, row in PATHS.items():
            for space, name in zip("unsure unpaid paid restricted offStreet".split(), row.split()):
                path = fallback or name
                clock = {"meter": "zone", "ordinary": "easels", "paidBox": "box", "unpaidBox": "box"}.get(path)
                paths.append(dict(city=city, equipment=use, space=space, path=path, clock=clock))

    minutes = []
    for day, choices in TIMES.items():
        for time in choices:
            values = times(day, time)
            stamp = values[0] if len(values) == 1 else None
            minutes.append(dict(day=day, time=time, instant=stamp,
                                post=earlier(stamp, 72) if stamp else None,
                                application=earlier(stamp, 24) if stamp else None,
                                reminder=earlier(times(day, "00:00")[0], 72)[:10]))
    return dict(paths=paths, minutes=minutes)


if __name__ == "__main__":
    OUTPUT.write_text(json.dumps(build(), indent=2) + "\n")
