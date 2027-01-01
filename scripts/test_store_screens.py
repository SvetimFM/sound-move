"""Use only generated stripes in private temporary directories. No capture or account."""
from contextlib import redirect_stdout
from copy import deepcopy
from datetime import date
import hashlib
from io import StringIO
import json
import os
from pathlib import Path
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch
import zlib

from pilot import check_release as gate


def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))


PHONE = (1206, 2622)
TABLET = (2064, 2752)
LARGE = (1320, 2868)


def stripes(size, *, channel=2, option=0, extra=b"", tail=b"", seed=71, depth=8,
            level=1, change_filter=False, pixels=None):
    w, h = size
    stride = w * (4 if channel == 6 else 3)
    if pixels is None:
        compressor = zlib.compressobj(level)
        rows = []
        last = None
        for y in range(h):
            color = seed if (y // 150) % 2 else 255
            row = bytes((color,)) * stride
            encoded = (b"\2" + b"\0" * stride if change_filter and last == row
                       else bytes((option,)) + row)
            rows.append(compressor.compress(encoded))
            last = row
        pixels = b"".join(rows) + compressor.flush()
    return (b"\x89PNG\r\n\x1a\n" +
            chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, depth, channel, 0, 0, 0)) +
            extra + chunk(b"IDAT", pixels + tail) + chunk(b"IEND", b""))


class CheckReviewSheet(unittest.TestCase):
    def sheet(self):
        return gate.packet({"version": "1", "build": "2"}, "a" * 40, "b" * 64, {"x": "text"})

    def test_review_does_not_transfer_to_a_different_set(self):
        expected = self.sheet()
        expected["screenshotsSHA256"] = {"iphone/01.png": "1" * 64, "ipad/01.png": "2" * 64}
        report = deepcopy(expected)
        for row in report["checks"].values():
            row.update(record="CASE-123", result="pass", reviewedOn=date.today().isoformat())
        gate.evidence(report, expected)
        with self.assertRaises(ValueError):
            gate.evidence(report, self.sheet())
        report["screenshotsSHA256"]["iphone/01.png"] = "0" * 64
        with self.assertRaises(ValueError):
            gate.evidence(report, expected)

    def test_ordered_hashes_only_and_no_implied_approval(self):
        safe = {"iphone/01.png": "1" * 64, "ipad/01.png": "2" * 64}
        with patch.object(gate, "reviewed_inputs", return_value=self.sheet()), \
             patch.object(gate, "command") as command, redirect_stdout(StringIO()) as out:
            command.return_value.stdout = json.dumps(safe).encode()
            self.assertEqual(gate.main(["--sheet", "--screens", "not-used"]), 0)
            sheet = json.loads(out.getvalue())
            self.assertEqual(sheet["screenshotsSHA256"], safe)
            self.assertIsNone(sheet["checks"]["screens"]["result"])
            for wrong in ({}, {**safe, "unsafe file": "1" * 64}, {**safe, "ipad/01.png": "sample"}):
                command.return_value.stdout = json.dumps(wrong).encode()
                with self.assertRaises(ValueError):
                    gate.screenshots(Path("."))


@unittest.skipUnless(sys.platform == "darwin", "Local Apple image reader")
class StoreImages(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tool = TemporaryDirectory()
        cls.addClassCleanup(cls.tool.cleanup)
        cls.exe = Path(cls.tool.name) / "check"
        subprocess.run(["swiftc", "-swift-version", "6", "-j", "1",
                        str(gate.ROOT / "scripts/check-store-screens.swift"), "-o", str(cls.exe)], check=True)
        cls.phone = stripes(PHONE)
        cls.tablet = stripes(TABLET)
        cls.large = stripes(LARGE)

    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.first = self.image("iphone", self.phone)
        self.pad = self.image("ipad", self.tablet)

    def image(self, group, raw, n=1):
        path = self.root / group / f"{n:02d}.png"
        path.parent.mkdir(exist_ok=True)
        path.write_bytes(raw)
        return path

    def run_reader(self, accepted=False):
        job = subprocess.run([str(self.exe), str(self.root)], capture_output=True, text=True, timeout=12)
        self.assertNotIn(str(self.root), job.stderr + job.stdout)
        if accepted:
            self.assertEqual(job.returncode, 0, job.stderr)
            return json.loads(job.stdout)
        self.assertEqual(job.returncode, 1, job.stderr)
        self.assertEqual(job.stdout, "")
        self.assertIn("HOLD", job.stderr)
        self.assertNotIn("private-note", job.stderr)
        return job.stderr

    def test_matching_dimensions_and_hashes_without_filename_leakage(self):
        self.image("iphone-large", self.large)
        self.image("iphone", stripes(PHONE, seed=72, extra=chunk(b"sRGB", b"\0")), 2)
        (self.root / ".DS_Store").touch()
        expected = {p.relative_to(self.root).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
                    for p in self.root.glob("*/*.png")}
        self.assertEqual(self.run_reader(True), expected)
        self.image("iphone", stripes((1179, 2556)), 2)
        self.run_reader()
        self.image("iphone", stripes((1179, 2556)))
        self.image("iphone", stripes((1179, 2556), seed=75), 2)
        self.image("ipad", stripes((2048, 2732)))
        self.run_reader(True)

    def test_same_pixels_with_another_row_filter_or_compression(self):
        for other in [self.phone, stripes(PHONE, level=5), stripes(PHONE, change_filter=True)]:
            self.image("iphone", other, 2)
            self.assertIn("Duplicate", self.run_reader())

    def test_ordinary_files_sequential_slots_and_both_devices(self):
        self.first.rename(self.first.with_name("02.png"))
        self.run_reader()
        self.first.with_name("02.png").rename(self.first)
        self.pad.unlink()
        self.run_reader()
        self.pad.symlink_to(self.first)
        self.run_reader()
        self.pad.unlink()
        os.mkfifo(self.pad)
        self.run_reader()
        self.pad.unlink()
        self.pad.parent.rmdir()
        self.run_reader()
        self.image("ipad", self.tablet)
        for n in range(2, 12):
            self.image("ipad", self.tablet, n)
        self.run_reader()

    def test_unexpected_files_links_and_private_metadata(self):
        extra = self.root / "private-note"
        extra.touch()
        self.run_reader()
        extra.unlink()
        target = self.root.parent / (self.root.name + "-sibling")
        with TemporaryDirectory(prefix=target.name) as real:
            self.first.unlink()
            self.first.parent.rmdir()
            (Path(real) / "01.png").write_bytes(self.phone)
            self.first.parent.symlink_to(real, target_is_directory=True)
            self.run_reader()
            self.first.parent.unlink()
        for tag in (b"tEXt", b"zTXt", b"iTXt", b"eXIf", b"tRNS", b"iCCP", b"acTL"):
            self.image("iphone", self.phone[:33] + chunk(tag, b"private-note") + self.phone[33:])
            self.run_reader()

    def test_check_pixels_even_if_header_and_size_are_valid(self):
        changed = bytearray(self.phone)
        changed[50] ^= 1
        for broken in [b"", b"data", changed, self.phone[:-1], self.phone + b"private-note",
                       stripes((32, 42)), stripes(PHONE[::-1]), stripes(PHONE, channel=6),
                       stripes(PHONE, depth=16), stripes(PHONE, option=10),
                       stripes(PHONE, tail=b"x"), stripes(PHONE, pixels=zlib.compress(b"short")),
                       stripes(PHONE, pixels=zlib.compress(b"\0" * (14_000_000)))]:
            with self.subTest(length=len(broken)):
                self.first.write_bytes(broken)
                self.run_reader()


if __name__ == "__main__":
    unittest.main()
