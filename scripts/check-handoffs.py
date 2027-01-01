#!/usr/bin/env python3
"""Rehearse file exchange between the Apple packages and the offline guide on a Mac.

Requires Swift 6.2 or newer, Node 24 or newer and pdftoppm. Use only
fictional test data in a fresh folder. No simulator, signing or gateway.
"""

import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
PYTHON = (sys.executable, "-B")


def run(*command, capture=False, merge=False, **variables):
    env = {k: v for k, v in os.environ.items() if not k.startswith("HOMER_TEST_")}
    env.update(variables)
    return subprocess.run(command, cwd=ROOT, check=True, env=env,
                          stderr=subprocess.STDOUT if merge else None,
                          stdout=subprocess.PIPE if capture else None).stdout


def swift_tests(package, pattern, flags, **variables):
    command = ["swift", "test", "--package-path", f"ios/Packages/{package}",
               "-j", "1", "--no-parallel", "--filter", pattern]
    build = os.environ.get("HOMER_BUILD_ROOT")
    if build:
        command.extend(["--scratch-path", Path(build) / "swiftpm" / package])
    command.extend(flags)
    # A mistyped filter can make SwiftPM succeed after running zero tests.
    result = run(*command, capture=True, merge=True, **variables)
    sys.stdout.buffer.write(result)
    sys.stdout.flush()
    if not all(name.encode() in result for name in pattern.split("|")):
        raise ValueError(f"Missing test output for {pattern}")
    return result


def check_receipts(result, files):
    # A Swift test can legitimately use a checked-in example when run on
    # its own. That must not make a fresh exchange pass without our files.
    prefix = b"Homer practice input "
    actual = [line for line in result.splitlines() if line.startswith(prefix)]
    expected = [
        prefix + role + b" " + hashlib.sha256(data).hexdigest().encode("ascii")
        for role, data in files
    ]
    if sorted(actual) != sorted(expected):
        raise ValueError("The Apple tests did not identify the exact inputs. Rebuild and check the test environment.")


def check_inputs(result, guide, delivery):
    check_receipts(result, [(b"guide", guide), (b"delivery", delivery)])


def check_list_receipt(protected, proof):
    if not protected or proof != hashlib.sha256(protected).hexdigest().encode("ascii"):
        raise ValueError("The guide did not identify the newly protected phone list")


def survey_exchange(folder, flags):
    print("Reviewing a supplied room and exporting only confirmed moving items", flush=True)
    outgoing, incoming = folder / "practice-survey.json", folder / "practice-survey-move.json"
    proof = folder / "survey-input.sha256"
    if outgoing.exists() or incoming.exists() or proof.exists():
        raise ValueError("The room exchange requires two new files")
    swift_tests("HomerData", "B3092ToB3095ReviewAndExportJustTheCheckedPieces", flags,
                HOMER_TEST_SURVEY_DIRECTORY=folder)
    if not outgoing.is_file() or incoming.exists() or proof.exists():
        raise ValueError("The Apple package must write just the reviewed room list")
    before = outgoing.read_bytes()
    print("Checking four chairs and 18 boxes against six chairs, a lamp and 34 planned boxes", flush=True)
    run("node", "--test", "--test-concurrency=1", "--test-name-pattern", "B3096",
        "kit/test/bundle.test.mjs", HOMER_TEST_SURVEY_DIRECTORY=folder)
    if not incoming.is_file() or outgoing.read_bytes() != before:
        raise ValueError("Expected a new guide copy and an unchanged list")
    check_list_receipt(before, proof.read_bytes())
    after = incoming.read_bytes()
    if not before or not after or before == after:
        raise ValueError("The room list and the whole move need separate contents")
    result = swift_tests("HomerData", "B3098ReopenAnEstimateForTheReviewedScanAsANewMove", flags,
                         HOMER_TEST_SURVEY_RETURN=incoming, HOMER_TEST_ACKNOWLEDGE="1")
    check_receipts(result, [(b"survey", after)])
    if incoming.read_bytes() != after or outgoing.read_bytes() != before:
        raise ValueError("The room import modified an input")
    print("Reopened both differences and the unchecked lamp without importing scan evidence.", flush=True)


def calendar_and_photos(folder, flags):
    print("Comparing the Apple and browser calendars", flush=True)
    swift_tests("HomerDomain", "CalendarRangesTests", flags, HOMER_TEST_CALENDAR=folder)
    calendar = folder / "guide.ics"
    calendar.write_bytes(run("node", "scripts/calendar-snapshot.mjs", capture=True))
    run(*PYTHON, "scripts/check-calendar.py", calendar, folder / "phone.ics")

    print("Checking synthetic photo pairs", flush=True)
    source = ROOT / "ios/Packages/HomerDomain/Sources/HomerDomain"
    program = folder / "photo-check"
    run("swiftc", "-O", "-j", "1", "-swift-version", "6", "-parse-as-library",
        source / "InspectionFocus.swift", source / "PhotoInspection.swift",
        "scripts/PhotoInspectionCheck.swift", "-o", program)
    run(program)


def lists_and_labels(folder, flags):
    print("Preparing an Apple inventory and printed carton labels", flush=True)
    swift_tests("HomerData", "PhoneListStorageTests|CrewHandoutPDFTests", flags,
                HOMER_TEST_LIST_DIRECTORY=folder, HOMER_TEST_BRIEFING=folder)
    run(*PYTHON, "scripts/check-carton-label.py", folder)

    print("Receiving the Apple list in the shipped script and returning a whole move", flush=True)
    if not (folder / "practice-apple.json").is_file():
        raise ValueError("The Apple package did not write its list")
    run("node", "--test", "--test-concurrency=1", "--test-name-pattern", "B1849",
        "kit/test/bundle.test.mjs", HOMER_TEST_LIST_DIRECTORY=folder)
    runs = []
    for suffix in ("", "-bytes"):
        copy = folder / f"practice-guide{suffix}.json"
        delivery = folder / f"practice-delivery{suffix}.json"
        if not copy.is_file() or delivery.exists():
            raise ValueError(f"Expected a fresh guide copy at {copy.name}")
        runs.append((copy, copy.read_bytes(), delivery))
    if runs[0][1] == runs[1][1]:
        raise ValueError("Expected two independently protected guide copies")
    print("Recording a payment, equal requests and a corrected delivery in each guide", flush=True)
    run("node", "--test", "--test-concurrency=1", "--test-name-pattern", "B2465",
        "kit/test/delivery-journey.test.mjs", HOMER_TEST_LIST_DIRECTORY=folder)
    if "--skip-build" not in flags:
        flags = [*flags, "--skip-build"]
    histories = set()
    for copy, before, delivery in runs:
        if not delivery.is_file():
            raise ValueError(f"Missing {delivery.name}")
        after = delivery.read_bytes()
        if not before or not after or after == before or copy.read_bytes() != before:
            raise ValueError("Expected two separate moves with the earlier copy intact")
        if after in histories:
            raise ValueError("Expected independent delivery copies")
        histories.add(after)
        print(f"Opening {copy.name} and {delivery.name} with the Apple importer", flush=True)
        result = swift_tests(
            "HomerData", "roundTripFromTheShippedGuide|deliveryRecordFromTheShippedGuide", flags,
            HOMER_TEST_LIST_RETURN=copy, HOMER_TEST_DELIVERY_RETURN=delivery, HOMER_TEST_ACKNOWLEDGE="1")
        check_inputs(result, before, after)
        print("Matched the Apple test inputs to these two new files.", flush=True)
        if copy.read_bytes() != before or delivery.read_bytes() != after:
            raise ValueError("The import modified a source file")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--skip-build", action="store_true",
                        help="Reuse the current Swift test binaries after running pnpm ios:test")
    parser.add_argument("--swift-arg", action="append", default=[], metavar="FLAG",
                        help="Forward a local build option, e.g. --swift-arg=--skip-update")
    args = parser.parse_args()
    flags = args.swift_arg
    if args.skip_build and "--skip-build" not in flags:
        flags.append("--skip-build")
    for program in ("swift", "swiftc", "node", "pdftoppm"):
        if not shutil.which(program):
            raise ValueError(f"Missing {program}")
    if "--skip-build" in flags:
        print("Reusing Swift test binaries. Only valid if built from this source.", flush=True)
    with TemporaryDirectory(prefix="homer-exchange-") as tmp:
        folder = Path(tmp).resolve()
        calendar_and_photos(folder, flags)
        lists_and_labels(folder, flags)
        survey_exchange(folder, flags if "--skip-build" in flags else [*flags, "--skip-build"])
    print("Calendar, synthetic photos, carton labels, protected list, delivery and room offer exchange passed.")


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        if error.stdout:
            sys.stderr.buffer.write(error.stdout)
        sys.exit(f"Handoff check stopped at {error.cmd[0]}. Exit status {error.returncode}.")
    except (ValueError, OSError) as error:
        sys.exit(f"Handoff check stopped. {error}")
