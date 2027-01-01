"""Separate offline prompts for the first attempt. No observer notes travel with a question."""
from __future__ import annotations

from html import escape
from pathlib import Path
import re


ROOT = Path(__file__).resolve().parents[2]
SOURCE = "docs/testing/first-use.md"
DIRECTORY = "pilot/Owner/Prompts/"
SET = (
    ("A", "en", "No computer"),
    ("A", "es", "Sin computadora"),
    ("B", "en", "The cheaper offer"),
    ("C", "en", "The building"),
    ("D", "en", "One more chair"),
    ("E", "en", "The bill"),
    ("F", "en", "Come back tomorrow"),
    ("G", "en", "The code"),
    ("G", "es", "El código"),
    ("H", "en", "A one-page estimate"),
)
TOP = "## Cards for the person trying it"
BOTTOM = "## For the observer only"
INTRO = {
    "en": ("Private practice", "Use just the made-up details here. You can stop at any time.",
           "No calls, payments or messages. Leave websites closed."),
    "es": ("Práctica privada", "Usa solo los datos del ejemplo. Puedes parar cuando quieras.",
           "No hagas llamadas ni pagos. No envíes mensajes ni abras sitios web."),
}
DEMO = "Fictional chair rehearsal only 28"


def filename(letter: str, lang: str) -> str:
    return f"{letter}-{lang}.html"


def expected():
    return {DIRECTORY + filename(letter, lang) for letter, lang, _ in SET}


def questions(raw: str):
    """A stricter format than the surrounding private guide. One plain paragraph per card."""
    if raw.count("\n" + TOP + "\n") != 1 or raw.count("\n" + BOTTOM + "\n") != 1:
        raise ValueError("Check the boundary between first-use questions and the answer key.")
    content = raw.split("\n" + TOP + "\n", 1)[1].split("\n" + BOTTOM + "\n", 1)[0]
    if not content.endswith("\n---\n"):
        raise ValueError("First-use questions must end before the answer key.")
    sections = content[:-5].strip().split("\n\n")
    if len(sections) != 2 * len(SET):
        raise ValueError("Use a single question paragraph for each first-use card.")
    result = {}
    for index, (letter, lang, title) in enumerate(SET):
        heading, text = sections[index*2:index*2+2]
        question = " ".join(text.split())
        literal = f"`{DEMO}`"
        if (heading != f"### {letter} · {title}" or not question
                or literal in question and letter != "F"
                or letter == "F" and question.count(literal) != 1
                or re.search(r"[`#<>\[\]|]|(?:https?:|tel:|mailto:|www\.|@)", question.replace(literal, ""), re.I)):
            raise ValueError(f"Check the approved question format for {letter} in {lang}.")
        result[(letter, lang)] = question
    return result


# These files are for a person to read or print on their own. In particular,
# no common header, navigation, examiner links, saved answers or URL actions.
STYLE = """
:root{color-scheme:light dark;--bg:#f8f6f0;--ink:#172e26;--quiet:#394f45;--accent:#155c40;--rule:#91a098}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--ink);font:1.125rem/1.54 system-ui,sans-serif;overflow-wrap:anywhere}
main{width:min(100%,42rem);margin:0 auto;padding:clamp(1.25rem,5vw,3.4rem)}
header{border-top:3px solid var(--accent);padding-top:.6rem;display:flex;justify-content:space-between;align-items:baseline;gap:.75rem;color:var(--accent);font-weight:650}
.letter{font:600 2rem/1 Georgia,serif}
h1{max-width:20ch;margin:1.2rem 0;font:500 clamp(2.15rem,6vw,3.6rem)/1.08 Georgia,serif;letter-spacing:-.025em;text-wrap:balance}
.boundary{max-width:52ch;color:var(--quiet);font-size:1rem;margin:0 0 1.45rem;padding-bottom:1.25rem;border-bottom:1px solid var(--rule)}
.question{margin:0;font-size:clamp(1.2rem,1.06rem + .55vw,1.45rem);line-height:1.56}
code{font:600 .9em/1.4 ui-monospace,monospace}
@media(prefers-color-scheme:dark){:root{--bg:#13221d;--ink:#fffdf3;--quiet:#d8e6dd;--accent:#9fe0bc;--rule:#70867a}}
@media(forced-colors:active){header,.boundary{border-color:CanvasText}}
@media print{
 @page{size:auto;margin:.75in}
 :root{color-scheme:light;--bg:#fff;--ink:#111;--quiet:#111;--accent:#111;--rule:#555}
 main{padding:0;max-width:none;width:100%}
 header,.boundary,.question{font-size:18pt;line-height:1.36}
 h1{font-size:30pt;margin:14pt 0}
 code{font-size:18pt}
}
"""


def render(letter, lang, title, question):
    category, consent, stop = INTRO[lang]
    prompt = escape(question).replace(f"`{DEMO}`", f"<code>{DEMO}</code>")
    return f"""<!doctype html>
<html lang="{lang}"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="format-detection" content="telephone=no">
<meta name="robots" content="noindex,nofollow"><meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
<title>{category} {letter} · {escape(title)}</title><style>{STYLE}</style></head>
<body><main>
<header><span>{category}</span><span class="letter">{letter}</span></header>
<h1>{escape(title)}</h1>
<p class="boundary">{consent} {stop}</p>
<p class="question">{prompt}</p>
</main></body></html>
"""


def cards():
    prompts = questions((ROOT / SOURCE).read_text(encoding="utf-8"))
    return {
        DIRECTORY + filename(letter, lang): render(letter, lang, title, prompts[letter, lang]).encode()
        for letter, lang, title in SET
    }


def check(blobs):
    for name, data in cards().items():
        if blobs.get(name) != data:
            raise ValueError("Use the original first-use questions without answers or private notes.")


def launcher(html: str):
    """Replace duplicated question text in the owner's copy with individual prompt links."""
    start = '<h3 id="a--no-computer">'
    end = '<h2 id="for-the-observer-only">'
    if html.count(start) != 1 or html.count(end) != 1:
        raise ValueError("Check the first-use heading links.")
    first = html.index(start)
    last = html.index(end, first)
    if html[first:last].count("<h3 ") != len(SET):
        raise ValueError("Check the first-use sections.")
    parts = ['<p>Open one prompt on a separate screen or print that page alone. Keep the answer key below out of sight. '
             'Each prompt opens offline and contains just the task. Start with A or G for a phone, H for a quote.</p>',
             '<nav class="prompt-list" aria-label="First-use prompts">']
    for letter, lang, title in SET:
        parts.append(f'<a href="../Prompts/{filename(letter, lang)}" lang="{lang}">{letter} · {escape(title)}</a>')
    parts.append("</nav>")
    return html[:first] + "".join(parts) + html[last:]
