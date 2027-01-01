"""Two sides of ordinary US Letter per language, using the same practice text."""
from __future__ import annotations

from reportlab.lib.utils import simpleSplit

if __package__:
    from . import print_pack as pp
else:
    import print_pack as pp


def lines(text, count, size=18, bold=False, width=528):
    """Keep each section together and avoid a nearly empty final line."""
    font = pp.BOLD if bold else pp.SANS
    result = simpleSplit(text, font, size, width)
    if len(result) > count:
        raise ValueError("Review the large print layout before printing.")
    for span in range(width - 4, 280, -4):
        test = simpleSplit(text, font, size, span)
        if len(test) > len(result):
            break
        result = test
    return result


def heading(s, d, page):
    lang = "es-US" if d["lang"] == "es" else "en-US"
    s.c.addLiteral(f"/Span << /Lang ({lang}) >> BDC")
    s.text(42, 52, d["place"], pp.BOLD, 18, pp.GREEN, 393)
    s.text(570, 52, d["language"] + f"   {page} / 2", pp.BOLD, 18, pp.GREEN, align_right=True)
    s.rule(42, 67, 570, ink=pp.GREEN, weight=1.8)


def step(s, d, i, y):
    title, text = d["steps"][i]
    s.text(42, y, str(i + 1), pp.BOLD, 24, pp.RUST, 70)
    s.text(76, y, title, pp.SERIF, 27)
    s.block(42, y + 30, lines(" ".join(text), 4), 18, 24)


def face(s, d):
    es = d["lang"] == "es"
    s.c.bookmarkPage(d["lang"])
    s.c.addOutlineEntry(d["language"] + "   /   " + d["title"], d["lang"])
    heading(s, d, 1)
    s.text(42, 110, d["title"], pp.SERIF, 36)
    s.block(42, 142, lines(d["lead"], 2, 19), 19, 25)
    s.fill(42, 190, 528, 271)
    s.text(58, 221, d["case"], pp.BOLD, 18, pp.GREEN)
    s.block(58, 254, lines(" ".join(d["lines"]), 3, 19, True, 494), 19, 25, pp.BOLD, limit=554)
    for i, label in enumerate(d["labels"]):
        y = 349 + i * 43
        s.text(58, y, label, pp.SANS, 20, limit=320)
        s.text(336, y, "$", pp.BOLD, 20, pp.GREEN)
        s.rule(359, y + 2, 550, ink=pp.GREEN, weight=1.5)
    step(s, d, 0, 502)
    turn = "Al dorso están los pasos 2 y 3." if es else "Turn over for steps 2 and 3."
    s.text(42, 657, turn, pp.BOLD, 19, pp.GREEN, 434)
    s.text(570, 657, d["stamp"], pp.BOLD, 18, pp.GREEN, align_right=True)
    s.rule(42, 683, 570, ink=pp.GREEN, weight=1.1)
    s.block(42, 720, lines(d["footer"], 2), 18, 24, ink=pp.SMALL)
    s.c.addLiteral("EMC")
    s.c.showPage()


def back(s, d, contacts, urls):
    heading(s, d, 2)
    step(s, d, 1, 104)
    step(s, d, 2, 244)
    s.rule(42, 371, 570, ink=pp.GREEN, weight=1.5)
    s.text(42, 410, d["route"], pp.SERIF, 28)
    for i, (host, number) in enumerate(contacts):
        y = 447 + i * 100
        s.text(42, y, d["head"][i], pp.BOLD, 20, limit=354)
        s.text(42, y + 25, d["use"][i], pp.SANS, 18)
        web, tel = urls(i)
        for baseline, text, url, size, right in [(y, number, tel, 22, True), (y + 52, host, web, 18, False)]:
            width = s.text(570 if right else 42, baseline, text, pp.BOLD, size, pp.GREEN, align_right=right)
            x = 570 - width if right else 42
            s.rule(x, baseline + 3, x + width, ink=pp.GREEN, weight=1.1)
            s.c.linkURL(url, (x, pp.H - baseline - 5, x + width, pp.H - baseline + size),
                        relative=0, thickness=0)
        if not i:
            s.rule(42, y + 72, 570, ink=pp.RULE)
    s.fill(42, 632, 528, 117)
    title, money = d["answer"].split("$", 1)
    amounts = [v.strip() for v in ("$" + money).split("/")]
    if len(amounts) != 3:
        raise ValueError("Check all three practice amounts.")
    s.text(58, 666, title.strip(), pp.BOLD, 19, pp.GREEN, 250)
    s.block(257, 666, amounts, 19, 30, pp.BOLD, limit=554)
    s.c.addLiteral("EMC")
    s.c.showPage()


def write(path, copies, contacts, urls):
    s = pp.Sheet(path, "Before loading | Antes de cargar | Large print | Letra grande", "en-US")
    s.c.setAuthor("Independent Seattle moving workshop")
    for d in copies:
        face(s, d)
        back(s, d, contacts, urls)
    s.c.save()
