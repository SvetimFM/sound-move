"""Record or review a serial rehearsal on two explicitly selected spare simulators."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

import ios_move

ROOT = Path(__file__).resolve().parents[1]
TABLET = "testTabletMovementBetweenLandscapeAndPortraitKeepsTheCurrentMove"
ROLES = ("iPhone", "iPad")
UUID = re.compile(r"[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}", re.I)


def plan(source: str) -> dict[str, list[str]]:
    """One destination per method, including the tablet exercise that would skip on a phone."""
    text = "\n".join(line for line in source.splitlines() if not line.lstrip().startswith("//"))
    ios_move.selectors(text)
    pattern = r"^    func (test\w+)\(\) (?:throws )?\{"
    methods = re.findall(pattern, text, re.MULTILINE)
    if len(set(methods)) != len(methods) or len(methods) != len(re.findall(r"\bfunc\s+test\w+\s*\(", text)):
        raise ValueError("Check UI declarations for duplicate or unsupported methods.")
    # Refuse to silently put another device-specific case on the phone.
    if TABLET not in methods or len(re.findall(r"\bXCTSkip\w*\b", text)) != 1:
        raise ValueError("Review the tablet test and all conditional skips.")
    tablet = text.split("func " + TABLET + "()", 1)[1].split("\n    }", 1)[0]
    if "userInterfaceIdiom == .pad" not in tablet or "throw XCTSkip(" not in tablet:
        raise ValueError("Review the tablet idiom check before assigning the two groups.")
    return {"iPhone": [name for name in methods if name != TABLET], "iPad": [TABLET]}


def devices(phone: str | None, tablet: str | None) -> dict[str, str]:
    if (not all(isinstance(uid, str) and UUID.fullmatch(uid) for uid in (phone, tablet))
            or phone.upper() == tablet.upper()):
        raise ValueError("Set HOMER_UI_DEVICE and HOMER_UI_IPAD to two different spare simulator UDIDs.")
    return dict(zip(ROLES, [phone.upper(), tablet.upper()]))


def available(inventory: dict, selected: dict[str, str]) -> None:
    """Use the simulator type, even when the owner gave the simulator a different name."""
    entries = inventory.get("devices", {}) if isinstance(inventory, dict) else {}
    if not isinstance(entries, dict):
        raise ValueError("Missing simulator list.")
    for role, uid in selected.items():
        matches = []
        for platform, rows in entries.items():
            version = re.search(r"\.iOS-(\d+)-", platform)
            if not version or int(version[1]) < 26 or not isinstance(rows, list):
                continue
            matches.extend(row for row in rows if isinstance(row, dict)
                           and str(row.get("udid")).upper() == uid)
        if (len(matches) != 1 or matches[0].get("isAvailable") is not True
                or not str(matches[0].get("deviceTypeIdentifier")).startswith(
                    "com.apple.CoreSimulator.SimDeviceType." + role + "-")):
            raise ValueError(f"Check the selected {role} simulator. Use an available iOS 26+ {role}.")


def source_digest() -> str:
    """Catch changed local sources between the two runs or when revisiting the results."""
    ios = ROOT / "ios"
    paths = [ios / "project.yml", ROOT / "scripts/ios_pair.py", ROOT / "scripts/ios_move.py"]
    folders = [ios / "Homer", ios / "HomerUITests"]
    for name in ("HomerContracts", "HomerData", "HomerDomain", "HomerGateway"):
        folder = ios / "Packages" / name
        paths.append(folder / "Package.swift")
        paths.extend(folder.glob("Package.resolved"))
        folders.append(folder / "Sources")
    for folder in folders:
        if not folder.is_dir():
            raise ValueError("Missing rehearsal source directory.")
        paths.extend(p for p in folder.rglob("*") if p.is_file()
                     and all(not part.startswith(".") for part in p.relative_to(folder).parts))
    digest = hashlib.sha256()
    for path in sorted(paths):
        digest.update(path.relative_to(ROOT).as_posix().encode() + b"\0")
        digest.update(hashlib.sha256(path.read_bytes()).digest())
    return digest.hexdigest()


def check_tree(report: dict, role: str, uid: str, methods: list[str]) -> str:
    seen = ios_move.results(report, set(methods))
    device = report["devices"][0]
    major = device["osVersion"].partition(".")[0]
    if (device["deviceId"].upper() != uid or not device["modelName"].startswith(role)
            or not major.isdecimal() or int(major) < 26):
        raise ValueError(f"The {role} report does not match its selected iOS 26+ destination.")
    issues = [(name, seen.get(name, "Missing")) for name in methods if seen.get(name) != "Passed"]
    if issues:
        for name, outcome in issues:
            print(f"{role} · {outcome} · {name}", file=sys.stderr)
        raise ValueError(f"{role} needs review for {len(issues)} of {len(methods)} tests.")
    # Report identity for this local record. Reformatting the same JSON is harmless.
    return hashlib.sha256(json.dumps(report, sort_keys=True).encode()).hexdigest()


def review(folder: Path, groups: dict[str, list[str]], selected: dict[str, str], source: str) -> dict:
    reports = {}
    for role, methods in groups.items():
        bundle = (folder / f"{role}.xcresult").resolve(strict=True)
        if not bundle.is_dir() or bundle.parent != folder:
            raise ValueError(f"Use the {role} result bundle in this pair directory.")
        raw = subprocess.check_output([
            "xcrun", "xcresulttool", "get", "test-results", "tests", "--path", str(bundle), "--compact",
        ])
        reports[role] = check_tree(json.loads(raw), role, selected[role], methods)
    if source != source_digest():
        raise ValueError("The rehearsal sources changed. Check both destinations on the same revision.")
    return {"devices": selected, "source": source, "reports": reports}


def launch(groups: dict[str, list[str]], selected: dict[str, str], source: str) -> Path:
    raw = subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"])
    available(json.loads(raw), selected)
    settings = ROOT / "ios/Config/Secrets.xcconfig"
    if not settings.exists():
        sample = settings.with_name("Secrets.example.xcconfig").read_bytes()
        with settings.open("xb") as new:
            new.write(sample)
    subprocess.run(["xcodegen", "generate", "--spec", "ios/project.yml"], cwd=ROOT, check=True)
    base = os.environ.get("HOMER_BUILD_ROOT") or ROOT / "ios/.derived-data"
    derived = Path(base).resolve() / "rehearsal"
    derived.mkdir(parents=True, exist_ok=True)
    folder = Path(tempfile.mkdtemp(prefix="pair.", dir=derived))
    print(f"Private rehearsal results will be in {folder}", flush=True)
    for role, methods in groups.items():
        if source != source_digest():
            raise ValueError("The local sources changed before the next rehearsal.")
        print(f"Starting {len(methods)} tests on the selected {role}.", flush=True)
        subprocess.run([
            "xcodebuild", "test", "-project", "ios/Homer.xcodeproj", "-scheme", "HomerRehearsal",
            "-configuration", "Debug", "-derivedDataPath", str(derived),
            "-destination", "platform=iOS Simulator,id=" + selected[role],
            "-jobs", "1", "-parallel-testing-enabled", "NO", "-maximum-parallel-testing-workers", "1",
            "-resultBundlePath", str(folder / f"{role}.xcresult"),
            *("-only-testing:" + ios_move.PREFIX + name for name in methods),
            "HOMER_CLOUDKIT_FLAG=", "DEVELOPMENT_TEAM=", "CODE_SIGN_IDENTITY=-",
        ], cwd=ROOT, check=True)
    record = review(folder, groups, selected, source)
    with (folder / "pair.json").open("x", encoding="utf-8") as out:
        json.dump(record, out, indent=2)
        out.write("\n")
    return folder


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_subparsers(dest="action", required=True)
    actions.add_parser("list", help="Print both groups without using simulator services.")
    actions.add_parser("run", help="Run on the two selected devices and check both bundles.")
    check = actions.add_parser("check", help="Review the two bundles and private record again.")
    check.add_argument("directory", type=Path)
    args = parser.parse_args()
    try:
        groups = plan(ios_move.SOURCE.read_text(encoding="utf-8"))
        if args.action == "list":
            for role, methods in groups.items():
                print(f"{role} · {len(methods)} tests")
                for method in methods:
                    print(ios_move.PREFIX + method)
            return 0
        if args.action == "run":
            selected = devices(os.environ.get("HOMER_UI_DEVICE"), os.environ.get("HOMER_UI_IPAD"))
            folder = launch(groups, selected, source_digest())
        else:
            folder = args.directory.resolve(strict=True)
            saved = json.loads((folder / "pair.json").read_text(encoding="utf-8"))
            if not isinstance(saved, dict) or not isinstance(saved.get("devices"), dict):
                raise ValueError("Missing the two recorded simulator destinations.")
            selected = devices(*(saved["devices"].get(role) for role in ROLES))
            source = source_digest()
            if saved.get("source") != source or saved != review(folder, groups, selected, source):
                raise ValueError("The current sources or results differ from the recorded pair.")
        print(f"Verified {len(groups['iPhone'])} iPhone and {len(groups['iPad'])} iPad passes in {folder}.")
    except subprocess.CalledProcessError as error:
        print(f"Rehearsal stopped at {error.cmd[0]} with status {error.returncode}.", file=sys.stderr)
        return error.returncode if error.returncode > 0 else 1
    except (OSError, ValueError) as error:
        print(f"Rehearsal stopped. {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
