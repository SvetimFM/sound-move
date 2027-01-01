# iOS packaging and privacy checks

## Source checkout

The standard XcodeGen project is the release source. Run from its repository root.
Keep real credentials out of examples and build logs.

```sh
test -f ios/Config/Secrets.xcconfig || cp ios/Config/Secrets.example.xcconfig ios/Config/Secrets.xcconfig
pnpm ios:project
python3 -B scripts/check-ios-resources.py
python3 -B scripts/test_ios_resources.py
```

The check reads Xcode's generated project with `plutil`. It resolves parent groups
and per-target resource references so two files named `PrivacyInfo.xcprivacy`
cannot be mistaken for each other. It checks both configurations of the three
products, extension embedding, App Group, App Attest environment, version
variables, camera purpose, Release configuration, blank Release token,
icon dimensions and pixel formats.

For each target including UI tests, it compares the list of Swift sources
in the generated build phases with files on disk. The app and rehearsal
must include every app source exactly once. The extension gets its own
sources and the two shared preparation files. UI tests must target the
isolated rehearsal app on a simulator. Regenerate the project after
adding a file even if both app targets still agree.

The [negative controls](../../scripts/test_ios_resources.py) change the
project description in memory. They try a missing source in both targets,
a duplicate, a different UI test host, the wrong entitlements, mixed
rehearsal and service settings, and a changed release address. They
also exercise the executable and property list checks with test inputs.
No device, signing profile, personal file or service call is needed.

## What belongs where

| Target | Purpose | Resources |
| --- | --- | --- |
| Homer | Moving and household record | App manifest, asset catalog, two moving worksheets, bilingual rental and moving-day guides, GRDB's resource bundle and the embedded Share extension |
| HomerShare | Local staging for a person to review | Its own manifest. No gateway config, app icon or household database |
| HomerRehearsal | Isolated Simulator practice | App manifest, same source and asset catalog, same guides and GRDB bundle. No extension, signing entitlements or gateway config |

The app and extension share the project version settings and an inbox
folder. Only the app uses its preferences.

### Reason inventory

Use Apple's [reason codes](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons)
and [TN3183](https://developer.apple.com/documentation/technotes/tn3183-adding-required-reason-api-entries-to-your-privacy-manifest)
to recheck this list as API use changes.

| Category | Targets | Reason and source |
| --- | --- | --- |
| File timestamp | All three | `C617.1` for app and group files. `SharedQueue` checks file identity, age and size using descriptor metadata. The app also checks local evidence, temporary imports, storage and CloudKit assets. |
| File timestamp | All three | `3B52.1` for files the user chooses. `SharePreparation` reads a selected representation from a provider. The app checks the chosen PDF, guide or condition image. |
| File timestamp | App and rehearsal | `DDA9.1` for showing the local inbox arrival and expiry derived from the staged file in `SharedFileButton`. These times stay local. A document import records a fresh event time. |
| User defaults | App and rehearsal | `CA92.1`. `RootView` remembers the last open move and `AppEnvironment` keeps the writing-device UUID in the app’s own defaults. Neither reads shared or unrelated preferences. |

A check of the linked executables can supplement a source review. For example,
inspect undefined symbols with `nm -u`, including `_lstat`, `_fstat`, Foundation
modification date APIs and `NSUserDefaults`. Symbol inspection alone cannot
establish purpose, complete coverage or policy compliance.

These manifests declare required reasons and disable tracking. The app's also
declares two collected types, other user content and photos or videos: what a
person asks Homer to read goes through our service to an AI provider. Both are
for app functionality, not linked to a person and not used for tracking. The
App Store privacy answers have to say the same. The check fails if the manifest
stops declaring them.

The app answers `ITSAppUsesNonExemptEncryption` with no. All of its encryption
is Apple's: HTTPS through URLSession, CryptoKit, CommonCrypto, the Keychain and
CloudKit. The check fails if a package that brings its own is added, so the
answer gets looked at again.
Reconcile the [privacy manifest](https://developer.apple.com/documentation/bundleresources/privacy-manifest-files)
and App Store disclosures with the actual deployed gateway, logging,
authentication, hosting, model providers and retention terms before distribution.
Inspect GRDB's own manifest in its bundle. Generate and read Xcode’s privacy
report from the signed archive. Review permission prompts on a device.

## Icon and asset catalog

The original mark combines a gable and a taped carton. The file generator uses
Core Graphics paths and gradients. No text, third-party art or pre-rounded mask
is part of the sources. Following Apple's
[asset catalog instructions](https://developer.apple.com/documentation/xcode/configuring-your-app-icon)
and [icon guidance](https://developer.apple.com/design/human-interface-guidelines/app-icons),
the three 1,024-pixel squares supply an opaque default, a transparent dark
variant and a grayscale tint source. Check each at 20, 40, 60 and 100 pixels
in addition to the larger artwork. Check clear and tinted system treatments
on device. A preview sheet only approximates the final mask.

```sh
scratch="$(mktemp -d)"
swift scripts/MakeHomerIcon.swift "$scratch"
open "$scratch/proof.png"
mkdir -p "$scratch/catalog"
xcrun actool ios/Homer/Assets.xcassets --compile "$scratch/catalog" \
  --output-format human-readable-text --notices --warnings --platform iphonesimulator \
  --minimum-deployment-target 26.0 --target-device iphone --app-icon AppIcon \
  --accent-color AccentColor --output-partial-info-plist "$scratch/catalog/info.plist"
python3 scripts/check-ios-resources.py --catalog "$scratch/catalog"
```

Use `swift scripts/MakeHomerIcon.swift` with no argument to deliberately
regenerate the three tracked images. A different toolchain can change PNG
compression. Compare the rendered artwork, formats and catalog too.

## Release product

Build on a Mac with normal access to Xcode, the package cache and an
installed iOS SDK. These checks do not install, sign or upload anything.

```sh
scratch="$(mktemp -d)"
xcodebuild build -project ios/Homer.xcodeproj -scheme Homer -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$scratch" CODE_SIGNING_ALLOWED=NO
python3 scripts/check-ios-resources.py \
  --app "$scratch/Build/Products/Release-iphoneos/Homer.app"
```

The optional built-product pass checks the processed app and extension property
lists, version and build number, executables, primary icon, accent color, resource
placement, all four reviewed PDF files, required reason declarations and
GRDB bundle. It checks the release gateway against the expected address
and rejects gateway configuration in the Share extension. Changing that
address calls for reviewing the deployment and updating the check along
with the configuration. An address match does not establish control of
the service or a working App Attest environment.

The check also looks for the example token across the product and the
`--homer-` launch switches and rehearsal identifier in both executables.
It rejects the scripted gateway, camera walkthrough and sample packing,
carton and reservation responses even if no launch switch survives.

A staged Release build with one compiler worker retained three screenshot
strings in the app. The app already chose the scripted client only in
Debug. Both binaries also retained a walkthrough script and a sample
packing response. The [gateway fixture](../../ios/Packages/HomerGateway/Sources/HomerGateway/FakeGatewayClient.swift)
and [walkthrough stepper](../../ios/Packages/HomerDomain/Sources/HomerDomain/WalkthroughStepping.swift)
now compile only for Debug and for Mac package builds used by the tests.
The three sample response methods have the same restriction. Screenshot
launch flags inside the client are Debug only. Keep the positive Debug and rehearsal
builds alongside the Release check. Test both device and simulator products
with a single compiler worker as well as the ordinary distribution build.

A string scan cannot determine what every code path will do. Run the
[simulator rehearsal](ios-rehearsal.md) and signed device checks separately.
Examine the entitlements in the signed archive, especially App Attest,
the push environment, iCloud and the shared group. Successful linking
does not verify provisioning.

### Check what the phone can ask for

The camera [purpose string](https://developer.apple.com/documentation/bundleresources/information-property-list/nscamerausagedescription)
is part of this pilot’s review. The app currently declares one camera
explanation. The Share extension declares no permission explanations.
The checks read both the source and processed property lists. A second
purpose, a device-specific version or a change of wording requires a
fresh review. [Localized property lists](https://developer.apple.com/library/archive/documentation/General/Reference/InfoPlistKeyReference/Articles/AboutInformationPropertyListFiles.html)
can supply text from a separate file. The current app and extension
have no such overrides. When adding them, check the text in each
language on hardware and extend the list of reviewed inputs.

Check the complete product, including its embedded targets. The review
covers the app, one Share extension and the three
[privacy manifests](https://developer.apple.com/documentation/bundleresources/privacy-manifest-files)
for Homer, HomerShare and the pinned GRDB package. The isolated rehearsal
has no extension. The checker compares each expected file as a property
list, preserving value types and ignoring XML versus binary encoding.
A missing, moved, changed or additional declaration requires inspection.
Review changes to package inputs before updating these expectations.

Run the signed app in each supported language on authorized devices.
Read the prompt when first opening the camera. Also open the Share
extension, select one picture and try the generated check without a
camera. Verify when each prompt appears and monitor the camera indicator.
These file checks cannot establish which prompts actually appear,
whether permission is respected or what a service does with an image.

## Rehearsal product

Build the isolated app and UI tests for a generic simulator from a
fresh project. Inspect both products without starting a simulator.

```sh
pnpm ios:rehearse build-for-testing
products="${HOMER_BUILD_ROOT:-ios/.derived-data}/rehearsal/Build/Products"
python3 -B scripts/check-ios-resources.py \
  --rehearsal "$products/Debug-iphonesimulator/HomerRehearsal.app"
```

The check expects the rehearsal ID, simulator platform, empty service
configuration, the same app resources as the Release product and no
embedded Share extension. It reads the one launch helper currently
used in [the UI suite](../../ios/HomerUITests/HomerUITests.swift).
The helper must set a fresh run identifier and pass both fake services
along with the selected options. Update the check if you change this
pattern. It reads literal Swift declarations and cannot follow arbitrary
program logic.

Each distinct `--homer-` option used by the suite must appear as a whole
option in the executable or Xcode's [debug library](https://developer.apple.com/documentation/xcode/understanding-build-product-layout-changes).
For example, finding `--homer-seed-inbox-pdfs` cannot establish that
`--homer-seed-inbox` is present too. The test bundle must also contain
the launch options. The check looks beside the app for
`HomerUITests-Runner.app` and inspects the runner and test bundle
identifiers. The method names it finds must match the synchronous
test declarations, including the extra error parameter for throwing
methods. This check assumes the observed build layout and selector
format. Review it after an Xcode or test framework change.

A matching string does not prove an option was passed, handled
correctly or even reachable. Run the
[short move](ios-rehearsal.md#check-the-ten-release-criteria-first)
and the complete UI suite on a spare simulator.

## Orientation, interruption and image handling

The iPhone window keeps its portrait layout. On iPad, the main and rehearsal
apps support all four orientations and a resizable window. The resource test
checks the source plist and also the processed device family and orientation
keys when given `--app`. See Apple's
[guidance on iPad windowing](https://developer.apple.com/documentation/technotes/tn3192-Migrating-your-app-from-the-deprecated-UIRequiresFullScreen-key).

`CameraRotation` uses the active rear camera and the actual preview layer.
Apply the [preview angle](https://developer.apple.com/documentation/avfoundation/avcapturedevice/rotationcoordinator/videorotationangleforhorizonlevelpreview)
to the preview connection. Use the
[capture angle](https://developer.apple.com/documentation/avfoundation/avcapturedevice/rotationcoordinator/videorotationangleforhorizonlevelcapture)
at the shutter and for the continuing video-data output. Check support before
applying either. The two angles may differ, even on a phone with a portrait
interface. See Apple's [rotation example](https://developer.apple.com/documentation/avfoundation/supporting-device-rotation-in-your-camera-app).

A single presentation may progress from permission through preparation,
startup, preview and one still photo. Any stage can end it. A later start
callback or authorization result cannot reopen that camera. The shutter waits
for a running session and the final delegate callback handles an early error.
Backgrounding stops capture. The room's final request follows the SwiftUI task
lifetime. A request already handed off cannot be recalled.

`CameraSessionStateTests` tries every late transition after stopping at each
stage. `CameraOrientationTests` starts with known colored quadrants, eight
EXIF placements, a synthetic GPS block and a camera make marker. It examines
actual pixels from re-encoded storage, both photo-analysis paths, the
comparison view's decoder, the claim image decoder and the paper scan. The
last check also draws the four rotations back out of a real one-page PDF.
Examine tests for platform-specific HEIC and Vision behavior separately.

Use a test chart and an otherwise empty room for the checks below. Keep service
requests off or use a build with synthetic adapters. Do not photograph a
customer's home, keys, access codes or real paperwork for this exercise.

1. Try both landscape directions and upside-down portrait on iPad. Repeat in
   a short split window. On a phone turn the device sideways while its
   interface stays upright. Fill the frame with four labeled corners.
2. Open Room photos, the paper camera, a box and a damage record. Verify all
   corners are visible, the source is upright on reopening and no controls
   disappear on a white wall. Check a saved photograph against its export.
3. Start a fresh walkthrough and box session. Rotate slowly, then quickly.
   Compare the preview to sampled frames and the image kept on review.
   Confirm the status and close control remain reachable at large text sizes.
4. Repeat with access denied, no camera, a system interruption and a pending
   prompt. Close during a frame, while finishing a room and on an incoming
   call. Reopen after backgrounding. Check the camera indicator turns off
   and there is no extra recognition request, duplicate item or blank file.

These last checks require hardware. Compiling and exercising the image codecs
cannot test a camera sensor, accelerometer, layout on glass or a system prompt.
