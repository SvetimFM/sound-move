"""Verify generated Xcode target membership and optional built products on macOS."""
import argparse
import hashlib
import json
import plistlib
import re
import struct
import subprocess
from pathlib import Path
from xml.parsers.expat import ExpatError

ROOT = Path(__file__).resolve().parent.parent
IOS = ROOT / "ios"
PHONE = "Moving day - Seattle.pdf"
SHEETS = {"Homer Seattle - EN.pdf", "Homer Seattle - ES.pdf", "Rent help - Seattle and King County.pdf", PHONE}
APP = "Homer"
SHARE = "HomerShare"
APP_ID = "fm.svetim.homer"
GROUP = "group." + APP_ID
EXTENSION = APP_ID + "." + SHARE
LOCK = "HomerGatewayDevToken"
ORIGIN = "https://homer-gateway.fly.dev"


def check(value, message):
    if not value:
        raise SystemExit("Failed check — " + message)


def plist(path):
    with path.open("rb") as source:
        return plistlib.load(source)


def privacy(manifest, app):
    info = plist(manifest)
    check(info["NSPrivacyTracking"] is False, "tracking enabled")
    check(not info.get("NSPrivacyTrackingDomains"), "tracking domains declared")
    expected = {"NSPrivacyAccessedAPICategoryFileTimestamp": {"C617.1", "3B52.1"}}
    if app:
        expected["NSPrivacyAccessedAPICategoryFileTimestamp"].add("DDA9.1")
        expected["NSPrivacyAccessedAPICategoryUserDefaults"] = {"CA92.1"}
    rows = info["NSPrivacyAccessedAPITypes"]
    uses = {row["NSPrivacyAccessedAPIType"]: set(row["NSPrivacyAccessedAPITypeReasons"]) for row in rows}
    check(len(uses) == len(rows) and uses == expected, "manifest reasons for " + manifest.parent.name)
    # What a person can choose to send for reading. Keep it equal to the App Store's privacy answers.
    sent = info.get("NSPrivacyCollectedDataTypes", [])
    types = {row["NSPrivacyCollectedDataType"] for row in sent}
    check(types == ({"NSPrivacyCollectedDataTypeOtherUserContent", "NSPrivacyCollectedDataTypePhotosorVideos"} if app else set())
          and len(types) == len(sent), "collected data types for " + manifest.parent.name)
    check(all(row["NSPrivacyCollectedDataTypeTracking"] is False for row in sent), "tracking purpose declared")


# This pilot has one reviewed purpose string and no localized overrides.
# Review the text and the user-facing flows together if this set changes.
CAMERA_PURPOSE = ("Use the camera to measure furniture, read paper lists, photograph belongings, "
                  "damage and paperwork, or scan moving labels. You choose when to send images for online recognition.")


def reviewed_permissions(info, app, purpose=CAMERA_PURPOSE):
    # Include device-specific keys such as NSCameraUsageDescription~ipad.
    found = {key: text for key, text in info.items() if key.startswith("NS") and "UsageDescription" in key}
    expected = {"NSCameraUsageDescription": purpose} if app else {}
    check(found == expected, "review permission declarations in " + (APP if app else SHARE))


def reviewed_bundles(app, *, with_share):
    """Check the scope of this review in the final build, including package resources."""
    share = app / "PlugIns/HomerShare.appex"
    roots = [app, share] if with_share else [app]
    targets, manifests = set(), set()
    for path in app.rglob("*"):
        if path.suffix.lower() in {".app", ".appex", ".xctest"}:
            targets.add(path)
        if path.suffix.lower() == ".xcprivacy":
            manifests.add(path)
        if re.fullmatch(r"InfoPlist(?:[-~][^.]+)?\.(?:strings|stringsdict|xcstrings)", path.name, re.I):
            owner = path.parent.parent if path.parent.suffix.lower() == ".lproj" else path.parent
            check(owner not in roots, "review localized property list text")
    check(targets == set(roots[1:]) and all(p.is_dir() and not p.is_symlink() for p in targets),
          "unexpected or missing embedded target")

    expected = {app: plist(IOS / APP / "PrivacyInfo.xcprivacy"),
                app / "GRDB_GRDB.bundle": {
                    "NSPrivacyTracking": False, "NSPrivacyTrackingDomains": [],
                    "NSPrivacyCollectedDataTypes": [], "NSPrivacyAccessedAPITypes": []}}
    if with_share:
        expected[share] = plist(IOS / SHARE / "PrivacyInfo.xcprivacy")
    check(manifests == {root / "PrivacyInfo.xcprivacy" for root in expected}, "review privacy manifest locations")
    for root, original in expected.items():
        path = root / "PrivacyInfo.xcprivacy"
        check(path.is_file() and not path.is_symlink(), "missing privacy manifest file")
        # Ignore XML vs binary encodings and dictionary order. Keep plist
        # types distinct, including a Boolean false vs an integer zero.
        try:
            matches = plistlib.dumps(plist(path)) == plistlib.dumps(original)
        except (OSError, ValueError, TypeError, ExpatError, plistlib.InvalidFileException):
            matches = False
        check(matches, "review changed privacy manifest for " + root.name)


def icons():
    folder = IOS / APP / "Assets.xcassets" / "AppIcon.appiconset"
    inputs = json.loads((folder / "Contents.json").read_text())["images"]
    expected_channels = {"default": 2, "dark": 6, "tinted": 0}  # PNG truecolor, RGBA and gray
    seen = set()
    for row in inputs:
        name = row["filename"]
        check(row["platform"] == "ios" and row["idiom"] == "universal", name)
        check(row["size"] == "1024x1024" and Path(name).name == name, "size or path")
        look = next((a["value"] for a in row.get("appearances", []) if a["appearance"] == "luminosity"), "default")
        header = (folder / name).read_bytes()[:26]
        check(header[:8] == b"\x89PNG\r\n\x1a\n" and header[12:16] == b"IHDR", name)
        width, height, depth, channels = struct.unpack(">IIBB", header[16:26])
        check((width, height, depth) == (1024, 1024, 8) and channels == expected_channels[look], name)
        seen.add(look)
    check(seen == set(expected_channels) and len(inputs) == 3, "missing or duplicated appearance")


def sources_for(target, files):
    folder = APP if target == "HomerRehearsal" else target
    expected = {p.relative_to(IOS).as_posix() for p in (IOS / folder).rglob("*.swift") if p.is_file()}
    if target == SHARE:
        for name in ("SharedQueue.swift", "SharePreparation.swift"):
            path = Path("Packages/HomerData/Sources/HomerData") / name
            check((IOS / path).is_file(), "missing Share input " + path.name)
            expected.add(path.as_posix())
    actual = set(files)
    check(expected and actual == expected and len(actual) == len(files),
          f"Swift sources for {target}. Missing {sorted(expected - actual)}, "
          f"unexpected {sorted(actual - expected)}, duplicates {len(files) - len(actual)}")


def gateway(main, share):
    check(main.get(LOCK) == "", "release dev token")
    check(main.get("HomerGatewayBaseURL") == ORIGIN, "production gateway")
    check(not {LOCK, "HomerGatewayBaseURL"}.intersection(share), "extension gateway settings")


def release_code(binary):
    # Bundle checks look for the entire family, including switches added after this check.
    for label in (b"--homer-", b"HOMER_REHEARSAL_ID"):
        check(label not in binary, "debug launch option in release")
    # Optimized libraries can retain an entire scripted service even if the app's
    # switch is absent. Cover the service types and their independent fixtures.
    for marker in (b"FakeGatewayClient", b"FakeWalkthroughStepper", b"Pioneer Van Lines",
                   b"Blue sectional sofa", b"Sample plan for review.", b"Is the whole set inside?",
                   b"demoResponse", b"sampleResponse", b"Orchard Example Transport",
                   b"Start practice scan", b"Practice an interruption", b"Practice a camera failure",
                   b"Two chairs, a fridge and stairs",
                   b"Use practice page", b"Practice page only.", b"Door code 0000",
                   b"Use practice chairs", b"Practice picture only.", b"Try an unreadable file",
                   b"Preview a practice picture"):
        check(marker not in binary, "practice implementation in release (" + marker.decode() + ")")


def release_settings(text):
    # The empty macro splits the slashes because // starts an xcconfig comment.
    assignments = [line for line in text.splitlines() if line.lstrip().startswith("HOMER_GATEWAY_BASE_URL")]
    encoded = ORIGIN.replace("//", "/$()/")
    pattern = r"HOMER_GATEWAY_BASE_URL\s*=\s*" + re.escape(encoded)
    check(len(assignments) == 1 and re.fullmatch(pattern, assignments[0].strip()),
          "production gateway configuration")


PUBLIC_NAME = "Sound Move"
PAGES = {"HOMER_PRIVACY_POLICY_URL": "https://soundmove.pages.dev/privacy",
         "HOMER_SUPPORT_URL": "https://soundmove.pages.dev/support"}


def public_pages(text):
    for name, address in PAGES.items():
        rows = [line.split("=", 1)[1].strip() for line in text.splitlines() if line.startswith(name)]
        check(rows == [address.replace("//", "/$()/")], "public page " + name)


def public_identity(info, product):
    check(info.get("CFBundleDisplayName") == PUBLIC_NAME, "public name of " + product)
    # Exempt because every algorithm is the operating system's. packages_without_crypto holds that.
    check(info.get("ITSAppUsesNonExemptEncryption") is False, "encryption answer of " + product)


def packages_without_crypto(manifests):
    found = set(re.findall(r'\.package\(\s*(?:name:[^,]+,\s*)?url:\s*"([^"]+)"', "\n".join(manifests)))
    check(found == {"https://github.com/groue/GRDB.swift.git"}, "review the encryption answer for a new package " + str(found))


SCENE_EVENTS = {
    "willDeactivate": "deactivating", "didEnterBackground": "background", "willEnterForeground": "foreground",
    "didActivate": "active", "didDisconnect": "disconnected",
}
SCENE_IMPORTS = ("_OBJC_CLASS_$_UIWindow", "_OBJC_CLASS_$_UIWindowScene",
                 *("_UIScene" + name[0].upper() + name[1:] + "Notification" for name in SCENE_EVENTS))


def cover_wiring(app, owner, view, title):
    def code(text):
        return "\n".join(line.split("//")[0] for line in text.splitlines())

    app, owner, view = code(app), code(owner), code(view)
    call = 'PrivacyCoverWindowController.install(name: "' + title + '")'
    check(app.count(call) == 1 and app.index(call) < app.index("var body:"), "privacy installation before the first window")
    check("connectedScenes" not in owner and "notification.object as? UIWindowScene" in owner
          and "covers.receive(event, for: scene)" in owner, "privacy notification scene")
    for name, event in SCENE_EVENTS.items():
        symbol = "UIScene." + name + "Notification"
        check(owner.count(symbol) == 2 and f"case {symbol}: event = .{event}" in owner, f"privacy event {name}")
    check("PrivacyWindow(windowScene: scene)" in owner and ".windowLevel = .alert + 1" in owner
          and "override var canBecomeKey: Bool { false }" in owner
          and "makeKey" not in owner and "cover.isOpaque = true" in owner and "cover.layoutIfNeeded()" in owner,
          "privacy overlay window")
    check("Text(name)" in view and "HomerTheme.canvas.ignoresSafeArea()" in view
          and "AppEnvironment" not in view and "AppEnvironment" not in owner, "static privacy cover")


def project():
    cover_wiring((IOS / "Homer/HomerApp.swift").read_text(), (IOS / "Homer/Support/PrivacyCoverWindowController.swift").read_text(),
                 (IOS / "Homer/Support/PrivacyCoverView.swift").read_text(), PUBLIC_NAME)
    review = json.loads((ROOT / "kit/paper/phone-review.json").read_text())
    phone = IOS / APP / "Paper" / PHONE
    check(review["file"] == PHONE and hashlib.sha256(phone.read_bytes()).hexdigest() == review["sha256"],
          "expected the reviewed phone copy")
    path = IOS / "Homer.xcodeproj" / "project.pbxproj"
    check(path.is_file(), "generate the project with pnpm ios:project")
    graph = json.loads(subprocess.check_output(["plutil", "-convert", "json", "-o", "-", str(path)]))
    obj = graph["objects"]
    parents = {child: key for key, row in obj.items() if row["isa"] == "PBXGroup" for child in row["children"]}

    def member(key):
        components = []
        while key in obj:
            if "path" in obj[key]:
                components.append(obj[key]["path"])
            key = parents.get(key)
        return "/".join(reversed(components))

    def paths(target, kind):
        return [member(obj[entry]["fileRef"]) for phase in target["buildPhases"]
                if obj[phase]["isa"] == kind for entry in obj[phase]["files"]]

    def configurations(target):
        configs = [obj[c] for c in obj[target["buildConfigurationList"]]["buildConfigurations"]]
        check(len(configs) == 2 and {c["name"] for c in configs} == {"Debug", "Release"},
              "unexpected configurations")
        return configs

    release_settings((IOS / "Config/Release.xcconfig").read_text())
    public_pages((IOS / "Config/Release.xcconfig").read_text())
    packages_without_crypto(p.read_text() for p in IOS.glob("Packages/*/Package.swift"))
    for cfg in configurations(obj[graph["rootObject"]]):
        settings = cfg["buildSettings"]
        debug = cfg["name"] == "Debug"
        expected = "development" if debug else "production"
        check(settings.get("HOMER_APP_ATTEST_ENVIRONMENT") == expected, "App Attest environment " + cfg["name"])
        conditions = settings["SWIFT_ACTIVE_COMPILATION_CONDITIONS"].split()
        check(settings.get("HOMER_CLOUDKIT_FLAG") == "HOMER_CLOUDKIT_ENTITLED"
              and "$(HOMER_CLOUDKIT_FLAG)" in conditions, "CloudKit compiler condition")
        check("HOMER_REHEARSAL" not in conditions and ("DEBUG" in conditions) == debug,
              "project compiler conditions " + cfg["name"])

    targets = {t["name"]: t for t in obj.values() if t["isa"] == "PBXNativeTarget"}
    for name in (APP, SHARE, "HomerRehearsal", "HomerUITests"):
        target = targets[name]
        sources_for(name, paths(target, "PBXSourcesBuildPhase"))
        if name == "HomerUITests":
            for cfg in configurations(target):
                values = cfg["buildSettings"]
                check(values.get("TEST_TARGET_NAME") == "HomerRehearsal"
                      and values.get("SUPPORTED_PLATFORMS") == "iphonesimulator", "UI test destination")
            continue
        app = name != SHARE
        product = APP if app else SHARE
        info = plist(IOS / product / "Info.plist")
        check(info["CFBundleVersion"] == "$(CURRENT_PROJECT_VERSION)", "build variable " + name)
        check(info["CFBundleShortVersionString"] == "$(MARKETING_VERSION)", "version variable " + name)
        reviewed_permissions(info, app)
        public_identity(info, product)
        if app:
            orientations(info)
        privacy(IOS / product / "PrivacyInfo.xcprivacy", app)
        required = {product + "/PrivacyInfo.xcprivacy"}
        if app:
            required.add("Homer/Assets.xcassets")
            required.update("Homer/Paper/" + paper for paper in SHEETS)
        files = paths(target, "PBXResourcesBuildPhase")
        check(set(files) == required and len(files) == len(required), f"resources for {name} {files}")
        for cfg in configurations(target):
            values = cfg["buildSettings"]
            conditions = values.get("SWIFT_ACTIVE_COMPILATION_CONDITIONS", "").split()
            if name == "HomerRehearsal":
                check("HOMER_REHEARSAL" in conditions and "HOMER_CLOUDKIT_ENTITLED" not in conditions
                      and "$(inherited)" not in conditions, "rehearsal compiler condition")
            else:
                check("HOMER_REHEARSAL" not in conditions and (cfg["name"] == "Debug" or "DEBUG" not in conditions)
                      and (not conditions or "$(inherited)" in conditions) and "HOMER_CLOUDKIT_FLAG" not in values,
                      "compiler conditions for " + name)
                check(values.get("CODE_SIGN_ENTITLEMENTS") == name + "/" + name + ".entitlements",
                      "entitlements for " + name)
                check("HOMER_APP_ATTEST_ENVIRONMENT" not in values, "App Attest override for " + name)
            check(values["INFOPLIST_FILE"] == product + "/Info.plist", "wrong Info.plist " + name)
            if app:
                check(values["ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME"] == "AccentColor", "accent")
                check(values["ASSETCATALOG_COMPILER_APPICON_NAME"] == "AppIcon", "icon")
            if name == APP:
                check(values["PRODUCT_BUNDLE_IDENTIFIER"] == APP_ID, "app bundle ID")
                if cfg["name"] == "Release":
                    check(values["HOMER_GATEWAY_DEV_TOKEN"] == "", "release token setting")
                    check(obj[cfg["baseConfigurationReference"]]["path"] == "Release.xcconfig", "release config")
            elif name == SHARE:
                check(values["PRODUCT_BUNDLE_IDENTIFIER"] == EXTENSION, "share extension bundle ID")
                check(values["APPLICATION_EXTENSION_API_ONLY"] == "YES", "extension-safe APIs")
                check("baseConfigurationReference" not in cfg and not {LOCK, "HomerGatewayBaseURL"}.intersection(info),
                      "extension gateway settings")
            else:
                check(values["SUPPORTED_PLATFORMS"] == "iphonesimulator", "rehearsal platform")
                check(values["PRODUCT_BUNDLE_IDENTIFIER"] == APP_ID + ".rehearsal", "rehearsal bundle ID")
                check(not values.get("CODE_SIGN_ENTITLEMENTS") and not values.get("HOMER_CLOUDKIT_FLAG"),
                      "rehearsal entitlements")
                check("baseConfigurationReference" not in cfg, "rehearsal has a gateway config")
        if name != "HomerRehearsal":
            ent = plist(IOS / name / (name + ".entitlements"))
            check(ent["com.apple.security.application-groups"] == [GROUP], "App Group " + name)
            if name == APP:
                check(ent.get("com.apple.developer.devicecheck.appattest-environment")
                      == "$(HOMER_APP_ATTEST_ENVIRONMENT)", "App Attest entitlement")
            else:
                check(set(ent) == {"com.apple.security.application-groups"}, "extension entitlements")
        print(name, "resources and settings OK")
    check(paths(targets[APP], "PBXCopyFilesBuildPhase") == ["HomerShare.appex"], "extension embedding")
    check(not paths(targets["HomerRehearsal"], "PBXCopyFilesBuildPhase"), "unexpected rehearsal extension")


def orientations(info):
    portrait = "UIInterfaceOrientationPortrait"
    tablet = {portrait, "UIInterfaceOrientationPortraitUpsideDown",
              "UIInterfaceOrientationLandscapeRight", "UIInterfaceOrientationLandscapeLeft"}
    check(info["UISupportedInterfaceOrientations"] == [portrait], "unexpected iPhone orientation")
    modes = info["UISupportedInterfaceOrientations~ipad"]
    check(set(modes) == tablet and len(modes) == 4, "incomplete iPad orientations")
    check(not info.get("UIRequiresFullScreen"), "full-screen restriction")


def catalog(path, info):
    check((path / "Assets.car").stat().st_size > 0, "compiled assets")
    check(info["CFBundleIcons"]["CFBundlePrimaryIcon"]["CFBundleIconName"] == "AppIcon", "primary icon")
    check(info["NSAccentColorName"] == "AccentColor", "compiled accent")


def app_resources(app, info):
    check(set(info["UIDeviceFamily"]) == {1, 2}, "iPhone and iPad device family")
    orientations(info)
    catalog(app, info)
    privacy(app / "PrivacyInfo.xcprivacy", True)
    check((app / "GRDB_GRDB.bundle" / "PrivacyInfo.xcprivacy").is_file(), "GRDB manifest")
    for paper in SHEETS:
        check((app / paper).read_bytes() == (IOS / APP / "Paper" / paper).read_bytes(), "built " + paper)


def swift_lines(source):
    return "\n".join(line for line in source.splitlines() if not line.lstrip().startswith("//"))


def rehearsal_flags(test_source):
    # Keep this check narrow. The suite has one literal target and supplies
    # literal options. UI execution must still prove that each handler runs.
    code = swift_lines(test_source)
    targets = re.findall(r'XCUIApplication\s*\(\s*bundleIdentifier:\s*"([^"]+)"\s*\)', code)
    check(targets == [APP_ID + ".rehearsal"] and len(re.findall(r'\bXCUIApplication\s*\(', code)) == 1,
          "UI suite should launch the isolated rehearsal only")
    switches = r'"(--homer-[A-Za-z0-9_-]+)"'
    flags = {s.encode() for s in re.findall(switches, code)}
    arguments = re.search(r'\bapp\.launchArguments\s*=\s*\[([^\]]*)\]\s*\+\s*options\b', code)
    check(arguments and code.count("app.launchArguments") == 1
          and {"--homer-fake-sync", "--homer-fake-gateway"} <= set(re.findall(switches, arguments[1])),
          "UI launch arguments must include both fake services and the selected options")
    check(b"--homer-block-storage" in flags, "missing storage failure exercise")
    run_id = re.search(r'app\.launchEnvironment\s*\[\s*"HOMER_REHEARSAL_ID"\s*\]\s*=\s*runID\b', code)
    check(run_id and re.search(r'let\s+runID\s*=\s*UUID\(\)\.uuidString\b', code), "UI suite run identifier")
    launches = list(re.finditer(r'\bapp\.launch\s*\(', code))
    check(len(launches) == 1 and max(run_id.end(), arguments.end()) < launches[0].start(),
          "use the shared launch helper after configuring the rehearsal")
    return flags


def rehearsal_code(images, flags):
    found = set()
    marker = False
    for image in images:
        # A longer option (e.g. -inbox-pdfs) cannot fulfill a shorter
        # one (-inbox). Xcode may link the code in a separate debug dylib.
        found.update(re.findall(rb'--homer-[a-zA-Z0-9_-]+', image))
        marker |= b"HOMER_REHEARSAL_ID\x00" in image
    check(marker, "missing isolated rehearsal ID")
    check(not flags - found, "missing rehearsal options " + ", ".join(sorted(b.decode() for b in flags - found)))


def rehearsal_ids(runner, suite):
    expected = APP_ID + ".rehearsal.uitests"
    check(runner["CFBundleIdentifier"] == expected + ".xctrunner"
          and suite["CFBundleIdentifier"] == expected, "UI runner and test bundle IDs")
    check(suite["CFBundleExecutable"] == "HomerUITests", "UI test executable")
    check(runner["DTPlatformName"] == suite["DTPlatformName"] == "iphonesimulator", "UI test platforms")


def rehearsal_methods(binary, source):
    # This suite uses synchronous XCTest methods. The Objective-C selectors
    # of throwing tests carry an error parameter in this toolchain.
    source = swift_lines(source)
    declarations = re.findall(r"^    func (test\w+)\(\) (throws )?\{", source, re.MULTILINE)
    names = {name for name, _ in declarations}
    check(names and len(names) == len(declarations) == len(re.findall(r"\bfunc\s+test\w+\s*\(", source)),
          "check UI declarations for new formats or duplicates")
    expected = {name + ("AndReturnError:" if throwing else "") for name, throwing in declarations}
    found = {m.decode() for m in re.findall(rb'\x00(test\w+:?)(?=\x00)', binary)}
    check(expected == found, f"UI method names missing {sorted(expected - found)}, extra {sorted(found - expected)}")
    return len(expected)


def rehearsal(app):
    info = plist(app / "Info.plist")
    check(info["CFBundleIdentifier"] == APP_ID + ".rehearsal", "rehearsal product ID")
    check(info["DTPlatformName"] == "iphonesimulator", "use a simulator rehearsal product")
    check(not info.get(LOCK) and not info.get("HomerGatewayBaseURL"), "unexpected rehearsal service settings")
    reviewed_bundles(app, with_share=False)
    reviewed_permissions(info, True)
    app_resources(app, info)
    check(info["CFBundleExecutable"] == "HomerRehearsal", "rehearsal executable name")
    main = app / "HomerRehearsal"
    debug = app / "HomerRehearsal.debug.dylib"
    check(main.is_file() and main.stat().st_size, "missing rehearsal executable")
    source = (IOS / "HomerUITests" / "HomerUITests.swift").read_text()
    flags = rehearsal_flags(source)
    rehearsal_code((p.read_bytes() for p in (main, debug) if p.is_file()), flags)

    runner = app.parent / "HomerUITests-Runner.app"
    suite = runner / "PlugIns" / "HomerUITests.xctest"
    check(suite.is_dir(), "expected the UI bundle beside the app from build-for-testing")
    rehearsal_ids(plist(runner / "Info.plist"), plist(suite / "Info.plist"))
    binary = (suite / "HomerUITests").read_bytes()
    check((APP_ID + ".rehearsal\x00").encode() in binary, "rehearsal ID in the UI suite")
    rehearsal_code([binary], flags)
    count = rehearsal_methods(binary, source)
    print(f"Found {len(flags)} UI launch options and {count} test methods in simulator products. No tests launched.")


# B2810. Inspect the shipped binary. Importing a framework in source alone
# does not mean the app target included the view that calls it.
CAMERA_FRAMEWORKS = ("AVFoundation", "PhotosUI", "RoomPlan", "Vision", "VisionKit")
CAMERA_SWIFT = (
    "RoomPlan.RoomCaptureSession.isSupported.getter",
    "RoomPlan.RoomCaptureView.captureSession.getter",
    "RoomPlan.RoomCaptureSession.run(configuration:",
    "RoomPlan.RoomCaptureSession.stop()",
    "VisionKit.DataScannerViewController.isSupported.getter",
    "VisionKit.DataScannerViewController.isAvailable.getter",
    "VisionKit.DataScannerViewController.startScanning()",
    "VisionKit.DataScannerViewController.stopScanning()",
    "PhotosPickerItem.loadTransferable",
)
CAMERA_CLASSES = ("AVCaptureDevice", "AVCaptureSession", "AVCapturePhotoOutput",
                  "AVCaptureVideoDataOutput", "AVCaptureVideoPreviewLayer", "AVCaptureDeviceRotationCoordinator",
                  "VNGenerateImageFeaturePrintRequest", "VNImageRequestHandler",
                  "VNRecognizeTextRequest", "VNDetectBarcodesRequest",
                  "VNDocumentCameraViewController")


def camera_settings(info, purpose):
    check(bool(purpose) and info.get("NSCameraUsageDescription") == purpose,
          "built camera purpose differs from the reviewed text")
    reviewed_permissions(info, True, purpose)
    capabilities = info.get("UIRequiredDeviceCapabilities", [])
    check(capabilities in ([], {}, ["arm64"], {"arm64": True}),
          "camera and LiDAR must be optional")


def camera_linkage(dylibs, imports, arch):
    paths = {row.strip().split(" (", 1)[0] for row in dylibs.splitlines()}
    for framework in CAMERA_FRAMEWORKS:
        path = f"/System/Library/Frameworks/{framework}.framework/{framework}"
        check(path in paths, f"{arch} missing scanner framework {framework}")
    names = set(imports.splitlines())
    for name in CAMERA_CLASSES:
        check("_OBJC_CLASS_$_" + name in names, f"{arch} missing scanner class {name}")
    for api in CAMERA_SWIFT:
        check(api in imports, f"{arch} missing scanner API {api}")
    for name in SCENE_IMPORTS:
        check(name in names, f"{arch} missing scanner privacy import {name}")


def scan_product(path, info):
    camera_settings(info, plist(IOS / APP / "Info.plist")["NSCameraUsageDescription"])
    binary = str(path.resolve())
    slices = subprocess.check_output(["xcrun", "lipo", "-archs", binary], text=True).split()
    check(slices, "no executable architectures")
    for arch in slices:
        dylibs = subprocess.check_output(["xcrun", "otool", "-arch", arch, "-L", binary], text=True)
        symbols = subprocess.check_output(["xcrun", "nm", "-arch", arch, "-u", "-j", binary])
        imports = subprocess.check_output(["xcrun", "swift-demangle"], input=symbols).decode()
        camera_linkage(dylibs, imports, arch)
    print("Scanner metadata and imports verified for " + ", ".join(slices) + ". No camera was used.")


def built(app):
    reviewed_bundles(app, with_share=True)
    main = plist(app / "Info.plist")
    check(main["CFBundleIdentifier"] == APP_ID, "release identifier")
    app_resources(app, main)
    extension = app / "PlugIns" / "HomerShare.appex"
    share = plist(extension / "Info.plist")
    reviewed_permissions(share, False)
    gateway(main, share)
    check(share["CFBundleIdentifier"] == EXTENSION, "share identifier")
    check(share["NSExtension"]["NSExtensionPointIdentifier"] == "com.apple.share-services", "share registration")
    check(share["NSExtension"]["NSExtensionPrincipalClass"] == "HomerShare.ShareViewController", "share class")
    privacy(extension / "PrivacyInfo.xcprivacy", False)
    for key in ("CFBundleShortVersionString", "CFBundleVersion"):
        check(main[key] == share[key] and "$(" not in main[key], key)
    example = (IOS / "Config" / "Secrets.example.xcconfig").read_text()
    placeholder = re.search(r"^HOMER_GATEWAY_DEV_TOKEN\s*=\s*(\S+)", example, re.MULTILINE)
    check(placeholder, "missing example token")
    for member in app.rglob("*"):
        if member.is_file():
            check(member.suffix not in {".xcconfig", ".swift", ".env", ".p12"}, "source file in product")
            check(placeholder[1].encode() not in member.read_bytes(), "example token in product")
    for path, obj in ((app, main), (extension, share)):
        executable = path / obj["CFBundleExecutable"]
        check(executable.is_file() and executable.stat().st_size > 0, "missing executable")
        release_code(executable.read_bytes())
    scan_product(app / main["CFBundleExecutable"], main)
    print("Built Release app and embedded Share extension passed resource, version and configuration checks")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--catalog", type=Path, help="actool output directory containing info.plist")
    parser.add_argument("--app", type=Path, help="built Release Homer.app, including the extension")
    parser.add_argument("--rehearsal", type=Path, help="HomerRehearsal.app next to its Debug UI test runner")
    args = parser.parse_args()
    icons()
    project()
    if args.catalog:
        catalog(args.catalog, plist(args.catalog / "info.plist"))
        print("Compiled catalog OK")
    if args.app:
        built(args.app)
    if args.rehearsal:
        rehearsal(args.rehearsal)
