# Camera Check on a test device

Use this private development build to answer one question. Can this
Apple device perform each local capture step before a household, account
or online service enters the picture?

**The real device result is open.** A successful build, a generated
example and a live scan are three different kinds of evidence. Keep a
separate record for each. Camera Check cannot sign off a release.

## Open the project

1. Use an authorized test phone or tablet, a Mac with Xcode and a
   matching iOS SDK. The project targets iOS and iPadOS 26 or later.
   Set up a clear, well-lit space with a table, two chairs and an empty
   carton. Use only the practice pages and tags. Keep people, mail,
   screen notifications and personal belongings out of the frame.
2. Extract **Homer - camera check.zip**. It contains private Swift
   source and a project. Keep it separate from public materials, review
   invitations and any signed build. Open **Start here.txt** first.
   From that folder in Terminal, run `shasum -a 256 -c Contents.sha256`
   before modifying anything. Every listed file should say OK.
3. Open **HomerCameraCheck.xcodeproj**, pick the **HomerCameraCheck**
   scheme and select the authorized test device. With your authorized
   development team, use a unique test ID in **Signing & Capabilities**.
   This build has its own permissions. Never use the production identity
   or grant cloud or app group capabilities. Follow
   [Apple’s device setup and signing guide](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices).
   Signing or pairing may contact Apple. Keep any resulting credentials
   and device identifiers out of the review packet.
4. Build and run the Debug app. Look for the amber carton icon labeled
   **Camera Check**. Once installed, disconnect networking. Use the
   supplied PDF and **Test tags.html** on paper or on a second screen.
   No Homer account or service key is needed. Use generated examples
   only in a simulator.
5. Scroll to the bottom of the opening screen. Record **App version**,
   **Build** and **OS version** as shown. Leave unavailable fields blank.
   The installed app reads its own [version](https://developer.apple.com/documentation/bundleresources/information-property-list/cfbundleshortversionstring),
   [build number](https://developer.apple.com/documentation/bundleresources/information-property-list/cfbundleversion)
   and [system version](https://developer.apple.com/documentation/foundation/processinfo/operatingsystemversion).
   The label identifies the product and flags a simulator. It cannot
   establish signing, the source revision or a successful scan.

## Seven exercises

| Exercise | What to do | Evidence to keep |
| --- | --- | --- |
| Four examples | Run before opening any camera. Stop and try again. | Separate list, QR, JPEG and HEIC outcomes. Record any permission prompt as unexpected here. An encoder failure leaves decoding untested. |
| Measure furniture | On LiDAR hardware, use the same long table and two chairs three times. Use the inch rows on page 1. Also try a device without LiDAR. | Record width, depth, height and each missing or extra object. Watch for swapped axes, uncertain labels and omitted surfaces. A type confidence rating cannot establish dimensions or fit. A device without support should still offer the other checks. |
| Take a picture | Photograph a practice page upright and sideways. Close before taking one, then retry. | Did the preview appear before the shutter became usable? Did the page come back upright with all four corners visible? A preview alone cannot verify the returned image. |
| Read one list | Frame just the six lines on page 2, then page 3. Select English or Español to match the sheet. | Look for two separate chair lines, 4 lamps, a mirror without a count and 3 plates. Mark any missing, extra, reordered or uncertain rows. The synthetic code must never be an item. One omitted line alone cannot establish which one was dropped. |
| Scan two pages | Scan pages 4 and 5 together, pickup then delivery. Try one page, three pages and cancellation. | A complete pair opens two PDF previews. Check pickup and the $240 request, then delivery and the $100 paid. Read the edges. Expect no partial pair after an error. |
| Read a label | Under **Tap one**, tap A then resume for B. Repeat in reverse order. [Try both tags](#collect-both-tags) without tapping. | Only the tapped letter should appear in single mode. Record the automatic check separately. Other codes should return a generic message. No URL, label contents or box record should appear. |
| Check a live view | Move between a detailed shelf and a blank wall. Try a steady hold, a turn and a loss of focus. Stop while moving. | Separate a visible preview from any selected frames. Compare first or changed views, steady holds, detail hints and interruptions. A frame count cannot establish item recognition. |

Repeat camera paths with denial, interruption, switching away, large
text, rotation, VoiceOver and both appearances. Each exercise should
stop on exit. Backgrounding discards temporary results. No unfinished
result should reappear after a restart. Stop testing for an unexplained
camera start, an active camera after exit, a household change, an
unexpected upload, or a result that belongs to another run.

## Collect both tags

Stay in **Read a label**. Use **Test tags.html** from the same
private ZIP. Try the first task with both tags visible and **Tap
one** selected. Wait before tapping. Look for just the tapped
letter. Resume the camera for the second letter.

1. Choose **Collect both**. Cover B and start the camera. Move the
   practice sheet out of frame and back. A should count just once.
   The scanner may deliver only one detection of a repeated code.
   The result should be one of two until B appears.
2. Uncover B and keep both white borders in view. Leave the screen
   alone. Look for **Tag A and Tag B** and an automatic pause. Check
   the camera indicator. Compare with the letters on the page.
3. Try again. After A, pause on purpose. Cover A and resume with B
   alone. The result should now contain only B. Switch to **Tap one**.
   Expect a pause, cleared letters and no automatic restart. Check
   again after interrupting a permission request.
4. Show only an unrelated synthetic code. Check for a generic
   message. Stop if an unexpected link opens or a raw code appears.
   Record issues separately for tapping, collection and restarting.
   These results cannot establish whether a household handoff saved.

## Return to Homer

Record only the build, broad device class, OS, date, exercise, expected
and observed result, and whether the reviewer would block a release.
Keep skipped, unavailable, failed and untried separate. Use a private
sheet labeled **Camera Check** or the blank **Camera Check trials**
page in the private owner packet. The trial log needs a separate save.
For the [table check](room-scan.md#match-the-tape-and-device), use
a tape in inches and copy either feet or inches from the screen.
Select the same unit on the sheet before entering the first number.
[Check a second iPad window](room-scan.md#protect-two-windows) if the
system supports it. Omit identifiers, screen captures of
real rooms, original camera data, addresses and raw logs. Clear the
exercise, remove the test app, and keep the local project private.
No statement about operating system caches or diagnostics is implied.

In the signed Homer candidate, use a new synthetic household. Repeat
[the complete device protocol](room-scan.md) with separate records.
Test consent, saved inventory, local encryption, cancellation, duplicate
handling, application restart, the photo picker, sharing and sync.
Use pages 6 and 7 to compare the separate sample offer with the items
actually moving. The private kit never confirms a count, verifies a
mover, accepts an agreement or sends a frame for online recognition.

## Check the ZIP in one step

Use this option with a matching trusted Homer source checkout and the
original **Homer - camera check.zip**. Unpack the source ZIP if needed.
On an Xcode Mac put the camera ZIP next to the source folder, inside a
regular folder you can write to. Leave both ZIPs private. From the
source root run this single command.

```sh
/usr/bin/python3 -B scripts/pilot/camera_kit.py --unpack "../Homer - camera check.zip"
```

The command checks the release bytes before reading any entries. It
checks a private temporary copy against the sources, project settings,
practice pages, test labels and file manifest. On success, open the new
**Homer Camera Check** folder beside the ZIP. Read **Start here.txt**
and continue with step 3 above. No project opens on its own. If the
folder already exists, move a copy of the ZIP to a different empty
folder and change the path in the command. Keep your working copy.

To check an already extracted, unmodified folder, use the following
command. The example assumes the project is inside a sibling folder
called **camera-review**. The command also works on the copy created
above if you omit **camera-review/** from the path.

```sh
/usr/bin/python3 -B scripts/pilot/camera_kit.py --check "../camera-review/Homer Camera Check"
```

Use a folder without symbolic links in its path. Stop if any file is
unexpected. Check before opening Xcode or adding notes. Either check
uses standard Python and Mac tools. Neither verifies an edited project
or a signed installation. Use a new, trusted copy if in doubt.

## Reproduce the project

These steps are for maintainers in the source checkout. XcodeGen
2.44.1 and Python 3.12 with ReportLab 4.4.9 were used for export.
Use the Python interpreter with ReportLab for the export command.
The extracted project and its check need neither ReportLab nor
XcodeGen. The trial log command uses Node.js.

```sh
python3 -B scripts/test_camera_kit.py
node scripts/pilot/scan_log.mjs "../Camera Check trials.html" --camera-check
python3 -B scripts/pilot/camera_kit.py --export ../camera-review
cd ../camera-review
unzip -q "Homer - camera check.zip"
cd -
project="../camera-review/Homer Camera Check"
python3 -B scripts/pilot/camera_kit.py --check "$project"
bash scripts/check-camera-kit.sh "$project"
```

For a new revision that changes the practice PDF or tags, review
the printed pages and independently read both codes. Check the new
files against the supplied examples before updating the two approved
hashes in `scripts/pilot/camera_kit.py`. A regenerated manifest alone
must never admit an altered page or tag. Use the original ZIP from
the export for each distribution rehearsal. After comparing the new
contents with a reviewed version and reproducing the file, update
`REVIEWED_ZIP` for the one-step command. Keep its 4 MiB input limit
in mind if adding files.

Use a fresh output directory. Run the file check before Xcode creates
user settings. The shell command compiles the three extracted modules
and runs synthetic tests locally on a Mac. To inspect a clean unsigned
arm64 build, pass its application folder to
`python3 -B scripts/pilot/camera_kit.py --device` or `--simulator`.
The product check verifies the platform, minimum OS, scanner imports,
purpose text and resources. It does not launch the app.

### Check the printed examples on a Mac

Keep the original extracted folder intact. Work in the matching source
checkout. The default command above checks the entire kit before
compiling. It runs the same page adapter as Camera Check, using the
marked areas on pages 2, 3, 6 and 7. It checks actual rendered ink and
supplies known readings. A correct render does not verify recognition.

For a separate strict test on the same Mac, run this command with the
same project path. This can take several minutes.

```sh
bash scripts/check-camera-kit.sh "$project" --apple
```

* A control failure stops before recognition. Check the project and
  manifest, all four corners and both ends of each printed row.
* The strict test uses Apple Vision on both generated language sheets,
  then tries the three sample lines, a generated QR label, JPEG and HEIC.
  Check each result even if an earlier one fails. A skipped or failed
  reader cannot pass the strict command. It never asks for a home photo.
* Record Mac failures separately. A clean result still leaves camera
  consent, the actual device, lighting, skew, orientation and all
  live tracking and measurement checks open. A match cannot certify the
  automatic removal of private details.

The export keeps the contract and domain files, a short list of
in-memory readers, and exact copies of the app’s camera adapters and
measurement views. The file lists are checked before export. A new
domain or contract file requires reviewing the changed inventory in
`scripts/pilot/camera_kit.py`. The manifest catches accidental changes.
Use a trusted copy of the source for independent verification.
