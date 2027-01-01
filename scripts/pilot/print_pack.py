"""Make local, non-interactive US Letter handouts. No app or network access."""
from __future__ import annotations

import argparse
from pathlib import Path
from reportlab.lib.colors import HexColor
from reportlab.pdfbase.pdfmetrics import stringWidth
from reportlab.pdfgen.canvas import Canvas

L, R, H = 42, 570, 792
INK, GREEN, LIGHT, SMALL, RULE, RUST = map(
    HexColor, ("#142e2a", "#154f40", "#edf4ee", "#3c5651", "#93a8a2", "#8b3e21"))
SANS, BOLD, SERIF = "Helvetica", "Helvetica-Bold", "Times-Bold"
TEST = "Homer - practice scans.pdf"
READINGS = (
    ("2 Chairs", "4 Lamps", "Mirror", "2 Chairs", "Door code 0000", "3 Plates"),
    ("2 Sillas", "4 Lámparas", "Espejo", "2 Sillas", "Código 0000", "3 Platos"),
)


class Sheet:
    def __init__(self, filename: Path, title: str, language: str):
        filename.parent.mkdir(exist_ok=True, parents=True)
        self.c = Canvas(str(filename), pagesize=(612, H), pageCompression=1,
                        invariant=1, lang=language)
        self.c.setAuthor("Homer Seattle")
        self.c.setTitle(title)
        self.c.setSubject("Seattle and King County")

    def text(self, x, y, words, font=SANS, size=13, ink=INK, limit=R, align_right=False):
        width = stringWidth(words, font, size)
        start = x - width if align_right else x
        if not (L - 1 <= start and start + width <= limit + 0.1 and 24 <= y <= H - 18):
            raise ValueError((words, start, start + width, limit))
        self.c.setFont(font, size)
        self.c.setFillColor(ink)
        self.c.drawString(start, H - y, words)
        return width

    def rule(self, x, y, end, bottom=None, ink=RULE, weight=0.7):
        self.c.setStrokeColor(ink)
        self.c.setLineWidth(weight)
        self.c.line(x, H - y, end, H - (bottom or y))

    def fill(self, x, y, w, h, ink=LIGHT):
        self.c.setFillColor(ink)
        self.c.rect(x, H - y - h, w, h, stroke=0, fill=1)

    def block(self, x, y, lines, size=13, step=18, font=SANS, ink=INK, limit=R):
        for i, words in enumerate(lines):
            self.text(x, y + step * i, words, font, size, ink, limit)

    def heading(self, line, right):
        self.text(L, 42, line, BOLD, 11, GREEN, 422)
        self.text(R, 42, right, BOLD, 11, GREEN, align_right=True)
        self.rule(L, 54, R, ink=GREEN, weight=1.2)

    def footer(self, message, right):
        self.rule(L, 733, R)
        self.text(L, 754, message, SANS, 10.5, SMALL, 460)
        self.text(R, 754, right, BOLD, 10.5, GREEN, align_right=True)
        self.c.showPage()


def scan_pack(folder: Path):
    s = Sheet(folder / TEST, "Homer | Practice scans with invented items", "en-US")
    s.heading("HOMER    /    PRIVATE DEVICE CHECK", "01   /   07")
    s.text(L, 98, "Check the count by hand", SERIF, 34)
    s.block(L, 126, ["Use a test household and a clear room. Pause online tools. Stay offline.",
                     "Use only the test sheets here. Keep personal details out of your notes."], 14, 19)
    s.fill(L, 164, R - L, 51)
    s.text(L + 12, 185, "Build", BOLD, 11, GREEN)
    s.text(223, 185, "Device class / OS", BOLD, 11, GREEN)
    s.text(453, 185, "Date", BOLD, 11, GREEN)
    for left, right in [(54, 202), (223, 431), (453, 558)]:
        s.rule(left, 205, right)
    s.text(L, 250, "01    Measure a table", SERIF, 23)
    s.block(L, 272, ["Use one copy per LiDAR device. Measure the same long table with a tape,",
                     "then scan it three times. Keep the axes in order. Record misses and swaps.",
                     "Include room dimensions only in scan 2. Leave the landlord’s appliances out."], 12.6, 17)
    xs = [L, 153, 233, 313, 395]
    for x, title in zip(xs, ["Inches", "Width", "Depth", "Height", "Missing / extra / swapped"]):
        s.text(x, 335, title, BOLD, 11.5, GREEN)
    s.rule(L, 344, R, ink=GREEN)
    for i, title in enumerate(["Tape", "Scan 1", "Scan 2", "Scan 3"]):
        y = 365 + 28 * i
        s.text(L, y, title, BOLD, 12)
        s.rule(L, y + 7, R)
    for x in xs[1:]:
        s.rule(x - 10, 344, x - 10, 456)
    s.block(L, 478, ["Keep one of two chairs. Check that the inventory stays unchanged until",
                     "you confirm. Restart offline. Check for one chair and its measurements."], 12.6, 17)
    s.text(L, 532, "02    Read a paper list", SERIF, 23)
    s.block(L, 554, ["For each page, use a fresh move for the camera and another for Photos.",
                     "Expect five item lines, two separate chair entries and no selectable code.",
                     "The mirror needs a count. Leave it out. Keep only the first chair row and set",
                     "the lamp count to 2. Review the room, save and restart. Expect four pieces."], 12.6, 17)
    s.text(L, 641, "Record errors or missed lines", BOLD, 11.5, GREEN)
    s.text(286, 641, "Camera", BOLD, 11.5, GREEN)
    s.text(429, 641, "Photo library", BOLD, 11.5, GREEN)
    s.rule(L, 649, R, ink=GREEN)
    for y, title in [(670, "English"), (698, "Spanish")]:
        s.text(L, y, title, BOLD, 12)
        s.rule(L, y + 7, R)
    for x in [277, 418]:
        s.rule(x, 649, x, 705)
    s.footer("Stop for lost data, unexpected sharing or additions without approval.", "DEC 2026")

    for i, rows in enumerate(READINGS):
        es = bool(i)
        s.heading("HOMER    /    PRÁCTICA EN ESPAÑOL" if es else "HOMER    /    PRACTICE IN ENGLISH",
                  f"0{i + 2}   /   07")
        s.text(L, 95, "Fotografía solo la lista" if es else "Photograph only the list", SERIF, 31)
        s.text(L, 120, "Usa las cuatro esquinas como guía. Todos los datos son ficticios." if es else
               "Frame all four corners. The items and code are invented.", SANS, 13, SMALL)
        for x, dx in [(L, 17), (R, -17)]:
            for y, dy in [(150, 17), (650, -17)]:
                s.rule(x, y, x + dx, ink=GREEN, weight=2)
                s.rule(x, y, x, y + dy, ink=GREEN, weight=2)
        for j, row in enumerate(rows):
            s.text(92, 225 + j * 75, row, BOLD, 36, HexColor("#111111"))
        if es:
            s.block(L, 689, ["Deja el espejo sin marcar. Comprueba que el código quede fuera.",
                             "Revisa las cantidades antes de guardar."], 13, 18)
        else:
            s.block(L, 689, ["Leave the mirror unchecked. Make sure the code stays out.",
                             "Compare every count with this page before saving."], 13, 18)
        s.footer("Material de prueba. No uses códigos reales." if es else
                 "For testing only. Never use a real access code.", "DIC 2026" if es else "DEC 2026")
    for leaf in (1, 2):
        example_paper(s, leaf)
    for spanish in (False, True):
        practice_offer(s, spanish)
    s.c.save()


def example_paper(s: Sheet, leaf: int):
    """A pair for the document camera. Read every corner after saving."""
    pickup = leaf == 1
    prefix = "P" if pickup else "D"
    heading = "Practice pickup" if pickup else "Practice delivery"
    s.heading("HOMER    /    FICTIONAL PAPERWORK", f"0{leaf + 3}   /   07")
    # Different markers expose edge loss, mirroring and page substitution.
    for corner, (x, y) in enumerate([(L, 83), (R, 83), (L, 713), (R, 713)], 1):
        s.text(x, y, f"{prefix}{corner}", BOLD, 11.5, RUST, align_right=x == R)
    s.text(83, 85, f"DOCUMENT    /    {leaf} OF 2", BOLD, 12, GREEN)
    s.text(83, 136, heading, SERIF, 37)
    s.block(83, 167, ["Camera exercise only. All figures and items are invented.",
                      "This page records no real agreement or payment."], 13.5, 19)
    s.rule(83, 211, 529, ink=GREEN)
    s.text(83, 245, "At the door" if pickup else "At arrival", SERIF, 23)
    if pickup:
        entries = (("Item", "2 Chairs"), ("Written estimate", "$800.00"),
                   ("Already paid", "$100.00"), ("New request", "$240.00"))
    else:
        entries = (("Item", "4 Lamps"), ("Condition", "One shade bent"),
                   ("Request status", "Still unpaid"), ("Additional payment", "$0.00"))
    for j, (label, value) in enumerate(entries):
        y = 285 + 43 * j
        s.text(83, y, label, SANS, 15.5)
        s.text(529, y, value, BOLD, 15.5, align_right=True)
        s.rule(83, y + 13, 529)
    s.fill(83, 463, 446, 115)
    s.text(100, 490, "CHECK THE COPY", BOLD, 11, GREEN)
    if pickup:
        lines = ["Scan both sheets. Place this page first.",
                 "Open the PDF and check P1 through P4.",
                 "Find the fine print below before you save."]
    else:
        lines = ["Keep this page second. Find D1 through D4.",
                 "Reopen the saved copy offline. Zoom to the total.",
                 "Confirm the new request was never recorded as paid."]
    s.block(100, 517, lines, 13.5, 18)
    s.text(83, 630, "Small print", SERIF, 19)
    note = ("The extra $240.00 is a request only. No additional payment was made."
            if pickup else "Total paid in this example includes only the earlier $100.00.")
    s.text(83, 656, note, SANS, 10, SMALL)
    s.rule(83, 676, 529)
    s.text(83, 701, "New request, still unpaid" if pickup else "Total paid in this example", BOLD, 11)
    s.text(529, 701, "$240.00" if pickup else "$100.00", BOLD, 11, align_right=True)
    s.footer("Fictional practice sheet. Keep personal information off this page.", "DEC 2026")


def practice_offer(s: Sheet, spanish: bool):
    def tr(en, es):
        return es if spanish else en

    s.heading(tr("HOMER    /    OFFER CHECK", "HOMER    /    REVISAR LA OFERTA"),
              tr("06   /   07", "07   /   07"))
    s.text(L, 98, tr("Which counts are included?", "¿Qué cantidades se incluyen?"), SERIF, 32)
    s.text(L, 126, tr("Fictional offer A. Photograph just the area between the marks.",
                      "Oferta A ficticia. Fotografía solo la zona entre las marcas."), SANS, 13, SMALL)
    for x, dx in [(L, 16), (R, -16)]:
        for y, dy in [(154, 16), (491, -16)]:
            s.rule(x, y, x + dx, ink=GREEN, weight=2)
            s.rule(x, y, x, y + dy, ink=GREEN, weight=2)
    s.text(67, 191, tr("Written estimate", "Presupuesto por escrito"), SERIF, 23)
    s.text(545, 191, "$850.00", BOLD, 20, INK, align_right=True)
    s.text(67, 233, tr("ROW", "FILA"), BOLD, 11, GREEN)
    s.text(152, 233, tr("ITEM", "ARTÍCULO"), BOLD, 11, GREEN)
    s.text(545, 233, tr("QUANTITY", "CANTIDAD"), BOLD, 11, GREEN, align_right=True)
    s.rule(67, 243, 545, ink=GREEN, weight=1.1)
    lines = [
        ("77", tr("Dining chairs", "Sillas de comedor"), "4"),
        ("78", tr("Boxes", "Cajas"), "18"),
        ("79", tr("Lamp", "Lámpara"), tr("Unclear", "Sin precisar")),
        ("80", tr("Rug", "Alfombra"), "1"),
    ]
    for i, (row, name, quantity) in enumerate(lines):
        y = 281 + i * 49 if i < 3 else 463
        if i == 3:
            s.text(67, 425, tr("OPTIONAL  /  PRICED SEPARATELY",
                               "OPCIONAL  /  PRECIO APARTE"), BOLD, 12, RUST)
        s.text(67, y, row, SANS, 19, SMALL)
        s.text(152, y, name, BOLD, 21, INK, limit=382)
        s.text(545, y, quantity, SANS if i == 2 else BOLD, 16 if i == 2 else 23,
               align_right=True)
        if i < 3:
            s.rule(67, y + 13, 545)
    s.text(L, 537, tr("Check before confirming", "Revisa antes de confirmar"), SERIF, 23)
    if spanish:
        body = ["Usa 4 sillas y 18 cajas. Los números 77 y 78 indican las filas.",
                "Deja la lámpara sin marcar. La alfombra es opcional.",
                "En casa hay 6 sillas y se planea llevar 34 cajas. Comprueba",
                "las dos diferencias. Pide los cambios y el precio total por escrito."]
    else:
        body = ["Use 4 chairs and 18 boxes. The numbers 77 and 78 identify rows.",
                "Leave the lamp unchecked. The rug is optional.",
                "Your home has 6 chairs. You plan to move 34 boxes. Check both",
                "differences. Ask for any changes and the full price in writing."]
    s.block(L, 564, body, 13.5, 18)
    s.fill(L, 651, R - L, 62)
    s.text(L + 13, 675, tr("AFTER SAVING", "AL VOLVER A ABRIR"), BOLD, 11, GREEN)
    s.text(L + 13, 698, tr("Check the $850 estimate and your home list. Both should be unchanged.",
                            "Revisa el presupuesto de $850 y tu inventario. Ambos deben seguir igual."),
           SANS, 13, INK, limit=R - 13)
    s.footer(tr("For testing only. No actual services or payments.",
                "Solo para pruebas. No hay servicios ni pagos reales."), tr("DEC 2026", "DIC 2026"))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, nargs="?", default=Path("output/pdf"))
    args = parser.parse_args()
    scan_pack(args.output)
