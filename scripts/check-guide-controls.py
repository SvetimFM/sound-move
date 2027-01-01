#!/usr/bin/env python3
"""Check fixed offline guide samples, not the computed accessibility tree.

Only the standard library and Node are needed. A passing check says nothing
about live speech, hit testing, rendering, native pickers or keyboard travel.
"""

from html.parser import HTMLParser
import json
from pathlib import Path
import re
import subprocess
import sys


ROOT = Path(__file__).resolve().parents[1]
VOID = set("area base br col embed hr img input link meta param source track wbr".split())
CONTROLS = set("input select textarea button summary a".split())
REFERENCES = "for aria-labelledby aria-describedby aria-controls aria-details aria-errormessage list".split()


class Element:
    def __init__(self, tag, attrs=(), parent=None):
        self.tag = tag
        self.attrs = dict(attrs)
        self.parent = parent
        self.children = []

    def __getitem__(self, key):
        return self.attrs.get(key) or ""

    def ancestor(self, tag):
        node = self
        while node and node.tag != tag:
            node = node.parent
        return node

    def words(self, own=True):
        # A temporarily hidden Clear button still needs a source for its
        # name once shown. The contents of a picker cannot label it.
        if not own and ("hidden" in self.attrs or self["aria-hidden"] == "true"):
            return ""
        if self.tag in {"textarea", "select", "input", "script", "style"}:
            return ""
        if self.tag == "img":
            return self["alt"]
        return " ".join(item if isinstance(item, str) else item.words(False)
                        for item in self.children).strip()

    @property
    def key(self):
        return self["id"] or self["name"] or self["data-act"] or self["class"] or self.tag


class Sample(HTMLParser):
    def __init__(self, fragment):
        super().__init__()
        self.issues = []
        self.current = Element("root")
        self.nodes = []
        self.by_id = {}
        self.labels = {}
        self.count = 0
        self.feed(fragment)
        self.close()
        self.inspect()

    def handle_starttag(self, tag, attrs):
        node = Element(tag, attrs, self.current)
        self.current.children.append(node)
        self.nodes.append(node)
        if len(node.attrs) != len(attrs):
            self.issues.append(f"duplicate attribute on {node.key}")
        if node["id"]:
            if node["id"] in self.by_id:
                self.issues.append(f"duplicate ID {node['id']}")
            self.by_id[node["id"]] = node
        if tag == "label" and node["for"]:
            self.labels[node["for"]] = node
        if tag not in VOID:
            self.current = node

    def handle_data(self, data):
        self.current.children.append(data.strip())

    def handle_endtag(self, tag):
        node = self.current.ancestor(tag)
        if node:
            self.current = node.parent

    def name_source(self, node):
        if node["aria-label"].strip() or node.words():
            return True
        for key in node["aria-labelledby"].split():
            target = self.by_id.get(key)
            if target and (target.words() or target["aria-label"].strip()):
                return True
        if node.tag == "input" and node["type"] in {"button", "submit", "reset"} and node["value"].strip():
            return True
        label = self.labels.get(node["id"]) or node.ancestor("label")
        return label and label.words()

    def inspect(self):
        heading = 0
        for node in self.nodes:
            for attr in REFERENCES:
                if attr == "for" and node.tag != "label":
                    continue
                for ref in node[attr].split():
                    if ref not in self.by_id:
                        self.issues.append(f"missing {attr} reference {ref}")
            if node.tag in CONTROLS and node["type"] != "hidden":
                self.count += 1
                if not self.name_source(node):
                    self.issues.append(f"missing name on {node.tag} {node.key}")
            if re.fullmatch(r"\+?\d+", node["tabindex"].strip()) and int(node["tabindex"]) > 0:
                self.issues.append(f"positive tabindex on {node.key}")
            if node.tag == "img" and "alt" not in node.attrs:
                self.issues.append(f"missing alt on {node.key}")
            if re.fullmatch("h[1-6]", node.tag):
                level = int(node.tag[-1])
                if heading and level > heading + 1:
                    self.issues.append(f"heading skips h{heading + 1} at {node.words()[:50]}")
                heading = level


def luminance(color):
    def linear(c):
        x = c / 255
        return x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4
    return sum(k * linear(c) for k, c in zip((.2126, .7152, .0722), bytes.fromhex(color)))


def ratio(a, b):
    dark, light = sorted((luminance(a), luminance(b)))
    return (light + .05) / (dark + .05)


def blend(color, surface, alpha):
    return bytes(round(alpha * x + (1 - alpha) * y)
                 for x, y in zip(bytes.fromhex(color), bytes.fromhex(surface))).hex()


def theme_checks(name, css):
    themes = [block for block in re.findall(r":root\s*\{([^}]+)\}", css) if "--edge:" in block]
    if len(themes) != 2:
        raise ValueError(f"{name} needs both light and dark palettes")
    issues = []
    for label, block in zip(("light", "dark"), themes):
        palette = dict(re.findall(r"--([\w-]+):\s*#([a-fA-F0-9]{6})\b", block))
        for token, minimum in [("edge", 3), ("ring", 3), ("ink", 4.5), ("pine", 4.5), ("secondary", 4.5),
                               ("forest", 4.5), ("alert", 4.5), ("umber", 4.5), ("on-forest", 4.5)]:
            surfaces = ("forest", "pine") if token == "on-forest" else ("paper", "sheet", "soft", "warm", "wash")
            for bg in surfaces:
                score = ratio(palette[token], palette[bg])
                if score < minimum:
                    issues.append(f"{name} {label} {token} against {bg} is {score:.3f}, needs {minimum}")
        if name == "style":
            rule = re.search(r"textarea::placeholder\s*\{([^}]*)\}", css)
            opacity = re.search(r"opacity:\s*([\d.]+)", rule[1]) if rule else None
            if not rule or "var(--secondary)" not in rule[1]:
                raise ValueError("Review the changed placeholder style")
            fg = blend(palette["secondary"], palette["sheet"], float(opacity[1]) if opacity else 1)
            if ratio(fg, palette["sheet"]) < 4.5:
                issues.append(f"{name} {label} faded placeholder")
    return issues


def negative_controls():
    broken = {
        '<input id="x"><input id="x">': "duplicate ID",
        '<button><svg aria-hidden="true"><title>A</title></svg></button>': "missing name",
        '<select id="empty"><option>Option</option></select>': "missing name",
        '<label for="other">Price</label>': "missing for",
        '<a href="#" aria-describedby="help">Ask</a>': "missing aria-describedby",
        '<div tabindex="2"></div>': "positive tabindex",
        '<img src="a">': "missing alt",
        '<h1>List</h1><h3>Offer</h3>': "heading skips",
    }
    for fragment, reason in broken.items():
        if not any(error.startswith(reason) for error in Sample(fragment).issues):
            raise ValueError(f"Test did not catch {reason}")
    if ratio("000000", "ffffff") != 21 or ratio("aaaaaa", "aaaaaa") != 1:
        raise ValueError("Incorrect contrast arithmetic")


def check():
    negative_controls()
    raw = subprocess.check_output(["node", "kit/test/guide-samples.mjs"], cwd=ROOT)
    data = json.loads(raw)
    tabs = data["tabs"]
    if set(tabs) != {"start", "plan", "movers", "items", "truck", "money", "issues"}:
        raise ValueError("Missing setup or fictional plan tab")
    screens = {name: Sample(markup) for name, markup in tabs.items()}
    history = data["history"]
    if set(history) != {"list", "expanded"}:
        raise ValueError("Missing long history")
    for name, markup in history.items():
        if markup.count('<article id="offer-') != 40 or markup.count('class="version-work"') != (1 if name == "list" else 40):
            raise ValueError("Review long list controls")
        screens["history-" + name] = Sample(markup)
    pieces = data["pieces"]
    lengths = {"start": 16, "last": 7, "one": 1, "empty": 0}
    if set(pieces) != {f"{tab}-{key}" for tab in ("items", "truck") for key in lengths}:
        raise ValueError("Missing inventory examples")
    for name, markup in pieces.items():
        count = lengths[name.split("-")[-1]]
        if markup.count('data-find-id="') != count or markup.count('data-piece-page') != int(count > 1):
            raise ValueError(f"Check the rendered inventory in {name}")
        shape = screens["list-" + name] = Sample(markup)
        if not {"find-piece", "piece-pages", "matching-pieces", "piece-results"} <= shape.by_id.keys():
            raise ValueError(f"Missing search or list in {name}")
    incidents = data["incidents"]
    if set(incidents) != {"plan", "list", "earlier", "later", "resolved", "removed"}:
        raise ValueError("Missing report navigation")
    if incidents["plan"].count('data-act="incidentOpen"') != 2:
        raise ValueError("Check both reminder links")
    for name, markup in incidents.items():
        shape = screens["report-" + name] = Sample(markup)
        focused = name not in {"plan", "list"}
        if ("incident-work" in shape.by_id) != focused or markup.count('data-act="incidentAll"') != int(focused):
            raise ValueError(f"Check return action for {name}")
        if ("518.44" in markup) != (name in {"list", "earlier", "resolved"}) or (
                ("123.45" in markup) != (name in {"list", "later"})):
            raise ValueError(f"Crossed delivery histories in {name}")
        if name in {"resolved", "removed"} and 'data-act="draft"' in markup:
            raise ValueError("Unusable draft must be absent")
    long_reports = data["reportPages"]
    lists = {"first": 12, "last": 4, "one": 1, "empty": 0}
    groups = {"latest": 8, "earliest": 4}
    if set(long_reports) != lists.keys() | groups.keys():
        raise ValueError("Missing report search or history page")
    for name, markup in long_reports.items():
        shape = screens["report-page-" + name] = Sample(markup)
        if shape.count >= 80:
            raise ValueError(f"Too many simultaneous controls in {name}")
        if name in lists:
            if not {"incident-search", "incident-query", "incident-results"} <= shape.by_id.keys():
                raise ValueError(f"Missing search controls in {name}")
            if markup.count('data-act="incidentOpen"') != lists[name] or any(
                    word in markup for word in ("Private original", "Private call", "Private outcome", "Hidden Freight", "987.54", "25.12")):
                raise ValueError(f"Check the report list and privacy of {name}")
            if name == "one" and "1–1 of 1 match<" not in markup:
                raise ValueError("Check the single result label")
        else:
            if markup.count('data-act="removeRelease"') != groups[name] + 1:
                raise ValueError(f"Exceeded follow-up controls in {name}")
            if any(markup.count(marker) != groups[name] for marker in ("Private call 1 ·", "Private outcome 1 ·")):
                raise ValueError(f"Check the visible history in {name}")
    ledger = data["requests"]
    if set(ledger) != {"ledger", "print", "en", "es"}:
        raise ValueError("Missing request history samples")
    page = screens["request-ledger"] = Sample(ledger["ledger"])
    if ledger["ledger"].count('data-act="incidentOpen"') != 18 or 'Charge 14 · Resolved' not in ledger["ledger"]:
        raise ValueError("Missing charge numbers in the payment ledger")
    for name in ("print", "en", "es"):
        markup = ledger[name]
        sheet = screens["request-" + name] = Sample(markup)
        if not sheet.count or sheet.by_id.keys() & page.by_id.keys() or "Private practice reply" in markup:
            raise ValueError(f"Check the request controls and privacy on {name}")
        if name == "print":
            options = [node for node in sheet.nodes if node.tag == "input" and node["type"] == "checkbox"]
            if sorted(node["name"] for node in options) != ["notes", "requestStatus"] or any(
                    "checked" in node.attrs for node in options):
                raise ValueError("Ledger prints need separate, initially unselected status and note options")
        elif markup.count('data-compare="requestDifference"') != 1:
            raise ValueError(f"Check the changed request in the {name} preview")
    background = tuple(key for key in screens if key not in {"request-print", "request-en", "request-es"})
    if set(data["views"]) != {"en", "es"}:
        raise ValueError("Both languages must be checked")
    issues = []
    if set(data["choices"]) != {"triple", "more"}:
        raise ValueError("Missing offer comparison examples")
    for name, markup in data["choices"].items():
        shape = Sample(markup)
        screens["choices-" + name] = shape
        if not shape.count or ("three-options" in shape.by_id) != (name == "more"):
            raise ValueError("Check comparison controls")
        for tab in background:
            if shape.by_id.keys() & screens[tab].by_id.keys():
                issues.append(f"Repeated IDs in comparison {name} over {tab}")
    exercise = data["exercise"]
    if set(exercise) != {"menu", "question", "answer", "draft"}:
        raise ValueError("Missing count exercise")
    question = exercise["question"]
    if (exercise["menu"].count('data-act="tryMove"') != 5
            or question.count('scope="col"') != 3 or question.count('scope="row"') != 4
            or any(question.count(f'name="{name}"') != 1 for name in ("tryChairs", "tryBoxes", "tryLamp"))
            or any(phrase not in exercise["answer"] for phrase in ("2 fewer on bid", "16 fewer on bid", "1 loose line"))
            or any(phrase in exercise["draft"] for phrase in ("Dining chairs", "Lamp", "Rug"))):
        raise ValueError("Review the fictional offer, both differences and the unnamed correction")
    for name, markup in exercise.items():
        node = screens["exercise-" + name] = Sample(markup)
        if not node.count:
            raise ValueError("Check the count exercise controls")
    for overlay, base in [("menu", "start"), ("question", "exercise-answer"), ("draft", "exercise-answer")]:
        overlap = screens["exercise-" + overlay].by_id.keys() & screens[base].by_id.keys()
        if overlap:
            issues.append(f"Quote example {overlay} repeats IDs {sorted(overlap)}")
    space = data["space"]
    if set(space) != {"items", "trial", "idea", "changes", "review", "ready", "saved"}:
        raise ValueError("Missing space check screens")
    screens["belongings"] = Sample(space.pop("items"))
    for name, markup in space.items():
        shape = Sample(markup)
        screens["space-" + name] = shape
        if not shape.count or ('data-act="spaceSave"' in markup) != (name == "ready"):
            raise ValueError("Check the load trial controls")
        if shape.by_id.keys() & screens["belongings"].by_id.keys():
            issues.append(f"Repeated IDs in load trial {name} over Belongings")
    for lang, views in data["views"].items():
        if sum(key.startswith("tool-") for key in views) != 17 or sum(key.startswith("rent-") for key in views) != 8:
            raise ValueError("Review tool or housing coverage")
        if not {"browse", "full", "corrections", "result", "request"} <= views.keys():
            raise ValueError("Missing directory or rental return scenario")
        expected = set("custody tookSome unclear office waiting newWindow canceled substitute timing error result".split())
        if {key.removeprefix("pickup-") for key in views if key.startswith("pickup-")} != expected:
            raise ValueError("Missing pickup situation or time check")
        for key in ("dated", "future", "missing", "impossible"):
            copy = views["federal-" + key]
            if ('name="useListing"' in copy) != (key != "impossible"):
                raise ValueError("Check the pasted data day")
            if key == "impossible" and ("calendario" if lang == "es" else "calendar day") not in copy:
                raise ValueError("Missing warning about an impossible listing date")
        for key in ("us", "wa", "rental", "change", "money"):
            call = views["agency-" + key]
            if (('9,999,999.99' in call) != (key == "money")
                    or ('data-act="agencyFigures"' in call) == (key == "change")
                    or ('data-paper="afterPayment"' in call) != (key in {"us", "money"})
                    or 'Private fictional' in call or '<form' in call
                    or ('href="tel:1-888-333-9882"' in call) != (key == "wa")
                    or ('href="tel:1-888-368-7238"' in call) != (key in {"us", "money", "change"})):
                raise ValueError("Check the private agency call")
        flag = 'href="https://www.fmcsa.dot.gov/protect-your-move/red-flags"'
        for key in ("tool-company", "company-us", "company-wa", "permit-recap"):
            markup = views[key]
            if (markup.count('class="verify-signs"') != 1
                    or (flag in markup) != (key in ("tool-company", "company-us"))):
                raise ValueError("Check the independent office questions and agency link")
        detail, recap = views["permit-details"], views["permit-recap"]
        if (detail.count('id="permit-review"') != 1 or 'name="useListing"' in detail
                or 'data-act="verifyRemove"' not in detail
                or any(value not in detail or value in recap for value in ("CC000719", "HG000719", "THG000719"))):
            raise ValueError("Review the multi-permit comparison and privacy of its summary")
        sheet = views["paper-reference"]
        panel = sheet.split('<details id="paper-reference" open>', 1)[1].split('</details>', 1)[0]
        if (f'class="paper-inner" lang="{lang}"' not in panel or ' name=' in panel
                or 'data-act=' in panel or sheet.count('name="lines"') != 1
                or panel.count('type="file"') != 1 or panel.count('type="range"') != 1
                or 'id="paper-view"' not in panel or 'data-reference="type"' not in panel):
            raise ValueError("Check the paper inventory reference in " + lang)
        copied = views["copied-names"]
        if (sheet.count('data-act="checkCopied"') != 2 or 'name="lines"' in copied or
                'type="file"' in copied or 'name="checkedList"' in copied or
                ('Línea 12 · 88 Sillas' if lang == 'es' else 'Line 12 · 88 Chairs') not in copied or
                any(copied.count(f'name="{field}{index}"') != 1
                    for field in ("name", "pieces", "skip") for index in range(1, 13)) or
                len(re.findall(r'<input [^>]*name="pieces\d+"[^>]*value=""[^>]*inputmode="numeric"', copied)) != 12):
            raise ValueError("Check the empty quantities and labels for copied lines in " + lang)
        offer = views["paper-offer"]
        if ('id="check-paste" open' not in offer or 'id="paper-reference" open' not in offer
                or f'class="paper-inner" lang="{lang}"' not in offer or 'id="f-lines"' in offer
                or offer.count('name="pasted"') != 1 or offer.count('id="paper-view"') != 1
                or ("números de fila" if lang == "es" else "row numbers") not in offer):
            raise ValueError("Check the mover's paper list in " + lang)
        for key in ("start", "example", "local", "example-review", "local-review"):
            page = views["photo-" + key]
            if ('id="tally-title"' not in page or page.count('data-act="pickPhoto"') != 1
                    or ('data-photo="confirm"' in page) != (key == "local-review")
                    or ('id="tally-file"' in page) != (key == "start")
                    or ('<canvas ' in page) != (key == "local")):
                raise ValueError("Check the photo count in " + lang + " " + key)
        for key, markup in views.items():
            name = f"{lang}-{key}"
            node = screens[name] = Sample(markup)
            if not node.count:
                issues.append(f"{name} has no controls")
            for tab in background:
                overlap = node.by_id.keys() & screens[tab].by_id.keys()
                if overlap:
                    issues.append(f"{name} over {tab} repeats IDs {sorted(overlap)}")
    for name, node in screens.items():
        issues.extend(f"{name} {message}" for message in node.issues)
    for sheet in ("style", "cleanbase"):
        css = (ROOT / f"kit/src/{sheet}.css").read_text(encoding="utf-8")
        changed = re.sub(r"--edge:\s*#[0-9a-fA-F]{6}", "--edge: #fffdf8", css, count=1)
        if not any("light edge against sheet" in issue for issue in theme_checks(sheet, changed)):
            raise ValueError("Test did not catch invisible control boundary")
        issues.extend(theme_checks(sheet, css))
    print(f"Inspected {len(screens)} fragments and {sum(v.count for v in screens.values())} control instances.")
    if issues:
        raise ValueError("\n".join(issues))
    print("Name sources, references, headings and theme pairs passed. Still check real devices.")


if __name__ == "__main__":
    try:
        check()
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as exc:
        sys.exit(f"Control check failed.\n{exc}")
