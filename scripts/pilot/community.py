"""A bilingual, app-independent exercise for Seattle and King County. No participant records."""
from __future__ import annotations

import argparse
from html import escape
from pathlib import Path

PDF_NAME = "Before loading - Seattle and King County.pdf"
LARGE_NAME = "Before loading - Large print - Letra grande.pdf"
WEB_NAME = "Before loading - Antes de cargar.html"
CONTACTS = (
    ("www.utc.wa.gov/hiring-mover", "1-888-333-9882"),
    ("www.fmcsa.dot.gov/protect-your-move", "1-888-368-7238"),
)
# Explicit breaks control the printed version. The text and phone versions reflow.
EN = {
    "lang": "en", "language": "English", "place": "SEATTLE AND KING COUNTY",
    "title": "Before they load the truck",
    "lead": "A different crew arrives. They want more money. What can you check first?",
    "case": "PRACTICE   /   THE PRICE CHANGES",
    "lines": ("The written estimate says $800. You already paid $100.",
              "At the door, a crew asks for $240 more. You have not paid it."),
    "labels": ("Written estimate", "Already paid", "New request"),
    "steps": [
        ("Check who is here",
         ("Ask who arranged the move and which company will carry your things.",
          "Find the mover’s phone number in an official listing. Call to confirm",
          "the crew and who should be paid. Avoid numbers in unexpected texts.")),
        ("Ask for the change in writing",
         ("“What changed? Please show the extra work, the price and the new total.”",
          "Compare it with your copy before agreeing. Never sign a blank form.",
          "A request for money is different from a payment.")),
        ("Keep your own record",
         ("Keep the estimate, messages, inventory and receipts. If it is safe, note",
          "the time and truck markings. Avoid a confrontation. If someone holds",
          "your belongings for more money, contact the agency for your move.")),
    ],
    "route": "Which agency can help?",
    "head": ("Within Washington", "Across state lines"),
    "use": ("WA UTC   /   Check a permit or ask for help", "FMCSA   /   Report a moving complaint"),
    "answer": "Practice answer    $800 estimated     /     $100 paid     /     $240 requested",
    "footer": "Independent exercise. Use invented details. Keep your copy.",
    "stamp": "DEC 2026",
}
ES = {
    "lang": "es", "language": "Español", "place": "SEATTLE Y EL CONDADO DE KING",
    "title": "Antes de cargar el camión",
    "lead": "Llega otro equipo y pide más dinero. ¿Qué puedes averiguar primero?",
    "case": "EJERCICIO   /   CAMBIA EL PRECIO",
    "lines": ("El presupuesto escrito es de $800. Ya pagaste $100.",
              "Al llegar, el equipo pide $240 más. Aún no has pagado esos $240."),
    "labels": ("Presupuesto escrito", "Ya pagaste", "Te piden aparte"),
    "steps": [
        ("Confirma quién llegó",
         ("Pregunta quién organizó la mudanza y qué empresa llevará tus cosas.",
          "Busca el teléfono de la empresa en un registro oficial. Llama para confirmar",
          "quién viene y a quién debes pagar. Evita números de mensajes inesperados.")),
        ("Pide el cambio por escrito",
         ("“¿Qué cambió? Muéstrenme el trabajo extra, su precio y el nuevo total”.",
          "Compáralo con tu copia antes de aceptar. Nunca firmes un formulario",
          "en blanco. Que te pidan dinero no significa que ya lo hayas pagado.")),
        ("Guarda tus comprobantes",
         ("Conserva el presupuesto, los mensajes, el inventario y los recibos. Si es",
          "seguro, anota la hora y los datos del camión. Evita enfrentamientos. Si",
          "retienen tus cosas para cobrar más, llama a la agencia que corresponda.")),
    ],
    "route": "¿Qué agencia puede ayudarte?",
    "head": ("Dentro de Washington", "De un estado a otro"),
    "use": ("UTC de Washington   /   Permisos y ayuda", "FMCSA   /   Quejas sobre mudanzas"),
    "answer": "Respuesta    $800 de presupuesto     /     $100 pagados     /     $240 solicitados",
    "footer": "Borrador para revisión comunitaria. Usa datos ficticios. Guarda tu copia.",
    "stamp": "DIC 2026",
}
COPIES = (EN, ES)


def urls(index):
    host, number = CONTACTS[index]
    return "https://" + host, "tel:+" + number.replace("-", "")


def print_workshop(folder):
    if __package__:
        from . import large_print, print_pack as pp
    else:
        import large_print
        import print_pack as pp
    s = pp.Sheet(folder / PDF_NAME, "Before they load the truck | Antes de cargar el camión", "en-US")
    s.c.setAuthor("Independent Seattle moving workshop")
    for data in COPIES:
        s.heading(data["place"], data["language"])
        s.text(42, 96, data["title"], pp.SERIF, 34)
        s.text(42, 120, data["lead"], pp.SANS, 14)
        s.fill(42, 138, 528, 136)
        s.text(56, 159, data["case"], pp.BOLD, 11, pp.GREEN)
        s.block(56, 183, data["lines"], 14, 19, pp.BOLD, limit=557)
        for i, label in enumerate(data["labels"]):
            x = 56 + 172 * i
            s.text(x, 228, label, pp.BOLD, 11.8, pp.GREEN, x + 155)
            s.text(x, 255, "$", pp.SANS, 16)
            s.rule(x + 14, 257, x + 153, ink=pp.GREEN)
        for i, (name, lines) in enumerate(data["steps"]):
            y = 309 + 96 * i
            s.text(42, y, f"0{i+1}", pp.BOLD, 13, pp.RUST)
            s.text(78, y, name, pp.SERIF, 21)
            s.block(78, y + 22, lines, 13.3, 17.5)
        s.rule(42, 576, 570, ink=pp.GREEN)
        s.text(42, 604, data["route"], pp.SERIF, 21)
        for i, (host, phone) in enumerate(CONTACTS):
            x = (42, 319)[i]
            s.text(x, 627, data["head"][i], pp.BOLD, 14, limit=x + 250)
            s.text(x, 646, data["use"][i], pp.SANS, 12.2, limit=x + 250)
            for y, words, url, size in [(669, phone, urls(i)[1], 16), (687, host, urls(i)[0], 12.1)]:
                width = s.text(x, y, words, pp.BOLD, size, pp.GREEN, x + 250)
                s.rule(x, y + 2, x + width, ink=pp.GREEN, weight=.6)
                s.c.linkURL(url, (x, pp.H - y - 3, x + width, pp.H - y + size), relative=0, thickness=0)
        s.rule(302, 616, 302, 690)
        s.text(42, 718, data["answer"], pp.BOLD, 11.9, pp.SMALL)
        s.footer(data["footer"], data["stamp"])
    s.c.save()
    large_print.write(folder / LARGE_NAME, COPIES, CONTACTS, urls)



def text_sheet(data):
    exercise = ["", data["title"], data["lead"], "", data["case"], *data["lines"], ""]
    for label in data["labels"]:
        exercise.append(label + "    $ ______")
    for number, (name, lines) in enumerate(data["steps"], start=1):
        exercise.extend(("", str(number) + ". " + name, " ".join(lines)))
    exercise.extend(("", data["route"]))
    for index, (host, phone) in enumerate(CONTACTS):
        exercise.extend(("", data["head"][index], data["use"][index], phone, "https://" + host))
    exercise.extend(("", data["answer"], "", data["place"] + "   /   " + data["stamp"], data["footer"]))
    return "\n".join(exercise[1:]) + "\n"


def article(d):
    es = d["lang"] == "es"
    other = EN if es else ES
    nav = (f'<a class="lang" href="#{other["lang"]}" lang="{other["lang"]}" '
           f'hreflang="{other["lang"]}">{other["language"]}</a>')
    practice = ("Di las tres cantidades en voz alta. Puedes anotarlas en un papel." if es else
                "Say the three amounts out loud or write them on your own paper.")
    solution = "Ver la respuesta" if es else "Check your answer"
    steps = "".join(f"<li><h2>{escape(title)}</h2><p>{escape(' '.join(lines))}</p></li>"
                    for title, lines in d["steps"])
    choices = "".join(f"<li>{escape(label)}</li>" for label in d["labels"])
    cards = ""
    for i, (host, phone) in enumerate(CONTACTS):
        label = ("Llamar al " if es else "Call ") + phone
        website, call = urls(i)
        cards += f"""
<section><h3>{escape(d["head"][i])}</h3>
<p>{escape(d["use"][i])}</p>
<a class="tel" href="{call}" aria-label="{label}">{phone}</a>
<a class="web" href="{website}">{host}</a></section>"""
    return f"""
<article id="{d['lang']}" lang="{d['lang']}" tabindex="-1">
<header><div><span>{d['place']}</span>{nav}</div>
<h1>{d['title']}</h1><p class="lead">{d['lead']}</p></header>
<section class="quiz"><h2>{d['case']}</h2>
<p><strong>{escape(' '.join(d['lines']))}</strong></p>
<p>{practice}</p><ol>{choices}</ol>
<details><summary>{solution}</summary><p>{d['answer']}</p></details>
</section>
<ol class="steps">{steps}</ol>
<h2 class="route">{d['route']}</h2><div class="cards">{cards}</div>
<footer>{d["footer"]} &nbsp; · &nbsp; {d["stamp"]}</footer>
</article>
"""


CSS = """
*{box-sizing:border-box}
:root{color-scheme:light dark;--paper:#fffef9;--text:#142e2a;--green:#155240;--line:#91a6a1;
--tint:#e7f1e9;--rust:#8b3e21;--muted:#405952}
@media(prefers-color-scheme:dark){:root{--paper:#11201e;--text:#f2f5ed;--green:#9edcc1;
--line:#708c85;--tint:#203631;--rust:#ffbf94;--muted:#c1d4cd}}
body{background:var(--paper);color:var(--text);font:1.125rem/1.53 -apple-system,BlinkMacSystemFont,
"Segoe UI",system-ui,sans-serif;margin:0}
article{max-width:42em;margin:0 auto;padding:1.4rem clamp(1rem,5vw,2.5rem) 3rem;overflow-wrap:anywhere}
header div{display:flex;justify-content:space-between;gap:.25rem 1rem;flex-wrap:wrap;align-items:center;
border-bottom:2px solid var(--green);padding-bottom:.4rem}
header span,.quiz h2{font:700 .87rem/1.45 system-ui,sans-serif;letter-spacing:.065em;color:var(--green)}
a,summary{color:var(--green);font-weight:650;text-decoration:underline;text-underline-offset:.2em;
text-decoration-thickness:1px;min-height:48px;padding:.7rem .1rem;cursor:pointer}
a{display:inline-block}a:hover,summary:hover{text-decoration-thickness:2px}
a:focus-visible,summary:focus-visible{outline:3px solid var(--rust);outline-offset:2px}
h1,h2,h3{line-height:1.12;margin:0;text-wrap:balance}
h1,h2{font-family:Georgia,"Times New Roman",serif}
h1{font-size:clamp(2.25rem,7vw,3.55rem);margin:1.35rem 0 .8rem;letter-spacing:-.022em}
h2{font-size:1.6rem}h3{font-size:1.2rem}
p{margin:.5rem 0}.lead{font-size:1.24rem}
.quiz{background:var(--tint);padding:1.3rem;margin:1.65rem 0}
.quiz ol{padding-left:1.65rem;margin:.5rem 0}
summary{margin-top:.5rem}
.steps{list-style-type:decimal-leading-zero;margin:0;padding-left:2.72rem}
.steps li{padding:.15rem 0 1.12rem .28rem}
ol li::marker{color:var(--rust);font-size:1rem;font-weight:bold;font-variant-numeric:tabular-nums}
.route{border-top:2px solid var(--green);padding-top:1.2rem}
.cards{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,16.25rem),1fr));gap:1.2rem}
.cards section{padding-top:1.2rem;min-width:0}
.cards p{font-size:1rem;color:var(--muted)}
.cards a{display:block;width:fit-content;padding-block:.55rem;max-width:100%}
.tel{font-size:1.22rem;font-variant-numeric:tabular-nums}
.web{font-size:1rem}
footer{font-size:.95rem;line-height:1.5;color:var(--muted);border-top:1px solid var(--line);margin-top:1.5rem;padding-top:1rem}
@media print{
@page{size:letter;margin:.5in}
:root{--paper:white;--green:#123b2d;--rust:#663521;--text:#000;--muted:#222;--line:#666;--tint:white}
body{font:11pt/1.25 Helvetica,Arial,sans-serif}
article{max-width:none;margin:0;padding:0;break-after:page}
article:last-child{break-after:auto}header div{padding-bottom:6pt}header span,.quiz h2{font-size:9pt}
h1{font-size:25pt;margin:12pt 0 4pt}h2{font-size:15pt}h3,.lead{font-size:12pt}
.quiz{padding:9pt;margin:11pt 0;border:1px solid var(--line)}
p{margin:4pt 0}.lang,details{display:none}
.quiz ol{padding-left:18pt;margin:6pt 0}
.quiz li{padding:1pt}.quiz li:after{content:"  $ __________"}
.steps{padding-left:22pt}.steps li{padding:2pt 0 6pt 3pt}.route{padding-top:9pt}
.cards{grid-template-columns:repeat(2,minmax(0,1fr))}.cards section{padding-top:10pt}
.cards p,.web{font-size:10pt}.cards a{min-height:0;padding:2pt 0}.tel{font-size:13pt}
footer{font-size:9pt;padding-top:6pt;margin-top:12pt}
}
"""


def web():
    return f"""<!doctype html>
<html lang="en"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
<title>Before they load the truck · Antes de cargar el camión</title>
<style>{CSS}</style></head>
<body><main>{''.join(article(copy) for copy in COPIES)}</main></body></html>
"""


def pack(output):
    output.mkdir(parents=True, exist_ok=True)
    (output / WEB_NAME).write_text(web(), encoding="utf-8")
    for data in COPIES:
        (output / ("Practice-" + data["lang"] + ".txt")).write_text(text_sheet(data), encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--pdf", type=Path, help="Also render standard and large print US Letter copies using ReportLab.")
    args = parser.parse_args()
    pack(args.output)
    if args.pdf:
        print_workshop(args.pdf)
