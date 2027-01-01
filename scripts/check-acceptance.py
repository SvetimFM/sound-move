#!/usr/bin/env python3
"""Check the Seattle acceptance index or look up one requirement by number."""

import argparse
from dataclasses import dataclass, field
from pathlib import Path
import re
import sys
import unicodedata


ROOT = Path(__file__).resolve().parents[1]
PLAN = "docs/product/seattle-release-bars.md"
INDEX = "docs/testing/acceptance.md"
TEST = re.compile(
    r"ios/Packages/Homer\w+/Tests/\w+/\w+Tests\.swift"
    r"|kit/(?:test_distribute|paper/check(?:_housing|_pocket)?)\.py"
    r"|kit/test/[\w-]+\.test\.mjs"
    r"|(?:packages/\w+|services/gateway)/test/[\w-]+\.test\.ts"
    r"|scripts/[\w-]+\.(?:py|swift|mjs|sh)"
)


@dataclass
class Section:
    heading: str
    cases: dict = field(default_factory=dict)

    @property
    def numbers(self):
        lo, hi = min(self.cases), max(self.cases)
        return f"B{lo}" if lo == hi else f"B{lo}–{hi}"

    def link(self):
        title, _, suffix = self.heading.partition(" · ")
        if suffix.startswith("B") and suffix != self.numbers:
            raise ValueError(f"Heading disagrees with {self.numbers} in {PLAN}")
        return f"[{self.numbers}](../product/seattle-release-bars.md#{slug(self.heading)}) {title}"


def sections(source):
    result, expected = [], 1
    current = None
    for line_no, line in enumerate(source.splitlines(), 1):
        if re.match(r"^#{1,6} ", line):
            current = Section(line.split(" ", 1)[1].strip())
        elif re.match(r"^\|\s*B[0-9]", line):
            columns = [cell.strip() for cell in line.strip().strip("|").split("|")]
            if (not current or len(columns) != 3 or not all(columns)
                    or columns[0] != f"B{expected}"):
                raise ValueError(f"{PLAN} line {line_no} needs B{expected} and two complete cells")
            if not current.cases:
                result.append(current)
            current.cases[expected] = columns[1:]
            expected += 1
    if not result:
        raise ValueError(f"No criteria found in {PLAN}")
    return result


def files(links, numbers):
    result = []
    for link in links.split(", "):
        match = re.fullmatch(r"\[([^\]]+)\]\(\.\./\.\./([^)]+)\)", link)
        if not match or not TEST.fullmatch(match[2]):
            raise ValueError(f"Invalid check for {numbers} in {INDEX} at {link}")
        path = ROOT / match[2]
        if not path.is_file() or not path.resolve().is_relative_to(ROOT):
            raise ValueError(f"Missing local check for {numbers} at {match[2]}")
        label = path.name.removesuffix("Tests.swift").removesuffix(".test.mjs").removesuffix(".test.ts")
        if match[1].split(" · ")[-1] != label or match[2] in result:
            raise ValueError(f"Mismatched or repeated check for {numbers} at {link}")
        result.append(match[2])
    return result


def slug(title):
    # Headings are plain text. Keep spaces on both sides of a middle dot.
    return "".join(c for c in title.lower()
                   if c in "-_ " or unicodedata.category(c)[0] in "LMN").replace(" ", "-")


def rows_by_journey(groups, index):
    rows, links = [], []
    current = None
    for line in index.splitlines():
        if line.startswith("## "):
            current = line[3:].strip()
        elif line.startswith("| ["):
            if not current or len(rows) >= len(groups):
                raise ValueError(f"Unexpected row in {INDEX} at {line[:32]}")
            group = groups[len(rows)]
            if not links or current != links[-1][0]:
                links.append([current, min(group.cases), max(group.cases)])
            else:
                links[-1][2] = max(group.cases)
            rows.append(line)
    if len(rows) != len(groups):
        raise ValueError(f"{INDEX} needs {len(groups)} rows and has {len(rows)}")
    nav = [line for line in index.splitlines() if line.startswith("- [B")]
    expected = [f"- [B{lo}–{hi} · {title}](#{slug(title)})" for title, lo, hi in links]
    if nav != expected:
        raise ValueError(f"Check journey numbers and links in {INDEX}")
    return rows


def validate(plan, index):
    groups = sections(plan)
    rows = rows_by_journey(groups, index)
    cases = {}
    for group, row in zip(groups, rows):
        cells = [cell.strip() for cell in row.strip().strip("|").split("|")]
        if len(cells) != 3 or cells[0] != group.link() or not cells[2]:
            raise ValueError(f"Check the range, link and exercise for {group.numbers} in {INDEX}")
        checks = files(cells[1], group.numbers)
        for number, (goal, challenge) in group.cases.items():
            cases[number] = (group.heading, goal, challenge, checks, cells[2])
    return cases, len(groups)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("number", nargs="?", help="For example B2223 or 2223")
    args = parser.parse_args()
    cases, count = validate((ROOT / PLAN).read_text(encoding="utf-8"),
                            (ROOT / INDEX).read_text(encoding="utf-8"))
    if args.number is None:
        print(f"Checked {len(cases)} criteria in {count} sections and their local links.")
        return
    match = re.fullmatch(r"[Bb]?([1-9][0-9]{0,8})", args.number)
    if not match or int(match[1]) not in cases:
        parser.error(f"Choose a requirement from B1 through B{len(cases)}.")
    number = int(match[1])
    heading, goal, challenge, checks, exercise = cases[number]
    print(f"B{number} · {heading}\n\n{goal}\n{challenge}")
    print("\nChecks for this section")
    for path in checks:
        print(f"  {path}")
    print(f"\nTry in person\n{exercise}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError) as error:
        sys.exit(f"Acceptance check stopped. {error}")
