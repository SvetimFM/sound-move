"""Verify fresh print output for both languages and both sizes. Run with ReportLab and pypdf."""
from collections import Counter
from io import BytesIO
from pathlib import Path
import re
from tempfile import TemporaryDirectory
from zipfile import ZipFile

from pypdf import PdfReader
from reportlab.pdfbase.pdfmetrics import stringWidth

from pilot import community as handout
from pilot import facilitator


def check(value, message):
    if not value:
        raise ValueError(message)


def compact(s):
    return " ".join(s.split())


def sheet(page, minimum, contacts, language=None):
    box = page.mediabox
    check((box.left, box.bottom, box.width, box.height) == (0, 0, 612, 792) and not page.rotation, "Use portrait Letter.")
    if language:
        starts = [args[1].get("/Lang") for args, op in page.get_contents().operations if op == b"BDC"]
        check(starts == [language + "-US"], "Check the language of this side.")
    printed = []

    def inspect(text, matrix, tm, font, size):
        if not text.strip():
            return
        face = font["/BaseFont"].removeprefix("/")
        check(minimum <= size and matrix == [1, 0, 0, 1, 0, 0] and tm[:4] == [1, 0, 0, 1],
              "Check print size or an unexpected transform.")
        x, y = tm[4:6]
        right = x + stringWidth(text.strip(), face, size)
        check(x >= 41.99 and right <= 570.01 and 32 <= y and y + size * .8 <= 763, "Check the print margin.")
        printed.append((text.strip(), x, right, y, size))

    text = page.extract_text(visitor_text=inspect)
    check(printed and "\ufffd" not in text, "Print text missing.")
    for i, (_, left, right, base, size) in enumerate(printed):
        for _, x1, x2, y, other in printed[:i]:
            if min(right, x2) > max(left, x1) + .1:
                check(abs(base - y) >= min(size, other), "Check overlapping text.")

    links = {}
    for entry in page.get("/Annots", []):
        ann = entry.get_object()
        check(ann["/Subtype"] == "/Link" and ann["/A"]["/S"] == "/URI" and "/AA" not in ann, "Unexpected print action.")
        uri = ann["/A"]["/URI"]
        check(uri not in links, "Repeated phone or website target.")
        links[uri] = tuple(float(x) for x in ann["/Rect"])
    expected = {}
    if contacts:
        for index, (host, number) in enumerate(handout.CONTACTS):
            expected.update(zip(handout.urls(index), (host, number)))
    check(set(links) == set(expected), "Unexpected print links.")
    for target, label in expected.items():
        left, bottom, right, top = links[target]
        under = []
        for s, x1, x2, base, size in printed:
            if bottom <= base + size * .3 <= top and max(x1, left) < min(x2, right):
                under.append(s)
                check(left <= x1 + .01 and x2 <= right + .01, "A print link misses part of its label.")
        check(under == [label], "Phone or website link does not match its text.")
    return compact(text), len(printed), len(links)


def verify(pdf, large):
    reader = PdfReader(BytesIO(pdf), strict=True)
    root = reader.trailer["/Root"]
    check(not reader.is_encrypted and all(k not in root for k in ["/AcroForm", "/OpenAction", "/AA", "/Names"]),
          "Unexpected active document.")
    check(len(reader.pages) == (4 if large else 2), "Check print page count.")
    if large:
        check([reader.get_destination_page_number(x) for x in reader.outline] == [0, 2],
              "Bookmarks must point to the first page in each language.")
    total = Counter()
    for i, d in enumerate(handout.COPIES):
        if large:
            pair = [sheet(reader.pages[i * 2 + side], 18, bool(side), d["lang"]) for side in range(2)]
        else:
            pair = [sheet(reader.pages[i], 10.5, True)]
        front, back = pair[0][0], pair[-1][0]
        answer, money = d["answer"].split("$", 1)
        amounts = ("$" + money).split("/")
        opening = [d["language"], d["place"], d["title"], d["lead"], d["case"], *d["lines"], *d["labels"],
                   d["footer"], d["stamp"]]
        closing = [d["route"], *d["head"], *d["use"], answer, *amounts]
        for host, phone in handout.CONTACTS:
            closing.extend([host, phone])
        for index, (title, text) in enumerate(d["steps"]):
            (closing if index else opening).extend([title, " ".join(text)])
        for body, parts in [(front, opening), (back, closing)]:
            for phrase in parts:
                check(compact(phrase) in body, "A shared line is missing or on the wrong side.")
        if large:
            check(compact(answer) not in front and compact(d["case"]) not in back, "Answers and exercise should be separate.")
            check("1 / 2" in front and "2 / 2" in back, "Check page numbering.")
        expected = re.findall(r"\$\d+", " ".join(d["lines"]) + " " + d["answer"])
        check(re.findall(r"\$\d+", " ".join(p[0] for p in pair)) == expected, "Check every dollar amount.")
        total.update(pages=len(pair), lines=sum(p[1] for p in pair), links=sum(p[2] for p in pair),
                     passages=len(opening) + len(closing))
    return dict(total)


def main():
    with TemporaryDirectory() as folder:
        path = Path(folder)
        handout.print_workshop(path)
        facilitator.review_zip(path / "review.zip")
        with ZipFile(path / "review.zip") as archive:
            check(len(archive.namelist()) == 9 and archive.testzip() is None, "Check the review packet.")
            for name, large in [(handout.PDF_NAME, False), (handout.LARGE_NAME, True)]:
                pdf = (path / name).read_bytes()
                check(pdf == archive.read("Participant/" + name), "Mismatched print copies.")
                print("Large" if large else "Standard", verify(pdf, large))
    print("Review paper copies with a local reader before public use.")


if __name__ == "__main__":
    main()
