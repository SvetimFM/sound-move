"""Render two static owner-review drafts. No deploy action, cookies, scripts or form."""
from __future__ import annotations

import argparse
from datetime import date
from html import escape
from pathlib import Path
import json
import re
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[2]
RELEASE = ROOT / "docs/release"
LINKS = {
    "apple": ("Apple’s iCloud security overview", "https://support.apple.com/en-us/102651"),
    "adaption": ("Adaption’s privacy policy", "https://adaptionlabs.ai/privacy-policy"),
    "utc": ("Washington UTC", "https://www.utc.wa.gov/hiring-mover"),
    "fm": ("FMCSA’s Protect Your Move", "https://www.fmcsa.dot.gov/protect-your-move"),
}
# Use plain public text only. No credentials, certificates, account IDs or real cases.
FIELDS = {
    "publisher": "Public name of the responsible publisher",
    "contact": "Monitored public support email",
    "contactDetails": "Publisher contact details and service area",
    "policyURL": "Published privacy policy URL",
    "supportURL": "Published support URL",
    "effective": "Effective date of the reviewed policy",
    "operations": "Hosting provider, operating regions, subprocessors, log access and retention periods",
    "modelTerms": "Actual AI agreement, model-specific retention, exceptions, processing locations and uses",
    "housingRecords": "Verified retention for household data, deleted records, synced files and backups",
    "supportRecords": "What happens to support email and attachments, access, storage period and deletion",
    "rights": "Applicable regional rights, contact route, request verification, appeals and timing",
    "assurances": "Verified protections across service providers and how policy changes will be communicated",
}


def public_url(value):
    # Same conservative public link format as PublicationLinks in HomerDomain.
    if not isinstance(value, str) or not 12 <= len(value) <= 512:
        return False
    try:
        parts = urlsplit(value)
        host = parts.hostname or ""
    except ValueError:
        return False
    if not value.isascii() or value != "https://" + parts.netloc + parts.path or parts.netloc.lower() != host:
        return False
    labels = host.split(".")
    return bool(
        len(host) <= 253 and len(labels) >= 2 and
        all(re.fullmatch(r"[a-z0-9-]{1,63}", label)
            and not label.startswith(("-", "xn--")) and not label.endswith("-") for label in labels)
        and re.fullmatch(r"[a-z]{2,}", labels[-1])
        and labels[-1] not in {"local", "localhost", "invalid", "test", "internal", "example", "onion", "home"}
        and ".".join(labels[-2:]) not in {"example.com", "example.net", "example.org"}
        and re.fullmatch(r"[/a-zA-Z0-9._-]*", parts.path)
        and "//" not in parts.path and not {".", ".."}.intersection(parts.path.split("/"))
    )


def omissions(owner):
    result = []
    for field in FIELDS:
        value = owner.get(field)
        if not isinstance(value, str) or not value or value != value.strip() or len(value) > 3000 or any(
            not c.isprintable() for c in value
        ) or re.search(r"(?i)\b(?:pending|unverified|unknown|TBD|FIXME|TODO|placeholder|insert here)\b|\{\{", value):
            result.append(field)
        elif field in ("policyURL", "supportURL"):
            if not public_url(value):
                result.append(field)
        elif field == "contact":
            valid = re.fullmatch(r"([a-zA-Z0-9_+.-]{1,64})@([a-zA-Z0-9.-]{3,253})", value)
            if not valid or not public_url("https://" + valid[2]) or ".." in valid[1] or valid[1].strip(".") != valid[1]:
                result.append(field)
        elif field == "effective":
            try:
                if date.fromisoformat(value).isoformat() != value:
                    result.append(field)
            except ValueError:
                result.append(field)
        elif len(value) < (2 if field == "publisher" else 12):
            result.append(field)
    if "policyURL" not in result and "supportURL" not in result and owner["policyURL"].lower().rstrip("/") == owner["supportURL"].lower().rstrip("/"):
        result.append("supportURL")
    return result


def link(key):
    label, href = LINKS[key]
    return f'<a href="{href}">{escape(label)}</a>'


def paragraphs(*lines):
    return "\n".join("<p>" + line + "</p>" for line in lines)


def section(slug, name, *lines):
    return f'<section id="{slug}"><h2>{name}</h2>{paragraphs(*lines)}</section>'


def pages(owner, *, approved=False):
    if type(owner) is not dict or set(owner) != set(FIELDS):
        raise ValueError("Use only the fields in publisher.example.json.")
    missing = omissions(owner)
    if approved and missing:
        raise ValueError("Public text still needs " + ", ".join(missing))

    def field(key):
        if key in missing:
            return f'<span class="review">Owner review needed · {escape(FIELDS[key])}</span>'
        return escape(owner[key])

    def contact():
        if "contact" in missing:
            return field("contact")
        return f'<a href="mailto:{field("contact")}">{field("contact")}</a>'

    policy = [
        section("choices", "Your choices",
                "You can enter items, review a saved document and record a pickup or delivery on your device. "
                "Start with local entries if a picture or document contains something you prefer to keep private.",
                "Open <strong>Privacy and online tools</strong> to review PDF permissions or pause new requests through Homer on this device. "
                "Pausing turns off those permissions for all moves on this device. Resuming leaves them off. A request that already left may finish.",
                "The pause is separate from iCloud, Photos, Maps, websites, email and copies you share. Check your other devices separately."),
        section("device", "Your move on this device",
                "Depending on what you enter, your local household can include addresses, dates, mover and contact details, estimates, agreements, charges, "
                "items, packing lists, damage records, pictures, measurements, home records and notes. Homer uses these to show your plans, compare information and record decisions.",
                "The local database holds readable information in the app’s protected storage. Files such as saved pictures and PDFs have separate encryption. "
                "Keep your device locked when you put it down. Keep originals separately.",
                "If you send an item to Homer from another app, it can wait in a shared inbox on this device. Review or discard pending copies. "
                "Adding a PDF does not enable online review."),
        section("camera", "Pictures and measurements",
                "For a furniture scan on a supported device, RoomPlan uses the camera and LiDAR. Saving keeps the selected measurements, "
                "including the layout only if you choose it. Homer keeps no video or 3D model from this scan.",
                "The optional sample check uses pictures made in memory. It checks available camera features and permission without turning on the camera. "
                "The examples and results stay out of your move.",
                "On supported devices, Apple’s document camera lets you adjust the edges of a page. "
                "Apple Vision reads a printed inventory on the device. Counting from a room picture uses your own marks. "
                "Homer drops these temporary images and marks when you leave the flow. The original in Photos remains there. "
                "Photos may download a selected picture from iCloud. Items you later save become household records.",
                "When you compare a paper offer, you enter the quantities. The picture stays out of the move. "
                "The checked lines go into an editable field. A comparison you choose to save can sync with your household.",
                "Photograph paperwork lets you check each page before keeping a PDF in the move. "
                "Saving a copy does not request online analysis. The copy can sync to your linked household.",
                "If you choose Keep a room photo, Homer asks you to check the reduced copy before saving it for this move. "
                "Older room pictures without a move listed can also appear in another move from the same room. "
                "Your saved photos and evidence can include everything visible on the page or in the background. "
                "Avoid people, keys, access codes and unrelated records."),
        section("sync", "Where iCloud fits",
                "A linked household can sync through a private CloudKit zone. Photos, room measurements and PDFs are encrypted before upload. "
                "The records and file key also sync using encrypted CloudKit fields. Apple services can see some metadata, such as record identifiers.",
                "Your Apple Account settings affect protection and recovery. " + link("apple") + " explains standard and advanced protection. "
                "If sync is unavailable, the device may hold your only copy."),
        section("services", "Optional online requests",
                "Homer’s service uses Apple App Attest to check an installation and issues credentials to authorize service use. "
                "The service can process network and request information to operate, prevent abuse and control costs.",
                "For AI suggestions, Homer sends the material described at the point of choice through its service to <strong>Adaption Labs</strong>, a company in the United States that hosts the AI models. "
                "A PDF review sends extracted text, which may include names, addresses, charges or other details. "
                "The device can retry a permitted PDF until you turn off that permission. A booking request sends the checked text and page numbers once.",
                "A room review can send smaller copies of selected images, room type and optional measurements. An online walkthrough or box camera can send a series of stills, "
                "answers and previous suggestions, plus chosen details like measurements, inventory or a box plan. Packing requests can include selected item details, timing and preferences.",
                "Text filters can miss private information. Check before sending. The app may keep a record of a request with the move, including the service, task, cost and outcome. "
                "A federal registration lookup sends a public mover identifier through Homer to FMCSA. A permitted interstate document review can also initiate this check.",
                "The gateway’s request logger is designed for operational details such as request ID, task, model, timing, cost and outcome. "
                "Hosting logs and provider retention are separate. " + link("adaption") + " describes its general practices.",
                field("operations"), field("modelTerms")),
        section("sharing", "Maps, exports and messages",
                "Apple Maps can receive places you submit for search or directions. Reminders you choose are scheduled on your device. "
                "A website, printer, email service or file provider you choose can receive information separately. "
                "Review each file, destination and recipient. Ordinary exports can be readable by others."),
        section("delete", "Changing or erasing records",
                "For a PDF, turn off future processing or use <strong>Delete PDF</strong> in its review. "
                "To review erasure, open <strong>Your moves</strong>, select the move, then return to <strong>Your moves</strong>. "
                "Read the removal summary before confirming. A separate home record, pending inbox item or booking may need its own removal.",
                "A correction can leave a history. Synced deletions depend on a successful sync. Erasing a record cannot retrieve copies already sent or remove files saved elsewhere. "
                "Requests that reached a service can be subject to that service’s retention rules.", field("housingRecords")),
        section("policy-contact", "Privacy questions",
                "Contact " + contact() + ". Start with a short description. Keep documents, passwords, entry codes, exact addresses and people’s names out of the first message.",
                field("contactDetails"), field("supportRecords"), field("rights"), field("assurances")),
    ]

    support = [
        section("contact", "Get help with Homer",
                "Write to " + contact() + " for help with the app, feedback or an accessibility issue.",
                field("contactDetails"),
                "Tell us which screen you were on, the step that failed, what you expected, and your app and system versions. "
                "Use a made-up example. Keep private photos, addresses, codes, agreements, receipts and passwords out of the message."),
        section("mover", "A mover or the price changed",
                "Homer cannot dispatch a truck, recover property or guarantee a mover’s identity. "
                "Compare the written estimate and agreed work. Ask for changes in writing and keep your own copy.",
                "For household moves within Washington, check a permit with " + link("utc") +
                " or call <a href=\"tel:+18883339882\">1-888-333-9882</a>. "
                "For an interstate move, check " + link("fm") + ". "
                "Use the contact information you find independently to confirm who is coming."),
        section("room", "I can’t find a scan button",
                "Choose <strong>Check scanning on this device</strong> under Privacy or in Rooms &amp; inventory. "
                "Try a sample without opening the camera. A sample result cannot predict every real picture.",
                "Open an origin room in <strong>Rooms &amp; inventory</strong>. RoomPlan needs a compatible LiDAR device, an open move and camera permission. "
                "Check access in Settings. Confidence describes the object type. A floor rectangle can include unusable space. "
                "Check the size of the item and the opening with a tape measure.",
                "Use <strong>Quick picks</strong> to enter counts, take a temporary photo or tap pieces in a downloaded picture. "
                "To keep a record, choose <strong>Keep a room photo</strong> and check the picture before saving it. "
                "For a paper inventory, choose <strong>Bring in a list</strong>. Check the name, room and count before saving. "
                "Where available, use <strong>Scan one page</strong> for a single column. "
                "Try <strong>Type from this page</strong> to magnify a line and enter a name and count by hand.",
                "To check an estimate, open the offer in Movers. Open its count comparison and choose <strong>Read the mover’s list</strong>, "
                "then <strong>Scan the mover’s list</strong>. Use the quantity column. Skip row numbers and optional extras. "
                "Check the lines and any proposed matches before you save the comparison. The offer price and home counts stay the same.",
                "To keep a form, choose <strong>Photograph paperwork</strong> in Movers. "
                "Use <strong>Scan document pages</strong> on a supported device, or add photos. "
                "Review up to eight pages, save and reopen the PDF. The Inventory type keeps a document without adding items."),
        section("files", "A document or picture is missing",
                "Keep the original. Check the selected household and move, then open <strong>Check files for offline use</strong>. "
                "A locked device or an unfinished sync can delay a copy. Check the device where you added it. "
                "Keep your only copy safe before changing accounts, removing the app or erasing records."),
        section("pause", "How do I stop online review?",
                "Open <strong>Privacy and online tools</strong>. Pause requests on this device or turn off the PDF’s permission. "
                "Pausing clears all continuing PDF permissions here. Requests already sent can finish. "
                "Check other devices, iCloud and any files you shared separately."),
        section("delete", "I want to remove a move",
                "Choose the move under <strong>Your moves</strong>. Return to <strong>Your moves</strong> and review what would be erased. "
                "Check the list carefully before you confirm. Keep anything you still need separately. "
                "Other devices update when sync succeeds. Copies you sent or saved elsewhere remain separate."),
    ]

    def render(key, title, intro, content):
        other = "support" if key == "policy" else "policy"
        other_title = "Support" if other == "support" else "Privacy policy"
        url = field(other + "URL") if approved else other + ".html"
        title_extra = "" if approved else "Draft · "
        robots = "" if approved else '<meta name="robots" content="noindex,nofollow">'
        warning = "" if approved else (
            '<div class="draft"><strong>Private review copy</strong> · Unpublished. '
            'Confirm public contacts, service terms and deletions before use.</div>')
        contents = "".join(content)
        date_line = (" · Effective " + field("effective")) if key == "policy" else ""
        sections = re.findall(r'<section id="([a-z-]+)"><h2>([^<]+)</h2>', contents)
        nav = "".join(f'<a href="#{slug}">{name}</a>' for slug, name in sections)
        return f"""<!doctype html>
<html lang="en"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="referrer" content="no-referrer">{robots}
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
<title>{title_extra}{title} · Homer</title>
<style>{STYLE}</style>
</head>
<body><div class="shell"><a class="skip" href="#main">Skip to content</a>
{warning}
<header><div class="mast"><strong>Homer</strong><a href="{url}">{other_title}</a></div>
<h1>{title}</h1><p class="intro">{intro}</p><p class="by">{field("publisher")}{date_line}</p></header>
<div class="grid">
<nav aria-label="On this page"><h2>On this page</h2>{nav}</nav>
<main id="main">{contents}</main></div>
<footer><a href="#main">Back to the first section</a><a href="{url}">{other_title}</a></footer>
</div></body></html>
"""

    return {
        "policy.html": render("policy", "Privacy policy", "How Homer handles your move, what you choose to send and how to change your mind.", policy),
        "support.html": render("support", "Help with your move", "Find a missing file, check a moving company or get in touch about the app.", support),
    }


STYLE = """
:root{color-scheme:light dark;--paper:#fbf9f3;--ink:#1a332a;--sub:#405a51;--link:#0a6046;
--rule:#bdc8bf;--warn:#743312;--wash:#f9ebd9}
@media(prefers-color-scheme:dark){:root{--paper:#161f1c;--ink:#f0f5ee;--sub:#bfd2c8;
--link:#95ddbc;--rule:#50665d;--warn:#ffdfbd;--wash:#3f2b1f}}
*{box-sizing:border-box}
body{margin:0;color:var(--ink);background:var(--paper);font:1.1rem/1.62 -apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;
overflow-wrap:anywhere}
.shell{margin:auto;max-width:72rem;padding:clamp(1rem,4vw,3.2rem)}
a{color:var(--link);text-underline-offset:.23em}
a:focus-visible{outline:3px solid currentColor;outline-offset:4px}
.skip{position:absolute;left:-111rem}
.skip:focus{left:1rem;top:1rem;background:var(--paper);padding:1rem}
.mast,footer{display:flex;justify-content:space-between;gap:.75rem;align-items:center;flex-wrap:wrap}
.mast{border-bottom:1px solid var(--ink);padding-bottom:.8rem}
.mast strong{font:700 1.85rem Georgia,serif;letter-spacing:-.05em}
header{margin:1.35rem 0 2.5rem}
h1,h2{line-height:1.12;font-family:Georgia,"Times New Roman",serif;letter-spacing:-.025em;text-wrap:balance}
h1{font-size:clamp(2.5rem,6.5vw,4.4rem);margin:.82em 0 .3em}
h2{font-size:clamp(1.75rem,3.3vw,2.2rem);margin:0 0 .5em}
p{margin:.65em 0 1em;max-width:62ch}
.intro{font-size:1.27rem;line-height:1.45;max-width:43ch}
.by{font-size:.95rem;color:var(--sub)}
.draft,.review{display:block;color:var(--warn);background:var(--wash);font-size:1rem;padding:.82rem 1rem;border-left:3px solid}
.draft{margin-bottom:1.75rem}.review{margin:.25rem 0}
.grid{display:grid;grid-template-columns: minmax(12rem,1fr) minmax(0,2.45fr);gap:clamp(1.5rem,7vw,6rem);border-top:1px solid var(--ink);padding-top:2rem}
section{padding-bottom:1.6rem;scroll-margin-top:1.3rem}
section+section{border-top:1px solid var(--rule);padding-top:2rem}
nav h2{font-size:1.35rem;margin:0 0 .65rem}
nav a,footer a,.mast a{display:block;padding:.6rem 0;min-height:2.75rem}
nav a{font-size:1rem;border-bottom:1px solid var(--rule)}
footer{border-top:1px solid var(--ink);padding-top:.6rem}
@media(max-width:48rem){.grid{display:block}nav{margin-bottom:2.5rem}}
@media print{body{background:white;color:black;font-size:11pt}.shell{padding:0}.grid{display:block}
nav,footer,.mast a,.skip{display:none}h1{font-size:28pt}h2{font-size:18pt;break-after:avoid}
p{orphans:3;widows:3}.review,.draft{color:black;background:none;border:1px solid}
section+section{padding-top:1rem}header{margin-bottom:1rem}.intro{font-size:13pt}}
"""


def review_json(raw):
    """Never let a later field silently replace an earlier finding or destination."""
    def unique_fields(pairs):
        row = {}
        for key, value in pairs:
            if key in row:
                raise ValueError("Repeated field in review input. Keep one unambiguous value per field.")
            row[key] = value
        return row

    def invalid_constant(_):
        raise ValueError("Review input must be standard JSON.")

    try:
        data = json.loads(raw, object_pairs_hook=unique_fields, parse_constant=invalid_constant)
    except (json.JSONDecodeError, UnicodeError, RecursionError) as exc:
        raise ValueError("Unreadable review input. Use valid JSON.") from exc
    if type(data) is not dict:
        raise ValueError("Use a single review object.")
    return data


def load_owner(file=None):
    return review_json((file or RELEASE / "publisher.example.json").read_text(encoding="utf-8"))


def write(output, owner=None, approved=False):
    rendered = pages(load_owner(owner), approved=approved)
    output.mkdir(parents=True, exist_ok=True)
    for name, text in rendered.items():
        target = output / name
        if target.is_symlink() or (target.exists() and target.read_text(encoding="utf-8") != text):
            raise ValueError("Choose a new directory to avoid replacing a reviewed page.")
    for name, text in rendered.items():
        (output / name).write_text(text, encoding="utf-8")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("output", type=Path)
    cli.add_argument("--publisher", type=Path)
    cli.add_argument("--reviewed", action="store_true", help="Generate final copy only after the owner reviewed all fields.")
    args = cli.parse_args()
    try:
        write(args.output, args.publisher, args.reviewed)
    except (OSError, ValueError, TypeError) as exc:
        cli.error(str(exc) if type(exc) is ValueError else "Check the output folder and publisher file.")
    print("Created two offline pages. Nothing published.")
