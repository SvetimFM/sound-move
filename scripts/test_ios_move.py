"""Exercise the short UI run's selection and reporting without opening Xcode."""

from __future__ import annotations

import contextlib
import io
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

import ios_move as run


def rehearsal():
    """A synthetic xcresulttool tree, never evidence of an actual phone run."""
    cases = [
        {
            "nodeType": "Test Case",
            "nodeIdentifier": f"HomerUITests/{name}()",
            "name": name + "()",
            "result": "Passed",
        }
        for _, _, name in run.CHECKS
    ]
    suite = {"nodeType": "Test Suite", "name": "HomerUITests", "children": cases}
    bundle = {"nodeType": "UI test bundle", "name": "HomerUITests", "children": [suite]}
    report = {
        "devices": [{
            "deviceId": "example", "deviceName": "Example", "modelName": "iPhone",
            "architecture": "arm64", "platform": "iOS Simulator", "osVersion": "26.0",
        }],
        "testPlanConfigurations": [{"configurationId": "sample", "configurationName": "Default"}],
        "testNodes": [{"nodeType": "Test Plan", "name": "HomerRehearsal", "children": [bundle]}],
    }
    return report, bundle, cases


class Selection(unittest.TestCase):
    def test_first_ten_criteria_select_twelve_real_methods(self):
        text = run.SOURCE.read_text()
        names = run.selectors(text)
        self.assertEqual(len(set(names)), 12)
        self.assertEqual({bar for bar, _, _ in run.CHECKS}, {f"B{i}" for i in range(1, 11)})
        self.assertTrue(all(name.startswith("HomerUITests/HomerUITests/test") for name in names))
        for _, _, method in run.CHECKS:
            with self.assertRaises(ValueError):
                run.selectors(text.replace("func " + method, "func renamed"))
            with self.assertRaises(ValueError):
                run.selectors(text + f"\n    func {method}() {{}}\n")

    def test_result_order_and_optional_parentheses(self):
        report, bundle, cases = rehearsal()
        cases.reverse()
        cases[1]["children"] = [{"nodeType": "Test Case Run", "name": "Once", "result": "Passed"}]
        cases[0]["nodeIdentifier"] = "HomerUITests/" + cases[0]["nodeIdentifier"].removesuffix("()")
        bundle["name"] += ".xctest"
        with contextlib.redirect_stdout(io.StringIO()) as output:
            self.assertTrue(run.summarize(report))
        self.assertEqual(output.getvalue().count("Passed"), 12)

    def test_every_result_is_required(self):
        for change in ("Failed", "Skipped", "Expected Failure", "unknown", "", None, "Missing"):
            for at in range(len(run.CHECKS)):
                report, _, cases = rehearsal()
                if change == "Missing":
                    del cases[at]
                else:
                    cases[at]["result"] = change
                with contextlib.redirect_stdout(io.StringIO()):
                    self.assertFalse(run.summarize(report))
        report, _, cases = rehearsal()
        cases.clear()
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertFalse(run.summarize(report))

    def test_cases_cannot_be_split_between_reports_or_hidden_inside_another_case(self):
        for kind in ("split", "nested", "empty destination", "invalid attempt", "other type"):
            report, bundle, cases = rehearsal()
            if kind == "split":
                report["testNodes"].append({**bundle, "children": [cases.pop()]})
            elif kind == "nested":
                cases[0]["children"] = [cases.pop()]
            elif kind == "empty destination":
                report["devices"] = [{}]
            elif kind == "invalid attempt":
                cases[0]["children"] = [{"name": "Attempt", "nodeType": "Test Case Run"}]
            elif kind == "other type":
                report["testNodes"].append({"name": "Other", "nodeType": "Different format"})
            with self.subTest(kind=kind), self.assertRaises(ValueError):
                run.results(report)

    def test_repeat_other_targets_extra_tests_or_conflicting_run(self):
        for action in (
            lambda r, b, c: c.append(c[0]),
            lambda r, b, c: c[0].update(nodeIdentifier="AnotherClass/testMissingThenRecovered()"),
            lambda r, b, c: c.append({**c[0], "nodeIdentifier": "HomerUITests/testOther()"}),
            lambda r, b, c: c[0].pop("nodeIdentifier"),
            lambda r, b, c: b.update(nodeType="Unit test bundle"),
            lambda r, b, c: b.update(name="OtherUITests"),
            lambda r, b, c: r["devices"].append(r["devices"][0]),
            lambda r, b, c: r["testNodes"][0].update(result="Failed"),
            lambda r, b, c: c[0].update(children=[{"name": "attempt", "nodeType": "Test Case Run", "result": "Failed"}]),
            lambda r, b, c: c[1].update(children=[
                {"nodeType": "Test Case Run", "name": "First", "result": "Passed"},
                {"nodeType": "Test Case Run", "name": "Again", "result": "Passed"},
            ]),
            lambda r, b, c: c[-1].update(children=[{"name": "reason", "nodeType": "Skip Message"}]),
        ):
            report, bundle, cases = rehearsal()
            action(report, bundle, cases)
            with self.assertRaises(ValueError):
                run.results(report)
        for bad in (None, [], {}, {"testNodes": "invalid"}, {"devices": [{}], "testNodes": [1]}):
            with self.assertRaises(ValueError):
                run.results(bad)


class Launcher(unittest.TestCase):
    """Use an isolated copy with local stand-ins for all three Apple build commands."""

    def setUp(self):
        workspace = tempfile.TemporaryDirectory()
        self.addCleanup(workspace.cleanup)
        self.root = Path(workspace.name) / "space in path"
        tools = self.root / "tools"
        tools.mkdir(parents=True)
        self.entry = self.root / "scripts/ios-rehearse.sh"
        self.entry.parent.mkdir()
        scripts = Path(__file__).resolve().parent
        for path in (self.entry, self.entry.with_name("ios_move.py")):
            shutil.copyfile(scripts / path.name, path)
        source = self.root / "ios/HomerUITests/HomerUITests.swift"
        source.parent.mkdir(parents=True)
        shutil.copyfile(run.SOURCE, source)
        self.config = self.root / "ios/Config/Secrets.xcconfig"
        self.config.parent.mkdir()
        self.config.with_name("Secrets.example.xcconfig").write_text("practice")
        self.report, _, self.cases = rehearsal()
        self.device = "AAAAAAAA-0000-1111-2222-BBBBBBBBBBBB"
        self.env = {
            "PATH": str(tools) + os.pathsep + os.environ["PATH"],
            "HOMER_BUILD_ROOT": str(self.root / "recorded build"),
            "HOMER_UI_DEVICE": self.device,
        }
        for name, stub in {
            "xcodegen": 'touch generated',
            "xcodebuild": r"""
printf '%s\n' "$@" > invocation
while (($#)); do
  if [[ "$1" == "-resultBundlePath" ]]; then mkdir -p "$2"; fi
  shift
done
exit "$BUILD_STATUS"
""",
            "xcrun": r"""
[[ "$1" == "xcresulttool" && "$2 $3 $4" == "get test-results tests" ]]
[[ "$5" == "--path" && -d "$6" && "$7" == "--compact" ]]
cat example.json
""",
        }.items():
            command = tools / name
            command.write_text("#!/bin/bash\nset -eu\n" + stub)
            command.chmod(0o700)
            self.assertEqual(shutil.which(name, path=self.env["PATH"]), str(command))

    def launch(self, mode, expected=0, status=0):
        (self.root / "example.json").write_text(json.dumps(self.report))
        result = subprocess.run(
            ["/bin/bash", str(self.entry), mode], cwd=self.root, capture_output=True, text=True,
            env={**self.env, "BUILD_STATUS": str(status)}, timeout=20,
        )
        self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
        if (self.root / "invocation").exists():
            return (self.root / "invocation").read_text().splitlines()
        return []

    def test_preview_and_invalid_device_never_start_a_build(self):
        self.assertEqual(self.launch("move-list"), [])
        self.env["HOMER_UI_DEVICE"] = "invalid"
        self.assertEqual(self.launch("move", expected=2), [])
        self.assertFalse((self.root / "generated").exists())
        self.assertFalse(self.config.exists())

    def test_short_run_is_serial_isolated_and_preserves_config(self):
        self.config.write_text("local example")
        args = self.launch("move")
        self.assertEqual(args[0], "test")
        self.assertEqual(args[args.index("-scheme") + 1], "HomerRehearsal")
        self.assertIn(f"platform=iOS Simulator,id={self.device}", args)
        self.assertEqual(args[args.index("-parallel-testing-enabled") + 1], "NO")
        self.assertEqual(args[args.index("-jobs") + 1], "1")
        self.assertIn("HOMER_CLOUDKIT_FLAG=", args)
        self.assertEqual([arg for arg in args if arg.startswith("-only-testing:")],
                         ["-only-testing:" + s for s in run.selectors(run.SOURCE.read_text())])
        bundle = args[args.index("-resultBundlePath") + 1]
        self.assertTrue(Path(bundle).is_relative_to(self.env["HOMER_BUILD_ROOT"]))
        self.assertNotIn(bundle, self.launch("move", status=65, expected=65))
        self.cases.pop()
        self.launch("move", expected=1)
        self.assertEqual(self.config.read_text(), "local example")

    def test_full_run_and_generic_build_keep_their_previous_scope(self):
        for name in ("test", "build-for-testing"):
            args = self.launch(name)
            self.assertEqual(args[0], name)
            self.assertFalse(any(arg.startswith("-only-testing") for arg in args))
            self.assertNotIn("-resultBundlePath", args)
            self.assertEqual(args[args.index("-parallel-testing-enabled") + 1], "NO")
        self.assertIn("generic/platform=iOS Simulator", args)


if __name__ == "__main__":
    unittest.main()
