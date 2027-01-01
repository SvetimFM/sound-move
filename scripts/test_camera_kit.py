"""B2837–2856. Exercise the private export without XcodeGen, signing, or a camera."""
from io import BytesIO
import hashlib
from pathlib import Path
import plistlib
import re
import runpy
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch
from zipfile import ZipFile

from pilot import camera_kit as kit


class CameraProject(unittest.TestCase):
    def test_in_memory_readers_and_live_adapters_are_the_production_sources(self):
        sources = kit.sources()
        for name in kit.SUPPORT:
            self.assertEqual(sources[f"App/Shared/{name}.swift"],
                             kit.ROOT / f"ios/Homer/Support/{name}.swift")
        for name in kit.FEATURES:
            self.assertEqual(sources[f"App/Shared/{name}.swift"],
                             kit.ROOT / f"ios/Homer/Features/{name}.swift")
        for name in kit.DATA:
            self.assertEqual(sources[f"Modules/HomerData/{name}.swift"],
                             kit.ROOT / f"ios/Packages/HomerData/Sources/HomerData/{name}.swift")
        self.assertEqual({p.stem for p in (kit.ROOT / "ios/CameraCheck/App").glob("*.swift")}, set(kit.APP))
        for file in sources.values():
            self.assertTrue(kit.checked_source(file))
        self.assertEqual({p.name for p in sources.values() if p.suffix not in {".swift", ".png", ".json"}},
                         set(kit.ORIGINALS))
        self.assertNotRegex("\n".join(sources), r"HouseholdStore|HomerShare|HomerGateway|GRDB|\.xcconfig|Secrets")

    def test_closed_set_of_pure_module_members(self):
        with patch.dict(kit.MEMBERS, {"HomerDomain": "old"}), self.assertRaisesRegex(ValueError, "Review file set"):
            kit.sources()

    def test_rejects_storage_outbound_or_logging_dependencies_and_links(self):
        with TemporaryDirectory() as temp:
            folder = Path(temp).resolve()
            f = folder / "Reader.swift"
            f.write_text("import Foundation\n// No print or URLSession.")
            self.assertIn(b"Foundation", kit.checked_source(f))
            alias = folder / "Other.swift"
            alias.symlink_to(f)
            with self.assertRaisesRegex(ValueError, "linked"):
                kit.checked_source(alias)
            with self.assertRaisesRegex(ValueError, "Linked"):
                kit.project_files(folder)
            for invalid in ("import GRDB", "import CoreLocation", "@preconcurrency import Network",
                            "import HomerGateway", "let s = URLSession.shared", "UIPasteboard.general",
                            "try bytes.write(to: temp)", "let store: CKContainer", "print(reading)",
                            "let image = Data(contentsOf: url)", "UIImageWriteToSavedPhotosAlbum",
                            "FileManager.default", "let db: HouseholdStore", "Logger()"):
                with self.subTest(invalid=invalid):
                    f.write_text(invalid)
                    with self.assertRaisesRegex(ValueError, "Unexpected"):
                        kit.checked_source(f)

    def test_launch_and_gen_tests_do_not_ask_for_camera(self):
        for component in ("CameraCheckApp", "CheckSamples"):
            data = (kit.ROOT / f"ios/CameraCheck/App/{component}.swift").read_text()
            self.assertNotRegex(data, r"requestAccess|AVCapture|CameraCaptureView|\.startRunning\(")
        self.assertIn("ScannerExamples.run()", (kit.ROOT / "ios/CameraCheck/App/CheckSamples.swift").read_text())
        self.assertIn("ScannerExampleReadings", (kit.ROOT / "ios/Homer/Features/ScannerCheckSheet.swift").read_text())

    def test_installed_build_is_shared_and_does_not_use_a_device_identifier(self):
        paths = kit.sources()
        for source in (paths["App/CameraCheckApp.swift"], kit.ROOT / "ios/Homer/Features/ScannerCheckSheet.swift",
                       kit.ROOT / "ios/Homer/Features/OnlineToolsView.swift"):
            text = source.read_text()
            self.assertIn("ScannerBuildLabel()", text)
            self.assertNotRegex(text, r"Camera Check \d+\.\d+")
        shared = paths["App/Shared/ScannerExampleReadings.swift"].read_text().split("struct ScannerBuildLabel: View")[1]
        for key in ("HOMER_CAMERA_CHECK", "HOMER_REHEARSAL", "targetEnvironment(simulator)",
                    "Bundle.main.infoDictionary", "CFBundleShortVersionString", "CFBundleVersion",
                    "ProcessInfo.processInfo.operatingSystemVersion", 'accessibilityIdentifier("scanners.build")'):
            self.assertIn(key, shared)
        self.assertNotRegex(shared, r"identifierForVendor|UIDevice|\.environment\b|\.hostName\b|Pasteboard|UIPasteboard|UUID")
        self.assertNotIn("1.0 (1)", paths["Start here.txt"].read_text())

    def test_build_constraints_and_permissions(self):
        definition = (kit.ROOT / "ios/CameraCheck/project.yml").read_text()
        self.assertEqual(definition.count("type: library.static"), 3)
        self.assertEqual(definition.count("type: application"), 1)
        self.assertIn("HomerCameraCheck: [run]", definition)
        self.assertIn('SWIFT_ACTIVE_COMPILATION_CONDITIONS: "DEBUG HOMER_CAMERA_CHECK"', definition)
        self.assertNotRegex(definition, r"(?i)entitlements|packages:|scripts:|\.xcconfig|HOMER_REHEARSAL|release:")
        current = plistlib.loads((kit.ROOT / "ios/CameraCheck/Info.plist").read_bytes())
        kit.check_info(current)
        for field in ("NSMicrophoneUsageDescription", "NSPhotoLibraryUsageDescription", "NSAppTransportSecurity",
                      "NSExtension", "UIFileSharingEnabled", "CFBundleURLTypes", "UIBackgroundModes", "CFBundleIdentifier"):
            with self.subTest(field=field), self.assertRaises(ValueError):
                kit.check_info(dict(current, **{field: "unexpected"}))

    def test_refuses_filled_or_extra_files_and_checksum_drift(self):
        with TemporaryDirectory() as temp:
            folder = Path(temp).resolve()
            notes = folder / "trial.txt"
            notes.write_text("example")
            with self.assertRaisesRegex(ValueError, "Unexpected or missing"):
                kit.inspect_project(folder)
            with self.assertRaisesRegex(ValueError, "Stale project manifest"):
                kit.inspect_project(folder, manifested=True)
            with self.assertRaisesRegex(ValueError, "unused destination"):
                kit.export(folder)
            self.assertEqual(notes.read_text(), "example")

    def test_modified_shared_source_rejected_even_with_an_updated_manifest(self):
        with TemporaryDirectory() as temp:
            folder = Path(temp).resolve()
            files = {f"{kit.PROJECT}/project.pbxproj": b"x",
                     f"{kit.PROJECT}/project.xcworkspace/contents.xcworkspacedata": b"x",
                     kit.SCHEME: b"x", kit.PAGES: b"x", kit.TAGS: b"x"}
            files.update({k: p.read_bytes() for k, p in kit.sources().items()})
            files["App/Shared/RoomPlanCaptureView.swift"] += b"\n"
            files[kit.MANIFEST] = kit.digest(files)
            with patch.object(kit, "project_files", return_value=files), self.assertRaisesRegex(ValueError, "Changed input"):
                kit.inspect_project(folder, manifested=True)

    def test_reader_refuses_other_arguments_or_an_unverified_copy_before_compiling(self):
        launcher = kit.ROOT / "scripts/check-camera-kit.sh"
        with TemporaryDirectory() as parent:
            folder = Path(parent).resolve() / "Unverified copy"
            folder.mkdir()
            page = folder / kit.PAGES
            page.write_bytes(b"unverified practice copy")
            for args in [[], [page], [folder, "other"], [folder, "--apple", "extra"], [folder, ""]]:
                result = subprocess.run(["bash", launcher, *args], capture_output=True, text=True, timeout=10)
                self.assertEqual(result.returncode, 2)
                self.assertIn("optionally --apple", result.stderr)
            for option in [[], ["--apple"]]:
                result = subprocess.run(["bash", launcher, folder, *option], capture_output=True,
                                        env={"PATH": "/usr/bin:/bin", "PRINT_PYTHON": sys.executable},
                                        text=True, timeout=10)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("Stale project manifest", result.stderr)
                self.assertNotIn("Checking HomerContracts", result.stdout)
            self.assertEqual(page.read_bytes(), b"unverified practice copy")

    def test_documented_sibling_path_works_and_does_not_allow_linked_folders(self):
        with TemporaryDirectory() as parent:
            root = Path(parent).resolve()
            work, archive = root / "Source", root / "Review"
            work.mkdir()
            archive.mkdir()
            folder = archive / kit.FOLDER
            folder.mkdir()
            (folder / "Read me").write_bytes(b"example")
            self.assertEqual(kit.project_files(work / ".." / "Review" / kit.FOLDER), {"Read me": b"example"})
            (root / "Other").symlink_to(archive, target_is_directory=True)
            (root / "Alias").symlink_to(folder, target_is_directory=True)
            for linked in [root / "Other" / kit.FOLDER, root / "Alias", root / "Other" / ".." / "Review" / kit.FOLDER]:
                with self.subTest(path=linked), self.assertRaisesRegex(ValueError, "regular project folder"):
                    kit.project_files(linked)

    def test_printed_examples_are_checked_without_optional_rendering_packages(self):
        # Use tiny controlled inputs to check both roles through the real
        # verifier. Integration runs use the full sheets and actual tags.
        samples = {kit.PAGES: b"approved paper", kit.TAGS: b"approved codes"}
        expected = {key: hashlib.sha256(data).hexdigest() for key, data in samples.items()}
        project = {f"{kit.PROJECT}/project.pbxproj": b"test",
                   f"{kit.PROJECT}/project.xcworkspace/contents.xcworkspacedata": b"test", kit.SCHEME: b"test"}
        for modified in [None, kit.PAGES, kit.TAGS]:
            with self.subTest(file=modified), TemporaryDirectory() as temp:
                root = Path(temp).resolve()
                files = {**project, **samples}
                if modified:
                    files[modified] += b" "
                files[kit.MANIFEST] = kit.digest(files)
                for name, value in files.items():
                    (root / name).parent.mkdir(exist_ok=True, parents=True)
                    (root / name).write_bytes(value)
                with patch.object(kit, "sources", return_value={}), patch.object(kit, "check_definition") as check, \
                        patch.object(kit, "REVIEWED_EXAMPLES", expected, create=True), \
                        patch.dict(sys.modules, {"reportlab": None, "reportlab.graphics.barcode.qrencoder": None}):
                    if modified:
                        with self.assertRaisesRegex(ValueError, "practice"):
                            kit.inspect_project(root, manifested=True)
                        check.assert_not_called()
                    else:
                        self.assertEqual(kit.inspect_project(root, manifested=True), files)
                        check.assert_called_once_with(root, files)

    def test_mac_runner_checks_the_supplied_path_before_resolving_a_link(self):
        launcher = kit.ROOT / "scripts/check-camera-kit.sh"
        with TemporaryDirectory() as parent:
            root = Path(parent).resolve()
            original = root / "Private folder"
            original.mkdir()
            shortcut = root / "Alias"
            shortcut.symlink_to(original, target_is_directory=True)
            for option in [[], ["--apple"]]:
                result = subprocess.run(["bash", launcher, shortcut, *option], capture_output=True,
                                        env={"PATH": "/usr/bin:/bin", "PRINT_PYTHON": sys.executable},
                                        text=True, timeout=10)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("regular project folder", result.stderr)
                self.assertNotIn("Checking HomerContracts", result.stdout)

    def test_export_explains_which_steps_need_a_print_renderer(self):
        with TemporaryDirectory() as parent:
            path = Path(parent) / "New export"
            result = subprocess.run([sys.executable, "-S", "-B", kit.__file__, "--export", path],
                                    env={"PATH": "/usr/bin:/bin"}, text=True, capture_output=True, timeout=10)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("ReportLab", result.stderr)
            self.assertIn("--check", result.stderr)
            self.assertNotIn("Traceback", result.stderr)
            self.assertFalse(path.exists())

    def test_unpack_holds_changed_or_unrecognized_archives_before_extraction(self):
        with TemporaryDirectory() as parent:
            root = Path(parent).resolve()
            original = root / kit.ARCHIVE
            with patch.object(kit.zipfile, "ZipFile", side_effect=AssertionError("unverified ZIP opened")):
                for data in (b"wrong", bytes(123)):
                    original.write_bytes(data)
                    with self.assertRaisesRegex(ValueError, "reviewed ZIP"):
                        kit.unpack(original)
                    self.assertEqual(list(root.iterdir()), [original])
                linked = root / "Alias.zip"
                linked.symlink_to(original)
                with self.assertRaisesRegex(ValueError, "regular"):
                    kit.unpack(linked)
                self.assertFalse((root / kit.FOLDER).exists())

    def test_unpack_uses_verified_zip_bytes_and_never_writes_over_a_real_project(self):
        with TemporaryDirectory() as parent:
            root = Path(parent).resolve()
            target = root / kit.FOLDER
            sample = {"Read.txt": b"example", "App/Run.swift": b"source"}
            data = kit.archive_bytes(sample)
            original = root / "Copy for review.zip"
            original.write_bytes(data)
            with patch.object(kit, "REVIEWED_ZIP", hashlib.sha256(data).hexdigest()):
                def verify(project, manifested):
                    self.assertTrue(manifested)
                    self.assertFalse(target.exists())
                    files = kit.project_files(project)
                    self.assertEqual(files, sample)
                    return files
                with patch.object(kit, "inspect_project", side_effect=ValueError("wrong version")):
                    with self.assertRaisesRegex(ValueError, "wrong version"):
                        kit.unpack(original)
                    self.assertFalse(target.exists())
                with patch.object(kit, "inspect_project", side_effect=verify) as check:
                    self.assertEqual(kit.unpack(original), target)
                    check.assert_called_once()
                self.assertEqual(kit.project_files(target), sample)
                (target / "Read.txt").write_bytes(b"working file")
                with self.assertRaisesRegex(ValueError, "exists"):
                    kit.unpack(original)
                self.assertEqual((target / "Read.txt").read_bytes(), b"working file")
                self.assertEqual(original.read_bytes(), data)

    def test_unpack_leaves_a_blank_folder_and_a_directory_alias_alone(self):
        with TemporaryDirectory() as parent:
            root = Path(parent).resolve()
            output = root / kit.FOLDER
            original = root / kit.ARCHIVE
            original.write_bytes(b"wrong")
            output.mkdir()
            with self.assertRaisesRegex(ValueError, "exists"):
                kit.unpack(original)
            self.assertFalse(list(output.iterdir()))
            output.rmdir()
            output.symlink_to(root / "Missing", target_is_directory=True)
            with self.assertRaisesRegex(ValueError, "exists"):
                kit.unpack(original)
            self.assertTrue(output.is_symlink())
            self.assertFalse((root / "Missing").exists())

    def test_stable_members_no_absolute_paths(self):
        files = {"Start here.txt": b"private", "App/Run.swift": b"test"}
        files[kit.MANIFEST] = kit.digest(files)
        zipped = kit.archive_bytes(files)
        self.assertEqual(zipped, kit.archive_bytes(dict(reversed(list(files.items())))))
        with ZipFile(BytesIO(zipped)) as z:
            self.assertIsNone(z.testzip())
            self.assertEqual(z.namelist(), sorted(f"{kit.FOLDER}/{key}" for key in files))
            self.assertTrue(all((entry.external_attr >> 16) == 0o100644 for entry in z.infolist()))
        self.assertEqual(kit.digest(files), files[kit.MANIFEST])
        files["App/Run.swift"] = b"changed"
        self.assertNotEqual(kit.digest(files), files[kit.MANIFEST])

    def test_source_tags_are_distinct_and_exact(self):
        data = (kit.ROOT / "ios/CameraCheck/Module/CameraTrial.swift").read_text()
        found = re.findall(r'case [ab] = "([0-9a-f-]{36})"', data)
        self.assertEqual(tuple(found), kit.TAG_IDS)
        self.assertEqual(len(set(found)), 2)
        self.assertIn("BoxQRCode.encode(boxId: id) == value", data)

    def test_actual_symbol_check_rejects_a_missing_reader_foreign_framework_or_wrong_platform(self):
        spec = runpy.run_path(str(kit.ROOT / "scripts/check-ios-resources.py"))
        libraries = "\n".join(f"/System/Library/Frameworks/{name}.framework/{name} (v)"
                              for name in ("AVFoundation", "RoomPlan", "VisionKit", "Vision", "PDFKit", "ImageIO"))
        symbols = "\n".join(["_OBJC_CLASS_$_" + name for name in spec["CAMERA_CLASSES"]] +
                            [name for name in spec["CAMERA_SWIFT"] if "PhotosPicker" not in name] + list(spec["SCENE_IMPORTS"]))
        build = " platform IOS\n minos 26.0\n"
        kit.check_linkage(libraries, symbols, "IOS", build)
        for api in symbols.splitlines():
            with self.subTest(api=api), self.assertRaises(ValueError):
                kit.check_linkage(libraries, symbols.replace(api, "-"), "IOS", build)
        for library in libraries.splitlines():
            with self.subTest(library=library), self.assertRaises(ValueError):
                kit.check_linkage(libraries.replace(library, ""), symbols, "IOS", build)
        for foreign in ("NSURLSession", "_OBJC_CLASS_$_CKContainer", "HomerGateway", "PhotosPickerItem"):
            with self.subTest(foreign=foreign), self.assertRaisesRegex(ValueError, "Unexpected"):
                kit.check_linkage(libraries, symbols + "\n" + foreign, "IOS", build)
        with self.assertRaisesRegex(ValueError, "Wrong architecture"):
            kit.check_linkage(libraries, symbols, "IOSSIMULATOR", build)


if __name__ == "__main__":
    unittest.main()
