"""Check every object in the review packets, including fonts used only by form fields.

Run from the root in the paper tools environment. The additional folder, if any,
should contain only the six fictional results from check-paper-reader.swift.
"""

from collections import Counter
from io import BytesIO
from pathlib import Path
import sys

from pypdf import PdfReader
from pypdf.errors import PdfReadError
from pypdf.generic import IndirectObject, StreamObject


HERE = Path(__file__).resolve().parents[2] / "ios" / "Homer" / "Paper"
PAGES = {
    "Homer Seattle - EN.pdf": 4,
    "Homer Seattle - ES.pdf": 4,
    "Moving day - Seattle.pdf": 16,
    "Rent help - Seattle and King County.pdf": 2,
}


def inspect(raw, pages):
    reader = PdfReader(BytesIO(raw), strict=True)
    if reader.is_encrypted or len(reader.pages) != pages:
        raise ValueError("Expected an unprotected review copy with its original page count")
    # A text extractor can return the right totals without ever touching the
    # embedded font programs. Resolve every cross-reference entry independently.
    refs = {(number, generation)
            for generation, table in reader.xref.items()
            for number in table if number}
    refs.update((number, 0) for number in reader.xref_objStm if number)
    if not refs:
        raise ValueError("Missing object references")
    problems = Counter()
    streams = 0
    for number, generation in sorted(refs):
        try:
            obj = reader.get_object(IndirectObject(number, generation, reader))
            if obj is None:
                raise ValueError("Unreadable object")
            if isinstance(obj, StreamObject):
                obj.get_data()
                streams += 1
        except PdfReadError as error:
            problems[str(error)] += 1
    return streams, problems


def review(folder, entries):
    failed = False
    for name, pages in entries.items():
        streams, problems = inspect((folder / name).read_bytes(), pages)
        if problems or not streams:
            print(name, "failed strict reading", dict(problems), file=sys.stderr)
            failed = True
        else:
            print(name, pages, "pages,", streams, "readable streams")
    return not failed


def control():
    # Keep all cross-reference offsets intact. Changing only the key leaves
    # a stream with data but without the required length.
    data = (HERE / "Homer Seattle - EN.pdf").read_bytes()
    before = b"/Length "
    if before not in data:
        raise ValueError("Update the missing-length control for the current worksheet")
    broken = data.replace(before, b"/Xength ", 1)
    _, problems = inspect(broken, 4)
    if sum(problems.values()) != 1 or not any("length" in s.lower() for s in problems):
        raise ValueError("Missing stream length was not detected")
    print("Rejected the deliberately damaged worksheet.")


def main():
    if len(sys.argv) > 2:
        raise SystemExit("Use check_streams.py [new PDFKit samples directory]")
    if not review(HERE, PAGES):
        raise SystemExit("Public PDF check failed")
    control()
    if len(sys.argv) == 2:
        saved = {f"{lang}-{step}.pdf": 4
                 for lang in ["EN", "ES"] for step in ["filled", "edited", "cleared"]}
        if not review(Path(sys.argv[1]), saved):
            raise SystemExit("The saved test copies did not pass strict reading. Keep originals.")


if __name__ == "__main__":
    main()
