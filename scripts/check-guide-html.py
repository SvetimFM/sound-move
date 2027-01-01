#!/usr/bin/env python3
"""Optional HTML5 tree check for the blank guide. No browser or page scripts run.

Run with html5lib installed, from any working directory. Only compare the
named distribution pages to their local builds. Never load personal plans.
"""
import argparse
import itertools
import json
from html.parser import HTMLParser
from pathlib import Path
import re
import runpy
import subprocess
import sys
from tempfile import TemporaryDirectory
from urllib.parse import unquote


ROOT = Path(__file__).resolve().parents[1]
CONTROLS = set("input select textarea button option optgroup form summary a label details dialog".split())
INTERACTIVE = set("button textarea select details summary label".split())
LABELABLE = set("input meter select output textarea progress button".split())
REFS = "aria-labelledby aria-describedby aria-controls aria-details aria-errormessage list form headers".split()


def parser_module():
    try:
        import html5lib
    except ModuleNotFoundError as error:
        if error.name != "html5lib":
            raise
        # Some Macs already have a copy. This private pip interface is
        # optional. A standalone installation takes precedence.
        try:
            from pip._vendor import html5lib
        except ImportError:
            sys.exit("The optional tree check needs html5lib. The main Seattle checks run without it.")
    return html5lib


class Tags(HTMLParser):
    """Record original control tags and attributes in their source order."""
    def __init__(self, text):
        super().__init__()
        self.controls = []
        self.feed(text)
        self.close()

    def handle_starttag(self, tag, attrs):
        values = {key: value or "" for key, value in attrs}
        if tag in CONTROLS or "id" in values:
            # Even with HTML namespaces disabled, html5lib puts an inline
            # SVG root in its own namespace. Expect that exact element.
            # Keep every ID, attribute and position in this comparison.
            expected = "{http://www.w3.org/2000/svg}svg" if tag == "svg" else tag
            self.controls.append((expected, values))


def interactive(node):
    return (node.tag in INTERACTIVE or (node.tag == "a" and "href" in node.attrib)
            or (node.tag == "input" and node.get("type") != "hidden"))


def labelable(node):
    return node.tag in LABELABLE and not (node.tag == "input" and node.get("type") == "hidden")


def inspect(module, text, *, complete=False, scripting=True):
    parser = module.HTMLParser(namespaceHTMLElements=False)
    if complete:
        root = parser.parse(text, scripting=scripting)
    else:
        root = parser.parseFragment(text, container="div", scripting=scripting)
    issues = [(name, position) for position, name, _ in parser.errors]
    nodes = list(root.iter())
    if not complete:
        # A permissive parser may drop a nested form or replace a control.
        # Compare structure before checking the labels in the resulting tree.
        parsed = [(n.tag, n.attrib) for n in nodes if n.tag in CONTROLS or "id" in n.attrib]
        for i, (source, final) in enumerate(itertools.zip_longest(Tags(text).controls, parsed)):
            if source != final:
                issues.append(("control changed", i))
                break
    ids = {}
    for node in nodes:
        if "id" in node.attrib:
            key = node.get("id")
            if not key or key in ids:
                issues.append(("empty or repeated id", node.tag))
            ids[key] = node
    for node in nodes:
        tag = node.tag
        if tag == "label":
            fields = [n for n in node.iter() if labelable(n)]
            if "for" in node.attrib:
                target = ids.get(node.get("for"))
                if target is None or not labelable(target):
                    issues.append(("bad label target", tag))
                if fields and fields != [target]:
                    issues.append(("conflicting label", tag))
            elif len(fields) != 1:
                issues.append(("ambiguous label", tag))
        if tag in {"button", "a", "label"}:
            for child in node.iter():
                if child is node or not interactive(child):
                    continue
                if tag != "label" or child.tag in {"a", "label", "summary", "details"}:
                    issues.append(("nested controls", (tag, child.tag)))
        if tag == "details":
            elements = [child.tag for child in node if isinstance(child.tag, str)]
            if not elements or elements[0] != "summary" or elements.count("summary") != 1:
                issues.append(("bad details", tag))
        if tag == "a":
            url = node.get("href", "")
            if url.startswith("#") and url != "#" and unquote(url[1:]) not in ids:
                issues.append(("bad jump", tag))
            if (url.startswith(("http:", "https:")) and node.get("target") == "_blank"
                    and "noopener" not in node.get("rel", "").split()):
                issues.append(("external rel", tag))
        for key in REFS:
            for ref in node.get(key, "").split():
                if ref not in ids:
                    issues.append(("lost " + key, tag))
        if tag == "form" and node.get("action"):
            issues.append(("form action", tag))
    return issues


def examples(data, name=""):
    if isinstance(data, str):
        yield name, data
    elif isinstance(data, dict):
        for key, value in data.items():
            yield from examples(value, f"{name}/{key}" if name else key)
    else:
        raise ValueError(f"Unexpected sample under {name}")


def notice_without_style(module, html):
    """An unstyled reader should encounter every article and all the original languages."""
    bare = re.sub(r"<style>.*?</style>", "", html, flags=re.S)
    root = module.HTMLParser(namespaceHTMLElements=False).parse(bare, scripting=False)
    if any({"hidden", "style", "inert"} & node.attrib.keys() or node.tag in {"style", "details", "script"}
           for node in root.iter()):
        raise ValueError("Check the unstyled notice for hidden or conditional content")
    languages = "en es am zh-Hant km ko om pa-Guru ru so ti uk vi".split()
    links = root.findall("./body/div/nav/a")
    cards = root.findall("./body/div/main/article")
    if [node.get("href") for node in links] != ["#" + key for key in languages]:
        raise ValueError("Check the language menu without styles")
    if sorted(node.get("id", "") for node in cards) != sorted(languages):
        raise ValueError("Missing a language without styles")
    for card in cards:
        copy = " ".join("".join(card.itertext()).split())
        if (card.get("lang") != card.get("id") or not card.findtext("h2")
                or copy.count("206-296-4692") != 1 or copy.count("09:00–17:00") != 1
                or "Independent draft" not in copy or "Which entrance" not in copy):
            raise ValueError(f"Check the unstyled {card.get('id')} draft")


def check_notice(module, folder):
    """Compare both review drafts before parsing the rebuilt page alone."""
    seattle = runpy.run_path(str(ROOT / "scripts/check-seattle.py"))
    controls = runpy.run_path(str(ROOT / "scripts/check-guide-controls.py"))
    with TemporaryDirectory(prefix="homer-notice-") as temp:
        seattle["run"]("node", "kit/build-notice.mjs", temp, capture=True)
        pages = list(Path(temp).glob("*.html"))
        if len(pages) != 1 or len(list(Path(temp).glob("*.txt"))) != 1:
            raise ValueError("Expected one HTML and one plain text review copy")
        for path in Path(temp).iterdir():
            seattle["same"](folder / path.name, path.read_bytes())
        html = pages[0].read_text(encoding="utf-8")
    for enabled in (True, False):
        issues = inspect(module, html, complete=True, scripting=enabled)
        if issues:
            raise ValueError(f"Check the notice with scripting={enabled} · {issues[:5]}")
    notice_without_style(module, html)
    for broken in (html.replace("<article ", "<article hidden ", 1),
                   html.replace('href="#am"', 'href="#en"', 1),
                   html.replace("09:00–17:00", "10:00–17:00", 1)):
        try:
            notice_without_style(module, broken)
        except ValueError:
            continue
        raise ValueError("Missed a deliberately broken copy without styles")
    print("Read 13 articles without styles and detected 3 altered copies.")
    sample = controls["Sample"](html)
    if sample.issues or sample.count != 52:
        raise ValueError(f"Notice links · {sample.count} · {sample.issues[:5]}")
    # Compare reading and call colors with both the page and phone block.
    blocks = re.findall(r":root\s*\{([^}]+)\}", html)
    if len(blocks) != 3:
        raise ValueError("Review the light, dark and print styles")
    for name, block in zip(("light", "dark"), blocks):
        colors = dict(re.findall(r"--([a-z]+):\s*#([a-fA-F0-9]{6})\b", block))
        if not {"paper", "wash", "ink", "mute", "warn", "pine", "ring"} <= colors.keys():
            raise ValueError(f"Check the {name} palette for the notice")
        def minimum(tokens):
            return min(controls["ratio"](colors[a], colors[b])
                       for a in tokens for b in ("paper", "wash"))
        contrast = minimum(["ink", "mute", "warn", "pine"])
        focus = minimum(["ring"])
        if contrast < 4.5 or focus < 3:
            raise ValueError(f"Check notice contrast in {name} colors")
        print(f"Notice · {name} · lowest sampled text {contrast:.2f} · focus {focus:.2f}")
    print(f"Matched both review drafts and checked {sample.count} links, including local language choices.")


def check(module, compare):
    broken = [
        ('<dialog aria-labelledby="gone"></dialog>', "lost aria-labelledby"),
        ('<input id="n"><label for="bad">Choose</label>', "bad label target"),
        ('<input id="n"><button id="n">Next</button>', "empty or repeated id"),
        ('<svg id="pins"></svg><input id="pins">', "empty or repeated id"),
        ('<label for="pins">Photo</label><svg id="pins"></svg>', "bad label target"),
        ('<button><a href="#">Try</a></button>', "nested controls"),
        ('<a href="#gone">Return</a>', "bad jump"),
        ('<details><p>Note</p><summary>Price</summary></details>', "bad details"),
        ('<form><form><button>Go</button></form></form>', "control changed"),
        ('<select><input id="item"></select>', "unexpected-input-in-select"),
        ('<label for="b"><input id="a"></label><input id="b">', "conflicting label"),
        ('<label>Price<input><input></label>', "ambiguous label"),
        ('<a href="https://example.invalid" target="_blank">Agency</a>', "external rel"),
        ('<form action="https://example.invalid"></form>', "form action"),
    ]
    for html, expected in broken:
        if not any(name == expected for name, _ in inspect(module, html)):
            raise ValueError(f"Missed negative control for {expected}")
    print(f"Detected {len(broken)} deliberately broken examples.", flush=True)
    # Reuse the exact builder list. Do not pass input HTML to Node.
    seattle = runpy.run_path(str(ROOT / "scripts/check-seattle.py"))
    run = seattle["run"]
    sample = json.loads(run("node", "kit/test/guide-samples.mjs", capture=True))
    fragments = list(examples(sample))
    if not fragments:
        raise ValueError("Missing samples")
    for name, text in fragments:
        issues = inspect(module, text)
        if issues:
            raise ValueError(f"Check {name} · {issues[:5]}")
    pages = seattle["PAGES"]
    with TemporaryDirectory(prefix="homer-tree-") as tmp:
        for name, (command, *args) in pages.items():
            path = Path(tmp) / name
            run("node", command, path, *args, capture=True)
            if compare is not None:
                seattle["same"](compare / name, path.read_bytes())
            for scripting in [True, False]:
                issues = inspect(module, path.read_text(encoding="utf-8"), complete=True, scripting=scripting)
                if issues:
                    raise ValueError(f"Check {name} scripting={scripting} · {issues[:5]}")
    print(f"Checked {len(fragments)} samples and {len(pages)} pages with both scripting settings for each page.")
    print("Rendered layout, keyboard use and browser downloads need separate checks.")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--compare", type=Path, metavar="DIRECTORY")
    cli.add_argument("--notice", type=Path, metavar="DIRECTORY",
                     help="Also check the separate Auburn language review files")
    args = cli.parse_args()
    module = parser_module()
    print("HTML parser", module.__name__, module.__version__)
    try:
        check(module, args.compare)
        if args.notice is not None:
            check_notice(module, args.notice)
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(f"Tree check stopped. {error}")
