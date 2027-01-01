"""Prepare release materials or check an exported distribution candidate. Entirely local."""
from __future__ import annotations

import argparse
from datetime import date
import hashlib
import json
from pathlib import Path
import plistlib
import re
import subprocess
import sys

if __package__:
    from . import pages
else:
    import pages

ROOT = pages.ROOT
STORE = pages.RELEASE / "store-en-US.json"
# The company that reads what a household sends. The router, the app's notice and the review notes
# all have to name the same one.
PROVIDER = "Adaption"
COMPANY = "Adaption Labs"
NOTES = pages.RELEASE / "app-review-en-US.txt"
APP = "fm.svetim.homer"
SHARE = APP + ".HomerShare"
URLS = {
    "policyURL": ("HOMER_PRIVACY_POLICY_URL", "HomerPrivacyPolicyURL"),
    "supportURL": ("HOMER_SUPPORT_URL", "HomerSupportURL"),
}
# Keep these in step with docs/release/README.md. References point to private
# QA records. Never put logs, signing identities, screenshots or cases in JSON.
GATES = {
    "correctness": "Independent feature and migration review",
    "security": "Independent privacy, sharing and security review",
    "regression": "Full tests, including the platform-dependent cases on a working host",
    "ui": "Run the rehearsal on iPhone and iPad and check the actual results",
    "room": "Signed Homer on LiDAR iPhone, LiDAR iPad and unsupported phone, including tape checks and offline recovery",
    "interruption": "Signed Homer camera stops, switcher thumbnails and two independent iPad windows after interruption",
    "paper": "Real camera and Vision on phone and tablet, one-page corrections, document edges, order and offline reopen",
    "photos": "HEIC and JPEG, temporary counts, selected storage, background, sync and recovery",
    "labels": "VisionKit on real cartons, handoff by number, interruption and mixed batches",
    "access": "Offline, cancellation, VoiceOver, large type, keyboard, contrast and rotation",
    "household": "Production iCloud setup, key recovery, sync, share extension, backup settings, restore and deletion",
    "service": "Production App Attest, service health, limits, consent and offline fallback",
    "privacy": "Policy, data retention, service agreements, manifest and privacy labels",
    "contact": "Public policy and support links, working contact, deletion requests and response owner",
    "store": "Store identity, territories, commerce, age, export, content rights and review access",
    "screens": "Screenshots from the tested build, checked for accuracy, accessibility and privacy",
    "response": "Support coverage, incident triage and rollback rehearsal",
}
LIMITS = {
    "name": (2, 30), "subtitle": (1, 30), "promotionalText": (1, 170),
    "keywords": (1, 100), "description": (1, 4000),
    "betaDescription": (1, 4000), "whatToTest": (1, 4000),
}


def require(value, label):
    if not value:
        raise ValueError(label)


def metadata(fields):
    require(type(fields) is dict and set(fields) == set(LIMITS) | {"locale"} and fields["locale"] == "en-US",
            "Unexpected store fields or locale.")
    for key, (low, high) in LIMITS.items():
        value = fields[key]
        require(isinstance(value, str) and value.strip() == value and "\x00" not in value, f"Review {key}.")
        size = len(value.encode("utf-8")) if key == "keywords" else len(value)
        require(low <= size <= high, f"Review length of {key} ({size}).")
        require(not re.search(r"(?i)\b(?:scam.proof|guaranteed|certified movers?|official partner|"
                              r"TBD|TODO|FIXME|placeholder)\b|\{\{", value), f"Review claims in {key}.")
    words = fields["keywords"].casefold().split(",")
    require(len(words) == len(set(words)) and all(len(w) > 2 and w.strip() == w for w in words),
            "Use distinct keywords of at least three characters.")
    require("Sound Move" in fields["name"] and "Homer" not in fields["name"] and "iCloud" in fields["description"]
            and "offline" in fields["description"] and "test" in fields["whatToTest"].lower(),
            "Review product, network and testing information.")


def reviewer_notes(text):
    """App Review notes use a UTF-8 byte budget, not a displayed character count."""
    require(isinstance(text, str) and len(text.encode("utf-8")) <= 4000 and
            all(c == "\n" or c.isprintable() for c in text), "Check App Review note bytes and formatting.")
    require(all(phrase in text for phrase in (
        "Homer", "fictional", "First step", "Choose pieces", "Rooms & inventory", "Scan a paper list",
        "Check scanning on this device", "Run sample check",
        "Take a list to a computer", "Review what’s moving", "Back to list",
        "Scan one page", "Type from this page", "Photograph paperwork", "Scan document pages", "Review PDF", "View saved copy",
        "Keep a room photo", "Count in a photo", "RoomPlan", "LiDAR", PROVIDER, "FMCSA",
        "Check a mover", "One in a hurry for your money", "Compare it by hand",
        "Scan the mover’s list", "Check offer quantities", "Review lines", "Save the comparison separately",
        "Record handoffs", "Add by printed number"
    )), "Reconcile App Review instructions with the current flows.")
    require(not re.search(r"(?i)\b(?:TODO|TBD|FIXME|placeholder|password|username|API[-_ ]?key|developer token)\b"
                          r"|@|(?:^|\s)--homer-|\{\{|https?://|[0-9]{7,}", text),
            "Keep credentials, contacts, unreviewed links and developer instructions out of App Review notes.")


def project():
    config = (ROOT / "ios/project.yml").read_text()

    def field(key):
        matches = re.findall(r'^\s*' + key + r': *"?([\w.]+)"? *$', config, re.M)
        require(len(matches) == 1, "Missing or ambiguous " + key)
        return matches[0]

    return {"team": field("DEVELOPMENT_TEAM"), "version": field("MARKETING_VERSION"),
            "build": field("CURRENT_PROJECT_VERSION")}


def destinations(config, info):
    result = {}
    for key, (setting, name) in URLS.items():
        rows = [r.strip() for r in config.splitlines() if r.lstrip().startswith(setting)]
        require(len(rows) == 1 and info.get(name) == "$(" + setting + ")", "Check binding of " + setting)
        match = re.fullmatch(setting + r"\s*=\s*(\S*)", rows[0])
        require(match is not None and "//" not in rows[0], "Check encoding of " + setting)
        value = match[1].replace("/$()/", "//")
        require(not value or pages.public_url(value), "Invalid " + setting)
        result[key] = value
    require(not result["policyURL"] or result["policyURL"] != result["supportURL"],
            "Use separate policy and support pages.")
    return result


def live_providers(router):
    """Who a request reaches with the release's keys: the default table, not the spare one."""
    table = re.search(r"export const defaultRouterConfig: RouterConfig = \{(.*?)\n\};", router, re.S)
    require(table is not None, "Check the default provider table.")
    named = re.findall(r"""\badapter\s*:\s*["']([^"']+)|\b(\w+)\(""", table[1])
    return {a or b for a, b in named}


def notices():
    router = (ROOT / "packages/ai/src/router.ts").read_text()
    # The routes used whenever ADAPTION_API_KEY is set. Every candidate goes through one helper.
    require(live_providers(router) == {PROVIDER.lower()} and '{ adapter: "adaption", model' in router,
            "Reconcile live providers and consent.")
    notice = (ROOT / "ios/Packages/HomerDomain/Sources/HomerDomain/OnlineDisclosure.swift").read_text()
    require(f'let provider = "{COMPANY}"' in notice and f'let documentNotice = "{PROVIDER.lower()}-' in notice,
            "Check the provider name and PDF grant version.")
    screens = ROOT / "ios/Homer/Features"
    for screen, tokens in {
        "DocumentReviewRow": ["OnlineDisclosure.document.message"],
        "ReservationView": ["OnlineDisclosure.booking.message"],
        "InventoryScanSheet": ["OnlineDisclosure.inventory.message"],
        "GuidedStartView": ["OnlineDisclosure.walkthrough.message"],
        "PackCameraConsent": ["OnlineDisclosure.carton.message"],
        "MoverCheckView": ["OnlineDisclosure.moverCheck.message"],
        "PackingSubmission": ["OnlineDisclosure.advice", ".plan).message"],
        "OnlineToolsView": ["OnlineDisclosure.provider", *[v[1] for v in URLS.values()]],
    }.items():
        source = (screens / (screen + ".swift")).read_text()
        require(all(t in source for t in tokens), f"Inspect consent or configuration in {screen}.")


def source():
    metadata(pages.review_json(STORE.read_text(encoding="utf-8")))
    reviewer_notes(NOTES.read_bytes().decode("utf-8"))
    template = pages.load_owner()
    require(set(pages.omissions(template)) == set(pages.FIELDS) and all(x is None for x in template.values()),
            "Publisher template must remain blank.")
    pages.pages(template)
    notices()
    return project(), destinations((ROOT / "ios/Config/Release.xcconfig").read_text(),
                                   plistlib.loads((ROOT / "ios/Homer/Info.plist").read_bytes()))


def signed_permissions(ent, product, team):
    require(isinstance(ent, dict), "Missing signed entitlements.")
    require(ent.get("application-identifier") == team + "." + product
            and ent.get("com.apple.developer.team-identifier") == team, "Unexpected application or team.")
    require(ent.get("get-task-allow", False) is False, "Debug permission in distribution profile.")
    require(ent.get("com.apple.security.application-groups") == ["group." + APP], "Check signed app group.")
    cloud = {
        "aps-environment": "production",
        "com.apple.developer.icloud-container-environment": "Production",
        "com.apple.developer.icloud-container-identifiers": ["iCloud." + APP],
        "com.apple.developer.icloud-services": ["CloudKit"],
        "com.apple.developer.devicecheck.appattest-environment": "production",
    }
    if product == APP:
        for name, expected in cloud.items():
            require(ent.get(name) == expected, "Check signed production entitlement " + name)
    else:
        require(product == SHARE and not cloud.keys() & ent.keys(), "Unexpected extension access.")


def bundle_info(info, product, expected, urls):
    require(isinstance(info, dict) and info.get("CFBundleIdentifier") == product, "Check product identifier.")
    require(info.get("DTPlatformName") == "iphoneos" and info.get("CFBundleSupportedPlatforms") == ["iPhoneOS"]
            and set(info.get("UIDeviceFamily", ())) == {1, 2}, "Expected a device build for phone and tablet.")
    require(info.get("CFBundleVersion") == expected["build"]
            and info.get("CFBundleShortVersionString") == expected["version"], "Version or build changed.")
    for key, (_, field) in URLS.items():
        if product == APP:
            require(info.get(field) == urls[key] and pages.public_url(urls[key]), "Check processed " + field)
        else:
            require(field not in info, "Unexpected public configuration in extension.")


def command(argv):
    job = subprocess.run(argv, cwd=ROOT, capture_output=True, timeout=90)
    require(job.returncode == 0, "Failed local check with " + Path(argv[0]).name + ".")
    return job



def check_product(app, expected, urls):
    require(app.name == "Homer.app" and app.is_dir() and not app.is_symlink(), "Supply the exported Homer.app.")
    for child, product in [(app, APP), (app / "PlugIns/HomerShare.appex", SHARE)]:
        require(child.is_dir() and not child.is_symlink(), "Missing app or extension.")
        bundle_info(plistlib.loads((child / "Info.plist").read_bytes()), product, expected, urls)
        command(["/usr/bin/codesign", "--verify", "--deep", "--strict", str(child)])
        output = command(["/usr/bin/codesign", "--display", "--verbose=4", "--entitlements", "-", "--xml", str(child)])
        require(b"Authority=Apple Distribution:" in output.stderr, "Inspect Apple Distribution identity.")
        signed_permissions(plistlib.loads(output.stdout), product, expected["team"])
    command([sys.executable, "-B", "scripts/check-ios-resources.py", "--app", str(app)])


def digest(content):
    return hashlib.sha256(content).hexdigest()


def app_digest(directory):
    rows = []
    for member in sorted(directory.rglob("*")):
        require(not member.is_symlink(), "Review symbolic link in exported app.")
        if member.is_dir():
            continue
        require(member.is_file(), "Unexpected object in exported app.")
        rows.append([member.relative_to(directory).as_posix(), digest(member.read_bytes())])
    require(rows, "Empty app.")
    return digest(json.dumps(rows, separators=(",", ":")).encode())


def screenshots(folder):
    # The reader restricts output to known slots and file checksums. Keep
    # all pixel content, file paths and inspection reports out of the sheet.
    result = command(["swift", "scripts/check-store-screens.swift", str(folder.absolute())])
    files = pages.review_json(result.stdout)
    require(type(files) is dict and 2 <= len(files) <= 30 and
            all(re.fullmatch(r"(?:iphone(?:-large)?|ipad)/(0[1-9]|10)\.png", key)
                and type(value) is str and re.fullmatch("[0-9a-f]{64}", value)
                for key, value in files.items()) and {"iphone/01.png", "ipad/01.png"} <= files.keys(),
            "Check screenshot reader output.")
    return dict(sorted(files.items()))


def packet(expected, revision, app_hash, public):
    return {
        "revision": revision, "version": expected["version"], "build": expected["build"],
        "appSHA256": app_hash, "metadataSHA256": digest(STORE.read_bytes()),
        "reviewNotesSHA256": digest(NOTES.read_bytes()),
        "pagesSHA256": {name: digest(text.encode()) for name, text in public.items()},
        "checks": {k: {"description": v, "result": None, "record": None, "reviewedOn": None}
                   for k, v in GATES.items()},
    }


def evidence(report, expected):
    require(type(report) is dict and set(report) == set(expected), "Use a fresh review sheet.")
    for name, field in expected.items():
        if name != "checks":
            require(report[name] == field, "Review belongs to a different candidate. Check " + name + ".")
    checks = report["checks"]
    require(type(checks) is dict and set(checks) == set(GATES), "Incomplete review list.")
    for key, title in GATES.items():
        row = checks[key]
        require(type(row) is dict and set(row) == set(expected["checks"][key]) and row["description"] == title,
                "Review changed for " + key + ".")
        require(row["result"] == "pass", "Needs successful review of " + title + ".")
        ref = row["record"]
        require(isinstance(ref, str) and re.fullmatch(r"[A-Za-z0-9_-]{2,32}-[1-9][0-9]{0,10}", ref)
                and not re.search(r"(?i)placeholder|TODO|example|TBD|pending", ref),
                "Supply a private review record ID for " + key + ".")
        when = row["reviewedOn"]
        try:
            day = date.fromisoformat(when)
        except (ValueError, TypeError):
            day = None
        require(day and day.isoformat() == when and day <= date.today(), "Check review date of " + key + ".")


def reviewed_inputs(app, owner_file, expected, urls):
    require(all(urls.values()), "Configure both public URLs in ios/Config/Release.xcconfig after publication.")
    require(owner_file and app, "Supply --publisher and --app.")
    owner = pages.load_owner(owner_file)
    public = pages.pages(owner, approved=True)
    require(all(owner[key] == href for key, href in urls.items()), "Publisher and iOS destinations differ.")
    require(date.fromisoformat(owner["effective"]) <= date.today(), "The policy is not in effect yet.")
    require(not command(["git", "status", "--porcelain", "--untracked-files=normal"]).stdout,
            "Use a clean checkout with review inputs outside the repository.")
    revision = command(["git", "rev-parse", "--verify", "HEAD"]).stdout.decode().strip()
    require(re.fullmatch(r"[a-f0-9]{40,64}", revision), "Check source revision.")
    check_product(app.absolute(), expected, urls)
    return packet(expected, revision, app_digest(app), public)


def main(argv=None):
    cli = argparse.ArgumentParser(description=__doc__)
    mode = cli.add_mutually_exclusive_group()
    mode.add_argument("--sheet", action="store_true", help="Print blank JSON for this exported candidate.")
    mode.add_argument("--distribution", action="store_true", help="Require the export, public information and reviews.")
    cli.add_argument("--screens", type=Path, help="Optional private set of portrait PNG screenshots.")
    cli.add_argument("--publisher", type=Path, help="Owner-approved public fields outside the repo.")
    cli.add_argument("--app", type=Path, help="Local exported App Store distribution Homer.app.")
    cli.add_argument("--evidence", type=Path, help="Private QA sheet completed by the release owner.")
    args = cli.parse_args(argv)
    try:
        expected, urls = source()
        if args.sheet or args.distribution:
            blank = reviewed_inputs(args.app, args.publisher, expected, urls)
            if args.screens:
                blank["screenshotsSHA256"] = screenshots(args.screens)
            if args.sheet:
                require(args.evidence is None, "Use --distribution when supplying evidence.")
                print(json.dumps(blank, ensure_ascii=False, indent=2))
            else:
                require(args.evidence is not None, "Supply --evidence with private review records.")
                evidence(pages.review_json(args.evidence.read_text(encoding="utf-8")), blank)
                print("Local candidate and recorded references match. Verify the records before submitting.")
            return 0
        require(not (args.app or args.evidence or args.publisher), "Choose --sheet or --distribution for a candidate.")
        if args.screens:
            files = screenshots(args.screens)
            print(f"Checked {len(files)} PNG files. Review the actual screens and the live size requirements.")
        print(f"Draft checks passed for Sound Move {expected['version']} ({expected['build']}).")
        print("Metadata, reviewer notes, publisher template, notice references and URL bindings checked.")
        for key, value in urls.items():
            print(key, "configured" if value else "awaiting publication")
        print("Distribution remains unverified. No signature, device, live service or human review was checked.")
        return 0
    except (ValueError, OSError, plistlib.InvalidFileException, subprocess.TimeoutExpired, TypeError) as exc:
        note = str(exc) if type(exc) is ValueError else "Check local inputs and tools (" + type(exc).__name__ + ")."
        print("HOLD  " + note, file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
