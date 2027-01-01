"""Test the two-destination reader and launcher using only invented results and local tools."""

from __future__ import annotations

import contextlib
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import ios_move
import ios_pair as pair
from test_ios_move import rehearsal

PHONE = "AAAA0000-AAAA-1111-2222-AAAAAAAAAAAA"
TABLET = "BBBB0000-BBBB-1111-2222-BBBBBBBBBBBB"
IDS = pair.devices(PHONE, TABLET)
TEXT = ios_move.SOURCE.read_text(encoding="utf-8")
GROUPS = pair.plan(TEXT)


def sample(role):
    report, _, cases = rehearsal()
    report["devices"][0].update(deviceId=IDS[role], modelName=role + " example")
    cases[:] = [{"nodeType": "Test Case", "nodeIdentifier": "HomerUITests/" + name + "()",
                 "name": name + "()", "result": "Passed"} for name in GROUPS[role]]
    return report, cases


def inventory():
    return {"devices": {"com.apple.CoreSimulator.SimRuntime.iOS-27-2": [
        {"isAvailable": True, "udid": uid, "name": "Renamed",
         "deviceTypeIdentifier": f"com.apple.CoreSimulator.SimDeviceType.{role}-Example"}
        for role, uid in IDS.items()
    ]}}


class Coverage(unittest.TestCase):
    def test_disjoint_groups_include_every_method_and_all_short_choices(self):
        import re
        methods = re.findall(r"^\s*func (test\w+)\(", TEXT, re.M)
        self.assertEqual(len(methods), 184)
        self.assertCountEqual([method for method in GROUPS["iPhone"] if method.startswith("testOfferPaper")], [
            "testOfferPaperQuantitiesNeverStartWithTheRowNumberAndNeedSeparateApproval",
            "testOfferPaperReopeningAndDiscardingLeavesThePreviousTextAtLargestSize",
        ])
        self.assertEqual(GROUPS["iPad"], [pair.TABLET])
        self.assertCountEqual(GROUPS["iPhone"] + GROUPS["iPad"], methods)
        for selector in ios_move.selectors(TEXT):
            self.assertIn(selector.removeprefix(ios_move.PREFIX), GROUPS["iPhone"])
        for bad in (
            TEXT.replace(pair.TABLET, "testTabletRenamed"), TEXT.replace(".pad else", ".phone else"),
            TEXT.replace("throw XCTSkip(", "throw unexpected("), TEXT + "\nthrow XCTSkip()",
            TEXT + "\n    func testUnknown() async {", TEXT + "\n    func " + pair.TABLET + "() {",
        ):
            self.assertNotEqual(bad, TEXT)
            with self.assertRaises(ValueError):
                pair.plan(bad)

    def test_installed_simulator_type_is_independent_of_display_name(self):
        pair.available(inventory(), IDS)
        with self.assertRaises(ValueError):
            pair.available(inventory(), pair.devices(TABLET, PHONE))
        for raw in (None, {}, [], {"devices": []}, {"devices": {"runtime": [1]}}):
            with self.assertRaises(ValueError):
                pair.available(raw, IDS)
        for kind in ("unavailable", "wrong type", "old runtime", "duplicate", "missing"):
            raw = inventory()
            rows = next(iter(raw["devices"].values()))
            if kind == "old runtime":
                raw["devices"] = {"com.apple.CoreSimulator.SimRuntime.iOS-18-3": rows}
            elif kind == "duplicate":
                rows.append(rows[0])
            elif kind == "missing":
                rows.pop()
            elif kind == "wrong type":
                rows[0].update(deviceTypeIdentifier="iPhone-Example", name="iPhone")
            else:
                rows[1]["isAvailable"] = False
            with self.subTest(kind=kind), self.assertRaises(ValueError):
                pair.available(raw, IDS)

    def test_every_case_including_tablet_is_required_once(self):
        for role in pair.ROLES:
            def check(tree):
                return pair.check_tree(tree, role, IDS[role], GROUPS[role])

            tree, cases = sample(role)
            self.assertEqual(len(check(tree)), 64)
            cases.reverse()
            check(tree)
            # Exercise each removal, including every throwing test.
            for i in range(len(cases)):
                node = cases.pop(i)
                with self.assertRaises(ValueError), contextlib.redirect_stderr(io.StringIO()):
                    check(tree)
                cases.insert(i, node)
            for value in ("Skipped", "Failed", "Expected Failure", "unknown", None):
                cases[0]["result"] = value
                with self.assertRaises(ValueError), contextlib.redirect_stderr(io.StringIO()):
                    check(tree)
            cases[0]["result"] = "Passed"
            cases.append(cases[0])
            with self.assertRaises(ValueError):
                check(tree)
            cases[-1] = sample("iPhone" if role == "iPad" else "iPad")[1][0]
            with self.assertRaises(ValueError):
                check(tree)

    def test_wrong_device_version_or_configuration_cannot_satisfy_a_pair(self):
        for role in pair.ROLES:
            for info in ({"deviceId": "stale"}, {"modelName": "Mac"}, {"osVersion": "18.5"},
                         {"modelName": "iPhone" if role == "iPad" else "iPad"}):
                report, _ = sample(role)
                report["devices"][0].update(info)
                with self.assertRaises(ValueError):
                    pair.check_tree(report, role, IDS[role], GROUPS[role])
            report, _ = sample(role)
            report["testPlanConfigurations"] *= 2
            with self.assertRaises(ValueError):
                pair.check_tree(report, role, IDS[role], GROUPS[role])


# These replace the simulator service, XcodeGen, build and result reader. No other Apple
# tools are on the test's PATH. Do not consult another project's devices or results.
FAKE = r'''
from pathlib import Path
import json, os, sys
tool = Path(sys.argv[0]).name
args = sys.argv[1:]
with Path("calls").open("a") as f:
    f.write(json.dumps([tool, *args]) + "\n")
if tool == "xcrun" and args == ["simctl", "list", "devices", "available", "-j"]:
    print(Path("inventory").read_text())
elif tool == "xcrun":
    assert args[:5] == ["xcresulttool", "get", "test-results", "tests", "--path"]
    assert args[6:] == ["--compact"]
    print((Path(args[5]) / "tree").read_text())
elif tool == "xcodegen":
    assert args == ["generate", "--spec", "ios/project.yml"]
else:
    assert tool == "xcodebuild"
    bundle = Path(args[args.index("-resultBundlePath") + 1])
    bundle.mkdir()
    (bundle / "tree").write_bytes(Path(bundle.stem + ".json").read_bytes())
    if os.environ.get("FAIL") == bundle.stem:
        sys.exit(65)
'''


class Launcher(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name) / "Pair in space"
        tools = self.root / "tools"
        tools.mkdir(parents=True)
        for name in ("xcrun", "xcodegen", "xcodebuild"):
            stub = tools / name
            stub.write_text("#!/usr/bin/env python3\n" + FAKE)
            stub.chmod(0o700)
        (tools / "dirname").symlink_to(shutil.which("dirname"))
        (tools / "python3").symlink_to(sys.executable)
        self.env = {"PATH": str(tools), "HOMER_UI_DEVICE": PHONE.lower(), "HOMER_UI_IPAD": TABLET,
                    "HOMER_BUILD_ROOT": str(self.root / "local build")}
        (self.root / "scripts").mkdir()
        for item in ("ios_move.py", "ios_pair.py", "ios-rehearse.sh"):
            shutil.copyfile(pair.ROOT / "scripts" / item, self.root / "scripts" / item)
        ios = self.root / "ios"
        for folder in ("Homer", "HomerUITests", "Config"):
            (ios / folder).mkdir(parents=True)
        for package in ("HomerContracts", "HomerData", "HomerDomain", "HomerGateway"):
            base = ios / "Packages" / package
            (base / "Sources").mkdir(parents=True)
            (base / "Package.swift").write_text("// Example")
        self.view = ios / "Homer/View.swift"
        self.view.write_text("// First")
        (ios / "project.yml").write_text("example")
        (ios / "HomerUITests/HomerUITests.swift").write_text(TEXT)
        self.local = ios / "Config/Secrets.xcconfig"
        self.local.with_name("Secrets.example.xcconfig").write_text("placeholder")
        (self.root / "inventory").write_text(json.dumps(inventory()))
        for role in pair.ROLES:
            (self.root / (role + ".json")).write_text(json.dumps(sample(role)[0]))

    def command(self, *args, status=0):
        path = self.root / "calls"
        if path.exists():
            path.unlink()
        cmd = ([sys.executable, "-B", "scripts/ios_pair.py"] if args[0] == "check"
               else ["/bin/bash", "scripts/ios-rehearse.sh"])
        result = subprocess.run([*cmd, *args], cwd=self.root, env=self.env, capture_output=True,
                                text=True, timeout=30)
        self.assertEqual(result.returncode, status, result.stderr + result.stdout)
        self.calls = [json.loads(row) for row in path.read_text().splitlines()] if path.exists() else []
        return result.stdout

    def test_preview_and_incomplete_or_swapped_selection_cannot_launch(self):
        preview = self.command("pair-list")
        self.assertEqual(preview.count(ios_move.PREFIX), 184)
        self.assertFalse(self.calls)
        for uid in ("", "invalid", PHONE.lower()):
            self.env["HOMER_UI_IPAD"] = uid
            self.command("pair", status=1)
            self.assertFalse(self.calls)
        self.env.update(HOMER_UI_IPAD=PHONE, HOMER_UI_DEVICE=TABLET)
        self.command("pair", status=1)
        self.assertEqual([cmd[0] for cmd in self.calls], ["xcrun"])
        self.assertFalse(self.local.exists())

    def test_one_job_two_private_bundles_and_review_without_simulator_access(self):
        self.local.write_text("kept")
        self.command("pair")
        self.assertEqual([args[0] for args in self.calls],
                         ["xcrun", "xcodegen", "xcodebuild", "xcodebuild", "xcrun", "xcrun"])
        builds = self.calls[2:4]
        for (role, uid), cmd in zip(IDS.items(), builds):
            self.assertEqual(cmd[1], "test")
            self.assertEqual(cmd[cmd.index("-scheme") + 1], "HomerRehearsal")
            self.assertEqual(cmd[cmd.index("-destination") + 1], "platform=iOS Simulator,id=" + uid)
            self.assertEqual(cmd[cmd.index("-jobs") + 1], "1")
            self.assertEqual(cmd[cmd.index("-parallel-testing-enabled") + 1], "NO")
            self.assertEqual([arg for arg in cmd if arg.startswith("-only-testing:")],
                             ["-only-testing:" + ios_move.PREFIX + name for name in GROUPS[role]])
            self.assertIn("HOMER_CLOUDKIT_FLAG=", cmd)
            self.assertIn("DEVELOPMENT_TEAM=", cmd)
            bundle = Path(cmd[cmd.index("-resultBundlePath") + 1])
            expected = Path(self.env["HOMER_BUILD_ROOT"]).resolve(strict=True) / "rehearsal"
            self.assertEqual(bundle.resolve(strict=True).parent.parent, expected)
            self.assertEqual(bundle.name, f"{role}.xcresult")
        folder = Path(builds[0][builds[0].index("-resultBundlePath") + 1]).parent
        original = (folder / "pair.json").read_bytes()
        self.assertNotIn("kept", original.decode())
        self.assertIn("183 iPhone and 1 iPad", self.command("check", folder))
        self.assertEqual([cmd[:2] for cmd in self.calls], [["xcrun", "xcresulttool"]] * 2)
        self.command("pair")
        self.assertEqual(len(list(self.root.rglob("pair.json"))), 2)
        self.assertEqual((folder / "pair.json").read_bytes(), original)
        self.assertEqual(self.local.read_text(), "kept")
        self.view.write_text("// Changed")
        self.command("check", folder, status=1)
        self.assertFalse(self.calls)
        self.view.write_text("// First")
        report = folder / "iPad.xcresult/tree"
        raw = json.loads(report.read_text())
        raw["testNodes"][0]["durationInSeconds"] = 10
        report.write_text(json.dumps(raw))
        self.command("check", folder, status=1)
        self.assertEqual((folder / "pair.json").read_bytes(), original)

    def test_failed_build_or_incomplete_result_cannot_create_a_pass_record(self):
        for role in pair.ROLES:
            self.env["FAIL"] = role
            self.command("pair", status=65)
            self.assertEqual(sum(c[0] == "xcodebuild" for c in self.calls), 1 if role == "iPhone" else 2)
            self.assertFalse(list(self.root.rglob("pair.json")))
        del self.env["FAIL"]
        report, cases = sample("iPad")
        cases[0]["result"] = "Skipped"
        (self.root / "iPad.json").write_text(json.dumps(report))
        self.command("pair", status=1)
        self.assertFalse(list(self.root.rglob("pair.json")))
        self.assertEqual(self.local.read_text(), "placeholder")


if __name__ == "__main__":
    unittest.main()
