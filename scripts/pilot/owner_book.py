"""Make a static, private reading copy for the Seattle project owner. No network or publishing."""
from __future__ import annotations

import argparse
from collections import Counter
from html import escape
from pathlib import Path
import unicodedata
from urllib.parse import quote, unquote, urlsplit

if __package__:
    from . import check_release as gate
    from . import first_use, pages
else:
    import check_release as gate
    import first_use, pages

ROOT = pages.ROOT
GUIDES = {
    first_use.SOURCE: ("FirstUse.html", "First attempt without hints"),
    "docs/testing/pilot-results.md": ("Results.html", "Verification record"),
    "docs/release/README.md": ("Release.html", "Release checklist"),
    "docs/release/submission.md": ("Submission.html", "Screenshots and beta"),
    "docs/release/data-review.md": ("Privacy.html", "Data review"),
    "docs/community/outreach.md": ("Outreach.html", "Outreach drafts"),
    "docs/community/facilitator.md": ("Workshop.html", "Workshop briefing"),
    "docs/testing/room-scan.md": ("Hardware.html", "Device protocol"),
    "docs/testing/camera-check.md": ("Device.html", "Camera Check project"),
    "docs/testing/ios-rehearsal.md": ("Rehearsal.html", "iOS rehearsal"),
    "docs/architecture/decisions/0020-room-scan.md": ("RoomPlan.html", "RoomPlan choices"),
    "docs/architecture/decisions/0021-printed-inventory.md": ("Reading.html", "Paper lists"),
    "docs/architecture/decisions/0025-document-camera.md": ("Documents.html", "Document camera"),
    "docs/architecture/decisions/0026-camera-foreground.md": ("Preview.html", "Live camera checks"),
    "docs/architecture/compare-inventory.md": ("Comparison.html", "Comparing inventory"),
    "docs/architecture/scan-weight.md": ("Estimates.html", "Scan estimates"),
}
COPY = {
    "name": "App name",
    "subtitle": "Subtitle",
    "promotionalText": "Promotional text",
    "keywords": "Keywords",
    "description": "Description",
    "betaDescription": "TestFlight description",
    "whatToTest": "What to test",
}
HOME = "Homer pilot.html"
BOOK = "pilot/Owner/Read/"
DATE = "30 December 2026"

# Only the paths below and sources in GUIDES are read from the checkout.
# Local links never cause a fetch, a directory traversal or a file copy.
TARGETS = {
    "docs/release/store-en-US.json": "Listing.html",
    "docs/release/app-review-en-US.txt": "Listing.html#review",
    "docs/release/publisher.example.json": "publisher.example.json",
    "docs/community/README.md": "../../../Homer%20pilot.html#workshop",
}
EXTRAS = {
    "Device.html": [("../Camera%20Check%20trials.html", "Local trial log"), ("Hardware.html", "Repeat in Homer"), ("../../../pdf/Homer%20-%20practice%20scans.pdf", "Practice pages")],
    "Hardware.html": [("Device.html", "Independent camera check"), ("../Scanner%20trials.html", "Record a trial"), ("../../../pdf/Homer%20-%20practice%20scans.pdf", "Print the seven pages")],
    "Release.html": [("Listing.html", "Listing and review notes"), ("../Pages/policy.html", "Policy draft"), ("../Pages/support.html", "Support draft")],
    "Outreach.html": [("../../Workshop/Before%20loading%20-%20Antes%20de%20cargar.html", "Participant preview"), ("../../Host/Host%20-%20Para%20facilitar.html", "Host preview")],
    "Submission.html": [("Listing.html", "See the draft copy"), ("Listing.html#review", "App Review notes")],
    "FirstUse.html": [("../../Seattle%20-%20offers/Homer%20Seattle.zip", "Blank guide and worksheets"),
                      ("../../Seattle%20-%20offers/Homer%20Seattle.html", "Open the offline guide")],
    "Results.html": [("Hardware.html", "Check on devices"), ("Release.html", "Review the release")],
    "Workshop.html": [("../../Host/Host%20-%20Para%20facilitar.html", "Bilingual timing guide")],
}


def slug(title):
    return "".join(c for c in title.lower()
                   if c in "-_ " or unicodedata.category(c)[0] in "LMN").replace(" ", "-")


def resolve_link(source, href):
    url = urlsplit(href)
    if url.scheme:
        if url.scheme != "https" or not url.hostname or url.username or url.password:
            return None
        return href
    if url.netloc or url.query or url.path.startswith("/"):
        return None
    key = source
    if url.path:
        try:
            key = (ROOT / source).parent.joinpath(unquote(url.path)).resolve().relative_to(ROOT).as_posix()
        except ValueError:
            return None
    if key in GUIDES:
        return GUIDES[key][0] + (f"#{url.fragment}" if url.fragment else "")
    return TARGETS.get(key)


def convert(source, engine):
    """Render the fixed release guides only. Keep absent source references as plain text."""
    raw = (ROOT / source).read_text(encoding="utf-8")
    tokens = engine.parse(raw)
    seen, chapters = Counter(), []
    for index, node in enumerate(tokens):
        if node.type == "heading_open":
            title = tokens[index + 1].content
            key = slug(title)
            suffix = str(seen[key])
            seen[key] += 1
            ident = key if suffix == "0" else f"{key}-{suffix}"
            node.attrSet("id", ident)
            if node.tag == "h2":
                chapters.append((f"#{ident}", title))
        if node.type == "table_open":
            node.attrSet("class", "readable")
        if node.type != "inline":
            continue
        active = True
        for part in node.children or []:
            if part.type == "image":
                raise ValueError(f"Unexpected image in {source}")
            if part.type == "link_open":
                new = resolve_link(source, part.attrGet("href"))
                active = new is not None
                if active:
                    part.attrSet("href", new)
                    if new.startswith("https://"):
                        part.attrSet("rel", "noreferrer noopener")
                else:
                    part.tag = "span"
                    part.attrs = {"class": "reference"}
            elif part.type == "link_close" and not active:
                part.tag = "span"
                active = True
    rendered = engine.renderer.render(tokens, engine.options, {})
    rendered = rendered.replace('<table class="readable">',
        '<div class="wide" tabindex="0" role="region" aria-label="Table. Scroll if needed."><table>')
    rendered = rendered.replace("</table>", "</table></div>")
    if source == first_use.SOURCE:
        rendered = first_use.launcher(rendered)
    return language_changes(source, rendered), chapters


def language_changes(source, rendered):
    """Isolate full Spanish passages for speech. Stop if an editorial landmark changed."""
    boundaries = {
        first_use.SOURCE: (
            ('<p>“Usa solo los datos del ejemplo.', '<p>Do not name a control'),
        ),
        "docs/community/outreach.md": (
            ('<p><strong>Asunto</strong>  Consulta', '<h3 id="one-follow-up-if-appropriate"'),
            ('<p><strong>Asunto</strong>  Vista previa', '<h2 id="check-the-paper-before-sharing"'),
            ('<p><strong>Antes de cargar el camión', '<h2 id="boundaries-and-next-decision"'),
        ),
        "docs/community/facilitator.md": (
            ('<p><strong>Equipo</strong>', '<h2 id="if-a-participant-needs-real-help"'),
        ),
    }
    pos = 0
    for start, end in boundaries.get(source, ()):
        if rendered.count(start) != 1 or rendered.count(end) != 1:
            raise ValueError(f"Review Spanish passage markers in {source}")
        first = rendered.index(start, pos)
        last = rendered.index(end, first)
        rendered = rendered[:first] + '<div lang="es">' + rendered[first:last] + "</div>" + rendered[last:]
        pos = rendered.index(end, first)
    return rendered


def link(href, label):
    return f'<a href="{escape(href, quote=True)}">{escape(label)}</a>'


def links(items, title):
    if not items:
        return ""
    return f'<nav aria-label="{escape(title)}" class="links">' + "".join(link(url, label) for url, label in items) + "</nav>"


def listing():
    data = pages.review_json(gate.STORE.read_text(encoding="utf-8"))
    notes = gate.NOTES.read_text(encoding="utf-8")
    gate.metadata(data)
    gate.reviewer_notes(notes)
    parts = ["<h1>Listing and beta copy</h1>",
             "<p>US English draft. Confirm the name, audience, pricing and actual build first. "
             "Keep the reviewer contact private. The owner still needs to supply the public support and privacy addresses.</p>"]
    for key, label in list(COPY.items()) + [("review", "App Review notes")]:
        text = notes if key == "review" else data[key]
        is_bytes = key in ("review", "keywords")
        amount = len(text.encode("utf-8")) if is_bytes else len(text)
        limit = 4000 if key == "review" else gate.LIMITS[key][1]
        parts.append(f'<section><h2 id="{key}">{label}</h2>'
                     f'<p class="meta">{amount:,} of {limit:,} {"bytes" if is_bytes else "characters"}</p>'
                     f'<div class="copy">{escape(text)}</div></section>')
    return "".join(parts)

STYLE = """
:root{color-scheme:light dark;--ink:#142f2a;--quiet:#465c55;--accent:#065847;--paper:#faf8f1;--wash:#e3efe6;--rule:#acbbb2;--field:#fffefa;--alert:#983a12;--focus:#865600}
*{box-sizing:border-box}
body{margin:0;background:var(--paper);color:var(--ink);font:1.06rem/1.6 -apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;overflow-wrap:anywhere}
header,main,footer{width:min(92%,61rem);margin-inline:auto}
header,footer,.links,.pair{display:flex;align-items:center;flex-wrap:wrap;gap:.25rem 1.35rem}
header,footer{justify-content:space-between;padding:1.25rem 0}
header{border-bottom:2px solid var(--accent)}
.brand{font:bold 1.75rem/1.2 Georgia,serif;display:inline-flex;gap:.75rem;align-items:center;text-decoration:none;min-height:46px;color:var(--accent)}
picture,img{display:block}img{border-radius:22%}
.meta,.number,footer,.eyebrow{font-size:.93rem;font-weight:500;line-height:1.45;color:var(--quiet)}
.eyebrow,.number{font-weight:650;letter-spacing:.075em;font-size:.82rem;color:var(--accent);text-transform:uppercase}
.eyebrow{margin:2.2rem 0 .25rem}
h1,h2,h3,h4{font-family:Georgia,serif;font-weight:400;line-height:1.16;letter-spacing:-.016em;margin:1.3em 0 .45em;text-wrap:balance;scroll-margin-top:1.25rem}
h1{font-size:clamp(2.35rem,6vw,3.8rem);line-height:1.06;margin:.42em 0 .35em;max-width:24ch}
h2{font-size:clamp(1.85rem,4vw,2.4rem);margin-top:1.75em}
h3{font-size:1.52rem}h4{font-size:1.3rem}
p,ol,ul,blockquote{max-width:69ch;margin:0 0 1em}
p.lead{font-size:clamp(1.12rem,2.2vw,1.32rem);line-height:1.5;max-width:58ch}
ol,ul{padding-left:1.35em}li+li{margin-top:.54rem}
a{color:var(--accent);text-decoration-thickness:.08em;text-underline-offset:.19em}a:hover{text-decoration-thickness:.15em}
:focus-visible{outline:3px solid var(--focus);outline-offset:4px}
.prompt-list{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,18rem),1fr));column-gap:1.6rem;margin-block:1.7rem 3rem}
.prompt-list a{display:flex;align-items:center;min-height:48px;border-bottom:1px solid var(--rule);padding:.7rem 0;font-weight:600}
.links a,summary,.action{display:inline-flex;align-items:center;min-height:46px;padding:.54em 0;font-weight:600}
summary{cursor:pointer;display:list-item;padding:.9em 0;text-decoration:underline;text-underline-offset:.21em;color:var(--accent)}
details{margin:1.35rem 0;border-block:1px solid var(--rule)}
details .links{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,17rem),1fr));padding:.3em 0 1em;gap:.15rem 1rem}
.action{padding:.75em 1em;color:var(--paper);background:var(--accent);border-radius:.38em;text-decoration:none}
.action:hover{box-shadow:inset 0 0 0 2px var(--ink);text-decoration:underline}
.pair .action+a{display:inline-flex;align-items:center;min-height:46px}
.tip{margin:1.5em 0;padding:1.05em 1.3em;border-left:.3em solid var(--accent);background:var(--wash)}
.tip p{max-width:72ch;margin:.15em 0}
.hold{font-weight:650;color:var(--alert)}
.step{display:grid;grid-template-columns:11rem 1fr;align-items:start;gap:1.5rem;padding:1.65rem 0;border-top:1px solid var(--rule);margin-top:1.9em}
.step h2{margin-top:0;max-width:23ch}
.step .number{padding-top:.63rem}
.step .links{margin-top:.95rem}
.step p:last-child{margin-bottom:0}
.copy{white-space:pre-wrap;max-width:72ch;padding:1.2rem;background:var(--field);border-left:.25rem solid var(--accent);font-variant-numeric:tabular-nums}
.wide{overflow:auto;margin:1.35rem 0 2rem}
table{border-collapse:collapse;min-width:min(46rem,100%);max-width:100%;font-size:.97rem;line-height:1.48;font-variant-numeric:tabular-nums}
td,th{vertical-align:top;border-bottom:1px solid var(--rule);padding:.75em .85em;text-align:left;min-width:9.5rem;overflow-wrap:break-word}
th{background:var(--wash);font-weight:650}td:first-child{font-weight:600}
code{font: .91em/1.5 ui-monospace,SFMono-Regular,monospace;overflow-wrap:anywhere}pre,blockquote{padding:1rem;background:var(--field);border-left:.24em solid var(--rule)}
pre{white-space:pre-wrap;line-height:1.4}
footer{margin-top:3.4em;border-top:1px solid var(--rule)}
.skip{position:absolute;top:-20rem;background:var(--paper);padding:1rem;z-index:2}
.skip:focus{top:.5rem;left:1rem}
@media(max-width:42rem){.step{grid-template-columns:1fr;gap:.55rem;margin-top:1rem;padding:1.2rem 0}.step .number{padding-top:0}.pair{gap:.85rem}header{align-items:start}td,th{padding:.62rem}}
@media(prefers-color-scheme:dark){:root{--ink:#f5f5ea;--quiet:#c8d8d0;--accent:#99e3c8;--paper:#112722;--wash:#193d32;--field:#1b352d;--rule:#60776e;--alert:#ffbc9c;--focus:#ffd376}}
@media print{body{color:#111;background:white;font:10pt/1.43 sans-serif}.links,details,.skip,footer,.pair,img,picture{display:none}header,main{width:100%}h1{font-size:24pt}h2{font-size:17pt}h1,h2,h3{break-after:avoid}tr{break-inside:avoid}table{font-size:8.6pt;width:100%;table-layout:fixed}td,th{min-width:0;overflow-wrap:anywhere;padding:4pt}.wide{overflow:visible}a,.brand,.meta,.number,.eyebrow{color:#111}.step{display:block}.copy,pre,.tip{padding:.4rem;background:white}}
"""


def page(title, content, *, home=False):
    base = BOOK if home else ""
    up = "#main" if home else "../../../" + quote(HOME)
    nav = "" if home else links([(up, "Overview"), ("Results.html", "Test results"),
        ("Release.html", "Release"), ("Hardware.html", "Devices"), ("Outreach.html", "Outreach")], "Review pages")
    return f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src 'self' file:; style-src 'unsafe-inline'; object-src 'none'; form-action 'none'; base-uri 'none'">
<title>{escape(title)} · Homer private review</title><style>{STYLE}</style></head>
<body><a class="skip" href="#main">Skip to main content</a><header>
<a class="brand" href="{up}"><picture><source media="(prefers-color-scheme: dark)" srcset="{base}Homer-Dark.png">
<img src="{base}Homer.png" width="44" height="44" alt=""></picture>Homer</a>
<span class="meta">Private review · {DATE}</span></header>
<main id="main">{nav}{content}</main>
<footer>Internal use · Keep with the project owner<a href="{up}">{"Back to top" if home else "Back to overview"}</a></footer>
</body></html>
"""


def chapter(source, engine):
    filename, title = GUIDES[source]
    body, chapters = convert(source, engine)
    if body.count("<h1 ") != 1:
        raise ValueError(f"Check the title in {source}")
    first, rest = body.split("</h1>", 1)
    toc = '<details><summary>In this guide</summary>' + links(chapters, "Sections") + "</details>"
    extra = links(EXTRAS.get(filename), "Related files")
    note = ""
    if 'class="reference"' in body:
        note = f'<p class="meta">For code references, see {escape(source)} in the separate source archive.</p>'
    return page(title, first + "</h1>" + extra + toc + rest + note)

def home_page():
    config = gate.project()
    version, build = config["version"], config["build"]
    if version != "1.0" or build != "1":
        raise ValueError("Check the pilot status against the actual version and build.")
    pilot = "pilot/"
    guide = pilot + "Seattle%20-%20offers/"
    room = pilot + "Owner/"
    packet = pilot + "Before%20loading%20-%20review%20copies.zip"
    host = pilot + "Host/Host%20-%20Para%20facilitar.html"
    workshop = pilot + "Workshop/Before%20loading%20-%20Antes%20de%20cargar.html"
    scans = "pdf/Homer%20-%20practice%20scans.pdf"
    tester = pilot + "Homer%20-%20test%20move.zip"
    paper = "pdf/Before%20loading%20-%20Seattle%20and%20King%20County.pdf"
    large = "pdf/Before%20loading%20-%20Large%20print%20-%20Letra%20grande.pdf"

    def chapter_links(*filenames):
        labels = {key: label for key, label in GUIDES.values()}
        labels.update({"Listing.html": "Listing and review notes"})
        return [(BOOK + filename + ".html", labels[filename + ".html"]) for filename in filenames]

    content = f"""
<div class="eyebrow">Seattle and King County</div>
<h1>Try a move before moving day</h1>
<p class="lead">Start with six chairs and a plan for 34 boxes. The mover’s estimate lists four chairs and 18 boxes. Find the two differences and prepare a question about the price.</p>
<div class="pair"><a class="action" href="{guide}Homer%20Seattle.html">Open the offline guide</a>
{link(BOOK + 'Results.html', 'See what was tested')}</div>
<div class="tip"><p><span class="hold">Native app on hold · {version} ({build})</span></p>
<p>The iPhone and simulator builds are unsigned. Camera results, signing, cloud recovery and independent reviews are still open. Keep this folder private. No outreach has been sent.</p></div>
<p>{link(room+"Check%20a%20ZIP.html", "Check a ZIP before sharing")} · Match a blank file to a guide reader, workshop reviewer or internal tester on this computer.</p>
{links([("#guide", "Try the guide"), ("#scanner", "Test a device"), ("#workshop", "Plan a workshop"), ("#release", "Prepare a release")], "In this folder")}

<section class="step" id="guide">
<div class="number">01 / On a computer</div><div>
<h2>Check what the estimate includes</h2>
<p>Choose <strong>Try an example → Find gaps in a quote</strong>. Read the Quantity column. Enter <strong>4</strong> chairs and <strong>18</strong> boxes. For the lamp, choose <strong>Ask the mover</strong>. The rug costs extra.</p>
<p>Choose <strong>Compare counts</strong>. The $850 offer has two fewer chairs and 16 fewer boxes than planned. Open <strong>Request corrections</strong>. Read the draft before adding item names. Nothing goes out. Close the draft and choose <strong>Exit example</strong>.</p>
{links([(guide+"Homer%20Seattle.zip","Blank guide and worksheets"), *chapter_links("Comparison","FirstUse")],"Guide materials")}
<p>For a first attempt, keep this overview private. Open one question from <strong>First attempt without hints</strong> on another screen. The reader gets only the prompt. Keep the answers with the host.</p>
<details><summary>Try entering the same estimate by hand</summary>
<p>In a fresh tab, set up a move with invented details. In <strong>Belongings</strong>, record the six chairs and a lamp. Open a fictional $850 offer in <strong>Movers</strong> and choose <strong>Check counts &amp; services</strong>. Enter the planned box total of 34.</p>
<p>Open <strong>Read the mover’s list</strong>. Type <strong>4 × Dining chairs</strong> on one line and <strong>18 × Boxes</strong> on the next. You can keep a JPEG or PNG beside the text with <strong>Use a photo for reference</strong>. Review the matches, apply the counts and save the comparison separately.</p>
<p>Leave the lamp unchecked. Read the draft correction request. The home counts and the $850 price should stay unchanged. Keep a private copy if you need the comparison later.</p>
</details>
<details><summary>Try a copied list without installing the app</summary>
<p>Open the offline guide in a fresh tab for a separate exercise. Choose <strong>Bring in a list</strong>. Type <strong>77 Dining chairs</strong> on one line and <strong>Mirror</strong> on the next.</p>
<p>Open <strong>Copied from a photo?</strong> and choose <strong>Check copied lines</strong> or <strong lang="es">Revisar líneas</strong>. Enter a room. The paper says four chairs on row 77. Type <strong>4</strong> for the chairs and skip the mirror.</p>
<p>Choose <strong>Review list</strong> and look for four loose pieces. Stop before adding anything. You can also try selecting these words in a practice photo with Apple Live Text. Use invented data only. Copying can share text with other devices. A typed example checks the review, leaving recognition untested.</p>
</details>
</div></section>

<section class="step" id="scanner">
<div class="number">02 / On a test device</div><div>
<h2>Try the scanner with known answers</h2>
<p>To try local readers without a move, use the separate private <strong>Camera Check</strong> Xcode project on an authorized test device. Keep those results separate from Homer’s release checks.</p>
<details><summary>Check the project on a Mac</summary>
<p>Use the matching private source checkout and camera ZIP, supplied separately. Put <strong>Homer - camera check.zip</strong> next to the source folder. From inside the source folder run this command.</p>
<pre><code>/usr/bin/python3 -B scripts/pilot/camera_kit.py --unpack "../Homer - camera check.zip"</code></pre>
<p>Look for a new <strong>Homer Camera Check</strong> folder beside the ZIP. Read <strong>Start here.txt</strong> before opening Xcode. The command checks a fresh project. Signing and running it require an authorized device and development team.</p></details>
<p>Use an authorized, signed test build of Homer and a test household. Open <strong>Check scanning on this device</strong> below <strong>Start my move</strong>. Choose <strong>Run sample check</strong> to try generated examples without opening the camera. Real scans need their own trials.</p>
<ol>
<li>Use page 1 to compare the same long table with a tape on a LiDAR iPhone and iPad. Try a phone without LiDAR separately.</li>
<li>Use pages 2–3 for the English and Spanish lists. Try a manual correction even after a successful read.</li>
<li>Use pages 4–5 for the two-page PDF. At pickup the crew asked for $240 extra. It was never paid.</li>
<li>Use page 6 or 7 for a separate $850 offer. Check four chairs and 18 boxes. The numbers 77 and 78 identify rows.</li>
</ol>
<p>Record unsuccessful attempts. Stop for lost data, unintended sharing, an unexpected camera start or a change without approval. Both worksheets keep your notes in the open tab until you choose to save or print. Neither has camera access.</p>
{links([(room+"Scanner%20trials.html","Record a Homer trial"), (room+"Camera%20Check%20trials.html","Record a Camera Check trial"), (scans,"Print seven practice pages"), *chapter_links("Device","Hardware","Preview","Rehearsal")],"Hardware materials")}
<p>For an authorized test session, the small <strong>test move</strong> ZIP has eight tasks, optional hints and practice pages. Choose one task. It contains no app, source, release notes or invitations. Keep it out of the community session.</p>
<p>For a separate check in Homer, save a room measurement with a chair. Reopen <strong>Rooms &amp; inventory → Resume a review</strong> on the same device. Choose the right room and date. Confirm the chair once. Its count should change only after that choice.</p>
<details><summary>Check which pieces can go into a file</summary>
<p>In <strong>Rooms &amp; inventory</strong>, choose <strong>Take a list to a computer</strong>. A new undecided chair counts in your household but stays out of the file. Choose <strong>Review what’s moving</strong>. Check the size and quantity, select the chair and confirm.</p>
<p>Choose <strong>Back to list</strong>. Look for an empty selection with names off. <strong>Select moving lines only</strong> leaves donations out. Check the short labels and preview the file. Stop before saving.</p>
</details>
{links([(tester,"Test move for one tester")],"Test instructions")}
<details><summary>How measurements and documents work</summary>
{links(chapter_links("RoomPlan","Estimates","Reading","Documents"),"Design notes")}</details>
</div></section>

<section class="step" id="workshop">
<div class="number">03 / With a host</div><div>
<h2>Practice a price change at the door</h2>
<p>Allow 12 minutes. The estimate was <strong>$800</strong>. The household paid <strong>$100</strong>. A different crew wants <strong>$240 more</strong>. Practice checking the company independently and asking for the change in writing. This exercise needs no app or account.</p>
<p><span class="hold">For review only.</span> Confirm both agency routes, ask a local speaker to review the Spanish material, and get approval for the sender and the specific message. Never include participant information or beta recruitment.</p>
<p>For an invited review, select only the small workshop ZIP. It includes both print sizes, phone and plain text copies and the host instructions. The outreach drafts stay here.</p>
<p>For large print, print both sides at actual size. Use pages 1–2 for English or 3–4 for Spanish. The answer is on the back.</p>
<p>Have two more minutes? The host guide changes who rented the truck and asks which of two different phone numbers to use. Work with the made-up examples without calling.</p>
{links([(paper,"Two-sided handout"), (large,"Large print"), (workshop,"Phone exercise"), (host,"Host guide"), (packet,"Workshop review ZIP")],"Workshop materials")}
{links(chapter_links("Outreach","Workshop"),"Private partner preparation")}
</div></section>

<section class="step" id="release">
<div class="number">04 / With the publisher</div><div>
<h2>Decide whether to invite a tester</h2>
<p>Begin with hardware and recovery tests on a clean, signed build. Confirm the legal publisher, support coverage, privacy disclosures, real service configuration and review contacts. The public URLs are unset. Inspect the actual screens and complete the independent reviews before distribution.</p>
<p><strong>Check the name first.</strong> A US App Store listing already uses Homer for home inventory and scanning. Resolve the public name before invitations. Ask testers to use only the exact build their host supplies.</p>
<p>The proposed US English listing and App Review instructions are drafts. No TestFlight or App Store submission is included.</p>
{links(chapter_links("Release","Listing","Submission","Privacy"),"Distribution materials")}
{links([(room+"Pages/policy.html","Privacy page draft"),(room+"Pages/support.html","Support page draft"),(BOOK+"publisher.example.json","Blank publisher fields")],"Publisher inputs")}
</div></section>
<p class="meta">This is the private working copy. Extract the entire folder to keep the links working. Offline pages can open public sites if you choose an external link. Code references use the separate source archive.</p>
"""
    return page("Seattle moving pilot", content, home=True)


def documents():
    from markdown_it import MarkdownIt

    gate.source()
    engine = MarkdownIt("commonmark", {"html": False, "linkify": False}).enable("table")
    intro = links([("Submission.html","Submission instructions"),("#betaDescription","TestFlight"),
                   ("#review","App Review notes")], "Listing fields")
    all_pages = {filename: chapter(key, engine) for key, (filename, _) in GUIDES.items()}
    all_pages["Listing.html"] = page("Draft listing", intro + listing())
    if len(all_pages) != len(GUIDES) + 1:
        raise ValueError("The private guide has duplicate names.")
    return all_pages


def write(output):
    drafts = documents()
    start = home_page()
    icons = ROOT / "ios/Homer/Assets.xcassets/AppIcon.appiconset"
    files = {
        HOME: start.encode("utf-8"),
        **first_use.cards(),
        **{BOOK + key: body.encode("utf-8") for key, body in drafts.items()},
        **{BOOK + k: (icons / k).read_bytes() for k in ("Homer.png", "Homer-Dark.png")},
        BOOK + "publisher.example.json": (pages.RELEASE / "publisher.example.json").read_bytes(),
    }
    output.mkdir(parents=True,exist_ok=False)
    for relative, blob in files.items():
        destination = output / relative
        destination.parent.mkdir(exist_ok=True, parents=True)
        with destination.open("xb") as stream:
            stream.write(blob)
    print(f"Prepared {len(drafts)} private guides, {len(first_use.SET)} prompts and an index. Add the matching companion folders before use.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="A new local output folder outside the source tree.")
    args = parser.parse_args()
    try:
        write(args.output)
    except (OSError, ValueError, ImportError) as cause:
        parser.error(str(cause))
