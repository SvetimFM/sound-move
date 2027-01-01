"""Check the public bilingual referral sheet. Run after housing.py."""

from __future__ import annotations

import argparse
import re
from pathlib import Path

import pdfplumber
from pypdf import PdfReader

from housing import H, L, NAME, R, ROOT, W, source

NUMBERS = {
    "screening": "1-855-657-8387",
    "family": "206-245-1026",
    "city": "206-684-5700",
    "referral": "211",
    "backup": "1-877-211-9274",
    "youth": "1-800-495-7802",
}
SITES = (
    "statewide", "state", "writ", "shelter", "family", "seattle", "lockout", "intake", "increase",
    "development", "charges", "city", "listing", "recovery", "hours",
)


def overlap(a, b):
    return (max(a[0], b[0]) + 0.15 < min(a[2], b[2])
            and max(a[1], b[1]) + 0.15 < min(a[3], b[3]))


def check(filename):
    data = source()
    reader = PdfReader(filename)
    assert len(reader.pages) == 2 and not reader.is_encrypted
    assert not reader.get_fields()
    for key in ["/OpenAction", "/AA", "/Names", "/AcroForm", "/AF"]:
        assert key not in reader.root_object, key
    assert {k: v[0] for k, v in data["phones"].items()} == NUMBERS
    assert len(data["topics"]) == 8
    with pdfplumber.open(filename) as pdf:
        for lang, page in enumerate(reader.pages):
            assert tuple(page.mediabox) == (0, 0, W, H)
            assert not page.get("/AA") and not page.get("/Rotate")
            text = page.extract_text()
            flat = " ".join(text.split())
            for key in ["title", "phoneHours", "interpreter", "interpreterLine", "check", "note"]:
                assert data["words"][key][lang] in flat, key
            assert data["danger"][lang] in flat
            assert text.count("911") == 1
            for number, en, es in data["phones"].values():
                assert text.splitlines().count(number) == 1, number
                assert (es if lang else en) + " " + number in flat, number
            assert sorted(re.findall(r"\b(?:1-)?\d{3}-\d{3}-\d{4}\b", flat)) == sorted(
                n for n in NUMBERS.values() if n != "211")
            for row in data["topics"]:
                block = row["title"][lang] + " " + row["paper"][lang]
                assert flat.count(block) == 1, block

            # Bounding boxes use top-down coordinates here.
            areas = []
            targets = []
            for ref in page["/Annots"]:
                a = ref.get_object()
                assert a["/Subtype"] == "/Link" and "/AA" not in a and "/Dest" not in a
                assert a["/A"]["/S"] == "/URI" and "/Next" not in a["/A"]
                targets.append(a["/A"]["/URI"])
                x0, y0, x1, y1 = map(float, a["/Rect"])
                assert L - .1 <= x0 < x1 <= R + .1 and 25 < y0 < y1 < 765
                area = (x0, H - y1, x1, H - y0)
                assert not any(overlap(area, other) for other in areas)
                areas.append(area)
            expected = []
            for site in SITES:
                values = data["resources"][site]
                expected.append(values[-1] if lang else values[2])
            assert targets == expected and all(url.startswith("https://") for url in targets)

            glyphs = []
            for c in pdf.pages[lang].chars:
                assert c["size"] >= 9 and c["text"] != "\ufffd", c
                box = (c["x0"], c["top"], c["x1"], c["bottom"])
                assert L - .1 <= box[0] < box[2] <= R + .1 and 26 < box[1] < box[3] < 765
                glyphs.append(box)
            active = []
            for box in sorted(glyphs, key=lambda v: v[1]):
                active = [prev for prev in active if prev[3] > box[1]]
                assert not any(overlap(box, prev) for prev in active), box
                active.append(box)
            for area in areas:
                label = [box for box in glyphs if overlap(box, area)]
                assert len(label) > 5
                assert all(area[0] - .1 <= b[0] and b[2] <= area[2] + .1 for b in label)
            print(f"Side {lang + 1} | 8 topics, 6 numbers, {len(targets)} links, "
                  f"{len(glyphs)} glyphs in bounds")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("output", nargs="?", type=Path, default=ROOT / "output" / "pdf")
    check(parser.parse_args().output / NAME)
