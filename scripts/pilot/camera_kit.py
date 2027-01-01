"""Produce and inspect a private, dependency-free Camera Check project.

No signing or installation. Use the clean project before letting Xcode
create per-user files. Run the finished trials again in Homer.
"""
from __future__ import annotations

import argparse
import hashlib
import io
import json
from pathlib import Path
import plistlib
import re
import runpy
import shutil
import subprocess
import tempfile
import xml.etree.ElementTree as ET
import zipfile

ROOT = Path(__file__).resolve().parents[2]
NAME = "HomerCameraCheck"
FOLDER = "Homer Camera Check"
ARCHIVE = "Homer - camera check.zip"
MANIFEST = "Contents.sha256"
# The single-command handoff accepts only the original release, before
# opening any ZIP entry. Local exports can still be inspected with --check.
REVIEWED_ZIP = "c40f9121f18d4d586616bf4291a34a3514ce4f87278e690aaa64afdda59981c1"
PROJECT = NAME + ".xcodeproj"
SCHEME = f"{PROJECT}/xcshareddata/xcschemes/{NAME}.xcscheme"
ORIGINALS = ("project.yml", "Info.plist", "PrivacyInfo.xcprivacy", "Start here.txt")
MODULES = ("HomerContracts", "HomerDomain", "HomerData")
# Check the file list, independently of Git, before copying entire pure
# modules. Review additions and removals even when they import no libraries.
MEMBERS = {
    "HomerContracts": "f80d104d440eaa17dad86be6d51d1d0e3471609488209e7306b44ca685a76a4a",
    "HomerDomain": "6c62f30285f813d8a16f3e65dd87bed63d2caa88f2aabb0076657c2d8a4880c7",
}
SUPPORT = ("RoomPlanCaptureView", "CameraPresence", "CameraCaptureView", "CameraRotation",
           "CaptureRunQueue", "WalkthroughCaptureSession", "DocumentCameraSheet", "BoxScannerView",
           "PrivacyCoverWindowController", "PrivacyCoverView")
FEATURES = ("ScannerExampleReadings", "ScanSize", "WalkthroughLens")
DATA = ("CameraAdmission", "CameraFrameWindow", "CameraSessionState",
        "WalkthroughKeyframeDecision", "WalkthroughImageDetail", "WalkthroughSample",
        "DocumentCamera", "PaperScan", "PrintedPage", "InspectionPhoto", "LocalReadTimeout",
        "ScannerExamples", "LetterPaper", "BoxLabelPDF", "ReadableThumbnail")
APP = ("CameraCheckApp", "CheckPaper", "CheckSamples", "MeasureFurniture", "ReadATag", "WatchThePreview")
LAB = ("CameraExercises", "CameraTrial", "LocalCounter")
IMPORTS = set("""
    AVFoundation CoreGraphics CoreImage CoreText CoreVideo CryptoKit Foundation ImageIO Observation PDFKit
    RoomPlan SwiftUI Synchronization UIKit UniformTypeIdentifiers Vision VisionKit HomerContracts HomerData HomerDomain
""".split())
FORBIDDEN = re.compile(
    r"\b(URLSession\w*|HomerGateway|URLRequest|NWConnection|SecItem\w*|GRDB|FileManager|HouseholdStore|"
    r"CKContainer|UserDefaults|SharedQueue|CloudKit|UIPasteboard|UIApplicationDelegate|PHPhotoLibrary|"
    r"UIImageWriteToSavedPhotosAlbum|AVCaptureMovieFileOutput|NSLog|Logger|os_log)\b"
    r"|\b(?:print|debugPrint)\s*\(|\bData\s*\(\s*contentsOf\s*:|\.write\s*\(\s*to\s*:")
TAG_IDS = ("8c751a30-10aa-4b12-88fe-0000000000a1", "8c751a30-10aa-4b12-88fe-0000000000b2")
TAGS = "Test tags.html"
PAGES = "Homer - practice scans.pdf"

# These exact examples were reviewed together with the source. Rebuilding
# needs a PDF renderer and the QR encoder. Verifying a finished copy must
# work with the tools already present on an Xcode Mac. Compare against
# the independent checkout even if someone rewrote the ZIP's own manifest.
REVIEWED_EXAMPLES = {
    PAGES: "7d15f45cd70aa744ce38e8ad3d23574fbc905d41dd98af88eab27e084d79728c",
    TAGS: "95a6b6a1acd39f4d527bc58e00fba1c51a20de4c04753de9c1cefa41dd799842",
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def checked_source(path: Path) -> bytes:
    require(path.is_file() and path.resolve() == path.absolute(), f"Missing or linked input {path.name}")
    data = path.read_bytes()
    if path.suffix != ".swift":
        return data
    swift = data.decode("utf-8")
    for raw in swift.splitlines():
        line = raw.split("//")[0]
        for name in re.findall(r"^\s*(?:@\w+\s+|(?:public|internal|private)\s+)*import\s+([A-Za-z_][A-Za-z_0-9]*)", line):
            require(name in IMPORTS, f"Unexpected import {name} in {path.name}")
        hit = FORBIDDEN.search(line)
        require(not hit, f"Unexpected dependency in {path.name} at {hit.group() if hit else ''}")
    return data


def sources(root: Path = ROOT):
    """Only the pure contract and domain packages and explicit adapters."""
    ios = root / "ios"
    kit = ios / "CameraCheck"
    result = {name: kit / name for name in ORIGINALS}
    for module in MODULES[:2]:
        package = ios / "Packages" / module / "Sources" / module
        candidates = sorted(package.rglob("*.swift"))
        require(candidates, f"Empty module {module}")
        for path in candidates:
            sub = path.relative_to(package)
            require(all(re.fullmatch(r"[\w.+-]+", part) and not part.startswith(".") for part in sub.parts),
                    f"Unexpected module member {sub}")
            result[f"Modules/{module}/{sub}"] = path
        members = sorted(key for key in result if key.startswith(f"Modules/{module}/"))
        digest_names = hashlib.sha256(("\n".join(members) + "\n").encode()).hexdigest()
        require(digest_names == MEMBERS[module], f"Review file set for {module} before export ({digest_names})")
    for folder, names, target in (
        (ios / "Packages/HomerData/Sources/HomerData", DATA, "Modules/HomerData"),
        (kit / "Module", LAB, "Modules/HomerData"),
        (kit / "App", APP, "App"),
        (ios / "Homer/Features", FEATURES, "App/Shared"),
        (ios / "Homer/Support", SUPPORT, "App/Shared"),
        (ios / "Homer/DesignSystem", ("HomerTheme",), "App/Shared")
    ):
        for name in names:
            result[f"{target}/{name}.swift"] = folder / (name + ".swift")
    for item in ("Contents.json", "CameraCheck.png"):
        result[f"App/Assets.xcassets/AppIcon.appiconset/{item}"] = kit / "AppIcon.appiconset" / item
    for item in ("Contents.json", "AccentColor.colorset/Contents.json"):
        result[f"App/Assets.xcassets/{item}"] = ios / "Homer/Assets.xcassets" / item
    for folder, names in ((kit / "App", APP), (kit / "Module", LAB)):
        require({p.relative_to(folder).as_posix() for p in folder.rglob("*.swift")} ==
                {n + ".swift" for n in names}, f"Review new files in {folder.name}")
    require(len({k.casefold() for k in result}) == len(result), "Colliding file names")
    return result


def tag_square(number: int):
    from reportlab.graphics.barcode.qrencoder import QRCode, QRErrorCorrectLevel

    text = "homer:box:" + TAG_IDS[number]
    code = QRCode(4, QRErrorCorrectLevel.M)
    code.addData(text)
    code.make()
    grid = [[int(cell) for cell in row] for row in code.modules]
    require(len(grid) == 33 and all(len(row) == 33 for row in grid), "Wrong tag size")
    decoder = runpy.run_path(str(ROOT / "scripts/check-carton-label.py"))
    require(decoder["decode"](decoder["bits"](grid)) == text, "QR test self-read failed")
    dots = "".join(f"M{x+4} {y+4}h1v1h-1z" for y, row in enumerate(grid) for x, b in enumerate(row) if b)
    name = "AB"[number]
    return f"""<figure><svg role="img" aria-label="Practice tag {name}" viewBox="0 0 41 41"
        shape-rendering="crispEdges" xmlns="http://www.w3.org/2000/svg">
        <rect width="41" height="41" fill="#fff"/><path d="{dots}" fill="#000"/></svg>
        <figcaption>Tag {name}</figcaption></figure>"""


def tags():
    return """<!doctype html>
<html lang="en"><head><meta charset="utf-8"><title>Two practice tags · Homer</title>
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
<style>
*{box-sizing:border-box}body{margin:0 auto;padding:clamp(18px,4vw,64px);max-width:62rem;color:#19382e;background:#f6f4ee;font:1.125rem/1.55 -apple-system,BlinkMacSystemFont,sans-serif}
main{padding-top:1.5rem;border-top:2px solid #315d48}header{font-size:.85rem;letter-spacing:.11em;text-transform:uppercase;font-weight:650}
h1{font:500 clamp(2.25rem,6vw,4rem)/1.05 Georgia,serif;letter-spacing:-.03em;margin:1rem 0}
p{max-width:60ch}section{display:flex;flex-wrap:wrap;gap:2rem;justify-content:space-evenly;margin:2rem 0}
figure{margin:0;text-align:center;break-inside:avoid}svg{display:block;width:min(100%,328px);height:auto}
figcaption{font-weight:650;padding-top:.6rem;font-size:1.5rem}footer{border-top:1px solid #a6b0a8;padding-top:1rem}
@media print{body{padding:.12in;background:white;font-size:12pt}section{gap:.18in}svg{width:2.55in}h1{font-size:30pt}}
</style></head><body><main><header>Homer &nbsp; / &nbsp; Camera Check</header>
<h1>Two practice tags</h1><p>Print this page or show it on another screen.
In Camera Check, choose <b>Read a label</b>.</p>
<p><b>Tap one</b> · Tap A, check the letter, resume and tap B. Repeat in reverse order.<br>
<b>Collect both</b> · Cover B. Show A twice. Uncover B and wait for both letters without tapping.</p>
<section aria-label="Test codes">""" + tag_square(0) + tag_square(1) + """</section>
<footer>These codes contain made-up box IDs. Keep the white borders.
Use them only for this exercise. Keep them off moving boxes.</footer>
</main></body></html>
"""

def stage(folder: Path):
    """Generate a pristine project without keys, SwiftPM or a developer team."""
    require(not folder.exists() and not folder.is_symlink(), "Choose a fresh project folder")
    folder.mkdir(parents=True)
    for member, source in sources().items():
        target = folder / member
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(checked_source(source))
    if __package__:
        from .print_pack import scan_pack
    else:
        from print_pack import scan_pack

    scan_pack(folder)
    (folder / TAGS).write_text(tags(), encoding="utf-8")
    subprocess.run(["xcodegen", "generate", "--spec", "project.yml"], check=True, cwd=folder)

def project_files(project: Path):
    # Preserve a real ../archive path. Check the components before
    # normalizing so that an alias followed by .. cannot cancel the check.
    project = Path.cwd() / project
    require(project.is_dir() and not any(p.is_symlink() for p in (project, *project.parents)),
            "Expected a regular project folder")
    project = project.resolve(strict=True)
    output = {}
    for path in project.rglob("*"):
        require(not path.is_symlink(), "Linked project member")
        if not path.is_dir():
            require(path.is_file(), "Nonregular project member")
            output[path.relative_to(project).as_posix()] = path.read_bytes()
    return output


def check_info(info: dict, built=False):
    required = "local.homer.camera-check" if built else "$(PRODUCT_BUNDLE_IDENTIFIER)"
    require(info.get("CFBundleIdentifier") == required and info.get("CFBundleDisplayName") == "Camera Check",
            "Wrong project identity")
    require([k for k in info if k.endswith("UsageDescription")] == ["NSCameraUsageDescription"] and
            "test objects" in info["NSCameraUsageDescription"], "Unexpected permission")
    require(not {"UIBackgroundModes", "CFBundleURLTypes", "NSExtension", "NSAppTransportSecurity",
                 "LSSupportsOpeningDocumentsInPlace", "UIFileSharingEnabled"}.intersection(info), "Unexpected capability")


def check_definition(project: Path, files: dict):
    """Read every target's source phase, including paths in nested groups."""
    check_info(plistlib.loads(files["Info.plist"]))
    review = runpy.run_path(str(ROOT / "scripts/check-ios-resources.py"))
    review["cover_wiring"](files["App/CameraCheckApp.swift"].decode(),
                           files["App/Shared/PrivacyCoverWindowController.swift"].decode(),
                           files["App/Shared/PrivacyCoverView.swift"].decode(), "Camera Check")
    require(plistlib.loads(files["PrivacyInfo.xcprivacy"]) == {
        "NSPrivacyTracking": False, "NSPrivacyTrackingDomains": [], "NSPrivacyCollectedDataTypes": [],
        "NSPrivacyAccessedAPITypes": []
    }, "Unexpected privacy declaration")
    workspace = ET.fromstring(files[f"{PROJECT}/project.xcworkspace/contents.xcworkspacedata"])
    require([v.get("location") for v in workspace] == ["self:"], "External Xcode workspace")
    scheme = ET.fromstring(files[SCHEME])
    require(not list(scheme.iter("ExecutionAction")), "Unexpected scheme action")
    steps = list(scheme.iter("BuildActionEntry"))
    require(len(steps) == 1 and steps[0].get("buildForRunning") == "YES" and
            steps[0].get("buildForArchiving") == "NO", "Expected one run-only build")
    require(all(ref.get("BlueprintName") == NAME and ref.get("ReferencedContainer") == f"container:{PROJECT}"
                for ref in scheme.iter("BuildableReference")), "Unexpected scheme target")
    require(all(v.get("buildConfiguration", "Debug") == "Debug" for v in scheme.iter()), "Expected Debug only")
    require(not any(v.tag in ("CommandLineArgument", "EnvironmentVariable", "PathRunnable",
                              "PreActions", "PostActions") for v in scheme.iter()), "Unexpected launch setting")

    raw = subprocess.check_output(["plutil", "-convert", "json", "-o", "-", str(project / PROJECT / "project.pbxproj")])
    require(not any(token in raw for token in (b"/Users/", b"../", b"file:", b"packageReferences\":[{",
                                               b"ENTITLEMENTS", b"PROVISIONING_PROFILE", b"scriptText")),
            "External setting, release settings or identity present")
    data = json.loads(raw)
    objects = data["objects"]
    allowed = set("""PBXProject PBXGroup PBXFileReference PBXBuildFile PBXNativeTarget PBXTargetDependency
                   PBXContainerItemProxy PBXSourcesBuildPhase PBXResourcesBuildPhase PBXFrameworksBuildPhase
                   XCConfigurationList XCBuildConfiguration""".split())
    require(all(o["isa"] in allowed for o in objects.values()), "Unexpected project type or build script")
    targets = [o for o in objects.values() if o["isa"] == "PBXNativeTarget"]
    require(len(targets) == 4 and {o["name"] for o in targets} == set(MODULES + (NAME,)), "Unexpected target set")
    configs = [o for o in objects.values() if o["isa"] == "XCBuildConfiguration"]
    require(len(configs) == 5 and all(o["name"] == "Debug" and not o.get("baseConfigurationReference")
                                     for o in configs), "Unexpected configuration")
    settings = [o["buildSettings"] for o in configs]
    require(all(not s.get("DEVELOPMENT_TEAM") and not s.get("OTHER_SWIFT_FLAGS") for s in settings),
            "Developer team or compiler override found")
    require([s["PRODUCT_BUNDLE_IDENTIFIER"] for s in settings if "PRODUCT_BUNDLE_IDENTIFIER" in s] ==
            ["local.homer.camera-check"], "Unexpected bundle identifier")
    require([s["SWIFT_ACTIVE_COMPILATION_CONDITIONS"] for s in settings if "SWIFT_ACTIVE_COMPILATION_CONDITIONS" in s]
            == ["DEBUG HOMER_CAMERA_CHECK"], "Unexpected build condition")
    project_node = objects[data["rootObject"]]
    require(not project_node.get("packageReferences"), "Unexpected package references")
    paths = {}

    def visit(key: str, parent: Path):
        obj = objects[key]
        source, leaf = obj["sourceTree"], obj.get("path", "")
        require(not leaf or (Path(leaf).name == leaf and not leaf.startswith(".")), "Unsafe project path")
        full = parent / leaf
        if obj["isa"] == "PBXGroup":
            require(source == "<group>", "Unexpected group root")
            for child in obj["children"]:
                visit(child, full)
        else:
            require(obj["isa"] == "PBXFileReference", "Unexpected project reference")
            if source == "BUILT_PRODUCTS_DIR":
                require(leaf in [NAME + ".app", *[f"lib{m}.a" for m in MODULES]], "Unexpected product")
            else:
                require(source == "<group>" and key not in paths, "External or repeated project reference")
                paths[key] = full.as_posix()

    visit(project_node["mainGroup"], Path())
    require(set(paths.values()) == {f for f in files if f.endswith(".swift")} |
            {"PrivacyInfo.xcprivacy", "App/Assets.xcassets"}, "Unexpected project file references")
    for target in targets:
        app = target["name"] == NAME
        kind = "application" if app else "library.static"
        require(target["productType"] == f"com.apple.product-type.{kind}", "Wrong product type")
        phases = [objects[k] for k in target["buildPhases"]]
        require(sorted(p["isa"] for p in phases) == sorted(["PBXSourcesBuildPhase"] +
                (["PBXResourcesBuildPhase", "PBXFrameworksBuildPhase"] if app else [])), "Unexpected build phase")
        for phase in phases:
            refs = [objects[k]["fileRef"] for k in phase["files"]]
            if phase["isa"] == "PBXFrameworksBuildPhase":
                actual = [objects[k]["path"] for k in refs]
                expected = [f"lib{module}.a" for module in MODULES]
            else:
                actual = [paths[k] for k in refs]
                prefix = "App/" if app else f"Modules/{target['name']}/"
                expected = ([f for f in files if f.startswith(prefix) and f.endswith(".swift")]
                            if phase["isa"] == "PBXSourcesBuildPhase" else ["App/Assets.xcassets", "PrivacyInfo.xcprivacy"])
            require(sorted(actual) == sorted(expected), "Wrong source or resource set in " + target["name"])


def digest(files):
    return "".join(f"{hashlib.sha256(data).hexdigest()}  {name}\n"
                   for name, data in sorted(files.items()) if name != MANIFEST).encode()


def inspect_project(project: Path, manifested=False):
    inputs = sources()
    files = project_files(project)
    expected = set(inputs) | {f"{PROJECT}/project.pbxproj", f"{PROJECT}/project.xcworkspace/contents.xcworkspacedata",
                              SCHEME, PAGES, TAGS}
    if manifested:
        expected.add(MANIFEST)
        require(files.get(MANIFEST) == digest(files), "Stale project manifest")
    require(set(files) == expected, "Unexpected or missing project members")
    for name, source in inputs.items():
        require(files[name] == checked_source(source), f"Changed input {name}")
    for name, approved in REVIEWED_EXAMPLES.items():
        require(hashlib.sha256(files[name]).hexdigest() == approved,
                f"Unexpected practice file {name}. Compare with the reviewed print and tag versions.")
    check_definition(project, files)
    return files


def archive_bytes(files):
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w") as bundle:
        for name, data in sorted(files.items()):
            member = zipfile.ZipInfo(f"{FOLDER}/{name}", date_time=(2026, 12, 30, 0, 0, 0))
            member.create_system = 3
            member.external_attr = 0o100644 << 16
            bundle.writestr(member, data, compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)
    return out.getvalue()


def export(destination: Path):
    require(not destination.exists() and not destination.is_symlink(), "Choose an unused destination")
    with tempfile.TemporaryDirectory() as temporary:
        folder = Path(temporary).resolve() / FOLDER
        stage(folder)
        files = inspect_project(folder)
        files[MANIFEST] = digest(files)
        data = archive_bytes(files)
        with zipfile.ZipFile(io.BytesIO(data)) as bundle:
            require(bundle.testzip() is None, "ZIP check failed")
            bundle.extractall(folder.parent / "extracted")
        require(inspect_project(folder.parent / "extracted" / FOLDER, manifested=True) == files, "Bad copy")
        destination.mkdir(parents=True)
        with (destination / ARCHIVE).open("xb") as handle:
            handle.write(data)
        print(f"{len(files)} files, {sum(f.endswith('.swift') for f in files)} Swift sources, " +
              f"{len(data)} bytes, {hashlib.sha256(data).hexdigest()}  {ARCHIVE}")

def unpack(archive: Path) -> Path:
    """Only the released copy. Verify in private before creating a project."""
    archive = Path.cwd() / archive
    require(archive.is_file() and not any(p.is_symlink() for p in (archive, *archive.parents)),
            "Use a regular ZIP file in a folder without aliases.")
    archive = archive.resolve(strict=True)
    target = archive.parent / FOLDER
    require(not target.exists() and not target.is_symlink(),
            f"{FOLDER} already exists. Put the ZIP in a new folder to keep your work.")
    # Read at most a little more than the reviewed archive. Keep using these
    # bytes so the original file cannot change between the check and extract.
    with archive.open("rb") as reader:
        data = reader.read(4 * 1024 * 1024)
        require(not reader.read(1) and hashlib.sha256(data).hexdigest() == REVIEWED_ZIP,
                "Use the reviewed ZIP and its matching source checkout.")
    with tempfile.TemporaryDirectory() as temp:
        isolated = Path(temp).resolve()
        with zipfile.ZipFile(io.BytesIO(data)) as bundle:
            bundle.extractall(isolated)
        verified = inspect_project(isolated / FOLDER, manifested=True)
    # A private, exclusive directory. Never merge with an edited checkout.
    target.mkdir(mode=0o700)
    for member, content in verified.items():
        path = target / member
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open("xb") as output:
            output.write(content)
    require(project_files(target) == verified, "Extracted files changed. Stop before opening Xcode.")
    return target


def check_linkage(libraries: str, symbols: str, platform: str, build: str):
    """Share the shipping API expectations, excluding library photo import."""
    review = runpy.run_path(str(ROOT / "scripts/check-ios-resources.py"))
    for name in review["CAMERA_FRAMEWORKS"] + ("PDFKit", "ImageIO"):
        if name != "PhotosUI":
            require(f"/System/Library/Frameworks/{name}.framework/{name} (" in libraries,
                    f"Missing scanner framework {name}")
    for name in review["CAMERA_CLASSES"]:
        require("_OBJC_CLASS_$_" + name in symbols.splitlines(), f"Missing scanner class {name}")
    for name in review["SCENE_IMPORTS"]:
        require(name in symbols.splitlines(), f"Missing scene privacy symbol {name}")
    for name in review["CAMERA_SWIFT"]:
        if "PhotosPicker" not in name:
            require(name in symbols, f"Missing scanner API {name}")
    for marker in ("CloudKit", "CKContainer", "GRDB", "HomerGateway", "URLSession", "NSURLConnection",
                   "PhotosPicker", "PHPhotoLibrary", "HouseholdStore", "SecItemAdd", "NSFileManager",
                   "NSPersistentContainer", "Network.framework", "Photos.framework", "PhotosUI.framework"):
        require(marker not in libraries and marker not in symbols, f"Unexpected linked dependency {marker}")
    require(platform in ("IOS", "IOSSIMULATOR") and re.search(rf"(?m)^\s*platform {platform}$", build)
            and re.search(r"(?m)^\s*minos 26\.0$", build), "Wrong architecture platform or OS minimum")


def inspect_product(product: Path, platform: str):
    """Check the unsigned build, including the Debug dylib when present."""
    files = project_files(product)
    product = product.resolve(strict=True)
    info = plistlib.loads(files["Info.plist"])
    check_info(info, built=True)
    require(info["NSCameraUsageDescription"] == plistlib.loads(
        (ROOT / "ios/CameraCheck/Info.plist").read_bytes())["NSCameraUsageDescription"], "Camera text changed")
    require(info["MinimumOSVersion"] == "26.0" and info["UIDeviceFamily"] == [1, 2] and
            info["CFBundleExecutable"] == NAME and info["DTPlatformName"] ==
            ("iphoneos" if platform == "IOS" else "iphonesimulator"), "Wrong built platform or device types")
    require(info.get("UIRequiredDeviceCapabilities", []) in ([], ["arm64"], {"arm64": True}),
            "Camera or LiDAR improperly required for launch")
    require(files["PrivacyInfo.xcprivacy"] == (ROOT / "ios/CameraCheck/PrivacyInfo.xcprivacy").read_bytes(),
            "Changed privacy manifest")
    require(files.get("Assets.car") and info.get("CFBundleIcons", {}).get("CFBundlePrimaryIcon", {}).get(
        "CFBundleIconName") == "AppIcon", "Missing compiled app icon")
    known = {"Info.plist", "PkgInfo", NAME, NAME + ".debug.dylib", "__preview.dylib",
             "PrivacyInfo.xcprivacy", "Assets.car"}
    require(all(p in known or re.fullmatch(r"AppIcon[\w@~]+\.png", p) for p in files), "Unexpected app content")
    main = product / NAME
    code = product / (NAME + ".debug.dylib")
    binary = code if code.exists() else main
    for executable in {main, binary}:
        archs = subprocess.check_output(["xcrun", "lipo", "-archs", executable], text=True).split()
        require(archs == ["arm64"], "Expected an unsigned arm64 validation build")
    libraries = subprocess.check_output(["xcrun", "otool", "-L", binary], text=True)
    symbols = subprocess.check_output(["xcrun", "nm", "-arch", "arm64", "-u", "-j", binary])
    names = subprocess.check_output(["xcrun", "swift-demangle"], input=symbols).decode()
    build = subprocess.check_output(["xcrun", "vtool", "-show-build", binary], text=True)
    check_linkage(libraries, names, platform, build)
    print(f"Camera Check · {platform} arm64 · local camera imports and app resources verified. No camera used.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--export", type=Path, help="Write the private ZIP in a new folder")
    mode.add_argument("--unpack", type=Path, help="Verify the released ZIP and create a new folder next to it")
    mode.add_argument("--check", type=Path, help="Inspect a fresh extracted project before opening Xcode")
    mode.add_argument("--device", type=Path, help="Inspect an unsigned arm64 iOS build")
    mode.add_argument("--simulator", type=Path, help="Inspect an unsigned arm64 simulator build")
    args = parser.parse_args()
    if args.export:
        try:
            from reportlab.graphics.barcode import qrencoder
            from reportlab.pdfgen import canvas
        except ImportError:
            parser.error("Export needs Python with ReportLab (reviewed with 4.4.9). "
                         "Use --check on an extracted copy without ReportLab.")
        if not shutil.which("xcodegen"):
            parser.error("Export needs XcodeGen. Use --check on an extracted copy without XcodeGen.")
        export(args.export)
    elif args.unpack:
        folder = unpack(args.unpack)
        print(f"Verified and extracted a new copy next to the ZIP. Open {folder.name}/{PROJECT} in Xcode.")
    elif args.check:
        files = inspect_project(args.check, manifested=True)
        print(f"Verified {len(files)} files including the sources, project membership, manifest and exercises.")
    elif args.device:
        inspect_product(args.device, "IOS")
    else:
        inspect_product(args.simulator, "IOSSIMULATOR")


if __name__ == "__main__":
    try:
        main()
    except ValueError as problem:
        raise SystemExit(f"Camera Check stopped. {problem}") from None
