"""Check blank pages, link destinations and an isolated round trip of every field.

Use python3 kit/paper/check.py [OUTPUT_DIR] [--samples TEMP_DIR].
Samples are deliberately fictional. Never distribute filled test files.
"""

from __future__ import annotations

import argparse
from io import BytesIO
from pathlib import Path
from urllib.parse import urlsplit

import pdfplumber
from pypdf import PdfReader, PdfWriter

from check_streams import inspect as read_streams
from make import LINKS


MARKS = {"p1_party", "p1_call", "p1_signed", "p3_check", "p3_coverage"} | {
    f"p2_{side}_{index}" for side in ("out", "in") for index in range(1, 17)
}


def intersect(a, b):
    return max(a[0], b[0]) + .2 < min(a[2], b[2]) and max(a[1], b[1]) + .2 < min(a[3], b[3])


def inspect(reader, expected=None):
    assert len(reader.pages) == 4 and not reader.is_encrypted
    root = reader.root_object
    assert not any(key in root for key in ["/OpenAction", "/AA", "/Names"])
    values = reader.get_fields()
    assert len(values) == 159 and MARKS <= values.keys()
    seen = set()
    links = set()
    bounds = []
    for page in reader.pages:
        assert tuple(page.mediabox) == (0, 0, 612, 792)
        assert not page.get("/AA")
        area = []
        for ref in page["/Annots"]:
            a = ref.get_object()
            x0, y0, x1, y1 = map(float, a["/Rect"])
            assert 37.9 <= x0 < x1 <= 574.1 and 32 < y0 < y1 < 761
            if a["/Subtype"] == "/Link":
                assert a["/A"]["/S"] == "/URI"
                url = a["/A"]["/URI"]
                assert urlsplit(url).scheme == "https" and url in LINKS.values()
                links.add(url)
                continue
            assert a["/Subtype"] == "/Widget" and "/A" not in a and "/AA" not in a
            name = str(a["/T"])
            assert name in values and name not in seen and str(a["/TU"]).strip()
            seen.add(name)
            # Area in top-left coordinates for comparison with static glyphs.
            rect = (x0, 792-y1, x1, 792-y0)
            assert not any(intersect(rect, other) for other in area), name
            area.append(rect)
            assert a["/F"] & 4 and not (a["/F"] & 3)
            actual = a["/V"]
            assert actual == values[name]["/V"]
            assert a["/FT"] == "/Tx" and int(a["/MaxLen"]) > 0
            assert (int(a["/MaxLen"]) == 1) == (name in MARKS), name
            if name in MARKS:
                assert str(a["/TU"]).endswith(("Type X", "Escriba X"))
            assert actual == (expected[name] if expected else ""), name
            stream = a["/AP"]["/N"].get_object().get_data()
            assert stream, name
            if expected and expected[name]:
                # Check the drawn stream as well as the logical /V. An encoded
                # string may be represented in hex by a PDF writer.
                assert b"Tj" in stream or b"TJ" in stream, name
        bounds.append(area)
    assert links == set(LINKS.values())
    assert seen == set(values)
    return bounds


def check(path: Path, lang, samples):
    streams, errors = read_streams(path.read_bytes(), 4)
    if not streams or errors:
        raise ValueError(f"Blank page stream check failed {errors}")
    original = PdfReader(path, strict=True)
    bounds = inspect(original)
    with pdfplumber.open(path) as document:
        for i, pg in enumerate(document.pages):
            text = pg.extract_text()
            assert f"{i+1} / 4" in text
            reminder = "Save and reopen a test copy first." if lang == "en" else "Guarde una prueba y vuelva a abrirla."
            assert reminder in text
            assert ("door codes and account numbers" if lang == "en" else "claves y números de cuenta") in text
            if i in (0, 3):
                assert "1-888-333-9882" in text and "1-888-368-7238" in text
            if i < 3:
                assert " X" in text, "Mark instructions"
            if i == 0:
                assert "911" in text
                assert ("paid" in text if lang == "en" else "camión" in text)
            if i == 2:
                assert "72" in text and "seattle.gov/transportation" in text
            for letter in pg.chars:
                area = tuple(letter[k] for k in ("x0", "top", "x1", "bottom"))
                assert 31 < area[0] < area[2] < 581 and 16 < area[1] < area[3] < 766, area
                assert not any(intersect(area, b) for b in bounds[i]), (i, letter["text"], area)

    fields = original.get_fields()
    # Exercise marked and unmarked fields, accents, decimal amounts and the
    # independent relationship between a requested amount and a payment.
    expected = {}
    for name in fields:
        expected[name] = ("" if name == "p2_in_3" else "X") if name in MARKS else "12"
    expected.update({
        "p1_carrier": "Example Carrier" if lang == "en" else "Mudanzas de prueba",
        "p1_original": "1680.00", "p1_extra": "2400.00", "p1_paid": "300.25",
        "p2_piece_1": "Oak table" if lang == "en" else "Sillón azul",
        "p2_note_3": "Missing" if lang == "en" else "Falta",
        "p3_A_seller": "A", "p3_B_seller": "B",
        "p4_amount": "321.00", "p4_repair": "385.00"
    })
    writer = PdfWriter()
    writer.clone_document_from_reader(original)
    for page in writer.pages:
        writer.update_page_form_field_values(page, expected, auto_regenerate=False)
    buffer = BytesIO()
    writer.write(buffer)
    streams, errors = read_streams(buffer.getvalue(), 4)
    if not streams or errors:
        raise ValueError(f"Practice page stream check failed {errors}")
    inspect(PdfReader(buffer, strict=True), expected)
    if samples:
        samples.mkdir(exist_ok=True, parents=True)
        (samples/f"sample-{lang}.pdf").write_bytes(buffer.getvalue())
    print(f"{lang}: 4 pages, {len(fields)} printable controls, {len(LINKS)} distinct official links. Round trip passed.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path, default=Path("output/pdf"), nargs="?")
    parser.add_argument("--samples", type=Path)
    args = parser.parse_args()
    for language in ("en", "es"):
        check(args.destination/f"Homer Seattle - {language.upper()}.pdf", language, args.samples)
