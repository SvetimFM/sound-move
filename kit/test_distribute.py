"""Rehearse the six-file distribution and fail closed on stray records."""

import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile

import distribute as kit


class Distribution(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.content = kit.read_public()

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.path = Path(folder.name) / "sample.zip"

    def test_two_builds_no_metadata_or_stray_files(self):
        self.path.with_name("private-move.json").write_text("Fictional unsaved move")
        kit.pack(self.path, self.content)
        first = self.path.read_bytes()
        kit.pack(self.path, dict(reversed(list(self.content.items()))))
        self.assertEqual(first, self.path.read_bytes())
        self.assertNotIn(b"private-move", first)
        kit.verify(self.path, self.content)
        with ZipFile(self.path) as archive:
            self.assertEqual(len(archive.infolist()), 6)
            for item in archive.infolist():
                self.assertEqual(item.date_time, (1980, 1, 1, 0, 0, 0))
                self.assertEqual(item.external_attr >> 16, 0o100644)
                self.assertFalse(item.extra or item.comment)
                self.assertTrue(item.filename.startswith(kit.FOLDER))

    def test_on_a_phone_without_a_browser(self):
        # Confirm the names printed on the quick card and extract both guides
        # separately without extracting the HTML or running scripts.
        handouts = ["Moving day - Seattle.pdf", "Rent help - Seattle and King County.pdf"]
        names = [
            "Start here - Empieza aqui.txt", "Homer Seattle.html",
            "Homer Seattle - EN.pdf", "Homer Seattle - ES.pdf", *handouts,
        ]
        kit.pack(self.path, self.content)
        with ZipFile(self.path) as archive:
            self.assertEqual(archive.namelist(), ["Homer Seattle/" + name for name in names])
            start = archive.read("Homer Seattle/" + names[0]).decode("utf-8")
            first = start.split("\nENGLISH\n")[0]
            self.assertIn("English · page 1", first)
            self.assertIn("Español · página 2", first)
            extracted_folder = self.path.parent / "Homer Seattle"
            for name in handouts:
                self.assertIn(name, first.splitlines())
                extracted = Path(archive.extract("Homer Seattle/" + name, self.path.parent))
                data = extracted.read_bytes()
                self.assertTrue(data.startswith(b"%PDF-"))
                self.assertEqual(data, (kit.ROOT / "ios/Homer/Paper" / name).read_bytes())
            self.assertEqual(sorted(p.name for p in extracted_folder.iterdir()), handouts)

    def test_missing_or_swapped_handouts_and_unreviewed_metadata(self):
        kit.pack(self.path, self.content)
        original = self.path.read_bytes()
        phone, rent = "Moving day - Seattle.pdf", "Rent help - Seattle and King County.pdf"
        for change in (
            {k: v for k, v in self.content.items() if k not in (phone, rent)},
            {**self.content, rent: self.content[phone], phone: self.content[rent]},
            {**self.content, rent: self.content[rent] + b"personal record"},
            {**self.content, phone: self.content[phone] + b"note"},
        ):
            with self.assertRaises(ValueError):
                kit.pack(self.path, change)
            self.assertEqual(original, self.path.read_bytes())
        # Repack identical bytes with an identifiable timestamp.
        with ZipFile(self.path) as archive:
            members = [(info, archive.read(info)) for info in archive.infolist()]
        members[-1][0].date_time = (2026, 12, 29, 15, 8, 0)
        with ZipFile(self.path, "w") as archive:
            for info, data in members:
                archive.writestr(info, data)
        with self.assertRaises(ValueError):
            kit.verify(self.path, self.content)

    def test_rejects_unlisted_data_before_or_after_the_archive(self):
        kit.pack(self.path, self.content)
        clean = self.path.read_bytes()
        note = b"Fictional private record"
        for before, after in ((note, b""), (b"", note)):
            with self.subTest(before=bool(before)):
                self.path.write_bytes(before + clean + after)
                with self.assertRaises(ValueError):
                    kit.verify(self.path, self.content)

    def test_help_survives_extraction_and_rejects_a_changed_number_or_schedule(self):
        kit.pack(self.path, self.content)
        original = self.path.read_bytes()
        with ZipFile(self.path) as archive:
            first = archive.infolist()[0]
            self.assertEqual(first.filename, kit.FOLDER + kit.START)
            text = archive.read(first).decode("utf-8")
        self.assertEqual(text, (kit.HERE / "start.txt").read_text(encoding="utf-8"))
        self.assertIn("Ponte a salvo", text.split("1-888-333-9882")[0])
        self.assertIn("1-888-368-7238", text.splitlines()[17])
        for edit in (
            text.replace("333-9882", "333-9883"),
            text.replace("333-9882", "TMP").replace("368-7238", "333-9882").replace("TMP", "368-7238"),
            text.replace("Mon, Wed, Fri", "Mon–Fri"),
            text.replace("9:00–12:30", "9:00–13:00"),
            text.replace("Hora del Este", "Hora del Pacífico"),
            text.replace("Al llamar a la agencia", ""),
            text.replace("Never share a login code.", "Share a login code."),
            text.replace("No compartas códigos de acceso.", "Comparte códigos de acceso."),
            text.replace("bank or payment service now", "bank or payment service next week"),
            text.replace("al proveedor de esa cuenta", "a la persona que llamó"),
            text.replace("Who gets paid?", ""),
            text.replace("¿Quién cobra?", ""),
            text.replace("registro oficial", "mensaje del vendedor"),
            text.replace("page 3 of the EN", "page 1 of the EN"),
            text[text.index("HOMER SEATTLE  /  MOVING GUIDE"):],
            text + "\nPrivate move note",
        ):
            self.assertNotEqual(text, edit)
            with self.assertRaisesRegex(ValueError, "start"):
                kit.pack(self.path, {**self.content, kit.START: edit.encode("utf-8")})
            self.assertEqual(original, self.path.read_bytes())

    def test_rejects_extra_files_and_changed_bytes(self):
        kit.pack(self.path, self.content)
        original = self.path.read_bytes()
        guide = self.content[kit.GUIDE]
        for change in [
            {"other.json": b"Fictional saved move"},
            {kit.START: self.content[kit.START] + b"\nfile:///private/test"},
            {kit.GUIDE: guide.replace(b"connect-src 'none'", b"connect-src *")},
            {kit.GUIDE: guide.replace(b"JVBERi", b"XXXXXX")},
            {kit.GUIDE: guide.replace(b'"phone":"JVBERi', b'"phone":"JXBERi')},
            {kit.GUIDE: guide.replace(b'"phone":"', b'"phone":"JVBERi==","phone":"')},
            {kit.GUIDE: guide.replace(b'download="Moving day - Seattle.pdf"', b'download="Other.pdf"', 1)},
            {kit.GUIDE: guide.replace(b'href="data:application/pdf;base64,JVBERi',
                                      b'href="data:application/pdf;base64,JXBERi', 2)},
            {kit.GUIDE: guide.replace(b'"renter":"JVBERi', b'"renter":"JXBERi')},
            {kit.GUIDE: guide.replace(b'"renter":"', b'"bonus":"JVBERi==","renter":"')},
            {kit.GUIDE: guide + b"\n/Users/example/file"},
            *[{name: self.content[name] + b"edited"} for name, _ in kit.PAPERS.values()],
        ]:
            with self.assertRaises(ValueError):
                kit.pack(self.path, {**self.content, **change})
            self.assertEqual(original, self.path.read_bytes())
        with ZipFile(self.path, "a") as archive:
            archive.writestr("unexpected.json", b"")
        with self.assertRaises(ValueError):
            kit.verify(self.path, self.content)

    def test_earlier_kit_must_match_todays_approved_sources(self):
        kit.pack(self.path, self.content)
        with self.assertRaises(ValueError):
            kit.verify(self.path, {**self.content, kit.START: self.content[kit.START] + b"\nNew instructions"})


if __name__ == "__main__":
    unittest.main()
