"""Build the public, offline Seattle kit from six named and checked inputs."""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import re
import subprocess
import tempfile
from io import BytesIO
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
FOLDER = "Homer Seattle/"
GUIDE = "Homer Seattle.html"
START = "Start here - Empieza aqui.txt"
# Reviewed public contact card and bilingual instructions. Recheck both
# agencies and languages when updating this value. See kit/README.md.
START_REVIEW = "15f9de23f5d725a183376f40d47f1b2e68ba7fb03e8ffaaa6d928294122deddb"
# Fix the ZIP paths here, even when a digest has its own reviewed source.
# The first two PDFs are blank fillable worksheets. The handouts have no fields.
PHONE = json.loads((HERE / "paper/phone-review.json").read_text())
PAPERS = {
    "EN": ("Homer Seattle - EN.pdf", "1a5a72e5f77377561be226e892b5b83e701c9291dc9ffd7c38475b1678ee3fd4"),
    "ES": ("Homer Seattle - ES.pdf", "54cd6ccfb8c2ceee22baa6c6670d1253a9710434c48ddf766061f1dba13f6583"),
    "phone": ("Moving day - Seattle.pdf", PHONE["sha256"]),
    "renter": ("Rent help - Seattle and King County.pdf",
               "7c0d6dd29bb3b1d97e7bc0512a115014a3756358f0b6888c463bf7a8040fb1ce"),
}
NAMES = (START, GUIDE, *(name for name, _ in PAPERS.values()))
STAMP = (1980, 1, 1, 0, 0, 0)


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def read_public() -> dict[str, bytes]:
    """Always rebuild the HTML. Never walk a working directory or export folder."""
    with tempfile.TemporaryDirectory(prefix="homer-blank-") as staging:
        page = Path(staging) / GUIDE
        subprocess.run(["node", str(HERE / "build.mjs"), str(page)],
                       check=True, cwd=ROOT, stdout=subprocess.DEVNULL)
        content = {START: (HERE / "start.txt").read_bytes(), GUIDE: page.read_bytes()}
    for name, _ in PAPERS.values():
        content[name] = (ROOT / "ios" / "Homer" / "Paper" / name).read_bytes()
    check_content(content)
    return content


def check_content(content: dict[str, bytes]) -> None:
    """Refuse accidental inclusion of a saved plan, filled form or private path."""
    if set(content) != set(NAMES):
        raise ValueError("Use only the six public files.")
    if PHONE["file"] != PAPERS["phone"][0]:
        raise ValueError("Unexpected phone handout name.")
    for name, expected in PAPERS.values():
        if digest(content[name]) != expected:
            raise ValueError(f"Expected the reviewed public PDF for {name}.")
    if digest(content[START]) != START_REVIEW:
        raise ValueError("The start sheet differs from the reviewed agency contacts and instructions.")
    start = content[START].decode("utf-8")
    page = content[GUIDE].decode("utf-8")
    if any(label not in start for label in ("Ayuda en español", "Save copy", "Phone guide", "Guía para el teléfono")):
        raise ValueError("Missing bilingual start and save instructions.")
    if not page.startswith("<!doctype html>") or "connect-src 'none'" not in page:
        raise ValueError("Expected the offline guide with its connection policy.")
    matches = re.findall(r"const packets = Object\.freeze\((\{.*?\})\);", page)
    if len(matches) != 1:
        raise ValueError("Missing public PDF directory.")
    packets = json.loads(matches[0])
    if (not isinstance(packets, dict) or set(packets) != set(PAPERS)
            or json.dumps(packets, separators=(",", ":")) != matches[0]):
        raise ValueError("Unexpected public PDF.")
    for key, (name, _) in PAPERS.items():
        if packets[key] != base64.b64encode(content[name]).decode("ascii"):
            raise ValueError("The downloadable PDF differs from the reviewed copy.")
    fallback = page.split("<script>", 1)[0]
    links = re.findall(r'href="data:application/pdf;base64,([^"]+)" download="([^"]+)"', fallback)
    if (fallback.count("data:application/pdf") != 4 or
            links != [(packets[key], PAPERS[key][0]) for key in ("EN", "phone", "ES", "phone")]):
        raise ValueError("The no-script download links differ from the reviewed public copies.")
    if any(s in start or s in page for s in (
        "file:///", "/Users/", str(ROOT), "BEGIN PRIVATE KEY", "BEGIN OPENSSH PRIVATE KEY",
        "ADAPTION_API_KEY=", "ANTHROPIC_API_KEY=", "-----BEGIN CERTIFICATE-----",
    )):
        raise ValueError("Review unexpected local paths or configuration in the public kit.")


def verify(path: Path, content: dict[str, bytes]) -> None:
    check_content(content)
    with ZipFile(path) as archive:
        if archive.comment or archive.namelist() != [FOLDER + name for name in NAMES]:
            raise ValueError("Unexpected archive contents.")
        # ZIP readers accept data outside the directory, even a prepended file.
        # Measure the headers for the same short ASCII names with empty bodies.
        # This leaves the actual compressor free to vary across platforms.
        headers = BytesIO()
        with ZipFile(headers, "w") as reference:
            for name in NAMES:
                reference.writestr(FOLDER + name, b"")
        expected_size = headers.tell() + sum(item.compress_size for item in archive.infolist())
        if path.stat().st_size != expected_size:
            raise ValueError("Unexpected data outside the public files.")
        for info, name in zip(archive.infolist(), NAMES):
            expected = content[name]
            if (info.file_size != len(expected) or info.comment or info.extra
                    or info.external_attr != 0o100644 << 16 or info.flag_bits
                    or info.date_time != STAMP or info.create_system != 3
                    or info.compress_type != ZIP_DEFLATED or archive.read(info) != expected):
                raise ValueError(f"Archive differs from the reviewed file for {name}.")


def pack(path: Path, content: dict[str, bytes]) -> None:
    check_content(content)
    if path.suffix.lower() != ".zip":
        raise ValueError("Choose a .zip file for the offline kit.")
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=path.parent, prefix=".homer-") as staging:
        target = Path(staging) / "kit.zip"
        with ZipFile(target, "x") as archive:
            for name in NAMES:
                # A fixed timestamp and mode keep local file metadata out of the archive.
                info = ZipInfo(FOLDER + name, date_time=STAMP)
                info.create_system = 3
                info.external_attr = 0o100644 << 16
                archive.writestr(info, content[name], compress_type=ZIP_DEFLATED, compresslevel=9)
        verify(target, content)
        os.replace(target, path)


def main() -> None:
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("file", type=Path, nargs="?", default=ROOT / "output" / "Homer Seattle.zip")
    cli.add_argument("--check", action="store_true", help="Check a previously built ZIP without replacing it.")
    args = cli.parse_args()
    content = read_public()
    if not args.check:
        pack(args.file, content)
    verify(args.file, content)
    print(f"Verified {len(content)} public files in {args.file.name}")
    print(f"{digest(args.file.read_bytes())}  {args.file.name}")


if __name__ == "__main__":
    main()
