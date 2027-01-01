"""Build only the blank private review materials in a fresh directory. No personal inputs."""
from __future__ import annotations

import argparse
import hashlib
import json
from io import BytesIO
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

if __package__:
    from . import community, facilitator, owner_book as book, tester_pack
else:
    import community
    import facilitator
    import owner_book as book
    import tester_pack

ROOT = book.ROOT
HERE = ROOT / "scripts" / "pilot"
OWNER = "pilot/Owner/"
GUIDE = "pilot/Seattle - offers/"
HANDOFF = OWNER + "Check a ZIP.html"
TRIAL = OWNER + "Scanner trials.html"
LOCAL = OWNER + "Camera Check trials.html"
SCANS = "pdf/Homer - practice scans.pdf"
SHEET = "pdf/" + community.PDF_NAME
LARGE = "pdf/" + community.LARGE_NAME
WORKSHOP = "pilot/Before loading - review copies.zip"
TESTER = "pilot/" + tester_pack.NAME
GUIDE_ZIP = GUIDE + "Homer Seattle.zip"
CHOICES = (WORKSHOP, TESTER, GUIDE_ZIP)
PACKAGE = "Homer - private review.zip"
MANIFEST = "Contents.sha256"
PREFIX = "Homer private review/"
BUILDS = {
    "Homer Seattle.html": ("build.mjs",),
    "King County cleanout.html": ("build-cleanout.mjs", "en"),
    "Residuos en King County.html": ("build-cleanout.mjs", "es"),
    "Rent help - Seattle and King County.html": ("build-housing.mjs",),
}


def expected():
    return {
        book.HOME, *book.first_use.expected(),
        *[book.BOOK + file for file, _ in book.GUIDES.values()],
        *[book.BOOK + file for file in ("Listing.html", "Homer.png", "Homer-Dark.png", "publisher.example.json")],
        OWNER + "Pages/policy.html", OWNER + "Pages/support.html", TRIAL, LOCAL,
        *[GUIDE + file for file in BUILDS], GUIDE_ZIP, HANDOFF,
        SCANS, SHEET, LARGE, WORKSHOP, TESTER,
        "pilot/Workshop/" + community.WEB_NAME, "pilot/Workshop/Practice-en.txt", "pilot/Workshop/Practice-es.txt",
        "pilot/Host/" + facilitator.WEB, "pilot/Host/Host-en.txt", "pilot/Host/Host-es.txt",
    }


def assemble(tree: Path, printer: str):
    book.write(tree)
    book.pages.write(tree / OWNER / "Pages")
    subprocess.run(["node", HERE / "scan_log.mjs", tree / TRIAL], check=True)
    subprocess.run(["node", HERE / "scan_log.mjs", tree / LOCAL, "--camera-check"], check=True)
    subprocess.run([printer, "-B", HERE / "print_pack.py", tree / "pdf"], check=True)
    subprocess.run([printer, "-B", HERE / "tester_pack.py", tree / TESTER], check=True)
    subprocess.run([printer, "-B", HERE / "community.py", tree / "pilot/Workshop", "--pdf", tree / "pdf"], check=True)
    subprocess.run([printer, "-B", HERE / "facilitator.py", tree / "pilot/Host"], check=True)
    subprocess.run([printer, "-B", HERE / "facilitator.py", "--zip", tree / WORKSHOP], check=True)
    (tree / GUIDE).mkdir()
    for name, (builder, *options) in BUILDS.items():
        subprocess.run(["node", ROOT / "kit" / builder, tree / GUIDE / name, *options], check=True)
    subprocess.run([sys.executable, "-B", ROOT / "kit/distribute.py", tree / GUIDE_ZIP], check=True)
    # Bind only the three portable copies. The outer ZIP, drafts, receipts
    # and physical-device project never become options on the checker.
    with (tree / HANDOFF).open("xb") as target:
        target.write(handoff({key: (tree / key).read_bytes() for key in CHOICES}))


def handoff(blobs):
    entries = [{"name": Path(key).name, "size": len(blobs[key]),
                "sha256": hashlib.sha256(blobs[key]).hexdigest()} for key in CHOICES]
    return subprocess.check_output(["node", HERE / "handoff.mjs"], input=json.dumps(entries).encode())


def check_guide(blobs):
    # Use the same public-file review as the independent kit. A matching
    # HTML member and file count alone say nothing about the other five.
    with TemporaryDirectory() as temp:
        copy = Path(temp) / Path(GUIDE_ZIP).name
        copy.write_bytes(blobs[GUIDE_ZIP])
        check = subprocess.run([sys.executable, "-B", ROOT / "kit/distribute.py", "--check", copy],
                               capture_output=True, timeout=90)
        if check.returncode:
            raise ValueError("Check the six original Seattle guide files and ZIP metadata.")
    with ZipFile(BytesIO(blobs[GUIDE_ZIP])) as archive:
        if archive.read("Homer Seattle/Homer Seattle.html") != blobs[GUIDE + "Homer Seattle.html"]:
            raise ValueError("The guide ZIP does not match its page.")


def check_tester(blobs):
    if blobs[TESTER] != tester_pack.package(blobs[SCANS]):
        raise ValueError("Use the original test move ZIP with only the three blank files.")


def check_workshop(blobs):
    # A matching count alone would allow a stray note in place of the cover.
    parts = facilitator.review_parts(blobs[SHEET], blobs[LARGE])
    with ZipFile(BytesIO(blobs[WORKSHOP])) as archive:
        if archive.comment or sorted(archive.namelist()) != sorted(parts):
            raise ValueError("Check the workshop ZIP members.")
        for name, data in parts.items():
            info = archive.getinfo(name)
            if info.comment or info.extra or info.file_size != len(data) or archive.read(name) != data:
                raise ValueError("A workshop ZIP entry changed.")
            if name.startswith("Host/"):
                outside = "pilot/" + name
            elif name.startswith("Participant/"):
                outside = ("pdf/" if name.endswith(".pdf") else "pilot/Workshop/") + Path(name).name
            else:
                continue
            if blobs[outside] != data:
                raise ValueError("A workshop copy outside the ZIP changed.")
    if blobs[WORKSHOP] != facilitator.review_file(blobs[SHEET], blobs[LARGE]):
        raise ValueError("Use the original workshop ZIP without other data.")


def contents(tree: Path):
    if tree.is_symlink():
        raise ValueError("Use an ordinary build directory.")
    nodes = list(tree.rglob("*"))
    if any(p.is_symlink() or not (p.is_dir() or p.is_file()) for p in nodes):
        raise ValueError("Unexpected path in the review copy.")
    actual = {p.relative_to(tree).as_posix() for p in nodes if p.is_file()}
    if actual != expected():
        raise ValueError("Build from source without added files.")
    blobs = {name: (tree / name).read_bytes() for name in sorted(expected())}
    if not all(blobs.values()):
        raise ValueError("A review file is empty.")
    # Re-render the known blank documents. The two HTML files can be
    # confused even with correct names, and a saved tab can hold notes.
    for name, subject in ((TRIAL, "homer"), (LOCAL, "camera")):
        clean = subprocess.check_output(
            ["node", "--input-type=module", "--eval",
             'import {build} from "./scan_log.mjs"; process.stdout.write(build(process.argv[1]))', subject],
            cwd=HERE)
        if blobs[name] != clean:
            raise ValueError("Use the original blank trial sheet for " + subject)
    book.first_use.check(blobs)
    check_tester(blobs)
    check_workshop(blobs)
    check_guide(blobs)
    if blobs[HANDOFF] != handoff(blobs):
        raise ValueError("The file checker does not match this packet.")
    return blobs


def manifest(blobs):
    return "".join(f"{hashlib.sha256(data).hexdigest()}  {name}\n" for name, data in sorted(blobs.items())).encode()


def pack(output: Path, printer: str):
    if output.exists() or output.is_symlink():
        raise ValueError("Choose a new destination for this review.")
    output.parent.mkdir(exist_ok=True, parents=True)
    with TemporaryDirectory(dir=output.parent) as temp:
        tree = Path(temp).resolve() / "fresh"
        assemble(tree, printer)
        blobs = contents(tree)
        blobs[MANIFEST] = manifest(blobs)
        archive_path = tree / PACKAGE
        with ZipFile(archive_path, "x") as archive:
            for name, data in blobs.items():
                info = ZipInfo(PREFIX + name, date_time=(2026, 12, 30, 0, 0, 0))
                info.external_attr = 0o100644 << 16
                archive.writestr(info, data, compress_type=ZIP_DEFLATED)
        with ZipFile(archive_path) as archive:
            if archive.testzip() or archive.namelist() != [PREFIX + key for key in blobs]:
                raise ValueError("Review archive integrity failed.")
            for name, data in blobs.items():
                if archive.read(PREFIX + name) != data:
                    raise ValueError("A packaged file differs from its source.")
        (tree / MANIFEST).write_bytes(blobs[MANIFEST])
        # Move the staged files only after checking all three inner archives.
        output.mkdir()
        for path in tree.iterdir():
            destination = output / path.name
            if destination.exists() or destination.is_symlink():
                raise ValueError("A destination appeared during the build.")
            path.rename(destination)
    print(f"{len(blobs) - 1} files and a checksum list verified. Internal use only.")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("output", type=Path)
    cli.add_argument("--print-python", default=sys.executable, help="Optional Python 3.10+ executable with ReportLab installed.")
    args = cli.parse_args()
    try:
        pack(args.output, args.print_python)
    except (ValueError, OSError, ImportError, subprocess.CalledProcessError) as e:
        cli.error(str(e))
