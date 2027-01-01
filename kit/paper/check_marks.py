"""Compare synthetic form values with the marks visible in an independent renderer.

Run from the repository root. Requires pypdf and pypdfium2. Give only the
fictional examples from check.py and check-paper-reader.swift to this tool.
"""

import argparse
from ctypes import byref, c_ushort
from io import BytesIO
from pathlib import Path

import pypdfium2 as pdfium
import pypdfium2.raw as lib
from pypdf import PdfReader, PdfWriter
from pypdf.generic import NameObject

HERE = Path(__file__).resolve().parents[2] / "ios" / "Homer" / "Paper"
MARKS = {"p1_party", "p1_call", "p1_signed", "p3_check", "p3_coverage"} | {
    f"p2_{side}_{i}" for side in ("out", "in") for i in range(1, 17)
}


def field_string(getter, forms, annotation):
    size = getter(forms, annotation, None, 0)
    if size == 0:
        return ""
    if size % 2 or size > 512:
        raise ValueError("Unexpected string in a test field")
    buffer = (c_ushort * (size // 2))()
    if getter(forms, annotation, buffer, size) != size or buffer[-1] != 0:
        raise ValueError("Incomplete field")
    return bytes(buffer)[:-2].decode("utf-16-le")


def visible(bitmap, annotation):
    # Letter at 144 dpi. Stay inside the widget so a printed box or
    # underline can never count as an entry. A blank is a negative control.
    rect = lib.FS_RECTF()
    if not lib.FPDFAnnot_GetRect(annotation, byref(rect)):
        raise ValueError("Missing field location")
    left, right = round(rect.left * 2) + 3, round(rect.right * 2) - 3
    top, bottom = round((792 - rect.top) * 2) + 3, round((792 - rect.bottom) * 2) - 3
    if not (0 <= left < right < bitmap.width and 0 <= top < bottom < bitmap.height):
        raise ValueError("Field outside page")
    count = 0
    for y in range(top, bottom):
        offset = y * bitmap.stride
        count += sum(v < 150 for v in bitmap.buffer[offset + left:offset + right])
        if count > 2:
            return True
    return False


def read_page(page, number, forms, fields, drawn):
    if tuple(page.get_size()) != (612, 792):
        raise ValueError("Expected a Letter page")
    bitmap = page.render(scale=2, may_draw_forms=True, grayscale=True)
    try:
        if (bitmap.width, bitmap.height, bitmap.n_channels) != (1224, 1584, 1):
            raise ValueError("Expected 144 dpi in grayscale")
        for i in range(lib.FPDFPage_GetAnnotCount(page)):
            annotation = lib.FPDFPage_GetAnnot(page, i)
            if not annotation:
                raise ValueError("Missing annotation")
            try:
                if lib.FPDFAnnot_GetSubtype(annotation) != lib.FPDF_ANNOT_WIDGET:
                    continue
                name = field_string(lib.FPDFAnnot_GetFormFieldName, forms, annotation)
                if name in fields or not name.startswith(f"p{number}_"):
                    raise ValueError("Duplicate or misplaced field")
                if lib.FPDFAnnot_GetFormFieldType(forms, annotation) != lib.FPDF_FORMFIELD_TEXTFIELD:
                    raise ValueError("Expected a text or single-letter field")
                fields[name] = field_string(lib.FPDFAnnot_GetFormFieldValue, forms, annotation)
                if visible(bitmap, annotation):
                    drawn.add(name)
            finally:
                lib.FPDFPage_CloseAnnot(annotation)
    finally:
        bitmap.close()


def read(source):
    fields, drawn = {}, set()
    with pdfium.PdfDocument(source) as doc:
        doc.init_forms()
        if not doc.formenv or len(doc) != 4:
            raise ValueError("Expected a four-page form")
        for i in range(4):
            page = doc[i]
            try:
                read_page(page, i + 1, doc.formenv, fields, drawn)
            finally:
                page.close()
    if len(fields) != 159 or not MARKS <= fields.keys():
        raise ValueError("Missing fields")
    return fields, drawn


def example(names, language, stage):
    # Reconstruct the intended values, independently of the saved files.
    es = language == "ES"
    if stage == "blank":
        return {name: "" for name in names}
    sample = stage == "python"
    arrived = stage in ("edited", "cleared")
    expected = {key: "12" if sample else str(501 + i) for i, key in enumerate(sorted(names))}
    expected.update({key: "X" for key in MARKS})
    expected.update({
        "p1_carrier": "Mudanzas de prueba" if es else "Example Carrier",
        "p1_original": "1680.00", "p1_extra": "2400.00",
        "p1_paid": "350.25" if arrived else "300.25",
        "p2_in_3": "X" if arrived else "",
        "p2_note_3": ("Apareció" if es else "Found") if arrived else ("Falta" if es else "Missing"),
        "p3_A_seller": "A", "p3_B_seller": "B",
        "p4_amount": "321.00", "p4_repair": "385.00",
    })
    if sample:
        expected["p2_piece_1"] = "Sillón azul" if es else "Oak table"
    else:
        expected.update({
            "p2_tag_3": "B-003", "p2_piece_3": "Sillón azul" if es else "Blue chair",
            "p2_tag_4": "B-03", "p2_piece_4": "Libros" if es else "Books",
        })
    if stage == "cleared":
        expected.update({"p2_in_4": "", "p2_note_4": "Falta" if es else "Missing", "p4_repair": ""})
    return expected


def check(source, expected, label):
    values, drawn = read(source)
    differences = {key for key in values.keys() | expected.keys() if values.get(key) != expected.get(key)}
    intended = {key for key, value in expected.items() if value}
    if differences:
        raise ValueError(f"{label} value mismatch in {sorted(differences)}")
    if drawn != intended:
        raise ValueError(f"{label} appearance mismatch in {sorted(drawn ^ intended)}")
    print(label, "159 values checked,", len(drawn), "entries visible, including", len(drawn & MARKS), "marks")


def control(source, expected):
    # Swap the drawings of two received squares without changing a single
    # field value. The resulting copy both drops an X and shows a stale X.
    reader = PdfReader(source, strict=True)
    writer = PdfWriter()
    writer.clone_document_from_reader(reader)
    fields = {obj["/T"]: obj for ref in writer.pages[1]["/Annots"]
              if (obj := ref.get_object())["/Subtype"] == "/Widget"}
    a, b = fields["p2_in_3"], fields["p2_in_4"]
    key = NameObject("/AP")
    a[key], b[key] = b.raw_get(key), a.raw_get(key)
    buffer = BytesIO()
    writer.write(buffer)
    try:
        check(buffer.getvalue(), expected, "Control")
    except ValueError as error:
        if str(error) != "Control appearance mismatch in ['p2_in_3', 'p2_in_4']":
            raise
        print("Detected both the missing and the stale X with intact field values.")
    else:
        raise ValueError("Swapped appearances went undetected")


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--blanks", type=Path, default=HERE)
    cli.add_argument("--apple", type=Path, help="New sample folder written by the Swift reader")
    cli.add_argument("--python", type=Path, help="Test samples from check.py")
    args = cli.parse_args()
    print("pypdfium2 and PDFium", pdfium.PYPDFIUM_INFO, pdfium.PDFIUM_INFO)
    for language in ("EN", "ES"):
        blank = args.blanks / f"Homer Seattle - {language}.pdf"
        names = PdfReader(blank, strict=True).get_fields().keys()
        check(blank, example(names, language, "blank"), blank.name)
        if args.python:
            sample = args.python / f"sample-{language.lower()}.pdf"
            expected = example(names, language, "python")
            check(sample, expected, sample.name)
            control(sample, expected)
        if args.apple:
            for stage in ("filled", "edited", "cleared"):
                copy = args.apple / f"{language}-{stage}.pdf"
                check(copy, example(names, language, stage), copy.name)


if __name__ == "__main__":
    main()
