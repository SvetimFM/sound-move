"""Verify the bilingual pocket PDF as text, geometry, tags and actual destinations."""

from __future__ import annotations

import argparse
from io import BytesIO
from pathlib import Path
import re

import pdfplumber
from pypdf import PdfReader
from pypdf.generic import NameObject, NumberObject, TextStringObject

from pocket import H, KEEP, LEAD, NAME, ROOT, TITLE, TOPICS, W, render, source

UTC = "https://www.utc.wa.gov"
FEDERAL = "https://www.fmcsa.dot.gov"
LINKS = {
    "crew": [UTC + "/companies?exposed_select_industry=568&page=0",
             FEDERAL + "/protect-your-move/search-mover"],
    "agency": [UTC + "/FileComplaint", "https://complaint.fmcsa.dot.gov/"],
}
RECOVERY = ["https://consumer.ftc.gov/articles/what-do-if-you-were-scammed",
            "https://consumidor.ftc.gov/articulos/que-hacer-si-lo-estafaron"]


def require(ok, message):
    if not ok:
        raise ValueError(message)


def destinations(i):
    """One-based destinations in visual order. This table is independent of the layout."""
    side = i % 2
    other = (i ^ 1) + 1
    if i < 2:
        return [other, *range(3 + side, 17, 2)]
    last = ([13 + side], LINKS["crew"], [13 + side], [11 + side],
            [RECOVERY[side]], [15 + side], LINKS["agency"])[(i - 2) // 2]
    return [1 + side, other, *last]


def overlap(one, two):
    return (max(one[0], two[0]) + .12 < min(one[2], two[2])
            and max(one[1], two[1]) + .12 < min(one[3], two[3]))


def geometry(page, i):
    areas = []
    for pointer in page["/Annots"]:
        left, bottom, right, top = map(float, pointer.get_object()["/Rect"])
        require(0 <= left < right <= W and 0 <= bottom < top <= H, f"Page {i+1} link bounds")
        require(right - left >= 44 and top - bottom >= 44, f"Page {i+1} touch target")
        box = (left, H - top, right, H - bottom)
        require(not any(overlap(box, earlier) for earlier in areas), f"Page {i+1} overlapping links")
        areas.append(box)
    return areas


def glyphs(page, i, areas):
    boxes = []
    for c in page.chars:
        if not c["text"].strip():
            continue
        box = (c["x0"], c["top"], c["x1"], c["bottom"])
        require(c["text"] != "\ufffd" and 15.8 <= box[0] < box[2] <= W - 15.8
                and 5 <= box[1] < box[3] <= H - 5, f"Page {i+1} glyph bounds {box}")
        small = i < 2 and (box[3] < 46 or box[1] > 534)
        require(round(c["size"], 6) >= (11.5 if small else 15), f"Page {i+1} small type")
        boxes.append(box)
    require(len(boxes) > 90, f"Page {i+1} missing selectable text")
    active = []
    for box in sorted(boxes, key=lambda b: b[1]):
        active = [b for b in active if b[3] > box[1]]
        require(not any(overlap(box, other) for other in active), f"Page {i+1} text overlaps {box}")
        active.append(box)
    for area, target in zip(areas, destinations(i), strict=True):
        inside = [c for c in page.chars if c["text"].strip() and
                  overlap(area, (c["x0"], c["top"], c["x1"], c["bottom"]))]
        require(len(inside) >= 4 and all(
            area[0] <= c["x0"] < c["x1"] <= area[2] and area[1] <= c["top"] < c["bottom"] <= area[3]
            for c in inside
        ), f"Page {i+1} unlabeled or clipped target")
        if isinstance(target, int):
            digits = re.findall(r"[0-9]+", "".join(c["text"] for c in inside))
            require(digits == [str(target)], f"Page {i+1} wrong printed destination for {target}")


def readable(page, i, data):
    words = data["words"]
    key, side = TOPICS[i // 2], i % 2
    lang = ("en-US", "es-US")[side]
    require(page["/Lang"] == lang, f"Page {i+1} language")
    text = " ".join(page.extract_text().split())
    require(TITLE[key][side] in text and text.endswith(f" {i+1}"), f"Page {i+1} title or number")
    require(text.count(words["danger"][side]) == 1 and text.count("911") == 1,
            f"Page {i+1} emergency line")
    phones = re.findall(r"(?:1-)?\d{3}-\d{3}-\d{4}", text)
    if key == "menu":
        for topic in TOPICS[1:]:
            require(TITLE[topic][side] in text, f"Missing {topic} in contents")
    elif key == "agency":
        for word in ("washington", "interstate", "waHours", "waClock", "federalHours", "federalClock"):
            require(words[word][side].replace("–", "-") in text, f"Page {i+1} {word}")
    else:
        for block in (LEAD[key][side], words[key + "Request"][side], KEEP[key][side]):
            require(text.count(block) == 1, f"Page {i+1} missing or repeated public copy")
    numbers = ["1-888-333-9882", "1-888-368-7238"] if key == "agency" else []
    require(phones == numbers, f"Page {i+1} consumer numbers")


def actions(reader, page, i):
    links = [a.get_object() for a in page["/Annots"]]
    targets = destinations(i)
    require(len(links) == len(targets), f"Page {i+1} link count")
    for link, target in zip(links, targets, strict=True):
        require(link["/Subtype"] == "/Link" and "/AA" not in link and link["/Contents"].strip(),
                f"Page {i+1} invalid link")
        if isinstance(target, int):
            require("/A" not in link and len(link.get("/Dest", [])) == 2
                    and link["/Dest"][1] == "/Fit"
                    and link["/Dest"][0] == reader.pages[target-1].indirect_reference
                    and link["/Contents"].endswith(f" {target}"), f"Page {i+1} internal destination")
        else:
            action = link["/A"]
            require("/Dest" not in link and action["/S"] == "/URI" and action["/URI"] == target
                    and set(action) <= {"/S", "/URI", "/Type"}, f"Page {i+1} outside destination")
    return links


def structure(reader):
    catalog = reader.root_object
    tree = catalog["/StructTreeRoot"]
    require(catalog["/MarkInfo"]["/Marked"].value and catalog["/Lang"] == "en-US", "Tagged language")
    root = tree["/K"][0].get_object()
    require(root["/S"] == "/Document" and len(root["/K"]) == 16, "Section list")
    numbers = tree["/ParentTree"]["/Nums"]
    parents = dict(zip(numbers[::2], numbers[1::2], strict=True))
    used = set()
    for i, section in enumerate(root["/K"]):
        page = reader.pages[i]
        content = section.get_object()
        left = f"Page {i+1}"
        require(page["/Tabs"] == "/S" and content["/S"] == "/Sect" and content["/Lang"] == page["/Lang"]
                and content.raw_get("/Pg") == page.indirect_reference, left + " reading order")
        elements = content["/K"]
        key = page["/StructParents"]
        require(key not in used and parents[key] == elements, left + " page structure parent")
        used.add(key)
        order = [int(n) for n in re.findall(rb"/MCID\s+(\d+)", page.get_contents().get_data())]
        require(order == list(range(len(elements))), left + " marked text order")
        refs = list(page["/Annots"])
        require(sum(ref.get_object()["/S"] == "/H1" for ref in elements) == 1, left + " heading")
        for pos, ref in enumerate(elements):
            item = ref.get_object()
            require(item.raw_get("/Pg") == page.indirect_reference and item.raw_get("/P") == section,
                    left + " structure relation")
            if item["/S"] != "/Link":
                require(item["/K"] == pos and item["/Lang"] == page["/Lang"], left + " text tag")
                continue
            expected = refs.pop(0)
            child = item["/K"][1]
            require(item["/K"][0] == pos and child["/Type"] == "/OBJR" and child.raw_get("/Obj") == expected,
                    left + " link structure")
            link = expected.get_object()
            index = link["/StructParent"]
            require(index not in used and parents[index] == ref
                    and link["/Contents"] == item["/Alt"] == item["/ActualText"], left + " link purpose")
            used.add(index)
            code = i % 2
            if "/Dest" in link:
                code = reader.get_page_number(link["/Dest"][0].get_object()) % 2
            require(item["/Lang"] == ("en-US", "es-US")[code], left + " language on link")
        require(not refs, left + " untagged links")
    require(used == set(parents) and len(used) == 78, "Parent tree")


def inspect(raw, data):
    reader = PdfReader(BytesIO(raw), strict=True)
    require(len(reader.pages) == 16 and not reader.is_encrypted, "16 visible pages")
    require(not reader.get_fields() and not reader.attachments, "No forms or attachments")
    catalog = reader.root_object
    require(not {"/AA", "/OpenAction", "/AcroForm", "/Names", "/AF"} & set(catalog), "Passive catalog")
    require(not re.search(rb"/(?:JavaScript|JS|EmbeddedFiles?|Launch|RichMedia|SubmitForm|GoToR)\b", raw),
            "No executable actions")
    require(len(reader.outline) == 16, "Contents bookmarks")
    bookmark = catalog["/Outlines"]["/First"]
    with pdfplumber.open(BytesIO(raw)) as rendered:
        for i, page in enumerate(reader.pages):
            require(tuple(page.mediabox) == (0, 0, W, H) and page.get("/Rotate", 0) == 0,
                    f"Page {i+1} phone dimensions")
            require(not {"/AA", "/AF", "/PresSteps", "/OpenAction"} & set(page), "Passive page")
            require(bookmark["/A"]["/S"] == "/GoTo" and "/Next" not in bookmark["/A"]
                    and reader.get_destination_page_number(reader.outline[i]) == i
                    and reader.outline[i].title == TITLE[TOPICS[i // 2]][i % 2], f"Page {i+1} bookmark")
            bookmark = bookmark["/Next"] if i < 15 else None
            readable(page, i, data)
            actions(reader, page, i)
            glyphs(rendered.pages[i], i, geometry(page, i))
    structure(reader)
    print("16 phone pages, 12 requests, 62 links, language tags, bookmarks and text bounds passed.")


def reject_changes(raw, data):
    def reject(rule, reason):
        r = PdfReader(BytesIO(raw))
        try:
            rule(r)
        except ValueError as exc:
            if reason not in str(exc):
                raise
        else:
            raise AssertionError(f"Accepted altered {reason}")

    def change_link(reader, i, mutation):
        page = reader.pages[i]
        links = page["/Annots"]
        mutation(links)
        actions(reader, page, i)
        geometry(page, i)

    def overlap_first_two(refs):
        refs[0].get_object()[NameObject("/Rect")] = refs[1].get_object()["/Rect"]

    def other_site(refs):
        refs[-1].get_object()["/A"][NameObject("/URI")] = TextStringObject("https://example.invalid/")

    def wrong_language(r):
        r.pages[3][NameObject("/Lang")] = TextStringObject("en-US")
        readable(r.pages[3], 3, data)

    def wrong_parent(r):
        r.pages[0][NameObject("/StructParents")] = NumberObject(2)
        structure(r)

    def wrong_number(r):
        # The hotlines are independently checked, even if the upstream copy drifts.
        page = r.pages[14]
        from pypdf.generic import DecodedStreamObject
        stream = DecodedStreamObject()
        stream.set_data(page.get_contents().get_data().replace(b"1-888-333-9882", b"1-888-333-9000"))
        page[NameObject("/Contents")] = stream
        readable(page, 14, data)

    reject(lambda r: change_link(r, 0, lambda a: a.pop()), "link count")
    reject(lambda r: change_link(r, 1, overlap_first_two), "overlapping links")
    reject(lambda r: change_link(r, 2, lambda a: a.reverse()), "internal destination")
    reject(lambda r: change_link(r, 4, other_site), "outside destination")
    reject(wrong_language, "language")
    reject(wrong_parent, "structure parent")
    reject(wrong_number, "consumer numbers")
    reject(lambda r: readable(r.pages[2], 4, data), "title or number")
    print("Eight deliberate changes rejected.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pdf", type=Path, nargs="?", default=ROOT / "ios/Homer/Paper" / NAME)
    path = parser.parse_args().pdf
    raw = path.read_bytes()
    data = source()
    inspect(raw, data)
    reject_changes(raw, data)
    require(raw == render(), "Rebuilt phone guide differs from the selected PDF")
    print("Byte comparison with a fresh build passed.")
