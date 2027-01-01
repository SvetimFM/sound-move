#!/usr/bin/env python3
"""Check the offline guide and shared data with the standard libraries of Python and Node.

Run from a checkout or an extracted source archive. Never open a personal move.
All generated outputs and the fictional calendar are confined to a fresh directory.
"""

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
PYTHON = (sys.executable, "-B")
GUIDE = "Homer Seattle.html"
KIT = "Homer Seattle.zip"
PAGES = {
    GUIDE: ("kit/build.mjs",),
    "King County cleanout.html": ("kit/build-cleanout.mjs", "en"),
    "Residuos en King County.html": ("kit/build-cleanout.mjs", "es"),
    "Rent help - Seattle and King County.html": ("kit/build-housing.mjs",),
}


def run(*command, capture=False, cwd=ROOT):
    # A shell set up for a live phone-to-browser test must never redirect
    # this check to an outside file or directory.
    env = {k: v for k, v in os.environ.items() if not k.startswith("HOMER_TEST_")}
    env.pop("NODE_PATH", None)
    return subprocess.run(command, cwd=cwd, check=True, env=env,
                          stdout=subprocess.PIPE if capture else None).stdout


def same(path, actual, *, json_values=False):
    expected = path.read_bytes()
    if json_values:
        # The JSON formatter can change the indentation. Keep numeric types,
        # array order, object keys and values. Don't equate True and 1.
        expected = json.dumps(json.loads(expected))
        actual = json.dumps(json.loads(actual))
    if actual != expected:
        raise ValueError(f"Rebuild differs from {path}")


def definitions(tmp):
    # Run the real entry points. Copy only inputs. A missing generator output
    # must never pass by falling back to a committed or previously built file.
    print("Rebuilding Swift and TypeScript definitions from the guide", flush=True)
    kit = tmp / "kit"
    (kit / "src").mkdir(parents=True)
    for module in (ROOT / "kit/src").glob("*.mjs"):
        shutil.copyfile(module, kit / "src" / module.name)
    for module in (ROOT / "kit").glob("make-*.mjs"):
        shutil.copyfile(module, kit / module.name)
    for folder in ["ios/Packages/HomerDomain/Sources/HomerDomain",
                   "packages/ai/src", "schemas/vectors"]:
        (tmp / folder).mkdir(parents=True)
    outputs = set()
    for generator in sorted(kit.glob("make-*.mjs")):
        if generator.name == "make-bilingual.mjs":  # shared formatting functions
            continue
        run("node", generator, cwd=tmp)
        added = {path for path in tmp.rglob("*") if path.is_file()
                 and kit not in path.parents} - outputs
        if not added:
            raise ValueError(f"No new output from {generator.name}")
        outputs.update(added)
    if not outputs:
        raise ValueError("No guide generators found")
    for path in sorted(outputs):
        same(ROOT / path.relative_to(tmp), path.read_bytes())
    run("node", "scripts/quote-numbers.mjs", "--check")
    print(f"Matched {len(outputs)} outputs and the three quote readers", flush=True)


def examples(tmp):
    print("Replaying independent examples and a fictional browser calendar", flush=True)
    (tmp / "scripts").mkdir(parents=True)
    (tmp / "schemas/vectors").mkdir(parents=True)
    for script, file, args in [
        ("crew", "crew-time", ["--write"]),
        ("curb", "seattle-curb", []),
        ("hour", "hourly-recording", ["--write"]),
        ("protection", "one-article", []),
    ]:
        source = Path(f"scripts/{script}-vectors.py")
        output = Path(f"schemas/vectors/{file}.json")
        shutil.copyfile(ROOT / source, tmp / source)
        run(*PYTHON, source, *args, cwd=tmp)
        same(ROOT / output, (tmp / output).read_bytes(), json_values=True)
    for script, name in [("copy", "SeattleProtectedCopy"), ("list", "SeattleProtectedList")]:
        data = run("node", f"scripts/protected-{script}-fixture.mjs", capture=True)
        same(ROOT / "schemas/fixtures" / name / "known.json", data)
    calendar = tmp / "browser.ics"
    calendar.write_bytes(run("node", "scripts/calendar-snapshot.mjs", capture=True))
    run(*PYTHON, "scripts/check-calendar.py", calendar)


def public_files(tmp, compare):
    print("Building blank pages and checking the distribution", flush=True)
    for name, (script, *args) in PAGES.items():
        destination = tmp / name
        run("node", script, destination, *args, capture=True)
        data = destination.read_bytes()
        if compare is not None:
            same(compare / name, data)
        print(f"{hashlib.sha256(data).hexdigest()}  {name}", flush=True)
    run(*PYTHON, "kit/test_distribute.py")
    run(*PYTHON, "kit/distribute.py", tmp / KIT)
    if compare is not None:
        # Check each archived file and its metadata. zlib versions may differ.
        run(*PYTHON, "kit/distribute.py", "--check", compare / KIT)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compare", type=Path, metavar="DIRECTORY",
                        help="Also check all four standalone pages and the blank ZIP in this folder")
    args = parser.parse_args()
    compare = args.compare.resolve() if args.compare else None
    run("node", "-e", "if (parseInt(process.versions.node) < 24) throw Error('Use Node 24 or newer')")
    run(*PYTHON, "scripts/check-acceptance.py")
    run(*PYTHON, "scripts/test_acceptance.py")
    with TemporaryDirectory(prefix="homer-review-") as directory:
        # Node resolves the main module through symlinks (notably /var on macOS).
        tmp = Path(directory).resolve()
        definitions(tmp / "shared")
        examples(tmp / "examples")
        public_files(tmp, compare)
        run(*PYTHON, "scripts/check-guide-controls.py")
        tests = sorted((ROOT / "kit/test").glob("*.test.mjs"))
        if not tests:
            raise ValueError("No guide tests found")
        print(f"Running {len(tests)} test files one at a time", flush=True)
        report = run("node", "--test", "--test-concurrency=1",
                     "--test-reporter=spec", *tests, capture=True)
        # Keep a full failure report and a short successful summary.
        for line in report.decode("utf-8", errors="replace").splitlines()[-8:]:
            print(line)
    print("Offline checks passed. Device, browser interaction and agency content reviews are separate.")


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        if error.stdout:
            sys.stderr.buffer.write(error.stdout)
        sys.exit(f"Seattle check stopped at {error.cmd[1]}. Exit status {error.returncode}.")
    except (OSError, ValueError) as error:
        sys.exit(f"Seattle check stopped. {error}")
