"""Draw the bilingual moving-day phone guide using public words only.

The first two pages are directories. Each subsequent pair is a single
question in English and Spanish. Physical page numbers survive offline
readers that strip internal links. No input accepts a household record.
"""

from __future__ import annotations

import argparse
from io import BytesIO
import json
from pathlib import Path
import subprocess

from pypdf import PdfWriter
from pypdf.annotations import Link
from pypdf.generic import (ArrayObject, BooleanObject, DictionaryObject,
                           NameObject, NumberObject, TextStringObject)
from reportlab.lib.colors import HexColor
from reportlab.pdfbase.pdfmetrics import stringWidth
from reportlab.pdfgen.canvas import Canvas

ROOT = Path(__file__).resolve().parents[2]
NAME = "Moving day - Seattle.pdf"
W, H, L = 320, 568, 16
R = W - L
HEAD, TEXT, BOLD = "Times-Bold", "Helvetica", "Helvetica-Bold"
INK, GREEN, MUTED, LINE, TINT, RED, CREAM = (HexColor(s) for s in (
    "#182c25", "#114e3c", "#37564c", "#a8bab0", "#e6f0e9", "#833911", "#fffdf7"))
TOPICS = ("menu", "pickup", "crew", "higher", "pressure", "sent", "held", "agency")
TITLE = {
    "menu": ("Moving day help", "Ayuda con la mudanza"),
    "pickup": ("No truck yet", "No llega el camión"),
    "crew": ("An unfamiliar crew", "No conozco al equipo"),
    "higher": ("A higher price", "Subió el precio"),
    "pressure": ("Money or a code", "Me piden dinero o un código"),
    "sent": ("I sent money or a code", "Ya envié dinero o un código"),
    "held": ("They won’t deliver", "No me entregan mis cosas"),
    "agency": ("Who can help?", "¿A quién llamo?"),
}


def source():
    js = """import {phones, sites, topics, words} from './kit/src/assistance.mjs'
import {sites as directories} from './kit/src/identity.mjs'
process.stdout.write(JSON.stringify({phones, sites, topics, words, directories}))"""
    data = json.loads(subprocess.check_output(
        ["node", "--input-type=module", "-e", js], cwd=ROOT, encoding="utf-8"))
    if set(data["topics"]) != set(TOPICS[1:-1]):
        raise ValueError("Review the six public questions and their page numbers")
    return data


def page_number(key, language):
    return TOPICS.index(key) * 2 + language + 1


# Where to turn first, who the quoted question is for, and what to keep.
# The actual questions and public phone numbers come from the guide.
LEAD = {
    "pickup": (
        "Does anyone else have any of your things? Check where they are before arranging another pickup. Confirm the time in your agreement.",
        "¿Alguien ya se llevó parte de sus cosas? Antes de pedir otro camión, averigüe dónde están. Revise la hora acordada.",
    ),
    "crew": (
        "If safe, pause the handoff. Find an official listing below and call the number there. Check the carrier and any broker separately.",
        "Si es seguro, espere antes de entregar sus cosas. Llame al número del registro oficial de abajo. Verifique por separado al transportista y al intermediario.",
    ),
    "higher": (
        "If safe, ask for a pause. Note what was already loaded when the price changed. Never sign a blank or mostly blank form or sign under pressure.",
        "Si es seguro, pida una pausa. Anote lo que ya se cargó al cambiar el precio. No firme en blanco, casi en blanco ni bajo presión.",
    ),
    "pressure": (
        "Pause the transfer. Never share a sign-in or bank verification code. Avoid links, QR codes and callback numbers in the request.",
        "Detenga la transferencia. No dé códigos de acceso o del banco. Evite los enlaces, códigos QR y números del mensaje.",
    ),
    "sent": (
        "Suspect fraud? Contact your bank or payment service now. Use your usual app or the number on your card. If you shared a code, contact that account provider too.",
        "¿Sospecha una estafa? Contacte a su banco o servicio de pago ya. Use su aplicación habitual o el teléfono de su tarjeta. Si dio un código, avise al proveedor de esa cuenta.",
    ),
    "held": (
        "If safe, ask for a written response. Keep the amount requested and any refusal to deliver or say where your belongings are.",
        "Si es seguro, pida una respuesta escrita. Guarde el monto exigido y toda negativa a entregar sus cosas o a decir dónde están.",
    ),
}
KEEP = {
    "pickup": (
        "Call the carrier, even if a broker booked it. Use an independently found number. A delay alone doesn’t prove fraud.",
        "Llame al transportista aunque haya un intermediario. Busque el número por su cuenta. El retraso por sí solo no prueba una estafa.",
    ),
    "crew": (
        "Compare the name and number on the truck with the paperwork. A real registration can be copied. Check any difference before handing over goods.",
        "Compare el nombre y número del camión con los documentos. Un registro real se puede copiar. Aclare las diferencias antes de entregar sus cosas.",
    ),
    "higher": (
        "Keep the original estimate, all changes and receipts. Asking for a breakdown doesn’t decide what you owe.",
        "Guarde el presupuesto original, los cambios y los recibos. Pedir el desglose no determina lo que debe.",
    ),
    "pressure": (
        "Use an office number you found yourself. If the payee changed, verify the new instructions before paying. Keep the message.",
        "Busque por su cuenta el número de la oficina. Si cambió el destinatario, verifique las instrucciones antes de pagar. Guarde el mensaje.",
    ),
    "sent": (
        "Keep the case number. A refund is uncertain. Don’t pay anyone up front to recover money. Change any exposed password wherever you used it.",
        "Guarde el número de caso. No hay garantía de reembolso. No pague anticipos para recuperar dinero. Cambie la contraseña expuesta en todas sus cuentas.",
    ),
    "held": (
        "Keep the estimate, bill of lading and proof of payment made or offered. If records are missing, ask the agency how to report what happened.",
        "Conserve el presupuesto, la carta de porte y prueba del pago hecho u ofrecido. Si faltan documentos, pregunte a la agencia cómo informar lo ocurrido.",
    ),
}


def measured(text, font, size):
    return stringWidth(text, font, size)


def wrap(text, width, font, size):
    lines = []
    for word in text.split():
        if measured(word, font, size) > width:
            raise ValueError(f"Unbreakable label {word}")
        if not lines or measured(lines[-1] + " " + word, font, size) > width:
            lines.append(word)
        else:
            lines[-1] += " " + word
    # Give a stranded final word a few companions without adding lines.
    if len(lines) > 1:
        while measured(lines[-1], font, size) < width * .47:
            left, _, last = lines[-2].rpartition(" ")
            if not left or measured(left, font, size) < width * .53:
                break
            if measured(last + " " + lines[-1], font, size) > width:
                break
            lines[-2], lines[-1] = left, last + " " + lines[-1]
    return lines


def language_tag(index):
    return ("en-US", "es-US")[index]


class Page:
    """Use a top-down grid. Keep the reading order and hit areas with the text."""

    def __init__(self, canvas, key, lang, data):
        self.c = canvas
        self.key = key
        self.lang = lang
        self.data = data
        self.no = page_number(key, lang)
        self.elements = []
        self.title = TITLE[key][lang]
        self.fill(0, 0, W, H, CREAM)
        self.fill(0, 0, W, 4, GREEN)

    def w(self, key):
        return self.data["words"][key][self.lang].replace("–", "-")

    def fill(self, x, top, width, height, color):
        self.c.addLiteral("/Artifact BMC")
        self.c.setFillColor(color)
        self.c.rect(x, H - top - height, width, height, fill=True, stroke=False)
        self.c.addLiteral("EMC")

    def text(self, x, y, value, size, font=TEXT, color=INK, under=False):
        self.c.setFont(font, size)
        self.c.setFillColor(color)
        self.c.drawString(x, H - y, value)
        if under:
            self.c.setStrokeColor(color)
            self.c.setLineWidth(0.65)
            self.c.line(x, H - y - 2.3, x + measured(value.rstrip(), font, size), H - y - 2.3)

    def block(self, role, lang=None, link=None, reading=None):
        self.c.addLiteral(f"/{role} <</MCID {len(self.elements)}>> BDC")
        self.elements.append((role, self.lang if lang is None else lang, link, reading))

    def end(self):
        self.c.addLiteral("EMC")

    def label(self, value, x, y, size=15, font=TEXT, color=INK, role="P"):
        if x + measured(value, font, size) > R + 0.1:
            raise ValueError(f"Page {self.no} label too wide: {value}")
        self.block(role)
        self.text(x, y, value, size, font, color)
        self.end()

    def lines(self, lines, y, x=L, font=TEXT, size=15.5, leading=20, color=INK, role="P"):
        self.block(role, reading=" ".join(lines))
        for i, value in enumerate(lines):
            # A real space between wrapped lines also helps simple text readers.
            self.text(x, y + leading * i, value + (" " if i + 1 < len(lines) else ""), size, font, color)
        self.end()
        return y + leading * (len(lines) - 1)

    def link(self, text, target, left, top, right, height=44, *, lang=None, size=15,
             number=False, align_right=False, label=None):
        # URI links only go to the fixed agency and recovery pages.
        shown = text + (f" · {target}" if isinstance(target, int) and not number else "")
        rect = (left, H - top - height, right, H - top)
        x = max(L, left + 2)
        far = min(right - 2, R)
        width = measured(shown, BOLD, size)
        if align_right:
            x = far - width
        number_width = 27 if number else 0
        if x < max(L, left) or x + width > far - number_width + 0.1:
            raise ValueError(f"Page {self.no} link too wide: {shown}")
        purpose = label or shown
        if isinstance(target, int):
            page_lang = self.lang if lang is None else lang
            page = ("page", "página")[page_lang]
            purpose = f"{text}, {page} {target}"
        self.block("Link", lang, (purpose, target, rect), reading=purpose)
        y = top + height / 2 + size * 0.33
        self.text(x, y, shown + (" " if number else ""), size, BOLD, GREEN, under=True)
        if number:
            self.text(far - measured(str(target), BOLD, size), y, str(target), size, BOLD, GREEN)
        self.end()

    def header(self):
        if self.key == "menu":
            self.label("Homer", L, 34, 21, HEAD, GREEN)
            self.label("SEATTLE", 85, 33, 11.5, BOLD, MUTED)
        else:
            self.link(("Contents", "Índice")[self.lang], page_number("menu", self.lang), 8, 5, 146)
        other = 1 - self.lang
        self.link(("English", "Español")[other], page_number(self.key, other),
                  163, 5, 312, align_right=True, lang=other)
        self.fill(L, 50, R - L, 0.8, LINE)

    def safety_lines(self):
        question, _, rest = self.w("danger").partition("? ")
        return [question + "?", rest]

    def danger(self, top):
        self.fill(0, top, W, H - top, RED)
        self.lines(self.safety_lines(), top + 21,
                   font=BOLD, size=15, leading=18, color=CREAM)
        value = str(self.no)
        self.label(value, R - measured(value, BOLD, 15), top + 30, 15, BOLD, CREAM)

    def menu(self):
        self.label(self.title, L, 83, 26, HEAD, GREEN, "H1")
        self.fill(L, 98, 3, 39, RED)
        self.lines(self.safety_lines(), 112,
                   x=L + 12, font=BOLD, size=15, leading=18, color=RED)
        top = 151
        for key in TOPICS[1:]:
            self.fill(L, top, R - L, 0.6, LINE)
            self.link(TITLE[key][self.lang], page_number(key, self.lang), 8, top, 312, 46,
                      size=16, number=True)
            top += 46
        self.fill(L, top, R - L, 0.8, LINE)
        note = ("Swipe to the page if links fail. This file makes no calls or reports. Websites need internet.",
                "Use el número de página. El PDF no llama ni envía informes. Los sitios web necesitan internet.")[self.lang]
        self.lines(wrap(note, R - L, TEXT, 15), 495, size=15, leading=18, color=MUTED)
        date = ("December 2026", "Diciembre de 2026")[self.lang]
        self.label(f"{date}    /    Homer Seattle", L, 554, 12, BOLD, MUTED)
        self.label(str(self.no), R - measured(str(self.no), BOLD, 15), 554, 15, BOLD, GREEN)

    def question(self):
        key, lang = self.key, self.lang
        heading = TITLE[key][lang]
        span = R - L
        size = 25 if measured(heading, HEAD, 25) <= span else 22
        self.label(heading, L, 84, size, HEAD, GREEN, "H1")
        lead = wrap(LEAD[key][lang], span, TEXT, 15.5)
        quote = wrap("“" + self.w(key + "Request") + "”", span - 24, BOLD, 15.5)
        keep = wrap(KEEP[key][lang], span, TEXT, 15)
        # Leave a clear band before the bottom button. Never shrink type.
        available = 457 - 102
        height = len(lead)*20 + len(quote)*20 + len(keep)*19 + 68
        if height > available:
            raise ValueError(f"Page {self.no} needs {height-available} fewer points "
                             f"({len(lead)} lead, {len(quote)} request, {len(keep)} note)")
        gap = min(24, 13 + (available - height) / 3)
        y = self.lines(lead, 111)
        top = y + gap + 5
        bottom = top + 41 + len(quote)*20
        self.fill(L, top, span, bottom - top, TINT)
        self.fill(L, top, 3, bottom - top, GREEN)
        ask = {
            "sent": ("Ask your provider", "Pregunte al proveedor"),
            "held": ("Ask the carrier", "Pregunte al transportista"),
            "pickup": ("Ask the carrier", "Pregunte al transportista"),
        }.get(key, ("Ask the office", "Pregunte a la oficina"))[lang]
        self.label(ask, L + 13, top + 21, 15, BOLD, GREEN, "H2")
        self.lines(quote, top + 44, x=L + 13, font=BOLD, size=15.5, role="BlockQuote")
        last = self.lines(keep, bottom + gap + 10, size=15, leading=19)
        if last > 457:
            raise ValueError(f"Page {self.no} overflows to {last:g}")
        self.fill(L, 464, R - L, 0.8, LINE)
        if key == "crew":
            sites = self.data["directories"]
            self.link(("UTC in WA", "UTC en WA")[lang], sites["waList"], 8, 465, 142, 46,
                      label=("Washington UTC directory", "Directorio de la UTC de Washington")[lang])
            self.link(("Interstate · FMCSA", "Entre estados")[lang], sites["federalList"], 143, 465, 312, 46,
                      label=("FMCSA interstate mover search", "Buscar en la FMCSA para mudanzas entre estados")[lang],
                      align_right=True)
        elif key == "sent":
            url = self.data["sites"]["recoverES" if lang else "recover"]
            self.link(("FTC recovery steps", "Pasos de la FTC")[lang], url, 8, 465, 312, 46)
        else:
            target, titles = {
                "pickup": ("held", ("They took my things", "Se llevaron mis cosas")),
                "pressure": ("sent", ("Already sent it?", "¿Ya lo envió?")),
                "higher": ("held", ("They won’t deliver", "No me entregan mis cosas")),
            }.get(key, ("agency", ("Who can help?", "¿A quién llamo?")))
            self.link(titles[lang], page_number(target, lang), 8, 465, 312, 46, number=True)
        self.danger(514)

    def agency(self):
        self.label(self.title, L, 83, 26, HEAD, GREEN, "H1")
        self.label(("For a move, use the whole route.", "Tome en cuenta todo el trayecto.")[self.lang], L, 107, 15)
        for ix, (key, schedule, clock, url, link) in enumerate([
            ("washington", "waHours", "waClock", "waHelp",
             ("UTC · Complaint options", "UTC · Cómo presentar una queja")),
            ("interstate", "federalHours", "federalClock", "federalHelp",
             ("FMCSA · Complaint center", "FMCSA · Centro de quejas")),
        ]):
            y = 133 + 141 * ix
            self.fill(L, y - 16, R - L, 0.7, LINE)
            self.label(self.w(key), L, y + 3, 15, BOLD, MUTED, "H2")
            self.label(self.data["phones"][key], L, y + 31, 24, BOLD, INK)
            self.label(self.w(schedule), L, y + 54, 15)
            self.label(self.w(clock), L, y + 73, 15)
            self.link(link[self.lang], self.data["sites"][url], 8, y + 77, 312, 44)
        limit = (
            "Hours may change. For other routes, ask the local regulator. A complaint won’t file a loss or damage claim. Ask the carrier how to file one.",
            "El horario puede cambiar. Otras rutas requieren consulta local. Para reclamar pérdidas o daños, la queja no basta. Pregunte al transportista cómo hacerlo.",
        )[self.lang]
        last = self.lines(wrap(limit, R-L, TEXT, 15), 423, size=15, leading=18)
        if last > 502:
            raise ValueError(f"Page {self.no} agency note ends too low at {last}")
        self.danger(514)


def attributes(**values):
    return DictionaryObject({NameObject("/" + k): v for k, v in values.items()})


def tag_content(writer, pages):
    """Tag text runs in the same order as the visual content.

    A page is a section with an explicit reading language. Every Link has
    marked text and an annotation reference, including reverse navigation.
    Artifacts like borders and underlines carry no information on their own.
    """
    name, number, string = NameObject, NumberObject, TextStringObject
    add = writer._add_object
    tree = attributes(Type=name("/StructTreeRoot"), K=ArrayObject())
    tree_ref = add(tree)
    doc = attributes(Type=name("/StructElem"), S=name("/Document"), P=tree_ref, K=ArrayObject())
    doc_ref = add(doc)
    tree["/K"].append(doc_ref)
    catalog = writer.root_object
    catalog.update(attributes(StructTreeRoot=tree_ref, Lang=string("en-US"),
                              MarkInfo=attributes(Marked=BooleanObject(True)),
                              ViewerPreferences=attributes(DisplayDocTitle=BooleanObject(True))))
    # One number tree for the pages and their annotations.
    parents = {}
    next_key = len(pages)
    for i, spec in enumerate(pages):
        page = writer.pages[i]
        pg = page.indirect_reference
        lang = string(language_tag(spec.lang))
        page.update(attributes(StructParents=number(i), Tabs=name("/S"), Lang=lang))
        parents[i] = ArrayObject()
        section = attributes(Type=name("/StructElem"), S=name("/Sect"), P=doc_ref, Pg=pg,
                             K=ArrayObject(), Lang=lang, T=string(spec.title))
        section_ref = add(section)
        doc["/K"].append(section_ref)
        writer.add_outline_item(spec.title, i)
        for mcid, (role, code, link, reading) in enumerate(spec.elements):
            entry = attributes(Type=name("/StructElem"), S=name("/" + role), P=section_ref, Pg=pg,
                               K=number(mcid), Lang=string(language_tag(code)))
            if reading is not None:
                entry.update(attributes(ActualText=string(reading)))
            ref = add(entry)
            section["/K"].append(ref)
            parents[i].append(ref)
            if link is not None:
                purpose, target, rect = link
                if isinstance(target, int):
                    annotation = Link(rect=rect, target_page_index=target - 1)
                else:
                    annotation = Link(rect=rect, url=target)
                live = writer.add_annotation(i, annotation)
                live.update(attributes(StructParent=number(next_key), Contents=string(purpose)))
                parents[next_key] = ref
                next_key += 1
                obj = attributes(Type=name("/OBJR"), Pg=pg, Obj=live.indirect_reference)
                entry.update(attributes(K=ArrayObject([number(mcid), obj]), Alt=string(purpose)))
    numbers = ArrayObject()
    for idx in sorted(parents):
        numbers.extend([number(idx), parents[idx]])
    tree.update(attributes(ParentTree=add(attributes(Nums=numbers)), ParentTreeNextKey=number(next_key)))


def render():
    data = source()
    raw = BytesIO()
    canvas = Canvas(raw, pagesize=(W, H), pageCompression=1, invariant=True,
                    pdfVersion=(1, 7), lang="en-US")
    canvas.setTitle("Homer Seattle / Moving day help / Ayuda con la mudanza")
    canvas.setAuthor("Homer Seattle")
    canvas.setSubject("Six questions in English and Spanish / Seis preguntas en inglés y español")
    pages = []
    for key in TOPICS:
        for lang in (0, 1):
            page = Page(canvas, key, lang, data)
            page.header()
            if key == "menu":
                page.menu()
            elif key == "agency":
                page.agency()
            else:
                page.question()
            pages.append(page)
            canvas.showPage()
    canvas.save()
    writer = PdfWriter(clone_from=raw)
    tag_content(writer, pages)
    output = BytesIO()
    writer.write(output)
    return output.getvalue()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ROOT / "output/pdf" / NAME)
    path = parser.parse_args().output
    pdf = render()
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(pdf)
    print(f"{path.name} • {len(TOPICS) * 2} pages • {len(pdf)} bytes")
