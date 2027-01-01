"""Phone prompts and plain-text copies for a host. No invitations or personal data."""
from __future__ import annotations

import argparse
from html import escape
from io import BytesIO
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

if __package__:
    from . import community as sheet
else:
    import community as sheet


WEB = "Host - Para facilitar.html"
TIMES = ("0–1", "1–3", "3–5", "5–7", "7–9", "9–11", "11–12")
WA_LANGUAGES = "https://www.utc.wa.gov/MovingGuide"
FM_ES = "https://www.fmcsa.dot.gov/protect-your-move/protect-your-move-checklist-spanish"
COMPLAINT = "https://www.fmcsa.dot.gov/protect-your-move/contact"
CALL = "https://www.fmcsa.dot.gov/mission/help/broker-and-carrier-fraud-and-identity-theft"

WA_AD = "https://app.leg.wa.gov/RCW/default.aspx?cite=81.80.357"
WA_SCOPE = "https://app.leg.wa.gov/WAC/default.aspx?cite=480-15-181"
FM_FIND = "https://www.fmcsa.dot.gov/protect-your-move/search-mover"

EN = {
    "tag": "HOST GUIDE   /   12 MINUTES",
    "prompt": "Read aloud", "response": "Listen for",
    "prep": "Review copy · Seattle and King County",
    "intro": "Offer each person a standard or large-print handout. Offer to read both parts. "
             "On large print, turn the sheet over after step 1. Cover the answer until the last minute. "
             "Allow extra time for interpretation. Never call the agencies during practice.",
    "short": "Only a minute?",
    "quick": "Ask which amount was actually paid, where to find a phone number independently "
             "and what to request in writing. Read the resident’s reply together.",
    "steps": (
        ("Give people a choice",
         "“A different crew arrives. Let’s practice what to say. You can watch, join in or pass. "
         "Use our made-up move. Please leave personal details out. Keep your paper.”",
         "No sign-in, phone, app or personal story needed."),
        ("Separate the three amounts",
         "“" + " ".join(sheet.EN["lines"]) + " Which figure goes on each line?”",
         "$800 estimated. $100 paid. $240 requested. A new total has not been confirmed."),
        ("Check who arrived",
         "“A text says the new crew is approved. It gives a phone number. Where else can we find one?”",
         "Find the company in an official listing. Use a number found independently. "
         "Confirm who arranged the move, who is carrying the goods, which crew was sent "
         "and who should be paid. A permit alone cannot identify a caller."),
        ("Take turns",
         "Crew — “The office sent us. There’s another $240. Pay a different person now. "
         "I’ll text you their number.”",
         "Resident — “Please show me the change in writing. What work changed, what does it cost "
         "and what’s the total now? I’ll check with the company using the phone number I find myself.”"),
        ("Keep a record",
         "“The truck is already loaded. What would you keep? What if you feel unsafe?”",
         "Prioritize safety. Avoid confrontation. Keep the estimate, agreements, inventory, payments and "
         "messages. Take notes only if safe. Never sign a blank form."),
        ("Choose the agency",
         "“The whole trip stays in Washington, from Seattle to Tacoma. Where do you start? "
         "What if the move is from Seattle to Portland, Oregon?”",
         "Washington UTC for the first example. Federal FMCSA for the second. "
         "Point to the numbers without dialing. Ask about the whole shipment if the route is unclear."),
        ("Ask people to show you",
         "“Point to what you paid and where to check the company. What would you ask for in writing?”",
         "Uncover the answer. Repeat a confusing step. Accept silence. Share the blank sheet. Leave completed papers with their owners."),
    ),
    "call": "Practice the call without dialing",
    "ask": "“I found your office number in the public listing. Which crew did you send? Who should I pay?”",
    "choose": "Take the office role. Choose one reply. Ask what is still uncertain.",
    "calls": (
        ("No answer",
         "“I still don’t know who sent this crew. I’ll try the office again using the number I found myself.”"),
        ("“We didn’t send anyone.”",
         "“I’ll step away if it’s safe and keep the messages. I can ask the agency for help.” Avoid a confrontation."),
        ("“That’s our crew. We can’t confirm a different person should be paid.”",
         "“I’ll ask the office to confirm the payee, extra work and new total in writing.” "
         "Confirming the crew leaves the payment question open."),
    ),
    "extra": "Two more minutes? Change one detail",
    "setup": "Optional. Use the same fictional Seattle to Tacoma move. Read one question at a time. "
             "Never look up a real company or dial during the exercise.",
    "changes": (
        ("Same name, different phone",
         "“The company packs, loads and drives its truck. Its ad and the state listing show the same "
         "name and permit. The ad’s phone ends in 24. The listing’s ends in 42. Which would you use?”",
         "Look up the company independently. Use the full number in the official listing, ending in 42. "
         "Compare the physical address too. Ask the office to confirm the crew and payment instructions. "
         "A mismatch can have several explanations. If the listing has no phone, ask UTC for help."),
        ("Who rented the truck?",
         "“This time I rent the truck and drive it. I hire people just to pack and load. "
         "Does the same Washington mover permit check apply?”",
         "Washington makes exceptions for a truck the customer owns or rents and for packing and loading "
         "without transport. Ask who provides the truck and who carries the goods. Ask UTC if unsure. "
         "A rental logo alone cannot answer those questions."),
    ),
    "private": "If someone needs help now",
    "care": "Stop the exercise. Offer a private conversation through the host. Let the person decide "
            "whether to call. Never take their records, say what they owe, promise a result or suggest a confrontation. "
            "For immediate danger, get to safety and contact emergency services.",
    "routes": "Official routes",
    "types": ("Entire move within Washington", "Move across state lines"),
    "using": ("Check the permit or ask for help", "Report an interstate moving complaint"),
    "sources": ("Washington moving guides in five languages", "FMCSA checklist in Spanish",
                "Federal complaint contact", "How to check company identity",
                "Washington household mover ads", "Exceptions to the Washington permit rule",
                "Search for an interstate mover"),
    "access": "The state guide is available in English, Spanish, Russian, Traditional Chinese and Vietnamese. "
              "Open these links with a connection. Check that each route still works before the session.",
    "phone_check": "Older Spanish handouts can show a different phone number. Compare both copies with UTC’s "
                   "Before Hiring a Mover page. If they disagree, pause and check with UTC before sharing.",
    "language": "Practice asking for help in Spanish without calling. Say “Spanish interpreter, please.” "
                "The resident can ask for another language instead.",
    "review": "Before sharing",
    "check": "Have a local reader review the Spanish and a service provider check the referrals. Ask what word "
             "to change. Keep only the step to explain again. Do not collect names, case notes, recordings or photos.",
    "date": "Independent practice material. Draft for review · 30 December 2026",
}

ES = {
    "tag": "GUÍA PARA FACILITAR   /   12 MINUTOS",
    "prompt": "Lee en voz alta", "response": "Qué escuchar",
    "prep": "Borrador para revisión · Seattle y el condado de King",
    "intro": "Ofrece a cada persona una hoja con letra estándar o grande. Puedes leer las dos voces del diálogo. "
             "En la versión con letra grande, dale la vuelta a la hoja después del paso 1. "
             "Cubre la respuesta hasta el último minuto. Si hay interpretación, reserva más tiempo. "
             "No llames a las agencias durante el ejercicio.",
    "short": "¿Solo tienes un minuto?",
    "quick": "Pregunta cuál es la cantidad ya pagada, dónde buscar el teléfono por cuenta propia "
             "y qué pedir por escrito. Lean en grupo la respuesta de la persona que se muda.",
    "steps": (
        ("Dales la opción de participar",
         "“Llega otro equipo de mudanza. Practiquemos qué decir. Pueden escuchar, participar o pasar. "
         "Vamos a usar un ejemplo inventado. No compartan datos personales. Quédense con su hoja”.",
         "No hace falta registrarse, usar un teléfono, instalar una aplicación ni contar experiencias personales."),
        ("Distingue las tres cantidades",
         "“" + " ".join(sheet.ES["lines"]) + " ¿Qué cantidad va en cada espacio?”",
         "El presupuesto es de $800. Ya se pagaron $100. Piden $240 más. No hay un nuevo total confirmado."),
        ("Confirma quién llegó",
         "“Un mensaje dice que la empresa autorizó al nuevo equipo y da un número de teléfono. "
         "¿Dónde más se puede buscar el número?”",
         "Busca la empresa en un registro oficial. Llama al número que encuentres por tu cuenta. "
         "Confirma quién organizó la mudanza, quién llevará las cosas, qué equipo enviaron y a quién se le paga. "
         "Un permiso por sí solo no confirma la identidad de quien llama."),
        ("Lean el diálogo por turnos",
         "Equipo — “Nos mandó la oficina. Son $240 más. Págale ahora a otra persona. Te mando su número por mensaje”.",
         "Persona que se muda — “Denme el cambio por escrito, por favor. ¿Qué trabajo cambió, cuánto cuesta "
         "y cuál es el nuevo total? Voy a confirmarlo con la empresa. Buscaré el teléfono por mi cuenta”."),
        ("Guarda los comprobantes",
         "“El camión ya está cargado. ¿Qué conservarían? ¿Qué harían si sintieran peligro?”",
         "La seguridad es lo primero. Evita enfrentamientos. Guarda el presupuesto, los acuerdos, el inventario, "
         "los comprobantes de pago y los mensajes. Toma notas solo si es seguro. Nunca firmes un formulario en blanco."),
        ("Elige la agencia",
         "“Todo el trayecto de Seattle a Tacoma se hace dentro de Washington. ¿A qué agencia acudirían? "
         "¿Y si la mudanza es de Seattle a Portland, Oregón?”",
         "En el primer caso, la UTC de Washington. En el segundo, la agencia federal FMCSA. "
         "Señala los teléfonos sin llamar. Si hay dudas, pregunta por todo el recorrido del envío."),
        ("Repasen los pasos",
         "“Señalen cuánto pagaron y dónde buscarían la empresa. ¿Qué pedirían por escrito?”",
         "Muestra la respuesta. Repite lo que no quedó claro. Nadie tiene que responder. Ofrece una hoja en blanco. Cada persona se lleva su hoja."),
    ),
    "call": "Ensayen la llamada sin marcar",
    "ask": "“Encontré el teléfono de su oficina en el registro público. ¿Qué equipo mandaron? ¿A quién le pago?”",
    "choose": "Haz el papel de la oficina. Elige una respuesta y pregunta qué falta por confirmar.",
    "calls": (
        ("Nadie contesta",
         "“Aún no sé quién mandó al equipo. Voy a volver a llamar a la oficina al número que encontré por mi cuenta”."),
        ("“No mandamos a nadie”.",
         "“Si puedo hacerlo sin riesgo, me pondré a salvo y guardaré los mensajes. "
         "Puedo pedir ayuda a la agencia”. Eviten enfrentamientos."),
        ("“Sí, es nuestro equipo, pero no podemos confirmar que haya que pagarle a otra persona”.",
         "“Voy a pedir que la oficina confirme por escrito a quién pagar, el trabajo extra y el nuevo total”. "
         "Aunque sepamos quién mandó al equipo, sigue pendiente la pregunta sobre el pago."),
    ),
    "extra": "¿Quedan dos minutos? Cambia un detalle",
    "setup": "Opcional. Usen la misma mudanza ficticia de Seattle a Tacoma. Lee una pregunta a la vez. "
             "Durante el ejercicio, no busquen empresas reales ni hagan llamadas.",
    "changes": (
        ("Mismo nombre, distinto teléfono",
         "“La empresa empaca, carga y conduce su camión. El nombre y el permiso coinciden en el anuncio "
         "y en el registro estatal. El teléfono del anuncio termina en 24. El del registro termina en 42. "
         "¿Cuál usarían?”",
         "Busquen la empresa por su cuenta. Usen el número completo del registro oficial, que termina en 42. "
         "Comparen también la dirección física. Pidan a la oficina que confirme qué equipo mandó y cómo pagar. "
         "Puede haber varias explicaciones. Si falta el teléfono en el registro, pidan ayuda a la UTC."),
        ("¿Quién alquiló el camión?",
         "“Esta vez yo alquilo y conduzco el camión. Contrato a unas personas solo para empacar y cargar. "
         "¿Se aplica el mismo requisito de permiso de Washington?”",
         "Washington hace excepciones cuando el camión es del cliente o el cliente lo alquila, y cuando "
         "la empresa solo empaca y carga sin transportar las cosas. Pregunten quién pone el camión y quién "
         "transporta las cosas. Si tienen dudas, consulten a la UTC. El logotipo de alquiler por sí solo "
         "no aclara esas preguntas."),
    ),
    "private": "Si alguien necesita ayuda ahora",
    "care": "Detén la actividad. Ofrece a la persona hablar en privado con la organización. Deja que decida "
            "si quiere llamar. No recojas documentos, no digas cuánto debe, no prometas resultados ni sugieras "
            "un enfrentamiento. Si hay peligro inmediato, ponte a salvo y llama a los servicios de emergencia.",
    "routes": "Fuentes oficiales",
    "types": ("Mudanza totalmente dentro de Washington", "Mudanza de un estado a otro"),
    "using": ("Verificar el permiso o pedir ayuda", "Presentar una queja sobre una mudanza entre estados"),
    "sources": ("Guías de mudanza de Washington en cinco idiomas", "Lista de la FMCSA en español",
                "Contacto federal para quejas", "Cómo comprobar la identidad de la empresa",
                "Anuncios de empresas de mudanza en Washington (en inglés)",
                "Excepciones al requisito de permiso de Washington (en inglés)",
                "Buscar una empresa de mudanzas entre estados (en inglés)"),
    "access": "La guía estatal está en inglés, español, ruso, chino tradicional y vietnamita. "
              "Los enlaces requieren internet. Antes de la sesión, comprueba que los datos sigan vigentes.",
    "phone_check": "Algunas guías anteriores en español tienen otro número de teléfono. Compara ambas hojas con "
                   "la página Before Hiring a Mover de la UTC. Si los números no coinciden, consulta a la UTC "
                   "antes de repartirlas.",
    "language": "Para practicar sin llamar, di “Spanish interpreter, please” (necesito un intérprete de español, "
                "por favor). También puedes pedir otro idioma.",
    "review": "Antes de compartir",
    "check": "Pide a una persona de la comunidad que revise el español y a un proveedor de servicios que "
             "confirme a dónde acudir. Pregunta qué palabra se podría cambiar. Anota solo el paso que haya que repetir. "
             "No recopiles nombres, detalles de casos, grabaciones ni fotos.",
    "date": "Ejercicio independiente. Borrador para revisión · 30 de diciembre de 2026",
}

GUIDES = ((EN, sheet.EN), (ES, sheet.ES))
RESOURCES = (WA_LANGUAGES, FM_ES, COMPLAINT, CALL, WA_AD, WA_SCOPE, FM_FIND)


def pairs(left, right):
    # The Mac's Markdown interpreter may predate zip(strict=True). It
    # re-creates these same files when checking the private review ZIP.
    if len(left) != len(right):
        raise ValueError("A practice step or agency link is missing.")
    return zip(left, right)


def sequence(g):
    return [(t, *row) for t, row in pairs(TIMES, g["steps"])]


def routes(g):
    for i, agency in enumerate(("Washington UTC", "FMCSA")):
        host, number = sheet.CONTACTS[i]
        yield g["types"][i], agency, g["using"][i], number, "https://" + host


def plain(g, handout):
    sections = [g["tag"], handout["title"], g["prep"], "", g["intro"], "", g["short"], g["quick"]]
    for time, title, say, reply in sequence(g):
        sections += ["", time + " min   " + title, g["prompt"], say, g["response"], reply]
        if time == "3–5":
            sections += ["", g["call"], g["ask"], g["choose"]]
            for office, response in g["calls"]:
                sections += ["", office, response]
    sections += ["", g["extra"], g["setup"]]
    for title, say, reply in g["changes"]:
        sections += ["", title, g["prompt"], say, g["response"], reply]
    sections += ["", g["private"], g["care"], "", g["routes"]]
    for title, agency, use, number, page in routes(g):
        sections += ["", title, agency + "   /   " + use, number, page]
    sections += ["", g["phone_check"], "", g["language"], "", g["access"]]
    for title, url in pairs(g["sources"], RESOURCES):
        sections += ["", title, url]
    return "\n".join(sections + ["", g["review"], g["check"], "", g["date"], ""])


def callback(g):
    rows = "".join(f"<dt>{escape(office)}</dt><dd>{escape(response)}</dd>" for office, response in g["calls"])
    return f"""<section class="callback"><h3>{escape(g["call"])}</h3>
<p>{escape(g["ask"])}</p><p>{escape(g["choose"])}</p>
<dl>{rows}</dl></section>"""


def contact_note(text, lang):
    # Mark the two English phrases for a reader speaking Spanish. Keep the
    # same words in plain text when a host has no HTML reader.
    safe = escape(text)
    if lang == "es":
        for words in ("Before Hiring a Mover", "Spanish interpreter, please"):
            safe = safe.replace(words, f'<span lang="en">{words}</span>')
    return safe


def web_part(g, d):
    target = sheet.ES if d["lang"] == "en" else sheet.EN
    rows = "".join(f"""
<section class="scene">
<div class="time">{time} min</div>
<div><h2>{escape(title)}</h2>
<h3>{escape(g['prompt'])}</h3><p>{escape(say)}</p>
<h3>{escape(g['response'])}</h3><p>{escape(reply)}</p>
{callback(g) if time == "3–5" else ""}</div>
</section>""" for time, title, say, reply in sequence(g))
    variations = "".join(f"""
<section><h3>{escape(title)}</h3>
<p><strong>{escape(g['prompt'])}</strong> {escape(say)}</p>
<p><strong>{escape(g['response'])}</strong> {escape(reply)}</p></section>"""
                         for title, say, reply in g["changes"])
    cards = "".join(f"""
<section><h3>{escape(title)}</h3>
<p>{agency} · {escape(use)}</p>
<strong class="tel">{number}</strong>
<a class="web" href="{url}">{url.removeprefix('https://')}</a></section>"""
                    for title, agency, use, number, url in routes(g))
    links = "".join(f'<li><a href="{url}">{escape(label)}</a></li>'
                    for label, url in pairs(g["sources"], RESOURCES))
    return f"""
<article id="{d['lang']}" lang="{d['lang']}" tabindex="-1">
<header><div><span>{g['tag']}</span>
<a class="lang" href="#{target['lang']}" lang="{target['lang']}" hreflang="{target['lang']}">{target['language']}</a></div>
<h1>{d['title']}</h1><p><strong>{g['prep']}</strong></p>
<p class="lead">{g['intro']}</p></header>
<section class="quiz"><h2>{g['short']}</h2><p>{g['quick']}</p></section>
{rows}
<section class="extra"><h2>{escape(g['extra'])}</h2><p>{escape(g["setup"])}</p>{variations}</section>
<section class="quiz"><h2>{g['private']}</h2><p>{g['care']}</p></section>
<section class="route"><h2>{g['routes']}</h2><div class="cards">{cards}</div>
<p>{contact_note(g["phone_check"], d["lang"])}</p>
<p>{contact_note(g["language"], d["lang"])}</p><p>{g['access']}</p><ul>{links}</ul></section>
<section><h2>{g['review']}</h2><p>{g['check']}</p></section>
<footer>{g['date']}</footer></article>"""


CSS = """
.scene{display:grid;grid-template-columns:7.5rem minmax(0,1fr);gap:1rem;border-top:1px solid var(--line);padding:1.45rem 0}
.scene h3,.time{font:bold 1rem/1.5 system-ui,sans-serif;color:var(--green)}
.time{color:var(--rust);font-variant-numeric:tabular-nums}
.scene h3{margin-top:.9rem}.scene p{margin:.2rem 0}
.callback{margin-top:1.15rem;padding:.2rem 1rem .9rem;border-inline-start:.22rem solid var(--green);background:var(--tint)}
.callback dl{margin:1rem 0 0}.callback dt{font-weight:650;margin-top:.8rem;break-after:avoid}
.callback dd{margin:.15rem 0 0;break-inside:avoid}
.extra{border-top:1px solid var(--line);padding-top:1.5rem}
.extra section{padding-inline-start:1rem;border-inline-start:.22rem solid var(--rust);margin:1.5rem 0}
.extra strong{display:block;color:var(--green)}
.route{margin-bottom:2rem}.route ul{padding-left:1.45rem}
.lead{margin-top:1rem}
@media(max-width:38rem){.scene{display:block}.time{margin-bottom:.45rem}}
@media print{
body{font-size:10.5pt;line-height:1.25}
.scene{grid-template-columns:58pt minmax(0,1fr);gap:8pt;padding:7pt 0}
.scene h3,.time{font-size:9pt}.scene h3{margin-top:4pt;line-height:1.2}
.scene p{margin:2pt 0}.scene,.quiz,.cards,li{break-inside:avoid}
h1,h2,h3,.time{break-after:avoid}a{min-height:0;padding:0}li{margin-bottom:5pt}
.callback{background:none;padding:.1rem .7rem;margin-top:.5rem}
.callback dl,.callback dt{margin-top:.45rem}
.extra{padding-top:7pt}.extra section{break-inside:avoid;margin:6pt 0}.extra p{margin:4pt 0}
.route{margin-bottom:9pt}.route ul{margin:6pt 0}
}
"""


def html():
    return f"""<!doctype html>
<html lang="en"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="referrer" content="no-referrer">
<meta name="format-detection" content="telephone=no">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
<title>Before loading · Facilitator guide / Guía para facilitar</title>
<style>{sheet.CSS + CSS}</style></head>
<body><main>{''.join(web_part(g, d) for g, d in GUIDES)}</main></body></html>
"""


def pack(folder):
    files = {WEB: html(), **{"Host-" + d["lang"] + ".txt": plain(g, d) for g, d in GUIDES}}
    folder.mkdir(parents=True, exist_ok=False)
    for name, text in files.items():
        with (folder / name).open("x", encoding="utf-8") as out:
            out.write(text)


COVER = """BEFORE LOADING  /  ANTES DE CARGAR
Seattle and King County   ·   30 December 2026
Review copy   /   Borrador para revisión

ENGLISH

Open a copy of the ZIP and extract the files first. Keep this set for
review. No event is scheduled. No sign-up or app is needed.

Participant
  Open the HTML page offline or use the plain text. For paper, print
  on both sides, actual size, flipping on the long edge.

  Standard PDF · English on page 1 and Spanish on page 2. Cover the
  last line to try the exercise.
  Large print PDF · 18 points or larger. Use pages 1–2 for English or
  3–4 for Spanish. Try the front first. The answer is on the back.

Host
  Start with Host-en.txt or the bilingual HTML page. Allow 12 minutes
  plus interpretation. Practice with invented information only. Never
  call a helpline for the exercise. Leave personal matters out of the group.

For the reviewer
  Try the task before looking at the last line. Can you tell what
  happened to the $100 and the $240? Try one reply in minutes 3–5.
  Which word would you change? No personal stories or forms needed.

Before sharing, have a local reader check both Spanish copies. Have a
service provider check the referral routes. Check every phone number
and web page. Calling and visiting a website are separate choices.

ESPAÑOL

Primero extrae los archivos del ZIP. Este material es para revisión.
No hay ningún evento programado. No hace falta inscribirse ni usar una
aplicación.

Participant  /  Para participar
  Abre la página HTML sin conexión o lee el archivo de texto. Para
  imprimir por ambas caras, elige el tamaño real y la opción de voltear
  por el borde largo.

  PDF estándar · Página 1 en inglés y página 2 en español. Cubre la
  última línea para hacer el ejercicio.
  PDF con letra grande · 18 puntos como mínimo. Usa las páginas 3–4 en
  español o las páginas 1–2 en inglés. Empieza por el frente de la hoja.
  La respuesta está al dorso.

Host  /  Para facilitar
  Empieza con Host-es.txt o la página bilingüe. Reserva 12 minutos y
  añade tiempo para la interpretación. Usa solo datos inventados.
  No llames a las líneas de ayuda durante la práctica. Evita hablar
  de casos personales en el grupo.

Para quien hace la revisión
  Haz el ejercicio sin leer la última línea. ¿Se entiende qué pasó
  con los $100 y los $240? Prueba una respuesta de los minutos 3–5.
  ¿Qué palabra cambiarías? Sin historias personales ni formularios.

Antes de compartir, pide a alguien de la comunidad que revise los dos
textos en español y a un proveedor de servicios que confirme a dónde
acudir. Comprueba cada teléfono y cada enlace. Puedes elegir si quieres
llamar o abrir un sitio web.
"""


def review_parts(pdf, large):
    """Use a fixed set of generated content. Do not walk any user folders."""
    parts = {
        "Start here - Inicio.txt": COVER.encode(),
        "Participant/" + sheet.PDF_NAME: pdf,
        "Participant/" + sheet.LARGE_NAME: large,
        "Participant/" + sheet.WEB_NAME: sheet.web().encode(),
        "Host/" + WEB: html().encode(),
    }
    for g, d in GUIDES:
        lang = d["lang"]
        parts[f"Participant/Practice-{lang}.txt"] = sheet.text_sheet(d).encode()
        parts[f"Host/Host-{lang}.txt"] = plain(g, d).encode()
    return parts


def review_file(pdf, large):
    parts = review_parts(pdf, large)
    result = BytesIO()
    with ZipFile(result, "w") as archive:
        for name, content in parts.items():
            entry = ZipInfo(name, date_time=(2026, 12, 30, 0, 0, 0))
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, content, compress_type=ZIP_DEFLATED)
    return result.getvalue()


def review_zip(path):
    with TemporaryDirectory() as work:
        sheet.print_workshop(Path(work))
        payload = review_file((Path(work) / sheet.PDF_NAME).read_bytes(), (Path(work) / sheet.LARGE_NAME).read_bytes())
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("xb") as out:
        out.write(payload)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--zip", action="store_true", help="Build only a new workshop review ZIP. Needs ReportLab.")
    args = parser.parse_args()
    if args.zip:
        review_zip(args.output)
    else:
        pack(args.output)
