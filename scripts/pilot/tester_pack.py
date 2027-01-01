"""A private, offline rehearsal for one authorized Homer tester. No arbitrary attachments."""
from __future__ import annotations

import argparse
from html import escape
from io import BytesIO
from pathlib import Path
from tempfile import TemporaryDirectory
from urllib.parse import quote
from zipfile import ZipFile, ZipInfo

NAME = "Homer - test move.zip"
INTRO = "Start here.txt"
PHONE = "Try a test move.html"
PAPER = "Homer - practice scans.pdf"

TITLE = "Try a test move"
LEAD = "Choose one task in the signed Homer test app. You can watch, skip a step or stop at any time."
SETUP = (
    "Start with the host. This folder contains no app or invitation. Use it only on an approved test device "
    "with the build and private feedback route the host supplied. Use the full Homer app for these tasks. "
    "Do not search the store for Homer. If you are unsure which app to use, stop and check with the host.",
    "Use a disposable test household. A signed-in device can sync changes to iCloud. Pausing Homer’s online "
    "tools does not stop household sync. Leave personal devices, personal Apple accounts and real moves alone.",
    "Keep online tools paused. Do not send an analysis request, contact a mover, place a call, share a file or pay. "
    "Ask the host to prepare a separate fictional move for each task that needs one.",
    "Use only the supplied pages or a clear, staged area. Keep people, mail, personal belongings, screen alerts, "
    "real addresses and real codes out of the picture. Declining the camera is fine. Stop moving if you cannot see a clear path.",
)
STOP = ("Stop immediately for a camera that starts unexpectedly or stays on after exit, a private screen left visible "
        "in the app switcher, another household’s data, an unintended transfer or an unexplained change or loss. "
        "Tell the host privately. Do not delete the app or erase the device.")
PAPER_NOTE = ("Use the page numbers below. Print at actual size or open on a second screen. Page 1 is for the host. "
              "Use pages 2 and 3 separately. Pages 4 and 5 go together. Pages 6 and 7 show the same separate offer "
              "in two languages.")
# Keep the goal separate from directions and the answer key. A person can
# try without coaching, ask for a hint, then compare with one clear outcome.
TASKS = (
    ("sample", "Test the readers", "No camera or move",
     "Find out which generated examples this device can read. Keep the camera closed.",
     "Below Start my move, choose Check scanning on this device, then Run sample check. "
     "In a test move, look in Rooms & inventory. Check each result separately.",
     "Look for 2 Chairs, 4 Platos and 3 Lamps. Check the generated QR, JPEG and HEIC results separately. "
     "Keep a failed or unavailable result. A sample cannot establish that a real camera works."),
    ("manual", "Add one chair", "No camera",
     "Make a room called Front room with one chair, no dates and no addresses. Close Homer and find the chair again.",
     "From First step choose Get a quick estimate, then Start my move. Choose Add a room, name it and open "
     "Choose pieces. Set Chair to 1. Choose Review, check the count and use Add to belongings.",
     "In Rooms & inventory find one chair in Front room. Personal information, a camera and an online request should "
     "all be unnecessary to count the chair."),
    ("room", "Measure a room", "Optional LiDAR camera",
     "Try to keep one of two matching chairs. Use a staged table and two chairs only. Check the measurements by hand.",
     "Open the empty origin room. Choose Scan room & add photos, then Scan with RoomPlan and Start room scan. "
     "Choose Finish scan. Inspect Units. Use Clear choices if available, then select one chair. Leave Also save "
     "room measurements off. Choose Check to see what you’ll save. "
     "Use Save measurements. Inspect the count before confirming the chair in review.",
     "The inventory stays empty until you confirm. Reopen to find one chair and no saved layout. "
     "The type rating does not establish fit. Report missed or repeated pieces. If RoomPlan is absent, "
     "record that and try Add one chair separately."),
    ("list", "Correct a printed list", "Page 2 or 3",
     "Start from the English or Spanish practice list. Keep just the first pair of chairs and two lamps. "
     "Try to correct a reading or enter one yourself.",
     "Start with Use my own list. Choose Bring in a list, then Scan a paper list. Scan one page or use the "
     "host’s prepared test picture. Try Read on this device. Record misses first. Rotate a sideways page. "
     "Try Type from this page for manual entry. Check the room, review and save.",
     "Look for four pieces across two lines after reopening. Skip the mirror, the second chair line, the "
     "practice code and the plates. Record any failure before counting a manual correction as a separate result."),
    ("document", "Save a two-page record", "Pages 4 and 5",
     "Keep pickup before delivery. Check the four corners and the smallest line of each page. "
     "Find the amount actually paid and the separate request.",
     "In Movers choose Photograph paperwork. Use Scan document pages or the host’s prepared page pictures. "
     "Choose Review PDF. Correct the order if needed, save and reopen View saved copy.",
     "You should see two complete pages in order. The $240 request is unpaid. The $100 payment stays separate. "
     "No belongings or payments should have appeared because you saved the pages."),
    ("offer", "Check a mover’s quantities", "Page 6 or 7",
     "Use a separate $850 test offer with six chairs and one lamp at home and a plan for 34 boxes. "
     "Compare the offered quantities without changing the household count or price.",
     "In Movers open the test offer. Choose Compare my list to this offer, Read the mover’s list and "
     "Scan the mover’s list. Use Type from this page. Read the quantity column. Check offer quantities, "
     "then Review lines. Check each match, apply to empty fields and save the comparison separately.",
     "Rows 77 and 78 cover 4 chairs and 18 boxes. That leaves a difference of 2 chairs and 16 boxes. "
     "The lamp stays unanswered. Skip the rug. The price stays $850. Never treat a row number as a quantity."),
    ("preview", "Check a chair before copying", "No camera or computer",
     "Start with one undecided chair and one lamp set aside for donation. Confirm that you’re taking just "
     "the chair. Preview a list without household names. Stop before entering a password or saving a file.",
     "In Rooms & inventory choose Take a list to a computer. Choose Review what’s moving. Check the count "
     "and size. Select the chair, choose Confirm, then Back to list. Check the switches. Choose Select moving "
     "lines only, then Review selected lines. Read the preview and close it.",
     "After Back to list nothing is selected and both name switches are off. The preview should have one "
     "piece with a short label. The lamp stays out. Reopen the room and check that the chair is moving "
     "and the lamp is still set aside. No file should have been saved."),
    ("carton", "Check a carton without recording it", "One staged label",
     "Use the host’s empty test carton with no delivery recorded. Put it in a review list once, then "
     "discard the list. First turn on Collect several before saving. Only then use the camera. Never tap a "
     "highlighted code in single mode. That can record a handoff immediately. Never choose Record.",
     "From Truck open Record handoffs by QR or number. Check Delivered and Me. With Collect several before "
     "saving on, choose Start label camera. Show the same test label twice. If you prefer, use Add by printed "
     "number, add that carton to review and choose Done. Choose Review, check the carton and choose Back. "
     "Choose Discard list and confirm. Close the screen and check Truck again.",
     "One carton should appear once. Returning to Truck should show it still waiting for delivery. "
     "If the camera missed the label, keep that result separate from a successful number entry. Stop and "
     "tell the host if the carton was recorded."),
)
CLOSE = (
    "Mark each attempt privately as worked, needed help, failed, unavailable or skipped. Keep the first result "
    "even if a later attempt works. A manual correction is a separate result from recognition.",
    "Read App version, Build and OS version at the bottom of Check scanning on this device or Privacy. "
    "If a number is missing, leave it blank.",
    "If you want to give feedback, use only the private route agreed with your host. Give the task, step, "
    "expected and observed result, device type, OS, app version and build. No names, contact details, IDs, pictures, raw logs, "
    "codes, documents or real examples. Never send a completed sheet.",
    "Close the test screen. Let the host handle the test records. These notes do not approve a release.",
)


def plain():
    lines = [TITLE, LEAD, f"Open {PHONE} for a screen version.", "Before you start", *SETUP,
             STOP, PAPER, PAPER_NOTE, "Pick one task"]
    for i, (_, name, kind, goal, _, _) in enumerate(TASKS, 1):
        lines.extend([f"{i}. {name}   /   {kind}", goal])
    lines.extend(["After a task", *CLOSE, "Hints"])
    for i, (_, name, _, _, hint, _) in enumerate(TASKS, 1):
        lines.append(f"{i}. {name}\n{hint}")
    lines.append("Check your result")
    for i, (_, name, _, _, _, key) in enumerate(TASKS, 1):
        lines.append(f"{i}. {name}\n{key}")
    return "\n\n".join(lines) + "\n"


STYLE = """
:root{color-scheme:light dark;--paper:#fcf9f1;--ink:#1a302a;--green:#155043;--line:#b5c2b7;--stop:#863411;
--tint:#e6efe8;--warn:#f6ede3;--muted:#485d54}
*{box-sizing:border-box}
body{margin:0;background:var(--paper);color:var(--ink);font:1.125rem/1.54 -apple-system,BlinkMacSystemFont,
Segoe UI,Helvetica,sans-serif;overflow-wrap:anywhere}
main{width:min(100%,46rem);margin:auto;padding:clamp(1rem,5vw,3rem) clamp(1rem,4vw,2rem)}
header{border-block:2px solid var(--green);padding-block:1rem;margin-bottom:1.6rem}
h1,h2,h3{font-family:Georgia,serif;line-height:1.12;font-weight:500;text-wrap:balance}
h1{font-size:clamp(2.55rem,8vw,4rem);margin:1rem 0 0;letter-spacing:-.025em}
h2{font-size:2rem;margin:1.5rem 0 .6rem}h3{font-size:1.6rem;margin:.6rem 0}
a,summary{color:var(--green);text-decoration:underline;text-underline-offset:.2em;font-weight:620;min-height:46px;
padding:.6rem 0}a{display:inline-block}summary{cursor:pointer}
small{font-size:1rem;color:var(--muted);font-weight:600}
a:focus-visible,summary:focus-visible,:target:focus{outline:3px solid var(--stop);outline-offset:3px}
:target{scroll-margin:1rem}header p{font-size:1.3rem;max-width:39ch}
p{margin:.7rem 0}li{margin:.65rem 0}ul{padding-inline-start:1.4rem}
.notice{color:var(--stop);background:var(--warn);padding:.85rem 1rem;border-left:5px solid}
nav a{display:flex;align-items:baseline;gap:1rem;border-bottom:1px solid var(--line)}
nav span{font-variant-numeric:tabular-nums}
article{margin:2rem 0;padding:1.2rem 0 .6rem;border-top:2px solid var(--green)}
details{border-top:1px solid var(--line);padding:.35rem 0}details[open] p{padding:.9rem;background:var(--tint)}
.guide{display:none}footer{margin:2rem 0 0;border-top:2px solid var(--green)}
@media(prefers-color-scheme:dark){
:root{--paper:#12251f;--ink:#faf4e6;--green:#92dfbf;--line:#638375;--stop:#ffc390;
--warn:#3a261a;--tint:#203c31;--muted:#c5d5cc}}
@media(forced-colors:active){:focus-visible{outline:3px solid Highlight}.notice{border-color:CanvasText}}
@media print{
:root{--ink:#111;--paper:#fff;--green:#111;--muted:#111;--stop:#111;--warn:#fff;--tint:#fff}
body{font-size:12pt}main{padding:0;width:auto}h1{font-size:25pt}h2{font-size:19pt}h3{font-size:16pt}
header p,small{font-size:12pt}a,details,nav{display:none}.guide{display:block}
article{break-inside:avoid;margin:1rem 0;padding:.5rem 0}footer{break-inside:avoid}header{margin-bottom:.75rem}
}
"""


def paragraphs(items):
    return "".join(f"<p>{escape(item)}</p>" for item in items)


def phone():
    links, tasks = [], []
    for i, (tag, name, kind, goal, hint, key) in enumerate(TASKS, 1):
        number = f"{i:02d}"
        links.append(f'<a href="#{tag}"><span>{number}</span>{escape(name)}</a>')
        support = []
        for label, text in (("Show a hint", hint), ("Check the result", key)):
            support.append(f'<details><summary aria-label="{label} · {escape(name)}">{label}</summary><p>{escape(text)}</p></details>'
                           f'<p class="guide"><strong>{label}</strong><br>{escape(text)}</p>')
        tasks.append(f"""<article id="{tag}" lang="en" tabindex="-1" aria-labelledby="title-{tag}">
<small>{number} &nbsp; / &nbsp; {escape(kind)}</small>
<h3 id="title-{tag}">{escape(name)}</h3><p>{escape(goal)}</p>
{''.join(support)}
<a href="#after" aria-label="Finish or stop · {escape(name)}">Finish or stop</a></article>""")
    return f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8"><title>{TITLE} · Homer</title>
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="format-detection" content="telephone=no"><meta name="referrer" content="no-referrer">
<meta name="robots" content="noindex,nofollow">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
<style>{STYLE}</style></head><body><main>
<header><small>Homer &nbsp; / &nbsp; Private test</small><h1>{TITLE}</h1><p>{LEAD}</p></header>
<section aria-labelledby="start"><h2 id="start">Before you start</h2>
<ul>{''.join(f'<li>{escape(s)}</li>' for s in SETUP)}</ul><p class="notice">{escape(STOP)}</p></section>
<section aria-labelledby="tasks"><h2 id="tasks" tabindex="-1">Pick one task</h2>
<p>Try it first. Open a hint if you get stuck, then check what happened.</p>
<nav aria-label="Test tasks">{''.join(links)}</nav>
<p>{escape(PAPER_NOTE)}</p><a href="{quote(PAPER)}">Open seven practice pages (PDF)</a>
{''.join(tasks)}</section>
<footer id="after" tabindex="-1" aria-labelledby="notes"><h2 id="notes">After a task</h2>
{paragraphs(CLOSE)}<a href="#tasks">Back to tasks</a></footer>
</main></body></html>
"""


def package(practice):
    """Only use the freshly generated, fictional print pack."""
    files = {INTRO: plain().encode(), PHONE: phone().encode(), PAPER: practice}
    output = BytesIO()
    with ZipFile(output, "w") as z:
        for name, data in files.items():
            info = ZipInfo(name, date_time=(2026, 12, 30, 0, 0, 0))
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            z.writestr(info, data)
    return output.getvalue()


def build(output):
    if __package__:
        from . import print_pack
    else:
        import print_pack
    if print_pack.TEST != PAPER:
        raise ValueError("Check practice sheet references before use.")
    with TemporaryDirectory() as tmp:
        print_pack.scan_pack(Path(tmp))
        packet = package((Path(tmp) / PAPER).read_bytes())
    output.parent.mkdir(parents=True, exist_ok=True)
    with output.open("xb") as f:
        f.write(packet)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("output", type=Path, help="A new private ZIP outside the checkout")
    args = cli.parse_args()
    build(args.output)
