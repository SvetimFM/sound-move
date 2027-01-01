"""Select a short, serial Homer UI rehearsal and check its Xcode results."""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

SOURCE = Path(__file__).resolve().parents[1] / "ios/HomerUITests/HomerUITests.swift"
TARGET = "HomerUITests"
# Target and XCTestCase happen to share a name.
PREFIX = f"{TARGET}/{TARGET}/"
CHECKS = (
    ("B1", "Return to the next task in large type", "testShortNoticeMoveInLargeTypeKeepsItsNextCheckAfterRelaunch"),
    ("B2", "Find a disputed carrier across three bids", "testThreeOffersHaveOneDisputedCarrierAndOnlyTwoApparentProviders"),
    ("B3", "Compare a new agreement with the earlier one", "testAgreementReviewIsASeparateVersion"),
    ("B4", "Review two possible pickup dates", "testCompareTwoWednesdaysBeforeChangingTheTimeline"),
    ("B5", "Keep one item from a room review", "testSaveOnlyOneLineAndReopenItsPhotoAfterClosingTheRest"),
    ("B5", "Edit and approve a box plan", "testPracticeBoxPlanRemainsEditableAndNeedsReview"),
    ("B6", "Leave unchecked pieces visible after closing", "testPackingAndSeparateDeliveryChecks"),
    ("B6", "Recover a missing piece", "testMissingThenRecovered"),
    ("B7", "Distinguish a request from a receipt", "testDeliveryNoteKeepsAPreviousRequestAndReceiptSeparate"),
    ("B8", "Review the current letter and its PDF", "testMixedLossesRequireFreshReviewOfTheLetterAndTheSpecificPDF"),
    ("B9", "Find the repair after reopening", "testHomeHistoryAndCareAcrossRelaunch"),
    ("B10", "Cancel erasure, then remove only the intended move", "testCancelErasureThenRemoveOnlyTheSelectedMoveAndStartAgain"),
)


def selectors(source: str) -> list[str]:
    """Catch a renamed or deleted test before asking Xcode to select it."""
    if "final class HomerUITests: XCTestCase {" not in source:
        raise ValueError("Check the class in HomerUITests.swift.")
    found = re.findall(r"^    func (test\w+)\(\) (?:throws )?\{", source, re.MULTILINE)
    methods = [name for _, _, name in CHECKS]
    if len(methods) != len(set(methods)) or {bar for bar, _, _ in CHECKS} != {f"B{i}" for i in range(1, 11)}:
        raise ValueError("Select distinct UI tests covering B1 through B10.")
    for method in methods:
        if found.count(method) != 1:
            raise ValueError(f"Expected one declaration of {method}.")
    return [PREFIX + name for name in methods]


# xcresulttool get test-results tests --schema on Xcode 27.2.
NODE_TYPES = {
    "Test Plan", "Unit test bundle", "UI test bundle", "Test Suite", "Test Case",
    "Device", "Test Plan Configuration", "Arguments", "Repetition", "Test Case Run",
    "Failure Message", "Source Code Reference", "Attachment", "Expression",
    "Test Value", "Runtime Warning", "Skip Message", "Expected Failure",
}


def results(report: dict, expected: set[str] | None = None) -> dict[str, str]:
    """Collect one outcome per method from xcresulttool's test tree."""
    if not isinstance(report, dict) or not isinstance(report.get("testNodes"), list):
        raise ValueError("Expected xcresulttool get test-results tests output.")
    seen = {}
    runs = set()
    if expected is None:
        expected = {name for _, _, name in CHECKS}
    if not expected:
        raise ValueError("Missing the list of UI tests to verify.")
    devices = report.get("devices")
    required = ("deviceId", "deviceName", "modelName", "architecture", "osVersion")
    if (not isinstance(devices, list) or len(devices) != 1 or not isinstance(devices[0], dict)
            or not all(isinstance(devices[0].get(k), str) and devices[0][k].strip() for k in required)):
        raise ValueError("Expected one identified test destination.")
    configurations = report.get("testPlanConfigurations")
    if (not isinstance(configurations, list) or len(configurations) > 1
            or any(not isinstance(row, dict) or not all(isinstance(row.get(k), str)
                    for k in ("configurationId", "configurationName")) for row in configurations)):
        raise ValueError("Check the test plan configuration.")
    bundles = 0
    other_failure = False

    def visit(node, in_bundle=False, method=None):
        nonlocal other_failure, bundles
        if not isinstance(node, dict) or not isinstance(node.get("children", []), list):
            raise ValueError("Malformed Xcode test node.")
        kind = node.get("nodeType")
        if not isinstance(kind, str) or kind not in NODE_TYPES or not isinstance(node.get("name"), str):
            raise ValueError("Unknown Xcode result format. Check the test node type and name.")
        outcome = node.get("result")
        if kind in ("Unit test bundle", "UI test bundle"):
            bundles += 1
            if bundles != 1 or kind != "UI test bundle" or node.get("name") not in (TARGET, TARGET + ".xctest"):
                raise ValueError("Use the result from one Homer UI rehearsal.")
            in_bundle = True
        if kind == "Test Case Run":
            if method is None or method in runs:
                raise ValueError("Unexpected or repeated attempt. Run once on one simulator.")
            runs.add(method)
            if outcome != "Passed":
                other_failure = True
        if kind == "Test Case":
            if method is not None:
                raise ValueError("Unexpected nested test case.")
            identity = node.get("nodeIdentifier")
            if not isinstance(identity, str):
                raise ValueError("A test case has no identifier.")
            match = re.fullmatch(r"(?:HomerUITests/)?HomerUITests/(test\w+)(?:\(\))?", identity)
            if not in_bundle or not match or match[1] not in expected:
                raise ValueError("Unexpected test or incomplete test identifier. Check the selected result bundle.")
            method = match[1]
            if method in seen:
                raise ValueError(f"Multiple results for {method}. Run once on one simulator.")
            seen[method] = outcome if outcome in ("Passed", "Failed", "Skipped", "Expected Failure") else "Unknown"
        elif outcome not in (None, "Passed") or kind in ("Skip Message", "Failure Message", "Expected Failure"):
            other_failure = True
        for child in node.get("children", []):
            visit(child, in_bundle, method)

    for root in report["testNodes"]:
        visit(root)
    if bundles != 1:
        raise ValueError("Missing the Homer UI test bundle.")
    if other_failure and all(seen.get(method) == "Passed" for method in expected):
        raise ValueError("Check the run details for a skip or failure outside the case totals.")
    return seen


def summarize(report: dict) -> bool:
    seen = results(report)
    for bar, title, method in CHECKS:
        print(f"{bar:<4} {seen.get(method, 'Missing'):<17} {title}")
    return all(seen.get(name) == "Passed" for _, _, name in CHECKS)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_subparsers(dest="action", required=True)
    actions.add_parser("list", help="Show the exercises without running Xcode.")
    actions.add_parser("selectors", help="Print Xcode test identifiers for ios-rehearse.sh.")
    review = actions.add_parser("check", help="Check the .xcresult from one short run.")
    review.add_argument("bundle", type=Path)
    args = parser.parse_args()
    try:
        chosen = selectors(SOURCE.read_text(encoding="utf-8"))
        if args.action == "selectors":
            print(*chosen, sep="\n")
        elif args.action == "list":
            for bar, title, method in CHECKS:
                print(f"{bar:<4} {title}\n     {method}")
        else:
            data = subprocess.check_output([
                "xcrun", "xcresulttool", "get", "test-results", "tests",
                "--path", str(args.bundle.resolve(strict=True)), "--compact",
            ])
            if not summarize(json.loads(data)):
                return 1
            print(f"All {len(chosen)} selected UI tests passed.")
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"Homer UI check stopped. {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
