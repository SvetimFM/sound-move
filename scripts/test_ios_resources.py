"""B145–147. Exercise the generated project in memory. No signing or service calls."""

from contextlib import redirect_stdout
from copy import deepcopy
from importlib.util import module_from_spec, spec_from_file_location
from io import StringIO
import json
from pathlib import Path
import plistlib
from tempfile import TemporaryDirectory
import subprocess
import unittest
from unittest.mock import patch

spec = spec_from_file_location("resources", Path(__file__).with_name("check-ios-resources.py"))
resource = module_from_spec(spec)
spec.loader.exec_module(resource)


class GeneratedProjectTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        path = resource.IOS / "Homer.xcodeproj/project.pbxproj"
        cls.generated = json.loads(subprocess.check_output(["plutil", "-convert", "json", "-o", "-", str(path)]))

    def setUp(self):
        self.project = deepcopy(self.generated)
        self.obj = self.project["objects"]
        self.targets = {t["name"]: t for t in self.obj.values() if t["isa"] == "PBXNativeTarget"}

    def sources(self, name):
        return next(self.obj[key]["files"] for key in self.targets[name]["buildPhases"]
                    if self.obj[key]["isa"] == "PBXSourcesBuildPhase")

    def settings(self, target, configuration="Release"):
        keys = self.obj[target["buildConfigurationList"]]["buildConfigurations"]
        return next(self.obj[key]["buildSettings"] for key in keys if self.obj[key]["name"] == configuration)

    def check(self):
        # Mutate the data returned by plutil, never the user's actual project.
        data = json.dumps(self.project).encode()
        with patch.object(resource.subprocess, "check_output", return_value=data), redirect_stdout(StringIO()):
            resource.project()

    def test_unmodified_project(self):
        self.check()

    def test_missing_in_both_app_targets(self):
        for target in ("Homer", "HomerRehearsal"):
            files = self.sources(target)
            key = next(key for key in files if self.obj[self.obj[key]["fileRef"]]["path"] == "RootView.swift")
            files.remove(key)
        with self.assertRaisesRegex(SystemExit, "Swift sources for Homer"):
            self.check()

    def test_same_file_twice(self):
        files = self.sources("HomerRehearsal")
        files.append(files[0])
        with self.assertRaisesRegex(SystemExit, "Swift sources for HomerRehearsal"):
            self.check()

    def test_share_and_ui_membership(self):
        for name in ("HomerShare", "HomerUITests"):
            with self.subTest(target=name):
                files = self.sources(name)
                real = files.pop()
                with self.assertRaisesRegex(SystemExit, "Swift sources for " + name):
                    self.check()
                files.append(real)

    def test_ui_tests_cannot_point_at_a_personal_container(self):
        self.settings(self.targets["HomerUITests"], "Debug")["TEST_TARGET_NAME"] = "Homer"
        with self.assertRaisesRegex(SystemExit, "UI test destination"):
            self.check()

    def test_device_app_attest_configuration(self):
        project = self.obj[self.project["rootObject"]]
        self.settings(project)["HOMER_APP_ATTEST_ENVIRONMENT"] = "development"
        with self.assertRaisesRegex(SystemExit, "App Attest"):
            self.check()

    def test_cloudkit_condition_and_isolation(self):
        project = self.obj[self.project["rootObject"]]
        self.settings(project)["HOMER_CLOUDKIT_FLAG"] = ""
        with self.assertRaisesRegex(SystemExit, "CloudKit compiler"):
            self.check()
        self.settings(project)["HOMER_CLOUDKIT_FLAG"] = "HOMER_CLOUDKIT_ENTITLED"
        settings = self.settings(self.targets["HomerRehearsal"], "Debug")
        settings["SWIFT_ACTIVE_COMPILATION_CONDITIONS"] += " HOMER_CLOUDKIT_ENTITLED"
        with self.assertRaisesRegex(SystemExit, "rehearsal compiler"):
            self.check()

    def test_no_rehearsal_in_the_device_application(self):
        self.settings(self.targets["Homer"])["SWIFT_ACTIVE_COMPILATION_CONDITIONS"] = "HOMER_REHEARSAL"
        with self.assertRaisesRegex(SystemExit, "compiler conditions for Homer"):
            self.check()

    def test_device_target_cannot_disable_its_inherited_conditions(self):
        self.settings(self.targets["Homer"])["HOMER_CLOUDKIT_FLAG"] = ""
        with self.assertRaisesRegex(SystemExit, "compiler conditions for Homer"):
            self.check()

    def test_app_and_extension_entitlements_must_be_their_own(self):
        self.settings(self.targets["HomerShare"])["CODE_SIGN_ENTITLEMENTS"] = "Homer/Homer.entitlements"
        with self.assertRaisesRegex(SystemExit, "entitlements for HomerShare"):
            self.check()


class PublicIdentityTests(unittest.TestCase):
    def test_the_name_the_pages_and_the_encryption_answer_are_held(self):
        good = {"CFBundleDisplayName": "Sound Move", "ITSAppUsesNonExemptEncryption": False}
        resource.public_identity(good, "Homer")
        for changed in ({}, good | {"CFBundleDisplayName": "Homer"}, good | {"ITSAppUsesNonExemptEncryption": True}):
            with self.subTest(changed=changed), self.assertRaises(SystemExit):
                resource.public_identity(changed, "Homer")
        text = (resource.IOS / "Config/Release.xcconfig").read_text()
        resource.public_pages(text)
        for broken in (text.replace("soundmove.pages.dev/support", ""), text.replace("/$()/soundmove", "//soundmove"), ""):
            with self.subTest(broken=broken[-80:]), self.assertRaisesRegex(SystemExit, "public page"):
                resource.public_pages(broken)

    def test_a_new_package_reopens_the_encryption_question(self):
        grdb = '.package(url: "https://github.com/groue/GRDB.swift.git", exact: "7.11.1")'
        resource.packages_without_crypto([grdb])
        with self.assertRaisesRegex(SystemExit, "encryption answer"):
            resource.packages_without_crypto([grdb, '.package(url: "https://github.com/apple/swift-crypto.git", from: "3.0.0")'])


class ScannerProductTests(unittest.TestCase):
    def test_built_camera_description_and_optional_devices(self):
        key, capability = "NSCameraUsageDescription", "UIRequiredDeviceCapabilities"
        for allowed in ([], ["arm64"], {"arm64": True}):
            resource.camera_settings({key: "Reviewed", capability: allowed}, "Reviewed")
        for changed in ({}, {key: ""}, {key: "Generic"}):
            with self.subTest(changed=changed), self.assertRaisesRegex(SystemExit, "camera purpose"):
                resource.camera_settings(changed, "Reviewed")
        for unexpected in (["arm64", "still-camera"], {"arkit": True}, {"front-facing-camera": False}, "arm64"):
            with self.subTest(unexpected=unexpected), self.assertRaisesRegex(SystemExit, "optional"):
                resource.camera_settings({key: "Reviewed", capability: unexpected}, "Reviewed")

    def test_inspect_frameworks_and_imports_individually(self):
        paths = [f"\t/System/Library/Frameworks/{name}.framework/{name} (version 1.0)"
                 for name in resource.CAMERA_FRAMEWORKS]
        apis = ["_OBJC_CLASS_$_" + name for name in resource.CAMERA_CLASSES] + list(resource.CAMERA_SWIFT) + list(resource.SCENE_IMPORTS)
        dylibs, imports = "\n".join(paths), "\n".join(apis)
        resource.camera_linkage(dylibs, imports, "arm64")
        for path in paths:
            with self.subTest(path=path), self.assertRaisesRegex(SystemExit, "arm64 missing scanner framework"):
                resource.camera_linkage(dylibs.replace(path, path.replace("/System/", "/Local/")), imports, "arm64")
        for name in apis:
            with self.subTest(name=name), self.assertRaisesRegex(SystemExit, "arm64 missing scanner"):
                resource.camera_linkage(dylibs, imports.replace(name, ""), "arm64")

    def test_scene_wiring_rejects_global_lookup_uncovered_startup_and_swapped_notifications(self):
        app = (resource.IOS / "Homer/HomerApp.swift").read_text()
        root = resource.IOS / "Homer/Support"
        owner = (root / "PrivacyCoverWindowController.swift").read_text()
        view = (root / "PrivacyCoverView.swift").read_text()
        resource.cover_wiring(app, owner, view, "Sound Move")
        with self.assertRaisesRegex(SystemExit, "installation"):
            resource.cover_wiring(app.replace("Controller.install", "Controller.ignore"), owner, view, "Sound Move")
        for defect in ("notification.object", "canBecomeKey", "cover.isOpaque", "layoutIfNeeded", ".alert + 1",
                       "covers.receive(event, for: scene)", *(f"event = .{e}" for e in resource.SCENE_EVENTS.values())):
            with self.subTest(defect=defect), self.assertRaisesRegex(SystemExit, "privacy"):
                resource.cover_wiring(app, owner.replace(defect, "BROKEN"), view, "Sound Move")
        with self.assertRaisesRegex(SystemExit, "privacy notification scene"):
            resource.cover_wiring(app, owner + "\nUIApplication.shared.connectedScenes.first", view, "Sound Move")
        with self.assertRaisesRegex(SystemExit, "static privacy cover"):
            resource.cover_wiring(app, owner, view + "\nlet data: AppEnvironment", "Sound Move")

    def test_missing_document_camera_in_second_slice(self):
        purpose = resource.plist(resource.IOS / "Homer/Info.plist")["NSCameraUsageDescription"]

        def output(command, **kwargs):
            name = command[1]
            if name == "lipo":
                return "arm64 x86_64\n"
            if name == "otool":
                return "\n".join(f"/System/Library/Frameworks/{fw}.framework/{fw}"
                                 for fw in resource.CAMERA_FRAMEWORKS)
            if name == "swift-demangle":
                return kwargs["input"]
            self.assertEqual(name, "nm")
            classes = list(resource.CAMERA_CLASSES)
            if "x86_64" in command:
                classes.remove("VNDocumentCameraViewController")
                classes.append("VNDocumentCameraViewControllerDelegate")
            return "\n".join(["_OBJC_CLASS_$_" + n for n in classes] + list(resource.CAMERA_SWIFT) + list(resource.SCENE_IMPORTS)).encode()

        with patch.object(resource.subprocess, "check_output", side_effect=output):
            with self.assertRaisesRegex(SystemExit, "x86_64 missing scanner class VNDocumentCameraViewController"):
                resource.scan_product(Path("Homer"), {"NSCameraUsageDescription": purpose})


class PermissionReviewTests(unittest.TestCase):
    def setUp(self):
        folder = TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.app = Path(folder.name) / "Homer.app"
        self.share = self.app / "PlugIns/HomerShare.appex"
        self.package = self.app / "GRDB_GRDB.bundle"
        for root in self.app, self.share, self.package:
            root.mkdir(parents=True)
        self.info = {}
        for root, name in ((self.app, "Homer"), (self.share, "HomerShare")):
            original = resource.IOS / name
            self.info[root] = resource.plist(original / "Info.plist")
            self.write(root / "PrivacyInfo.xcprivacy", resource.plist(original / "PrivacyInfo.xcprivacy"))
        self.write(self.package / "PrivacyInfo.xcprivacy", {
            "NSPrivacyTracking": False, "NSPrivacyTrackingDomains": [],
            "NSPrivacyCollectedDataTypes": [], "NSPrivacyAccessedAPITypes": []})

    def write(self, path, obj):
        path.write_bytes(plistlib.dumps(obj, fmt=plistlib.FMT_BINARY))

    def test_another_camera_or_photo_purpose_needs_review(self):
        key = "NSCameraUsageDescription"
        purpose = self.info[self.app][key]
        resource.camera_settings(self.info[self.app], purpose)
        for other in ("NSMicrophoneUsageDescription", "NSPhotoLibraryUsageDescription", key + "~ipad",
                      key + "-iphoneos", key + "-iphoneos~iphone"):
            with self.subTest(other=other), self.assertRaisesRegex(SystemExit, "permission"):
                resource.camera_settings(self.info[self.app] | {other: "Other"}, purpose)

    def test_source_wording_and_share_are_separate(self):
        for root in (self.app, self.share):
            resource.reviewed_permissions(self.info[root], root == self.app)
            for key in ("NSCameraUsageDescription", "NSPhotoLibraryAddUsageDescription~ipad"):
                with self.subTest(key=key, share=root == self.share), self.assertRaisesRegex(SystemExit, "permission"):
                    resource.reviewed_permissions(self.info[root] | {key: "Different"}, root == self.app)

    def test_read_binary_copies_and_keep_the_runner_outside_the_app(self):
        (self.app.parent / "HomerUITests-Runner.app").mkdir()
        resource.reviewed_bundles(self.app, with_share=True)
        with self.assertRaisesRegex(SystemExit, "target"):
            resource.reviewed_bundles(self.app, with_share=False)
        self.share.rename(self.app.parent / self.share.name)
        resource.reviewed_bundles(self.app, with_share=False)
        with self.assertRaisesRegex(SystemExit, "target"):
            resource.reviewed_bundles(self.app, with_share=True)

    def test_changed_manifest_in_each_component(self):
        for root in self.app, self.share, self.package:
            path = root / "PrivacyInfo.xcprivacy"
            original = resource.plist(path)
            for change in ({"NSPrivacyCollectedDataTypes": [{"unexpected": True}]},
                           {"NSPrivacyTracking": True}, {"NSPrivacyTracking": 0}):
                self.write(path, original | change)
                with self.subTest(root=root.name, fields=change), self.assertRaisesRegex(SystemExit, "manifest"):
                    resource.reviewed_bundles(self.app, with_share=True)
                self.write(path, original)

    def test_new_targets_and_localized_overrides_need_review(self):
        for name in ("PlugIns/Another.appex", "Other.app", "PlugIns/Extra.xctest", "Watch/Watch.app"):
            path = self.app / name
            path.mkdir(parents=True)
            with self.subTest(name=name), self.assertRaisesRegex(SystemExit, "target"):
                resource.reviewed_bundles(self.app, with_share=True)
            path.rmdir()
        for root in self.app, self.share:
            for name in ("InfoPlist.strings", "es.lproj/InfoPlist.strings", "en.lproj/InfoPlist.stringsdict",
                         "es.lproj/InfoPlist~ipad.strings"):
                path = root / name
                path.parent.mkdir(exist_ok=True)
                path.write_text('"NSCameraUsageDescription" = "Unreviewed";')
                with self.subTest(root=root.name, name=name), self.assertRaisesRegex(SystemExit, "localized"):
                    resource.reviewed_bundles(self.app, with_share=True)
                path.unlink()

    def test_unreadable_manifest_needs_review(self):
        for data in (b"missing", b'<?xml version="1.0"?><plist version="1.0"><dict>'):
            (self.package / "PrivacyInfo.xcprivacy").write_bytes(data)
            with self.subTest(data=data), self.assertRaisesRegex(SystemExit, "manifest"):
                resource.reviewed_bundles(self.app, with_share=True)

    def test_added_missing_or_moved_manifest_needs_review(self):
        extra = self.app / "Future.bundle/PrivacyInfo.xcprivacy"
        extra.parent.mkdir()
        expected = self.share / "PrivacyInfo.xcprivacy"
        extra.write_bytes(expected.read_bytes())
        for path in [None, expected, extra]:
            if path:
                path.unlink()
            with self.assertRaisesRegex(SystemExit, "manifest"):
                resource.reviewed_bundles(self.app, with_share=True)


class ProductTests(unittest.TestCase):
    def test_origin_assignment(self):
        entry = "HOMER_GATEWAY_BASE_URL = https:/$()/homer-gateway.fly.dev"
        resource.release_settings("// practice\nOTHER_SETTING = extra\n" + entry)
        for config in ("", "// " + entry, entry + "\n" + entry, entry + ".invalid", entry + "/private",
                       entry.replace("$()", "")):
            with self.subTest(config=config), self.assertRaisesRegex(SystemExit, "production gateway"):
                resource.release_settings(config)

    def test_release_origin_and_token(self):
        url = "https://homer-gateway.fly.dev"
        info = {"HomerGatewayBaseURL": url, resource.LOCK: ""}
        resource.gateway(info, {})
        for wrong in ("", url + ".invalid", url + "/other", url + "?example=1", "https://service.invalid"):
            with self.subTest(wrong=wrong), self.assertRaisesRegex(SystemExit, "production gateway"):
                resource.gateway({**info, "HomerGatewayBaseURL": wrong}, {})
        with self.assertRaisesRegex(SystemExit, "release dev token"):
            resource.gateway({**info, resource.LOCK: "example"}, {})
        for key in info:
            with self.subTest(key=key), self.assertRaisesRegex(SystemExit, "extension gateway"):
                resource.gateway(info, {key: info[key]})

    def test_sample_services_in_release_even_without_launch_flags(self):
        for marker in (b"FakeGatewayClient", b"FakeWalkthroughStepper", b"Pioneer Van Lines",
                       b"Blue sectional sofa", b"Sample plan for review.", b"Is the whole set inside?",
                       b"demoResponse", b"sampleResponse", b"Orchard Example Transport",
                       b"Start practice scan", b"Practice an interruption", b"Practice a camera failure",
                       b"Two chairs, a fridge and stairs",
                       b"Use practice page", b"Practice page only.", b"Door code 0000",
                       b"Use practice chairs", b"Practice picture only.", b"Try an unreadable file",
                       b"Preview a practice picture"):
            with self.subTest(marker=marker), self.assertRaisesRegex(SystemExit, "practice implementation"):
                resource.release_code(b"\0app\0" + marker + b"\0end")

    def test_practice_strings_in_either_executable(self):
        resource.release_code(b"\0Homer\0HomerShare\0")
        for option in (b"--homer-hold-lookup", b"--homer-interrupt-display", b"--homer-practice-carton",
                       b"--homer-screenshot-rooms", b"--homer-practice-roomscan", b"--homer-practice-paperlist",
                       b"--homer-practice-tally", b"--homer-practice-roomphoto", b"--homer-practice-paperwork",
                       b"HOMER_REHEARSAL_ID", b"--homer-new-option"):
            with self.subTest(option=option), self.assertRaisesRegex(SystemExit, "debug launch"):
                resource.release_code(b"\0app\0" + option + b"\0end")


    def test_launch_checks_the_isolated_app(self):
        source = (resource.IOS / "HomerUITests" / "HomerUITests.swift").read_text()
        flags = resource.rehearsal_flags(source)
        self.assertIn(b"--homer-seed-inbox", flags)
        self.assertIn(b"--homer-practice-roomscan", flags)
        self.assertIn(b"--homer-practice-paperlist", flags)
        self.assertIn(b"--homer-practice-tally", flags)
        self.assertIn(b"--homer-practice-roomphoto", flags)
        self.assertIn(b"--homer-practice-paperwork", flags)
        self.assertIn(b"--homer-seed-inbox-pdfs", flags)
        for old, replacement in [
            (resource.APP_ID + ".rehearsal", resource.APP_ID),
            ("--homer-fake-gateway", "--homer-misspelled"),
            ("--homer-fake-sync", "--homer-misspelled"),
            ("HOMER_REHEARSAL_ID", "UNSET"),
        ]:
            with self.subTest(old=old), self.assertRaises(SystemExit):
                resource.rehearsal_flags(source.replace(old, replacement))
        with self.assertRaisesRegex(SystemExit, "isolated rehearsal"):
            resource.rehearsal_flags(source + "\nlet other = XCUIApplication()")

    def test_both_fake_services_are_required_on_every_launch(self):
        source = (resource.IOS / "HomerUITests" / "HomerUITests.swift").read_text()
        # Leaving an option in one example is insufficient. The common
        # helper needs to pass both fake services to every launch.
        for old in ("--homer-fake-sync", "--homer-fake-gateway"):
            variant = source.replace(old, "--homer-missing") + '\nlaunch("' + old + '")\n'
            with self.subTest(old=old), self.assertRaisesRegex(SystemExit, "launch arguments"):
                resource.rehearsal_flags(variant)
        for old, new in [
            ("] + options", "]"),
            ("app.launch()", 'app.launchArguments = []\n        app.launch()'),
            ("UUID().uuidString", '"abc"'),
            ("app.launch()", "app.launch()\n        app.launch()"),
        ]:
            self.assertIn(old, source)
            with self.subTest(change=new), self.assertRaises(SystemExit):
                resource.rehearsal_flags(source.replace(old, new))

    def test_longer_switch_cannot_replace_one_used_in_a_test(self):
        # In a Debug product the code may be in a dylib beside the app.
        header = b"\x00HOMER_REHEARSAL_ID\x00"
        short = b"--homer-seed-inbox"
        long = b"--homer-seed-inbox-pdfs"
        fields = {short, long}
        choices = b"\x00".join([short, long])
        resource.rehearsal_code([header + choices], fields)
        resource.rehearsal_code([b"stub", header + choices], fields)
        with self.assertRaisesRegex(SystemExit, "isolated rehearsal ID"):
            resource.rehearsal_code([choices], fields)
        with self.assertRaisesRegex(SystemExit, "isolated rehearsal ID"):
            resource.rehearsal_code([b"HOMER_REHEARSAL_ID_OLD\x00" + choices], fields)
        for incomplete in [short, long, long + b"\0" + short + b"-v2"]:
            with self.subTest(option=incomplete), self.assertRaisesRegex(SystemExit, "missing rehearsal options"):
                resource.rehearsal_code([header, incomplete], fields)

    def test_isolation_precedes_any_rehearsal_marker(self):
        info = {"CFBundleIdentifier": resource.APP_ID + ".rehearsal", "DTPlatformName": "iphonesimulator"}
        for field, value, expected in [
            ("CFBundleIdentifier", resource.APP_ID, "rehearsal product ID"),
            ("DTPlatformName", "iphoneos", "simulator rehearsal"),
            (resource.LOCK, "nonempty", "rehearsal service settings"),
            ("HomerGatewayBaseURL", resource.ORIGIN, "rehearsal service settings"),
        ]:
            with self.subTest(field=field), patch.object(resource, "plist", return_value=info | {field: value}):
                with self.assertRaisesRegex(SystemExit, expected):
                    resource.rehearsal(Path("HomerRehearsal.app"))

    def test_built_ui_methods_match_the_source_including_throwing_tests(self):
        source = """
    func testPay() {
    func testPayLater() throws {
"""
        binary = b"\x00testPay\x00testPayLaterAndReturnError:\x00"
        self.assertEqual(resource.rehearsal_methods(binary, source), 2)
        for bad in (
            binary.replace(b"testPay\x00", b"testPayAgain\x00"),
            binary.replace(b"AndReturnError:", b""),
            binary.replace(b"AndReturnError:", b"AndReturnError"),
            binary + b"testNotInSource\x00",
        ):
            with self.subTest(binary=bad), self.assertRaisesRegex(SystemExit, "UI method"):
                resource.rehearsal_methods(bad, source)
        for bad in ("", source + source, source + "    func testAsync() async {"):
            with self.subTest(source=bad), self.assertRaisesRegex(SystemExit, "UI declarations"):
                resource.rehearsal_methods(binary, bad)

    def test_ui_runner_cannot_change_its_host_or_test_identity(self):
        runner = {"CFBundleIdentifier": resource.APP_ID + ".rehearsal.uitests.xctrunner",
                  "DTPlatformName": "iphonesimulator"}
        suite = {"CFBundleIdentifier": resource.APP_ID + ".rehearsal.uitests",
                 "DTPlatformName": "iphonesimulator", "CFBundleExecutable": "HomerUITests"}
        resource.rehearsal_ids(runner, suite)
        for where, key, value in (
            ("runner", "CFBundleIdentifier", resource.APP_ID),
            ("suite", "CFBundleIdentifier", resource.APP_ID + ".uitests"),
            ("suite", "CFBundleExecutable", "Other"),
            ("runner", "DTPlatformName", "iphoneos"),
            ("suite", "DTPlatformName", "iphoneos"),
        ):
            with self.subTest(part=where, key=key), self.assertRaises(SystemExit):
                resource.rehearsal_ids(runner | ({key: value} if where == "runner" else {}),
                                       suite | ({key: value} if where == "suite" else {}))


if __name__ == "__main__":
    unittest.main()
