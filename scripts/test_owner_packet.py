"""Check the private packet boundaries without rendering PDFs or requiring a Markdown package."""
from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from pilot import owner_packet as packet


class PrivateReviewBoundaries(unittest.TestCase):
    def test_exactly_the_blank_review_surfaces_and_the_three_nested_packets(self):
        names = packet.expected()
        self.assertEqual(len(names), 52)
        self.assertEqual(len(packet.book.first_use.expected()), 10)
        self.assertTrue(packet.book.first_use.expected() <= names)
        self.assertIn(packet.book.BOOK + 'FirstUse.html', names)
        self.assertIn(packet.HANDOFF, names)
        self.assertIn(packet.TESTER, names)
        self.assertIn(packet.LARGE, names)
        self.assertIn(packet.TRIAL, names)
        self.assertIn(packet.LOCAL, names)
        self.assertNotEqual(packet.TRIAL, packet.LOCAL)
        self.assertIn(packet.book.BOOK + "Device.html", names)
        self.assertFalse(any("camera check.zip" in name.lower() for name in names))
        self.assertIn(packet.book.BOOK + "Preview.html", names)
        self.assertEqual({s for s in names if s.endswith(".zip")}, {packet.GUIDE + "Homer Seattle.zip", packet.WORKSHOP, packet.TESTER})
        self.assertEqual({s for s in names if s.endswith(".json")}, {packet.book.BOOK + "publisher.example.json"})
        self.assertTrue(all(not Path(s).is_absolute() and ".." not in Path(s).parts for s in names))
        self.assertFalse(any("Source" in s or s.endswith((".bundle", ".ipa", ".swift", ".mobileprovision")) for s in names))

    def test_destination_is_never_reused(self):
        with TemporaryDirectory() as tmp:
            dest = Path(tmp) / "used"
            dest.mkdir()
            entry = dest / "notes.txt"
            entry.write_text("synthetic test")
            with self.assertRaises(ValueError):
                packet.pack(dest, "unused")
            self.assertEqual(entry.read_text(), "synthetic test")

    def test_added_notes_and_symbolic_links_are_refused_before_reading(self):
        with TemporaryDirectory() as tmp:
            base = Path(tmp) / "tree"
            base.mkdir()
            for file in packet.expected():
                p = base / file
                p.parent.mkdir(parents=True, exist_ok=True)
                p.write_bytes(b"stand-in")
            notes = base / "pilot" / "filled trial.txt"
            notes.write_text("test")
            with self.assertRaisesRegex(ValueError, "added files"):
                packet.contents(base)
            hidden = base / packet.TRIAL
            hidden.unlink()
            hidden.symlink_to(notes)
            with self.assertRaisesRegex(ValueError, "Unexpected path"):
                packet.contents(base)

    def test_rejects_swapped_or_filled_scanner_records(self):
        import subprocess

        with TemporaryDirectory() as tmp:
            base = Path(tmp)
            for name in packet.expected():
                file = base / name
                file.parent.mkdir(parents=True, exist_ok=True)
                file.write_bytes(b"nonempty")
            logs = [base / packet.TRIAL, base / packet.LOCAL]
            for path, args in zip(logs, ([], ["--camera-check"])):
                path.unlink()
                subprocess.run(["node", packet.HERE / "scan_log.mjs", path, *args], check=True)
            a, b = (p.read_bytes() for p in logs)
            for first, second, app in ((b, a, "homer"), (a + b"review", b, "homer"),
                                       (a, a, "camera"), (a, b + b"note", "camera")):
                logs[0].write_bytes(first)
                logs[1].write_bytes(second)
                with self.subTest(app=app), self.assertRaisesRegex(ValueError, f"blank trial sheet for {app}"):
                    packet.contents(base)

    def test_workshop_checks_the_cover_and_both_sizes_in_every_copy(self):
        from io import BytesIO
        from zipfile import ZipFile

        small, large = b"standard render", b"large render"
        entries = packet.facilitator.review_parts(small, large)
        files = {packet.WORKSHOP: packet.facilitator.review_file(small, large),
                 packet.SHEET: small, packet.LARGE: large}
        for name, data in entries.items():
            if name.startswith("Host/"):
                files["pilot/" + name] = data
            elif name.startswith("Participant/") and not name.endswith(".pdf"):
                files["pilot/Workshop/" + Path(name).name] = data
        packet.check_workshop(files)

        def substitute(name, replacement=None):
            dest = BytesIO()
            with ZipFile(dest, "w") as archive:
                for path, data in entries.items():
                    if path == name:
                        archive.writestr(replacement or name, b"private draft notes")
                    else:
                        archive.writestr(path, data)
            return dest.getvalue()

        for name in entries:
            with self.subTest(entry=name), self.assertRaisesRegex(ValueError, "workshop ZIP"):
                packet.check_workshop(files | {packet.WORKSHOP: substitute(name)})
        replaced = substitute("Start here - Inicio.txt", "Notes.txt")
        with self.assertRaisesRegex(ValueError, "workshop ZIP members"):
            packet.check_workshop(files | {packet.WORKSHOP: replaced})
        for name in files:
            if name == packet.WORKSHOP:
                continue
            with self.subTest(outside=name), self.assertRaisesRegex(ValueError, "workshop"):
                packet.check_workshop(files | {name: b"edited"})

    def test_workshop_trailing_data_and_prepended_notes_cannot_ride_along(self):
        small, large = b"one", b"two"
        parts = packet.facilitator.review_parts(small, large)
        data = packet.facilitator.review_file(small, large)
        files = {packet.WORKSHOP: data, packet.SHEET: small, packet.LARGE: large}
        for name, blob in parts.items():
            if name.startswith("Host/"):
                files["pilot/" + name] = blob
            elif name.startswith("Participant/") and not name.endswith(".pdf"):
                files["pilot/Workshop/" + Path(name).name] = blob
        for changed in (b"extra" + data, data + b"extra"):
            with self.assertRaisesRegex(ValueError, "original workshop ZIP"):
                packet.check_workshop(files | {packet.WORKSHOP: changed})

    def test_zip_checker_is_bound_only_to_three_specific_files(self):
        inputs = {path: ("Synthetic example " + str(n)).encode() for n, path in enumerate(packet.CHOICES)}
        page = packet.handoff(inputs)
        self.assertEqual(page, packet.handoff(inputs | {packet.PACKAGE: b"confidential"}))
        self.assertNotIn(b"confidential", page)
        self.assertNotIn(b"Synthetic example", page)
        self.assertNotIn(packet.PACKAGE.encode(), page)
        for name, contents in inputs.items():
            self.assertIn(Path(name).name.encode(), page)
            self.assertIn(sha256(contents).hexdigest().encode(), page)
            self.assertNotEqual(packet.handoff(inputs | {name: contents + b" "}), page)

    def test_private_pack_rechecks_all_six_nested_guide_members(self):
        import subprocess
        import sys
        from io import BytesIO
        from zipfile import ZipFile

        with TemporaryDirectory() as tmp:
            original = Path(tmp) / "blank.zip"
            subprocess.run([sys.executable, "-B", packet.ROOT / "kit/distribute.py", original],
                           check=True, capture_output=True)
            with ZipFile(original) as source:
                contents = [(info, source.read(info)) for info in source.infolist()]
            guide = "Homer Seattle.html"
            loose = packet.GUIDE + guide
            files = {packet.GUIDE_ZIP: original.read_bytes(), loose: next(
                raw for entry, raw in contents if entry.filename.endswith("/" + guide))}
            packet.check_guide(files)
            with self.assertRaisesRegex(ValueError, "does not match"):
                packet.check_guide(files | {loose: b"saved local notes"})
            # A member can keep its name and length while its contents change.
            for index in range(6):
                target = BytesIO()
                with ZipFile(target, "w") as changed:
                    for i, (info, body) in enumerate(contents):
                        changed.writestr(info, bytes([body[0] ^ 1]) + body[1:] if i == index else body)
                with self.subTest(member=index), self.assertRaisesRegex(ValueError, "six original"):
                    packet.check_guide(files | {packet.GUIDE_ZIP: target.getvalue()})

    def test_checksum_entries_use_the_exact_content_and_stable_order(self):
        a = {"Notes for a room": b"furniture", "Archive": bytes(range(256))}
        result = packet.manifest(a)
        self.assertEqual(result, packet.manifest(dict(reversed(list(a.items())))))
        self.assertTrue(result.endswith((sha256(b"furniture").hexdigest() + "  Notes for a room\n").encode()))
        a["Notes for a room"] += b"\n"
        self.assertNotEqual(result, packet.manifest(a))

    def test_reader_only_links_to_chosen_local_guides_or_public_https(self):
        source = "docs/release/README.md"
        def target(url):
            return packet.book.resolve_link(source, url)

        self.assertEqual(target("../testing/room-scan.md#check-floor-bounds"), "Hardware.html#check-floor-bounds")
        self.assertEqual(target("store-en-US.json"), "Listing.html")
        self.assertEqual(target("https://www.utc.wa.gov/"), "https://www.utc.wa.gov/")
        for url in ("javascript:void(0)", "//invalid.example/", "file:///tmp", "../%2e%2e/unknown", "http://example.com",
                    "https://user@example.org", "mailto:example@example.org", "../../ios/Config/Secrets.xcconfig"):
            self.assertIsNone(target(url))

    def test_language_ranges_cannot_swallow_the_following_english_or_choose_a_duplicate(self):
        chapter = "docs/community/facilitator.md"
        start = '<p><strong>Equipo</strong></p>'
        end = '<h2 id="if-a-participant-needs-real-help">Help</h2>'
        result = packet.book.language_changes(chapter, "Crew" + start + "texto" + end)
        self.assertEqual(result, 'Crew<div lang="es">' + start + 'texto</div>' + end)
        for bad in [start, end, start * 2 + end, end + start, start + end * 2]:
            with self.assertRaises(ValueError):
                packet.book.language_changes(chapter, bad)
        self.assertEqual(packet.book.language_changes("other", start), start)

    def test_outreach_and_store_copy_require_deliberate_action(self):
        for text in (packet.book.listing(), packet.book.home_page()):
            self.assertNotRegex(text.lower(), r"<(script|form|button|input|iframe)\b|mailto:")
        self.assertIn("Scan the mover’s list", packet.book.listing())
        self.assertIn("Native app on hold", packet.book.home_page())
        self.assertIn("Check%20a%20ZIP.html", packet.book.home_page())
        for phrase in ("Check copied lines", 'lang="es">Revisar líneas', "77 Dining chairs",
                       "skip the mirror", "four loose pieces", "leaving recognition untested"):
            self.assertIn(phrase, packet.book.home_page())


if __name__ == "__main__":
    unittest.main()
