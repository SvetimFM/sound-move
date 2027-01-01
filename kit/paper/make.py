"""Build the two self-contained, US Letter Homer Seattle worksheets.

From the repository root run python3 kit/paper/make.py [OUTPUT_DIR].
No network, Javascript, embedded files, form actions, account or source documents.
All marks are optional. AcroForm fields are blank and printable as issued.
"""

from __future__ import annotations

import argparse
from pathlib import Path
from reportlab.lib.colors import HexColor, white
from reportlab.pdfbase.pdfmetrics import stringWidth
from reportlab.pdfgen.canvas import Canvas

L, R, W, HEIGHT = 38, 574, 536, 792
INK, GREEN, GRAY, RULE = map(HexColor, ("#172C2D", "#164B40", "#3D5150", "#75837D"))
WASH, RUST = map(HexColor, ("#EEF2ED", "#82411F"))
SANS, BOLD, SERIF, ITALIC = "Helvetica", "Helvetica-Bold", "Times-Bold", "Times-Italic"
US = "https://www.fmcsa.dot.gov"
WA = "https://www.utc.wa.gov"
SEA = "https://www.seattle.gov/transportation/permits-and-services/permits"
LINKS = {
    "utc": WA + "/hiring-mover",
    "wa-guide": WA + "/MovingGuide",
    "wa-issue": WA + "/FileComplaint",
    "directory": WA + "/companies?exposed_select_industry=568&page=0",
    "select": US + "/protect-your-move/select-mover",
    "blank": US + "/protect-your-move/blank-document-warning",
    "fm": US + "/protect-your-move",
    "identity": US + "/mission/help/broker-and-carrier-fraud-and-identity-theft",
    "held": US + "/consumer-protection/protect-your-move/what-information-required-submit-household-goods-hhg-hostage",
    "loss": US + "/protect-your-move/what-if-problems",
    "report": "https://complaint.fmcsa.dot.gov/",
    "parking": SEA + "/parking-permits/temporary-no-parking-permits",
    "container": SEA + "/storage-container-and-residential-dumpster-permits",
}


def build(output: Path, lang: str) -> None:
    def tr(en: str, es: str) -> str:
        return en if lang == "en" else es

    c = Canvas(str(output), pagesize=(612, HEIGHT), pageCompression=1, invariant=1,
               lang=tr("en-US", "es-US"))
    c.setTitle(tr("Homer Seattle | A move on paper", "Homer Seattle | Mi mudanza en papel"))
    c.setAuthor("Homer Seattle")
    c.setSubject(tr("Moving checklist and personal records", "Guía y registro personal de mudanza"))
    form = c.acroForm
    page = 0
    field_count = 0
    section = ""
    names: set[str] = set()

    # Coordinates in points, from the top. Deliberately avoid auto-shrinking
    # text to fit the page. Fail the build when a translation needs more space.
    def line(x1, top1, x2, top2, color=RULE, width=.65):
        c.setStrokeColor(color)
        c.setLineWidth(width)
        c.line(x1, HEIGHT - top1, x2, HEIGHT - top2)

    def box(x, y, w, h, color=WASH):
        c.setFillColor(color)
        c.rect(x, HEIGHT - y - h, w, h, stroke=0, fill=1)

    def text(x, top, msg, size=11, font=SANS, color=INK, width=None,
             align="left", link=None, underline=False, space=0):
        n = stringWidth(msg, font, size) + max(0, len(msg) - 1) * space
        if width is None:
            width = R - x
        if n > width + .1:
            raise ValueError(f"p{page} {top} text {n:.1f} > {width:.1f}: {msg}")
        off = x + (width - n) * {"left": 0, "center": .5, "right": 1}[align]
        if off < L - .1 or off + n > R + .1 or top > 765:
            raise ValueError((msg, off, top))
        c.setFillColor(color)
        t = c.beginText(off, HEIGHT - top)
        t.setFont(font, size)
        t.setCharSpace(space)
        t.textOut(msg)
        t.setCharSpace(0)
        c.drawText(t)
        if link:
            c.linkURL(LINKS[link], (off, HEIGHT - top - 3, off + n, HEIGHT - top + size),
                      relative=0, thickness=0)
        if underline:
            line(off, top + 1.6, off + n, top + 1.6, color, .45)

    def paragraph(x, y, msg, width=W, maxlines=2, size=11, leading=14, font=SANS, color=INK):
        lines = []
        current = ""
        for word in msg.split():
            trial = f"{current} {word}".strip()
            if current and stringWidth(trial, font, size) > width:
                lines.append(current)
                current = word
            else:
                current = trial
        if current:
            lines.append(current)
        if len(lines) > maxlines:
            raise ValueError(f"p{page} {y} {len(lines)} > {maxlines} lines: {lines}")
        for i, value in enumerate(lines):
            text(x, y + i * leading, value, size, font, color, width)

    def small(x, y, msg, width=W):
        text(x, y, msg, 9.6, BOLD, GRAY, width)

    def widget(key, label, x, top, w, h=18, check=False, n=None, size=11):
        nonlocal field_count
        name = f"p{page}_{key}"
        assert name not in names and x >= L and x + w <= R and 80 <= top <= 740, name
        names.add(name)
        field_count += 1
        description = section + " / " + label
        if check:
            # Keep the square on the paper, independent of the form appearance.
            # A one-character mark can survive readers that disagree on button states.
            c.setStrokeColor(GREEN)
            c.setLineWidth(.85)
            c.rect(x + .45, HEIGHT - top - w + .45, w - .9, w - .9, stroke=1, fill=0)
            # Use one AcroForm font to avoid duplicate /Font keys in the form resources.
            description += tr(" / Type X", " / Escriba X")
            form.textfield(name=name, x=x + 2, y=HEIGHT - top - w + 1, width=w-4, height=w-2,
                           fontName=SANS, fontSize=10.8, textColor=GREEN, fillColor=white,
                           borderWidth=0, borderColor=white, forceBorder=False,
                           maxlen=1, fieldFlags="doNotScroll", annotationFlags="print", tooltip=description)
        else:
            form.textfield(name=name, x=x, y=HEIGHT - top - h, width=w, height=h,
                           fontName=SANS, fontSize=size, textColor=INK, fillColor=white,
                           borderWidth=0, borderColor=white, forceBorder=False,
                           maxlen=n or max(3, int((w - 4) / (size * .61))),
                           fieldFlags="doNotScroll", annotationFlags="print", tooltip=description)

    def row(y, columns, height=24):
        # A full pen-height below the label, also editable in a PDF reader.
        x = L
        for i, (key, label, w) in enumerate(columns):
            if not w:
                w = R - x
            small(x, y, label, w)
            widget(key, label, x, y + 2, w, height - 3)
            line(x, y + height, x + w, y + height)
            x += w + 14
        assert x - 14 <= R

    def done(y, key, label, x=L, w=W):
        widget(key, label, x, y - 12.1, 17, check=True)
        text(x + 23, y, label, 10.9, SANS, INK, w - 23)

    def label(y, number, title):
        nonlocal section
        section = title
        text(L, y, f"{number:02}", 10, BOLD, RUST, 22, space=1)
        text(L + 25, y, title, 17.6, SERIF, GREEN, W - 25)

    def mark():
        # Line-cut view of a Seattle move. Drawn for these sheets.
        c.saveState()
        c.translate(R - 136, HEIGHT - 80)
        c.setStrokeColor(GREEN)
        c.setLineCap(1)
        c.setLineJoin(1)
        c.setLineWidth(1.1)
        def stroke(*points, fill=None):
            p = c.beginPath()
            p.moveTo(*points[0])
            for pt in points[1:]:
                p.lineTo(*pt)
            if fill:
                c.setFillColor(fill)
                p.close()
            c.drawPath(p, stroke=1, fill=int(bool(fill)))
        stroke((0, 2), (136, 2))
        stroke((3, 17), (17, 23), (36, 25), (47, 29), (61, 26), (77, 33),
               (84, 38), (91, 37), (111, 25), (122, 28), (134, 21))
        stroke((72, 31), (78, 31), (82, 28), (87, 33), (90, 31), (93, 33))
        stroke((38, 3), (42, 22), (41, 40), (44, 40), (43, 22), (47, 3))
        stroke((32, 43), (53, 43), (49, 39), (36, 39), fill=white)
        stroke((33, 43), (40, 46), (45, 46), (52, 43), fill=GREEN)
        stroke((42.5, 46), (42.5, 54))
        for a, h in ((12, 31), (24, 23), (122, 38), (131, 23)):
            stroke((a, h), (a-4, h*.63), (a-1.7, h*.64), (a-7, h*.25),
                   (a-1, h*.32), (a-1, 3), (a+1, 3), (a+1, h*.32),
                   (a+7, h*.25), (a+1.6, h*.64), (a+4, h*.63), fill=GREEN)
        stroke((31, 3), (31, 18), (45, 27), (60, 18), (60, 3), fill=white)
        stroke((28, 18), (45, 29), (62, 18))
        c.rect(35, 8, 6, 7)
        c.rect(46, 3, 7, 12)
        stroke((57, 7), (57, 24), (91, 24), (91, 7), fill=white)
        stroke((91, 7), (91, 19), (100, 19), (105, 12), (110, 11), (110, 7), fill=white)
        stroke((94, 12), (94, 17), (99, 17), (102, 12), fill=GREEN)
        stroke((55, 6), (111, 6))
        stroke((60, 21), (88, 21))
        c.setFillColor(GREEN)
        for a in (65, 101):
            c.circle(a, 5, 3.6, stroke=1, fill=1)
            c.setFillColor(white)
            c.circle(a, 5, 1.4, stroke=0, fill=1)
            c.setFillColor(GREEN)
        c.restoreState()

    def start(num, title, tag):
        nonlocal page, section
        page, section = num, title
        c.bookmarkPage(f"sheet{num}")
        c.addOutlineEntry(title, f"sheet{num}")
        text(L, 39, "Homer", 18.5, SERIF, GREEN, 60)
        line(99, 28, 99, 40, RUST, .9)
        text(109, 38, "SEATTLE", 9, BOLD, GREEN, 75, space=1.5)
        text(183, 38, tag, 9, BOLD, GRAY, 244, space=.6)
        text(L, 76, title, 31.5, SERIF, INK, W - 147)
        mark()
        line(L, 90, R, 90, GREEN, 1.3)

    def footer(links):
        # Short visible agency destinations for paper, individually clickable in a reader.
        line(L, 728, R, 728, GREEN, .9)
        x = L
        for key, name in links:
            text(x, 742, name, 9.1, SANS, GREEN, R - x, link=key, underline=True)
            x += stringWidth(name, SANS, 9.1) + 15
        text(L, 758, tr("Keep private. Omit door codes and account numbers. Save and reopen a test copy first.",
                        "Registro privado. Omita claves y números de cuenta. Guarde una prueba y vuelva a abrirla."),
             9.4, SANS, GRAY, 407)
        text(R-119, 758, f"12 / 2026      {page} / 4", 9.3, BOLD, GREEN, 119, "right")
        c.showPage()

    start(1, tr("At the truck", "Al llegar el camión"), tr("PICKUP & DELIVERY", "RECOGIDA Y ENTREGA"))
    box(L, 100, W, 26)
    text(L+10, 117, tr("Immediate danger? Get to safety and call 911.",
                       "¿Hay peligro inmediato? Póngase a salvo y llame al 911."),
         12, BOLD, GREEN, W-20)

    label(150, 1, tr("Check who is taking your belongings", "Confirme quién se lleva sus cosas"))
    text(R-155, 149, tr("Type or write an X", "Marque con una X"),
         10.2, BOLD, RUST, 155, "right")
    done(171, "party", tr("Compare the name and number on the truck with the carrier on your paperwork.",
                         "Compare el nombre y número del camión con los del transportista en sus documentos."))
    done(191, "call", tr("Call the number in the official listing. Confirm the crew, price and who gets paid.",
                        "Llame a un número oficial que usted buscó. Confirme el equipo, el precio y quién cobra."))
    done(211, "signed", tr("Read each page. Never sign a blank document. Keep copies of everything you sign.",
                          "Lea cada página. Nunca firme un documento en blanco. Guarde copia de todo lo que firme."))
    row(233, [("carrier", tr("Actual carrier", "Transportista que llega"), 253),
              ("id", tr("Permit or USDOT number", "Permiso o número USDOT"), 151),
              ("date", tr("Date and time", "Fecha y hora"), 0)])
    row(274, [("crew", tr("Driver or crew lead", "Chofer o encargado"), 253),
              ("plate", tr("Truck and trailer plates", "Placas del camión y del remolque"), 0)])

    label(326, 2, tr("If the price changes, ask for the details", "Si cambia el precio, pida detalles"))
    paragraph(L, 347, tr(
        '“What changed? Please show me the items, measurements, rates and contract terms behind the difference. I need the new total in writing before I agree to any changes.”',
        '«¿Qué cambió? Muéstreme los artículos, las medidas, las tarifas y las condiciones que justifican la diferencia. Necesito el nuevo total por escrito antes de aceptar cambios».'),
        size=13.4, leading=16, font=ITALIC, maxlines=3)
    row(401, [("original", tr("Written price ($)", "Precio por escrito ($)"), 159),
              ("extra", tr("Extra requested ($)", "Monto adicional pedido ($)"), 185),
              ("paid", tr("Paid so far ($)", "Ya pagué ($)"), 0)])
    row(444, [("why", tr("Who asked, when, what they said and whether loading had started",
                        "Quién lo pidió, cuándo, qué dijo y si ya habían empezado a cargar"), 0)])
    row(486, [("response", tr("If delivery is refused, record the demand, the response and where the goods are",
                             "Si se niegan a entregar, anote la exigencia, la respuesta y dónde están sus cosas"), 0)])

    label(539, 3, tr("Where to ask for help", "Dónde pedir ayuda"))
    paragraph(L, 558, tr(
        "Keep the estimate, bill of lading, proof of payment or offer to pay and any refusal in writing. If the route is unclear or documents are missing, call and explain what you have.",
        "Guarde el presupuesto, la carta de porte, el comprobante de pago u oferta de pago y toda negativa por escrito. Si no sabe qué ruta corresponde o le faltan documentos, llame y explique lo que tiene."),
        size=10.9, maxlines=3)
    line(L, 598, R, 598)
    line(305, 606, 305, 708)
    for x, region, agency, number, url, key, helptext in (
        (L, tr("Entire move in Washington", "Solo dentro de Washington"), "Washington UTC",
         "1-888-333-9882", "utc.wa.gov/hiring-mover", "utc",
         tr("Ask about a mover’s permit, rates or complaint process.",
            "Pregunte por el permiso del transportista, las tarifas o cómo presentar una queja.")),
        (320, tr("Interstate move", "Mudanza entre estados"), "FMCSA",
         "1-888-368-7238", "fmcsa.dot.gov/protect-your-move", "fm",
         tr("Report a complaint, including a refusal to deliver. A loss claim goes to the mover.",
            "Informe si le niegan la entrega. Reclame los daños o pérdidas al transportista.")),
    ):
        text(x, 619, region, 14, SERIF, GREEN, 251)
        text(x, 642, number, 17.7, BOLD, INK, 249)
        text(x, 660, agency + "   /   " + url, 9.6, BOLD, GREEN, 252, link=key, underline=True)
        paragraph(x, 680, helptext, 250, 3, 10.7, 13.3)
    footer([("wa-issue", tr("UTC complaints", "Quejas ante la UTC")),
            ("identity", tr("FMCSA identity checks", "FMCSA e identidad")),
            ("blank", tr("Blank documents", "Documentos en blanco")),
            ("held", tr("Refusal to deliver", "Negativa de entrega")),
            ("report", "complaint.fmcsa.dot.gov")])

    start(2, tr("Count each piece", "Cuente cada bulto"), tr("REPRINT AS NEEDED", "IMPRIMA MÁS COPIAS SI HACE FALTA"))
    paragraph(L, 111, tr(
        "Write the same number on the box or loose item. Mark each handoff yourself with an X. Check the contents separately. Note any disagreement on the mover’s list before signing and keep a copy.",
        "Anote el mismo número en la caja o el objeto suelto. Marque cada paso con una X y revise el contenido por separado. Anote diferencias en el inventario del transportista antes de firmar. Guarde una copia."),
        size=11.3, leading=14.5, maxlines=3)
    row(155, [("pickup", tr("Pickup date", "Fecha de recogida"), 143),
              ("delivery", tr("Delivery date", "Fecha de entrega"), 142),
              ("page", tr("This sheet / total sheets", "Hoja actual / total de hojas"), 0)])
    section = tr("Inventory", "Inventario")
    box(L, 192, W, 29)
    cols = [(48, "tag", tr("No.", "N.º")), (152, "piece", tr("Box or item", "Caja u objeto")),
            (55, "out", tr("Loaded", "Cargado")), (57, "in", tr("Received", "Recibido")),
            (97, "room", tr("New room", "Habitación")),
            (127, "note", tr("Missing or damage", "Faltante o daño"))]
    x = L
    for w, _, title in cols:
        text(x + 2, 210, title, 9.8, BOLD, INK, w - 4, "center")
        if x != L:
            line(x, 192, x, 637, RULE, .5)
        x += w
    assert x == R
    line(L, 221, R, 221, GREEN, .85)
    for i in range(16):
        top = 221 + 26 * i
        x = L
        for w, key, title in cols:
            desc = tr("Row", "Fila") + f" {i+1} / " + title
            if key in ("out", "in"):
                widget(f"{key}_{i+1}", desc, x + (w-19)/2, top+3.5, 19, check=True)
            else:
                widget(f"{key}_{i+1}", desc, x + 2, top + 3, w - 4, h=20, size=10)
            x += w
        line(L, top+26, R, top+26, GREEN if i % 4 == 3 else RULE, .85 if i % 4 == 3 else .5)
    row(657, [("loaded", tr("Loaded", "Cargados"), 93), ("got", tr("Received", "Recibidos"), 93),
              ("missing", tr("Missing", "Faltantes"), 93), ("damage", tr("Damaged", "Dañados"), 93),
              ("todo", tr("Unchecked", "Sin revisar"), 0)])
    paragraph(L, 701, tr(
        "Count a damaged piece as received too. Leave an unchecked piece open until you know what happened. Use page 4 for details and keep the original photos.",
        "Cuente el bulto dañado también como recibido. Si no lo ha revisado, déjelo pendiente. Use la página 4 para los detalles y conserve las fotos originales."), maxlines=2, size=10.7, leading=13)
    footer([("wa-guide", "utc.wa.gov/MovingGuide"), ("loss", "fmcsa.dot.gov/protect-your-move/what-if-problems")])

    start(3, tr("Compare two bids", "Compare dos ofertas"), tr("BEFORE BOOKING", "ANTES DE CONTRATAR"))
    paragraph(L, 112, tr(
        "Give both movers the same list. Ask for a survey and a written price. A broker arranges a move. Check the broker and the carrier that will take your belongings separately. Type or write an X.",
        "Dé la misma lista a ambas empresas. Pida una inspección y un precio por escrito. El intermediario organiza la mudanza. Verifique por separado al intermediario y a quien llevará sus cosas. Marque con una X."),
        size=11.2, leading=14.5, maxlines=3)
    done(165, "check", tr(
        "Check that each company has permission to handle your move. Call the official listing.",
        "Verifique la autorización vigente para el servicio y la ruta. Llame al número del registro oficial."))
    done(185, "coverage", tr(
        "Ask what loss and damage protection costs, what it pays and what it excludes.",
        "Pregunte cuánto cuesta la protección por daños o pérdida, cuánto paga y qué excluye."))
    row(207, [("count", tr("Planned boxes", "Cajas previstas"), 101),
              ("pieces", tr("Loose items", "Objetos sueltos"), 104),
              ("access", tr("Stairs, elevator and curb distance at both ends", "Escaleras, ascensor y distancia en cada lugar"), 0)])
    section = tr("Compare", "Comparación")
    box(L, 248, W, 25)
    text(L+8, 265, tr("Ask both companies", "Pregunte a las dos"), 10.1, BOLD, GREEN, 166)
    text(217, 265, tr("Bid A", "Oferta A"), 10.2, BOLD, INK, 175, "center")
    text(395, 265, tr("Bid B", "Oferta B"), 10.2, BOLD, INK, 178, "center")
    line(L, 273, R, 273, GREEN, .9)
    line(215, 248, 215, 533)
    line(394, 248, 394, 533)
    for i, (k, name) in enumerate((
        ("seller", tr("Company and role", "Empresa y función")),
        ("carrier", tr("Carrier and permit / USDOT", "Transportista y permiso / USDOT")),
        ("date", tr("Pickup and delivery dates", "Fechas de recogida y entrega")),
        ("type", tr("Binding or nonbinding?", "¿Precio fijo o estimado?")),
        ("size", tr("Boxes, loose items and units", "Cajas, objetos y medidas")),
        ("exclude", tr("Services left out", "Servicios excluidos")),
        ("price", tr("Written total ($)", "Total por escrito ($)")),
        ("extras", tr("Separate charges ($)", "Cargos por separado ($)")),
        ("deposit", tr("Deposit and refund terms", "Depósito y reembolso")),
        ("pending", tr("Still need to confirm", "Falta confirmar")),
    )):
        top = 273 + i*26
        text(L+4, top+16.5, name, 10.2, SANS, INK, 170)
        for prefix, startx in (("A", 218), ("B", 397)):
            widget(f"{prefix}_{k}", prefix + " / " + name, startx, top+3, 174, 20, size=10.3)
        line(L, top+26, R, top+26, GREEN if i == 9 else RULE)
    paragraph(L, 552, tr(
        "A blank means unknown. Add only charges outside the written total. Record a deposit as paid only after you have paid it. Keep the receipt.",
        "Una casilla vacía indica que falta información. Sume solo los cargos que no estén incluidos. Anote un depósito como pagado solo cuando lo haya pagado. Guarde el recibo."),
        size=10.6, maxlines=2)
    text(L, 596, tr("Make room for the truck in Seattle", "Reserve espacio para el camión en Seattle"),
         17.6, SERIF, GREEN, W)
    paragraph(L, 617, tr(
        "Check signs and permits with Seattle DOT. For a temporary no-parking zone, plan to place signs and notices 72 hours ahead. A portable container on the public right of way needs a Street Use permit before delivery. Check local rules separately in other cities.",
        "Consulte las señales y permisos con Seattle DOT. Para una zona temporal sin estacionamiento, prevea colocar señales y avisos con 72 horas de antelación. Un contenedor en la vía pública requiere un permiso de uso de la calle antes de la entrega. Consulte las normas de otras ciudades."),
        maxlines=4, size=10.8, leading=13.4)
    text(L, 683, tr("Seattle DOT resources", "Recursos de Seattle DOT"), 10.6, BOLD, GREEN, 155)
    text(189, 683, "Temporary No Parking", 10.4, SANS, GREEN, 132, link="parking", underline=True)
    text(326, 683, "Storage Container Permits", 10.4, SANS, GREEN, 242, link="container", underline=True)
    text(L, 705, tr("On paper, search these titles at seattle.gov/transportation.",
                     "En papel, busque estos títulos en seattle.gov/transportation."),
         10.7, SANS, GRAY)
    footer([("directory", tr("Washington UTC directory", "Directorio de la UTC")),
            ("utc", "utc.wa.gov/hiring-mover"),
            ("select", "fmcsa.dot.gov/protect-your-move/select-mover")])

    start(4, tr("Keep an issue record", "Registre un problema"), tr("REPRINT FOR EACH ISSUE", "USE UNA HOJA POR PROBLEMA"))
    label(118, 1, tr("What happened?", "¿Qué pasó?"))
    row(139, [("date", tr("Date, time and place", "Fecha, hora y lugar"), 178),
              ("contact", tr("Company and person I spoke to", "Empresa y persona con quien hablé"), 0)])
    row(181, [("invoice", tr("Piece no. or charge", "N.º de bulto o cargo"), 123),
              ("summary", tr("Item, service or reason given", "Objeto, servicio o motivo indicado"), 0)])
    row(223, [("before", tr("Condition before pickup or terms I agreed to", "Estado previo o condiciones que acepté"), 0)])
    row(265, [("after", tr("What changed and how I noticed", "Qué cambió y cómo me di cuenta"), 0)])
    row(307, [("proof", tr("Photos, estimates, inventory, receipts or messages I kept", "Fotos, presupuestos, inventario, recibos o mensajes guardados"), 0)])

    label(361, 2, tr("What would resolve it?", "¿Qué solución pide?"))
    row(382, [("declared", tr("Declared value ($)", "Valor declarado ($)"), 148),
              ("replacement", tr("Replacement cost ($)", "Costo de reposición ($)"), 183),
              ("repair", tr("Repair estimate ($)", "Reparación estimada ($)"), 0)])
    row(424, [("remedy", tr("Requested action", "Solución que pido"), 343),
              ("amount", tr("Amount I request ($)", "Monto que solicito ($)"), 0)])
    paragraph(L, 468, tr(
        "These figures have different meanings. Keep the basis for each one. Confirm the applicable coverage and deadlines with the carrier promptly.",
        "Estas cifras tienen significados distintos. Guarde el respaldo de cada una. Confirme cuanto antes la protección y los plazos aplicables con el transportista."),
        size=10.8, maxlines=2)
    label(512, 3, tr("Keep track of the next step", "Anote el próximo paso"))
    paragraph(L, 533, tr(
        "For loss or damage, ask the carrier how and where to send a written claim. Keep a copy and proof it arrived. A complaint to an agency is separate. This worksheet does not file either one.",
        "Para daños o pérdidas, pregunte al transportista cómo y adónde enviar un reclamo por escrito. Guarde copia y acuse de recibo. Una queja ante una agencia es un trámite aparte. Esta hoja no presenta ninguno de los dos."),
        size=10.8, maxlines=3, leading=13.3)
    row(580, [("deadline", tr("Deadline and source", "Plazo y fuente"), 177),
              ("sent", tr("What I sent, where and when", "Qué envié, adónde y cuándo"), 0)])
    row(623, [("received", tr("Received on and confirmation no.", "Recibido el día y n.º de confirmación"), 210),
              ("next", tr("Follow-up date and contact", "Fecha de seguimiento y contacto"), 0)])
    row(667, [("answer", tr("Response or resolution", "Respuesta o solución"), 0)])
    text(L, 713, tr("Mover help     /     Within Washington   1-888-333-9882     /     Interstate   1-888-368-7238",
                     "Ayuda     /     Dentro de Washington   1-888-333-9882     /     Entre estados   1-888-368-7238"),
         10.4, BOLD, GREEN)
    footer([("wa-guide", "utc.wa.gov/MovingGuide"), ("wa-issue", "utc.wa.gov/FileComplaint"),
            ("loss", "fmcsa.dot.gov/protect-your-move/what-if-problems")])
    c.save()
    print(f"{output}  ·  {page} pages  ·  {field_count} fields")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path, default=Path("output/pdf"), nargs="?")
    out = parser.parse_args().destination
    out.mkdir(parents=True, exist_ok=True)
    for language in ("en", "es"):
        build(out / f"Homer Seattle - {language.upper()}.pdf", language)
