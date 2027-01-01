"""Build the bilingual, blank US Letter renter referral sheet from public copy.

The contact labels, phone numbers, prompts, paragraphs and links come from
the fixed catalogue shipped in Homer. This script takes no move file.
"""
from __future__ import annotations

import argparse
import json
import subprocess
from pathlib import Path

from reportlab.lib.colors import HexColor
from reportlab.pdfbase.pdfmetrics import stringWidth
from reportlab.pdfgen.canvas import Canvas

ROOT = Path(__file__).resolve().parents[2]
NAME = "Rent help - Seattle and King County.pdf"
W, H = 612, 792
L, R = 35, 577
WIDTH = R - L
INK, GREEN, SUB, LINE, LIGHT, RUST = (HexColor(c) for c in (
    "#172f29", "#114f3d", "#40564e", "#708b7d", "#edf4ef", "#89411b"))
BODY, HEAVY, HEAD = "Helvetica", "Helvetica-Bold", "Times-Bold"
PANEL = (WIDTH - 24) / 2


def source():
    js = """import * as data from './kit/src/housing.mjs'
import { words } from './kit/src/assistance.mjs'
process.stdout.write(JSON.stringify({...data, danger: words.danger}))
"""
    return json.loads(subprocess.check_output(
        ["node", "--input-type=module", "-e", js], cwd=ROOT, encoding="utf-8"))


def wrap(s, width, font, size):
    lines = []
    for word in s.split():
        new = f"{lines[-1]} {word}" if lines else word
        if lines and stringWidth(new, font, size) <= width:
            lines[-1] = new
        else:
            lines.append(word)
    return lines


def build(out: Path):
    data = source()
    out.mkdir(parents=True, exist_ok=True)
    target = out / NAME
    c = Canvas(str(target), pagesize=(W, H), pageCompression=1,
               invariant=1, lang="en-US")
    c.setAuthor("Homer Seattle")
    c.setTitle("Seattle and King County | Rent help / Ayuda de vivienda")
    c.setSubject("Public renter resources in English and Spanish")
    c.setCreator("Homer Seattle")

    def line(y, start=L, end=R, width=0.65, color=LINE):
        c.setStrokeColor(color)
        c.setLineWidth(width)
        c.line(start, H - y, end, H - y)

    def write(x, y, msg, size=11, font=BODY, color=INK, limit=WIDTH, align="left"):
        msg.encode("cp1252")
        width = stringWidth(msg, font, size)
        if width > limit + 0.05:
            raise ValueError(f"Need {width:.1f} not {limit:.1f} for {msg}")
        if align == "right":
            x -= width
        if x < L - 0.1 or x + width > R + 0.1 or y < 25 or y > 762:
            raise ValueError(f"Bounds {msg}")
        c.setFont(font, size)
        c.setFillColor(color)
        c.drawString(x, H - y, msg)
        return width

    def paragraph(x, y, msg, width, size=11, leading=13.6, font=BODY, color=INK):
        for text in wrap(msg, width, font, size):
            write(x, y, text, size, font, color, width)
            y += leading
        return y

    def link(x, y, label, key, limit):
        item = data["resources"][key]
        url = item[3] if lang and len(item) == 4 else item[2]
        assert url.startswith("https://")
        span = write(x, y, label, 9.8, HEAVY, GREEN, limit)
        line(y + 1.8, x, x + span, 0.55, GREEN)
        c.linkURL(url, (x, H - y - 3, x + span, H - y + 9), relative=0, thickness=0)
        return x + span + 12

    # A short human - readable source accompanies every printed situation.
    sites = {
        "court": [("WashingtonLawHelp.org", "state"), ("Writ of Restitution", "writ")],
        "shelter": [("KCRHA.org", "shelter"), ("MarysPlaceSeattle.org", "family")],
        "notice": [("Seattle.gov · Renting in Seattle", "seattle"), ("Lockouts", "lockout")],
        "arrears": [("UWKC.org/renthelp", "intake")],
        "increase": [("Seattle.gov · EDRA", "increase")],
        "building": [("Seattle.gov · TRAO", "development")],
        "deposit": [("RCW 59.18.610", "charges"), ("Seattle.gov · SDCI", "city")],
        "listing": [("FTC.gov", "listing"), ("After a scam", "recovery")],
    }
    assert list(sites) == [row["key"] for row in data["topics"]]
    for lang in range(2):

        def tr(en, es):
            return es if lang else en

        def t(key):
            return data["words"][key][lang]

        write(L, 38, "HOMER   /   SEATTLE + KING COUNTY, WA", 9.4, HEAVY, GREEN)
        write(R, 38, tr("ENGLISH   /   ESPAÑOL AL DORSO      1 / 2",
                      "ESPAÑOL   /   ENGLISH ON REVERSE      2 / 2"),
              9.2, HEAVY, SUB, 245, "right")
        line(48, width=1.3, color=GREEN)
        write(L, 80, t("title"), 30.8, HEAD, INK)
        write(L, 101, data["danger"][lang], 12.3, HEAVY, RUST)
        c.setFillColor(LIGHT)
        c.rect(L, H - 202, WIDTH, 89, fill=1, stroke=0)
        phone_order = ["screening", "family", "city", "referral", "backup", "youth"]
        for i, key in enumerate(phone_order):
            x = L + 9 + (i % 3) * WIDTH / 3
            y = 128 + 42 * (i // 3)
            digits, en, es = data["phones"][key]
            write(x, y, tr(en, es), 9.8, HEAVY, INK, WIDTH / 3 - 13)
            write(x, y + 18, digits, 15.8, HEAVY, GREEN, WIDTH / 3 - 13)
        line(157, L + 9, R - 9, 0.38)
        y = paragraph(L, 219, t("phoneHours"), WIDTH, 10.5, 12.6)
        write(L, y, t("interpreter") + ' "' + t("interpreterLine") + '"', 10.5, HEAVY)
        link(R - 56, y, "WA211.org", "statewide", 56)

        # Row heights follow the longest paragraph in either column.
        rows = data["topics"]
        groups = list(zip(rows[::2], rows[1::2]))

        def size_of(row):
            return (len(wrap(row["title"][lang], PANEL, HEAD, 14.2)) * 15.1
                    + len(wrap(row["paper"][lang], PANEL, BODY, 11)) * 13.4 + 22)

        heights = [max(size_of(a), size_of(b)) for a, b in groups]
        top = y + 13
        leftover = 714 - top - sum(heights)
        if leftover < 0:
            raise ValueError(f"Over by {-leftover:.1f} points, {heights}")
        for index, pair in enumerate(groups):
            line(top, width=0.7)
            for x, row in zip((L, L + PANEL + 24), pair):
                base = paragraph(x, top + 15, row["title"][lang], PANEL, 14.2, 15.1, HEAD, GREEN)
                label_y = paragraph(x, base, row["paper"][lang], PANEL, 11, 13.4) + 0.4
                link_x = x
                for label, key in sites[row["key"]]:
                    if key == "writ" and lang:
                        label = "Orden de restitución"
                    if key == "lockout" and lang:
                        label = "Acceso negado"
                    if key == "seattle" and lang:
                        label = "Seattle.gov · Avisos del propietario"
                    if key == "recovery":
                        label = tr("FTC · After a scam", "FTC · Tras una estafa")
                    link_x = link(link_x, label_y, label, key, PANEL - (link_x - x))
            top += heights[index] + leftover / 4
        line(714, width=1.1, color=GREEN)
        bottom = paragraph(L, 729, t("note"), WIDTH, 10.2, 12.1, BODY, SUB)
        write(L, bottom + 3, t("check"), 9.8, HEAVY, SUB, 250)
        link(R - 156, bottom + 3, tr("Local 211 hours and languages", "Horario e idiomas del 211"), "hours", 156)
        c.showPage()
    c.save()
    return target


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("output", nargs="?", type=Path, default=ROOT / "output" / "pdf")
    print(build(parser.parse_args().output))
