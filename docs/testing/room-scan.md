# Check a room scan on real hardware

**Open for the pilot.** No physical result is recorded here.
Use B2509–2536
with an authorized test build and a separate test household. Do not
scan a resident’s home, paperwork, faces or family photos. Do not
erase a personal phone to repeat a permission prompt.

If the signed household build is unavailable, [Camera Check](camera-check.md)
can isolate local camera and reader problems on an authorized test device.
Keep its results separate. Return here for the complete Homer trial.

For a short, hosted usability session, use the separate
test move. The participant
can try one goal with optional hints. Keep technical trial notes and
release decisions with the reviewer. A manual correction does not
turn a missed automatic reading into a successful scan.

## Record one trial privately

For the full Homer build use **Scanner trials** in the private owner
folder. The stand-alone [camera project](camera-check.md) has its own
**Camera Check trials** sheet. Keep the correct one open on a second
screen. To make blank pages from source, choose a local
folder outside the checkout and run the following from the root.

```sh
node --test scripts/test-scan-log.mjs
node scripts/pilot/scan_log.mjs "../Scanner trials.html"
node scripts/pilot/scan_log.mjs "../Camera Check trials.html" --camera-check
```

Open the file in a browser. It has no camera, upload, automatic storage
or device lookup. Scroll to the bottom of **Check scanning on this
device** or **Privacy**. Copy **App version**, **Build** and **OS version**
exactly, including dots. Check the product name too. Keep simulator and
rehearsal results separate from device trials. If metadata is unavailable,
leave the corresponding field empty. Use a separate sheet
for each device and each repeat of the protocol. A completed sheet is
a tester’s report. The release reviewer must check the underlying work.

* Use the local day of the trial. A future date is highlighted and
  omitted. If today is marked, check the computer’s date and time zone.
* Use a new sheet for a second attempt. If you change a problem, an
  unavailable check or a missed or interrupted scan, review **Earlier
  selections** in the notes. The earlier concern keeps the trial open
  for review. It may reflect a corrected entry. It does not establish
  that two attempts took place. Explain a correction in the separate
  private record. Keep the original and any repeat.
* **Earlier selections** covers distinct adverse choices on this open
  sheet. There is no history of typed numbers. Closing or reloading
  can lose this record. Check for browser-restored values before a
  new attempt. Save your notes before starting over. Give
  each file its own name so a repeat cannot replace an earlier attempt.
* Record privacy on both phones and tablets. The iPad profiles include
  two window checks even without RoomPlan. Mark a missing setup as
  **Couldn’t run**. An exposed screen or unintended camera use stops
  the trial. Keep that record even after a later successful run.
* Record **Window and live preview** separately from the four generated
  examples. Keep the live room and carton exercises in the approved
  test environment. If it is unavailable, mark **Couldn’t run**.
* Record each generated sample separately. A sample success leaves the
  real camera checks open. Record problems before trying a manual path.
* [Match the tape and device](#match-the-tape-and-device) before
  entering a reading. Keep the long side as the tape width for all
  three attempts. Leave the displayed axes in their original order.
* Record exact floor and opening differences separately on the test
  room’s paper log. Keep them out of support correspondence. The page
  records whether that check was performed. Add any reproduction steps
  to the private issue record using only test data.
* For unexpected capture, transmission, storage, a change without approval
  or a lost record, mark **Stop the trial** immediately. That warning
  stays on the sheet. Stop working with the device and follow the
  incident instructions.
* Choose **Save text file**. If the browser blocks that download, choose
  **Select notes** and copy them to a private file. Check the saved version
  before closing, even for an interrupted session. Closing or reloading
  may lose the entries. Never include these notes with the handouts.

### Match the tape and device

Choose **Units shown on the device** in the trial sheet. Use the
same table and tape measurements throughout the three attempts.

| On the device | Enter on the tape line | Enter from each scan | Differences |
| --- | --- | --- | --- |
| Feet | Inches | Feet with up to one decimal place | Inches, after multiplying the scan by 12 |
| Inches | Inches | Inches with up to one decimal place | Inches |
| Centimeters in Homer | Centimeters | Whole centimeters | Centimeters |

Camera Check shows feet and inches together. Choose one and check
the other reading separately. Match the sheet to the **Units** menu
in the full app. Use a decimal comma or point, without grouping digits.
Copy the rounded display exactly. Use up to two decimal places on
the tape line. Leave unavailable dimensions empty. Once any number
is present, the unit menu is locked. If a correction is necessary,
save the notes and start a fresh sheet or clear all twelve measurements.

For example, a tape width of 167.64 cm and a displayed width of 168 cm
give **+0.36 cm**. Some difference can come from rounding alone. For
each side the sheet shows the largest absolute difference from the tape
and the range from the smallest to the largest scan after all three
readings. An interruption or missing measurement removes that summary.
Keep all results, even when the table was missed.

Reversed width and depth or a reading twice the size of the other one
prompt another look at the units and the object. These checks can miss
errors. Never use them to decide that an item fits through an opening.
Measure by hand. Use the signed numbers for review. A plus sign means
the displayed scan was larger.

## Check scanning without a move

Before setup, keep **Use my own list** selected or choose **Walk through my home**
or **Get a quick estimate**. Below **Start my move**, choose
**Check scanning on this device**. In an open move, the same button
is under **Rooms & inventory**. You can also use the Privacy screen.

The check is optional. Homer generates all four examples in memory.
It does not open Photos or the camera, ask for permission, send to a
service, create a household record or export results. A private build
can be tested in airplane mode. A pre-existing sync is separate.

1. Before the first request, check what the device reports for
   RoomPlan, the document camera and live labels. A supported reader can still need
   permission or be temporarily unavailable. Only show Settings
   when permission has been denied. Return to the sheet and verify it
   picks up a changed permission. Rehearsal and Simulator builds
   must direct the tester to a physical device for this check.
2. Choose **Run sample check**. Check the three displayed lines
   against the results for `2 Chairs`, `4 Platos` and `3 Lamps`.
   The result must indicate a duplicate, wrong count, unavailable
   crop, extra line or low-confidence reading. A user still needs to
   check every count on real paper. The sample never enters Quick picks.
3. Confirm the QR message describes a generated label. This runs
   [Apple Vision on a still image](https://developer.apple.com/documentation/vision/vndetectbarcodesrequest).
   The separate [VisionKit camera reader](https://developer.apple.com/documentation/visionkit/scanning-data-with-the-camera)
   still requires a live label test.
4. Record JPEG and HEIC separately. A failed encode leaves the
   matching format’s decoder untested here. A good encode must
   also decode with the right dimensions, type and black and white
   pattern. Neither sample substitutes for real metadata, color,
   rotation or picker checks.
5. Stop during a run, repeat, lock or background the app and return.
   The previous result should be gone. Reopen the sheet in large
   text, read it with VoiceOver and check dark mode and rotation.
   Return to the same unfinished setup. No extra household, capture,
   inventory change or service request should appear.

For a strict check on a Mac with working Apple media services,
run the following from the repository root. A native failure is
a release issue to investigate. A passing Mac cannot confirm an
iPhone camera, hardware tracking or user permissions.

```sh
HOMER_VERIFY_SCANS=1 HOMER_VERIFY_HEIC=1 HOMER_VERIFY_VISION=1 \
  swift test --package-path ios/Packages/HomerData -j 1 --no-parallel \
  --filter 'B2568|B2635|B2668'
```

The enum-only output of B2668 lists text, label, JPEG and HEIC in
that order. The [sample code](../../ios/Packages/HomerData/Sources/HomerData/ScannerExamples.swift)
uses the normal paper reader and PDF renderer. Check B2661–2676
and record any misses. Continue with the hardware work below even
when all four generated samples succeed.

## What needs hardware

[Apple’s RoomPlan overview](https://developer.apple.com/videos/play/wwdc2022/10127/)
explains the LiDAR requirement and limits of glass and mirrors.
A simulator can exercise selection, storage and review. It cannot
validate camera access, AR tracking, a floor axis or a dimension.

Use one supported iPhone, one supported iPad and one iPhone without
RoomPlan. Record the device class, OS, build, result and date. Keep
serial numbers, Apple accounts, exact addresses, photos and scan files
out of the report. Use the same code revision and build on all three.
Use a signed development or internal build for actual RoomPlan. The
isolated rehearsal never starts a room camera.

## Set up a repeatable room

Choose an uncluttered test area in even light. Use two ordinary
matching chairs and a table that is clearly longer than it is deep.
Treat any appliance as staying behind. Place one empty box nearby
as a reminder to check missed belongings. Use only an area where
you can stand safely. Stop if you cannot see a clear path.

Measure the outside width, depth and height of the table in inches,
including the top. Keep those three numbers in order. Make three
separate scans per supported device. Start from a different clear
view each time. In the second run include the optional room size
and independently measure a rectangular floor and an opening.
Do not count a bounding rectangle as usable floor area.

## Follow the household

1. Prepare a **test household** while connected. Check that its key
   and local record are available. Pause Homer’s online tools. Use
   airplane mode with Wi-Fi off. Open **Rooms & inventory**, choose an origin
   room and **Scan room & add photos → Scan with RoomPlan**. Repeat
   once in a room with an ordinary photo. The camera should stay off
   until **Start room scan**.
2. On a first-use test install, decline access. Verify the explanation,
   exit and Settings link. No scan, new items or uploads should appear.
   Allow access in Settings and try again. Stop an attempt by switching
   apps. Cancel another while it is processing. Reopen the room and
   verify the absence of a new scan. Never deliberately overheat a device.
3. Return and start again. Keep the edges of the furniture visible.
   Follow the camera guidance. Tap **Finish scan** once. Verify that
   the camera stops and the selection opens. Confirm chairs are separate
   if both are found. Check that a detected appliance starts off and
   fixed features cannot become items. Record missed, extra or incorrect
   detections. A missing table counts as a failed measurement trial.
4. Read all dimensions in the displayed order. Convert each foot value
   to inches by multiplying by 12. Keep a record of each difference
   from the tape and any width or depth swap. Do not reorder axes to
   make a reading pass. Verify room size and opening width separately.
   Tell people to measure tight fits by hand even if this check passes.
5. For the first attempt, discard the selection and verify no new
   record. On a repeat, try **Clear choices**. Expect an empty selection
   and no way to save. Use **Undo clear** once. Clear again and choose
   one chair. The other should stay off. **Check** should take you to
   the selected pieces, with the original chair number, without saving.
   Use **Back to choices** to compare. Include the layout only in the
   designated trial. Verify its status next to Save. Tap **Save
   measurements**. The inventory count must be unchanged. The review
   must open exactly once. Use **Check saved measurements** to verify
   the choice. Check that pounds are labeled as an estimate.
6. Confirm the chair once. Restart offline. Check the count, dimensions
   and source. Try another scan of the chair. Verify it is flagged as
   a possible repeat and excluded from the group action. Keep both
   reviews available. Delete a test item while retaining its file.
   Once authorized to inspect the online flow, check the removed-item
   warning and the off switches in both sharing prompts. Leave before
   starting a request. An online opt-in test needs separate authorization.
7. Repeat with VoiceOver, the largest text size and dark appearance.
   Rotate the iPad during preview. Listen for piece numbers, dimensions,
   units, uncertainty and switch states. Check that no controls overlap,
   no unsaved preview reappears after backgrounding and a previously
   saved scan can be found without restarting the camera.
8. On the phone without RoomPlan, verify that room scanning is absent
   and that a list, quick picks and ordinary photos are still available.
   A synced measurement should be readable even without LiDAR. Use
   only dedicated test accounts for any cross-device sync check.

## How to judge the pilot

A missing or extra piece, clipped control, swapped dimension or
misleading status needs investigation. Any unexpected camera start,
data retention, transmission, inventory addition or lost record stops
the pilot. Keep a failed run in the record. Do not silently replace it
with a better result. Three runs on two devices are a smoke test.
They cannot establish general accuracy. Keep review and independent
measurement advice even after passing. A successful hardware check
does not authorize publication, outreach or live service testing.

## Read a paper inventory

Check B2545–2568
on an iPhone without LiDAR and on the iPad. Use a signed build with
a test household and pause online tools. Print two sheets in large,
plain black type. The third line on each sheet has no number.

| English sheet | Spanish sheet |
| --- | --- |
| 2 Chairs | 2 Sillas |
| 4 Lamps | 4 Lámparas |
| Mirror | Espejo |
| 2 Chairs | 2 Sillas |
| Door code 0000 | Código 0000 |
| 3 Plates | 3 Platos |

Use one language at a time. Keep the rest of the paper out of view.
The access code is invented. Never use a resident’s own belongings
sheet for diagnostics. Use a fresh test move for each combination of
language and camera or picker. Keep room measurement tests separate.
Print with `python3 -B scripts/pilot/print_pack.py` using the same
ReportLab environment as [the worksheets](../../kit/paper/README.md).

1. Start with **Bring in a list → Try sample rows**. Open **Scan a
   paper list**. Cancel replacement, then accept it. Deny camera
   access on a dedicated device. Close and confirm the same original
   three-room spreadsheet is available. Try a downloaded library copy
   offline. Try a cloud-only copy without a connection. Verify a
   missing asset does not replace a draft. Close the picker.
2. Turn the camera on only at the device prompt or in Settings.
   Read a fresh image in portrait, then landscape. Repeat in airplane
   mode. Check orientation in the preview. Check that the camera roll
   is unchanged. Try an upside-down image, glare, a blank page,
   columns and a cropped number. Recover by retaking or typing.
3. After **Read on this device**, compare each strip with the original.
   Record exact rows, misses, extra rows, merged or split lines,
   out-of-order crops, incorrect counts, unexpected contact or code
   fragments and time to review. Spanish accents count. A clear
   test page should show the five item readings in order, with no
   selection and no selectable code. Do not count a filtered line
   as proof of automatic redaction.
4. Keep only the first chairs and the lamps. Correct the lamps to 2
   and make sure an empty count cannot add a mirror. Check both
   chairs briefly, then remove just the second row. Expect two lines
   and four pieces. Background while choosing. The temporary page
   should be gone. The earlier spreadsheet should still be available.
5. Repeat the selection. Use the two checked lines. Set a room, check
   the names and corrected counts, then review. Save and reopen
   offline. Expect four loose pieces, no photo, code, mirror, extra
   chair row or plate. Repeat in a separate test move with both chairs
   kept. Explicit duplicate approval is required.
6. Repeat with VoiceOver and the largest size, including the count
   keyboard and discard alert. Ensure private text and photos are
   absent from the app switcher. Check device activity for unexpected
   Homer network work, ignoring independent Photos and OS activity.
   Give each language and each source its own result. Block a pilot
   claim on any clear-page mismatch or unreviewed change.

On a Mac with usable local Vision services, run
`HOMER_VERIFY_VISION=1 swift test --package-path ios/Packages/HomerData --filter B2568ActualVisionOnOneGeneratedPage`.
It reads an invented page through the real Vision request. A skipped
or failed result leaves live recognition open. This test has no
camera and cannot establish real-device accuracy.

### Check a possible row number

Use another test room. Make a short practice table with **Row**, **Item**
and **Qty**. Put **77** on the left, **Dining chairs** in the middle and
**4** at the right edge. Try **Fila**, **Artículo**, **Cantidad** and
**Sillas** on a separate sheet. Use a third page with `1 Desk`, `2 Chair`
and `3 Lamp` in order.

* If the page splits into a name with a row number and a separate
  quantity, or Homer recognizes the header, check that the affected
  lines require typed quantities. A sequence of three plain numbers
  should prompt a check. Record any wrong shortcut, missed row or
  unnecessary warning, including when only the left half was recognized.
* Open **Enter a count → Read across the page**. Check the first and
  last columns on a wide and a narrow phone. Try Fit, 2×, 3× and sliding
  the picture sideways. Compare adjacent lines. When a close-up is
  missing, start from the top. The quantity must remain empty.
* Enter `4` for the chairs. Check the resulting line and tally, cancel
  the import, then reopen. Check separately for a successful manual
  correction and the original recognition outcome. No table, contact,
  price, page or unconfirmed count should appear in the household.

## Count in a photo

For B2569–2592,
use one staged picture with two chairs, a moving carton and a table.
Keep people, identifying labels, personal documents and reflective
surfaces out of it. Start each saved run in a fresh practice move.

1. In **Quick picks**, select Dining as the suggestion set. Type one
   chair from a different corner. Choose **Count in a photo**. Verify
   that the picker stays closed until explicitly requested. Cancel.
   Verify one earlier chair. Repeat with an unsupported picture and
   an undownloaded iCloud photo while offline.
2. Choose a downloaded picture or use **Take a counting photo**. The upright picture should open without
   an item selected. Choose Chair. Tap the first chair twice. Expect
   one mark and an overlap warning. Rotate and tap the same spot.
   Check the warning and placement. Tap the other chair. Add a moving
   box with a tap and a second box with **Add one**. Leave the table.
3. Verify each number in the list. Remove the first chair, undo the
   last box, add both again and check before and after counts. Confirm
   that going back preserves the marks and that new numbers do not
   reuse old ones. Expect three loose pieces and two boxes. Confirm
   both the earlier count and the quantities added by the photo.
4. Check that the app switcher shows no image. Background while
   counting, then while reviewing. The tally is discarded and the
   original draft remains. Repeat after a household change. No part
   of the old picture should appear in the new household.
5. Use the counts. Verify that Quick picks is still editable. Review
   and confirm there. Restart offline. Expect three loose pieces and
   two boxes awaiting pickup. No new room photo, annotation, capture,
   photo upload, recognition request, evidence or handoff should exist.
6. Try a narrow portrait photo, one in landscape and marks near every
   edge. Repeat using only **Add one**, **Undo** and the numbered list
   at the largest text size with VoiceOver and in dark appearance.
   Change item language to Spanish. Verify that new labels follow
   the choice and existing labels stay as entered. Record problems
   with spoken counts, clipping and marker drift.

## Check the pixels in a picture

Use B2633–2642.
The [fixed HEIC input](../../ios/Packages/HomerData/Tests/HomerDataTests/SyntheticHEIC.swift)
is synthetic, independent of the Apple encoder, and lives only in
the data test target. It contains invented location, lens, maker,
city and creator values. Do not use it for marketing or submit it
to any service.

```sh
HOMER_VERIFY_HEIC=1 swift test -j 1 --no-parallel \
  --package-path ios/Packages/HomerData \
  --filter 'B2633|B2635|B2638|B2639|B2640|processStripsEveryMetadataCategoryFromAHEICInput'
```

Always run the strict check and the ordinary native encoder test on
a working host before distribution. On a host without a working HEIC
decoder, the normal synthetic test can exercise safe rejection
instead. The strict environment variable makes that route fail its
capability requirement. The separate test creating an Apple HEIC from
scratch retains its original requirement for successful finalization.

On a test iPhone or iPad, prepare a new JPEG and HEIC with one blue
piece on the left of a white sheet and a green one on the right.
Use only staged objects. Avoid existing private images. Open each
through the paper preview, photo counter, room photo review and
report attachment. Compare the actual pixels, handedness and
orientation with the originals. Restart offline and inspect the
saved report. Review the exported claim and loss packets locally.
Check the actual image on each page before any sharing.

With an unavailable or unreadable source, look for the explanation
and a local way forward. Verify there is no blank page, suggested
count, attachment or automatic request. Choose a downloaded JPEG
or PNG, retake the picture, or type the original lines. Confirm a
rejected image never substitutes for a previously saved exhibit.
Repeat with large and transparent pictures, low storage, a lock
during the picker and a missing sync file. Leave personal storage
and device settings untouched.

## Keep a picture or just count

Use two test moves and a single test household. Arrange one tabletop,
two matching chairs and a card marked PRACTICE. Keep faces, keys,
mail, mirrors, photos and private surroundings out of view. Check the
home and room name before each action. Record pass, fail or blocked
and the device, OS and build for B2643–2660.

1. Pause Homer’s online tools. In **Rooms**, open a room without
   a LiDAR scanner, then on a supported device with a previous
   measurement. Both should offer **Count with Quick picks** and
   **Keep a room photo**. **Find items** needs separate online access.
2. In Quick picks, add one chair, choose **Count in a photo**, then
   **Take a counting photo**. Decline permission once and use Photos
   or buttons. With permission, rotate, stage two other chairs, take
   a picture, add two chair marks and discard. Your first chair stays.
   Repeat through review. Expect three chairs after confirming the
   room. Check that no photo was added to the room or Photos.
3. Try **Keep a room photo**. Cancel a library download and reopen
   the sheet. Open a damaged test file, then a rotated image. Choose
   another picture. Background during review. Expect no upload,
   recognition, new photo or empty item. Check the original in Photos.
4. Photograph the shelf, check the actual reduced image and save.
   Hear the confirmation with VoiceOver. Restart and inspect the
   picture count and saved time. Repeating the exact processed file
   should report an existing copy. A new encoding or camera exposure
   can differ. Try storage failure, key loss and a simultaneous room
   edit on a controlled fixture. No record should survive a failed
   save. Avoid changing an existing user’s account or storage.
5. After sync, check the second device. The saved shelf photo belongs
   only to the selected move. If a fixture includes an older survey
   without a move reference, expect a warning. No picture or mark
   from temporary counting should appear.
6. With a local test service, open **Find items**. Check all toggles
   start off and missing previews cannot be chosen. Try removing the
   file after selection. Check that nothing partial is sent. Cancel
   without a request. Use only synthetic input in a permitted send.
7. Repeat with VoiceOver, dark mode, rotation and large text. Verify
   the difference between counting and saving in the introductory
   prompts. A passing simulation cannot confirm a physical camera,
   system picker, iCloud round trip or the app switcher display.

## Check the document camera

Use pages 4 and 5 of the [practice pack](../../scripts/pilot/print_pack.py).
Print single-sided so you can scan both sheets together. Pickup has
corners P1 through P4, two chairs and an unpaid $240.00 request.
Delivery has corners D1 through D4, four lamps and $100.00 total paid.
Start with an empty test move, camera access undecided and new online
requests paused. Try both iPhone and iPad. Record the device, OS,
build, orientation, permission, number of sheets and result. Leave
images, household identifiers, file names and addresses out of reports.

1. Check scanning on this device. Confirm the document camera and live
   label reader have separate entries. Run the sample check. There must
   be no permission request. A device without the document camera still
   needs the photo and manual options.
2. From **Rooms & inventory → Bring in a list → Scan a paper list**, tap
   **Scan one page**. Deny video access. Check the explanation, choice
   of photo and route back to typing. With permission restored in
   Settings, cancel the scanner, then try two pages. Finish both in
   Apple’s camera. Neither should enter review. Scan just one. Check
   that the corners are visible in the preview and that reading begins
   only with **Read on this device**. Close without accepting any line.
3. Open **Movers → Photograph paperwork** and choose Inventory. Tap
   **Scan document pages**. Test auto and manual shutter, adjust
   corners, undo one capture, retake and finish with both pages. Check
   orientation, edges, marks and order. Repeat with a normal photograph
   and a rotated picture from Photos. One failure must leave the
   previous pages untouched. Try adding two pages with seven already
   in place. No partial import. Stop and return to the seven pages.
4. With just two pages, reorder, rotate, restore and choose **Review
   PDF**. Open **View full PDF**, zoom to the total and inspect every
   corner. Check page 1, then go back from page 2. Check again. Lock
   and unlock before saving. Check that the switcher hides the content,
   the editor requires an explicit return and both confirmations are
   gone. Repeat at the largest text size, with VoiceOver and in dark
   mode. Listen for the action and page number. Verify no clipping.
5. Confirm both pages. Check classification, page count and move.
   Cancel, keep editing, remove one page and discard. Reopen empty.
   Repeat on a second pass and save once. With the network off, choose
   **View saved copy**, zoom into both pages and compare all marks and
   totals. Quit and reopen the original in Movers. No added belongings,
   duplicate document or permission for online review. With a test
   household enrolled in sync, check authorized copies separately.
6. Also background the app during permission, capture, preparation
   and saving. A late result cannot reopen a review or attach to a
   different move. A write that already completed must appear once.
   A lost, illegible or misordered page, silent truncation, unexpected
   outbound request or mixed household is a release blocker.

[The two rehearsal exercises](ios-rehearsal.md#check-two-pages-of-paperwork)
use generated pages. They cannot certify permission handling, optical
quality, accessibility or the real camera.

## Type from the page

Use pages 2 and 3 of the practice pack. Test offline. Try a supported
phone and a tablet. Include a picture saved sideways, a portrait camera
image, a page with adjusted edges and one deliberately poor reading.

1. Start **Scan a paper list**. Choose one page. Use **Rotate right**
   until the numbers are upright. Find **Type from this page** without
   selecting **Read on this device**. Check that no automatic reading
   starts. Move down one step at a time, then drag the slider. Enlarge
   the line to 2× and 3×. Check the first and final numbers horizontally.
   Compare to **See the whole page**. Check the position is announced.
2. Enter the first item with a count of two. Choose **Keep**. Open a
   second line. Compare its position to the last one. The fields should
   be empty. Type the last item with a count of three. Open the first
   entry and confirm the strip returns to its earlier position. A count
   of zero must keep the editor open. Correct it to two.
3. Check two lines and five pieces, then use **Use checked lines**.
   Confirm the room before saving. Restart offline and inspect the
   records. Try an edit at the largest text size in dark mode, rotate
   the device, dismiss the numeric keyboard and listen with VoiceOver.
   Verify button names, step sizes and that all text remains readable.
4. On another run, start an automatic read and tap **Stop** while the
   page is still being processed. If the reader finishes too quickly,
   test the late result with the automated check. A stop should retain
   the picture. A failed recognition should also allow manual entry.
   On a successful recognition, keep a printed line and type a missed
   item. Confirm typed items follow the checked readings. Use a repeated
   label to verify duplicate review.
5. Remove the only typed entry from an unrecognized page. The preview
   and reading button should return. Try discarding all changes and
   restoring a previously typed list. Lock the device while editing
   and confirm the picture and partial line do not return.

## Check an estimate on paper

Use pages 6 and 7 of the [practice pack](../../scripts/pilot/print_pack.py)
**separately**. These are English and Spanish copies of one fictional
$850 offer. The $800 on page 4 belongs to another exercise. Print at
actual size. Never send a correction request from this test.

Set up a fresh household offline. Enter six dining chairs and one lamp
as loose pieces, plan for 34 boxes and record one $850 offer. Leave its
quoted counts blank. Use a phone and a tablet. Try an upright picture
and a sideways one, VoiceOver, the largest text size and dark mode.
Record the device class, OS, build, steps and outcome privately.

1. Open **Movers**, select the offer, then choose **Compare my list to this
   offer** or **Review counts and charges**. Choose **Read the mover’s
   list → Scan the mover’s list**. Check that refusing permission still
   leaves **Choose a photo** and ordinary text entry available.
2. Try **Scan one page** where available. Keep the four corner marks
   and the entire quantity column. On a separate run use **Photograph
   the list**, then try **Choose a photo**. Two document pages should
   stop here. The paperwork tool can keep a multi-page copy separately.
3. Choose **Rotate right** as needed. For the table, use **Type from this
   page**. Follow the same row across the page and type `Dining chairs`
   with `4`, then `Boxes` with `18`. Try the Spanish sheet with `Sillas
   de comedor` and `Cajas`. Review any unpaired names by hand. Homer
   does not translate the household’s item labels.
4. On another pass, try **Read on this device**. Columns can split or be
   missing. For each usable name, **Enter a count** should start blank.
   Choose **Read across the page**. Confirm the name and quantity
   belong to the same line. Correct the name if needed and type the
   quantity. Record missing, split and incorrect lines. Never use 77 or
   78. Skip the unclear lamp and the separately priced rug. If no lines
   are usable, record that result and try the manual path separately.
5. Check **2 lines checked · 22 pieces**. Tap **Check offer quantities**.
   Choose **Keep checking** once. Confirm the entries remain editable.
   Then choose **Use in offer text**. Inspect both lines and the message
   **No counts have been applied**. Try reopening the photo tools and
   discarding another page. Both previous lines should survive.
6. Choose **Review lines**. Check both matches before **Check 2 proposed
   counts**. Confirm the version and **Apply to empty fields**. Cancel
   the form once and verify no change. Repeat and save the comparison.
   Restart offline. Expect 4 quoted chairs against 6, 18 boxes against 34,
   and the lamp still unchecked. The offer remains $850. Check that the
   request asks about the unknown count separately and omits item names
   by default. No additional photo, PDF or household item should appear.
7. Lock with a page open, then with the confirmation open. No picture
   or pending approval should come back. Try again with an edit to the
   offer, a change to the planned boxes or a household switch while a
   page is pending. A stale approval must never move to another version.

In the [offline guide](../../kit/README.md#compare-quantities-before-agreeing)
repeat the table by hand from a local JPEG or PNG. Check keyboard focus
and the Spanish photo controls. Close the picture, then its parent,
switch tabs and print a preview in separate trials. Reopening should
require a new photograph. Keep typed quantities intact. Check that
canceling review returns to the right offer without reviving the photo.
A browser that cannot open the image must still allow typing.

The two `testOfferPaper` exercises in the [rehearsal](ios-rehearsal.md)
use supplied readings and a larger household. They should leave three
rows unchecked. The one-lamp setup above should leave one. Record
the release checks
separately from simulated and supplied-input results.

## Change the scale without changing the scan

In Homer choose **Units** just above the objects. Try **Inches**, then
**Centimeters**. Follow a table whose width and depth are different.
The first number must still be the width. The next two are the depth
and height. A high confidence label describes the type of object.
Rounding a converted size cannot improve an original measurement.

* In the practice room check the first chair. The displayed
  2 × 2.3 × 3.3 ft becomes 24 × 27.6 × 39.6 in or 61 × 70 × 101 cm.
  Leave the other chair selected. Verify the appliance and room
  layout stay off as the scale changes.
* Repeat on a saved scan on an unsupported phone and a tablet.
  The new view should start in feet. Change units again, expand
  **Walls and openings**, and verify floor bounds and opening heights
  with VoiceOver. The floor shows width and length. An opening shows
  width and height. Check decimal point and decimal comma regions.
* The display choice must never save an extra object, include a
  layout, start a camera, request a service or change a mover’s
  estimate. Return to **Feet** before recording a scan in the log.

## Check floor bounds

Use the second scan of the table on each supported device. Select
**Also save room measurements** only for this trial. Use an empty
rectangular area with one opening you can measure without blocking
anyone. Measure each boundary and the clear opening separately. Compare
the rectangle to **Floor bounds** and the opening to **Walls and openings**.
A recorded wall describes the height that was seen. Never use it to
claim overhead clearance. For a turn or tight fit, measure the item,
its narrowest path and each opening independently.

Add a separate optional run in a room with a recess. Check that the
rectangle is described as approximate even when part of it extends
beyond a wall. If there is no single floor size, inspect any available
surfaces. An absent size is compatible with several causes. A missing
floor does not prove that Apple returned multiple sections. The
[controlled cases](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/RoomSurveyTests.swift)
exercise both orderings and identical sections without a camera.

Reopen each saved trial on a device without LiDAR. Check the floor note,
spoken axis order and confidence in the object type. Compare the same
chair in the earlier review and in English and Spanish handouts. No
object match promises a fit, rates the accuracy of a dimension or weighs
the chair. Keep real results separate from any supplied examples.

## When the room camera cannot open

Run the [startup checks](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/RoomScanStartTests.swift)
and the [retry rehearsal](ios-rehearsal.md#preview-an-apple-room-scan).
In the practice room, choose **Practice a camera failure**. Listen for
the heading and the route to **Count with Quick picks**. The screen
must offer **Try again** and **Back to room**, with no Save action.
Choose **Try again**, interrupt once, retry and save one chair. Reopen
the app without the scanner and confirm exactly one chair. Repeat the
error, choose **Back to room** and add a box by hand. No extra scan
should appear. The rehearsal supplies a failure. The unit tests supply
a missing session. Neither requires disrupting a real Apple camera.

Before a hardware session, run the following in the source directory
on a Mac with Xcode, substituting a built Release app for each path.

```sh
pnpm ios:project
python3 -B scripts/check-ios-resources.py --app "$DEVICE_APP"
python3 -B scripts/check-ios-resources.py --app "$SIMULATOR_APP"
```

The check compares the built camera purpose with the app’s source,
keeps devices without a scanner eligible and inspects every executable
architecture. It looks for the photo session and picker, RoomPlan
support and start/stop calls, document camera, text and barcode
requests, and live label support, availability and start/stop calls.
A changed SDK or app architecture may require inspecting newly named
imports. A pass only establishes that the relevant symbols and
configuration are in the inspected build.

On the phone or tablet, leave while starting, deny access, return from
Settings and try again. Check that the camera light turns off when
expected. Check previous scans and a fresh attempt. Record what the
device actually showed. Treat an unobserved missing-session condition
as untested on hardware.

## Catch an interruption or a buffered picture

Use a dedicated test device and invented samples only. Keep online
recognition off for the first four checks. Record build, OS, camera,
elapsed time, any unexpected activity and whether manual entry worked.
Keep attempts separate. Do not include camera pictures, names,
tokens or the contents of any move in the test notes.

1. On a cold start, start a temporary counting photo. Allow the first
   camera prompt. Wait for a picture before expecting a working shutter.
   Deny on a separate test installation. No prompt loop. Test a return
   from Settings, a slow start and an immediate cancel.
2. Start again. Cover the app with Control Center during startup and
   during a shutter press. Reopen. No new picture should appear from
   the interrupted attempt. Try another photo in low light with the
   camera held still. Track any false stop at exposure.
3. Scan two test pages. Interrupt the second scan and check the review
   for extra pages. Background the app separately and follow the
   paperwork discard rules above. Repeat with a one-page list. Pause
   a live label reader, rotate the tablet, then resume by number.
4. Where supported, put Homer in two windows. Change which one is active
   during the prompt, while starting and after the preview opens. Try
   closing the original window. The other window cannot accept a picture
   for it or turn its session on. Check the camera privacy indicator.
   Stop if the camera stays on after leaving.
5. For the following tests use an authorized internal environment,
   synthetic objects, explicit permission for the relevant online tool
   and a test responder that can identify each invented view. Keep the
   live service out of the test. Try a room and a carton separately.
   Start on a card marked A, ask to check again, then show only card B.
   Use a controlled delayed frame in the test harness to check that
   a frame from before the request cannot satisfy it. Never infer the
   timing of a frame just from which card the responder describes.
6. Interrupt before a preview appears, then after one suggestion, then
   as an analyzed picture returns. A retired session must never start
   sending again. A request already sent may finish. Check a previously
   received suggestion, leave it unconfirmed and continue by hand.
   Compare the saved inventory against the starting list.
7. Allow ten seconds for an AV preview. In a controlled build, withhold
   successful Vision analyses for twelve seconds after preview. Check
   for a stop and a way out. Test a covered lens separately. Recognition
   may analyze a blurry frame without finding a usable picture. Check
   the hint, pause button and manual route. Record false stops. If the
   delayed or missing inputs cannot be supplied, leave those checks open.

See [camera timing and its limits](../architecture/decisions/0026-camera-foreground.md)
for the distinction between a displayed preview, local image analysis
and a picture the app actually used.

## Rotate a clear view

Check the [live picture rules](../architecture/decisions/0026-camera-foreground.md#how-homer-chooses-a-clear-view)
with a phone and tablet. This check concerns a live room walkthrough
and a live carton pass only. Use the same private test conditions and
controlled responder as in the preceding camera checks.

1. Lay three empty cartons on a plain surface. Align the seams first
   horizontally then vertically. Include a shelf with distinct edges.
   Mark a standing position so the distance stays the same. Place no
   private information in view. Make a separate pass in each orientation.
2. Hold each view steady under even light. Note the delay to the first
   preview and the first accepted picture for both orientations. Rotate
   once in the middle. Inspect each retained picture and its orientation.
   A clear view silently skipped in just one orientation is a problem.
3. Move too close for focus, cover the lens briefly, then restore the
   original view. Listen for the reminder to hold still and check the
   light. A continuous low-detail signal should produce a hint after
   about two seconds. It must clear on recovery and must not be announced
   over and over. Record flicker, false warnings and any clipped text at
   the largest accessibility size.
4. Repeat in dim light, on a blank box and while panning. A plain object
   may be sharp yet lack texture. Noise or glare can look like edges.
   Record missed clear pieces and accepted unusable images. Include
   originals only if they are invented test objects and the owner has
   approved the private evidence folder.
5. Keep the view still through at least three local holds. Inspect the
   test responder’s request count. An unchanged scene should settle
   and stop generating new requests. Ask for another view explicitly.
   Then stop, review the suggestions and decline all. Confirm no new
   item, box or handoff appeared. Count by hand with no online feature.

Do not treat a rendered preview or a passing detail score as evidence
that an item name, quantity, box assignment or weight is right.

## Protect two windows

Use a signed development build and invented material. Use a device
and OS that support two windows of the same app. Record the type of
surface and the result, never a screenshot of a personal window.

1. Open an estimate in A and a practice room in B. Keep A active.
   Make B inactive and enter the app switcher. Inactive windows should
   show only a solid screen with the app name. A window that remains
   active must still accept taps and keyboard input.
2. Repeat with the windows created in the other order. Enter the
   switcher with both visible. Restore just one and check the other
   thumbnail. Look at the first frame during restore, including on a
   cold launch or when the device was locked.
3. Try a sheet, a full-screen still preview, the document camera, a
   label reader and a room scan on supported hardware. Cause an
   interruption using an ordinary system prompt. Check each stopped
   camera and the absence of pictures, text and amounts in the snapshot.
4. Return to the first window, close the other and reopen a new one.
   Check for a stale cover, focus loss, an unexpected camera restart or
   a frame accepted from a previous attempt. Repeat with VoiceOver,
   an external keyboard, rotation, both appearances and large text.
5. Repeat independently in Camera Check. Expect the Camera Check name
   there. If the device cannot show two windows, mark the second-window
   trial untested. A single-window result cannot close it.

Hold distribution for an exposed snapshot, an inaccessible active
window or a camera that continues after leaving. Investigate using a
synthetic reproduction. Do not request a resident’s files.

## Finish a move during review

Use two authorized test devices and only the staged room. Save a chair
measurement. Before confirming the chair, finish the move on the other
device. Wait until the first device receives the new stage. Return to
the sheet. A late action must leave the saved count unchanged. Open
**Room records** and **Earlier reviews**. The original measurement
and review should still be readable. No add, edit, skip or new scan
action should appear in that review.

Repeat with one prepared walkthrough photo, then a separate photo
selection. Use the authorized test service only. Check that the live
camera stops, that old choices cannot authorize a new request and
that nothing new is added to inventory, photo storage or the sync
queue after the closure arrives. An earlier request may already have
been sent. Check the receipt and logs separately.

Return to delivery. Try a delayed tap, then choose the photo again.
Only the fresh action can proceed. Repeat after switching accounts.
Test the offline interval separately and record when each device
actually learned of the change. Stop if a change appears under the
wrong household. The [local storage tests](../../ios/Packages/HomerData/Tests/HomerDataTests/ClosedInventoryTests.swift)
exercise the received event on one Mac. They cannot verify cloud
delivery, camera shutdown or requests in flight.

## Check three rooms together

Use three empty test rooms or staged areas on a prepared offline
household. In the Kitchen record one chair and one table. In the Den
record one sofa. In the Bedroom record one bed and a second chair.
A sink stays out. Omit the room layouts. Close each review without
confirming anything. Reopen the move and check all three original
measurements before working through Kitchen, Den and Bedroom.

The [repeatable example](../../ios/Packages/HomerData/Tests/HomerDataTests/ThreeRoomTests.swift)
uses supplied dimensions. It exercises normal local storage and review.
It cannot establish what a phone will detect in a real room.

| After approving | Supplied width × depth × height in feet | Pieces included | Nominal cubic feet so far |
| --- | --- | --- | --- |
| Kitchen | Chair 2 × 2 × 2.5 and table 5 × 2.5 × 2 | 2 | 35 |
| Den | Sofa 6 × 3 × 2.5 | 3 | 80 |
| Bedroom | Bed 6 × 5 × 2 and another chair 2 × 2 × 2.5 | 5 | 150 |

The example reaches **138–162 ft³** and **450–1,200 lb**. Scan the
Kitchen chair again. Check that it needs a separate decision and
skip it. Mark the table for donation and reopen the move. The example
now reads **115–135 ft³** and **375–1,000 lb**. Five records should
remain. Confirm each chair still belongs to its own room.

For a real trial use the dimensions and counts the device actually
shows. Multiply each object’s three dimensions before adding, and
keep a written record of missing or extra pieces. Check each count.
A partial list, an uncertain measurement, a pile of boxes or a real
weight ticket cannot be evaluated by comparing it with these example
numbers.

## Resume a review

Return from a saved measurement without confirming anything. Go to
**Rooms & inventory**. Under **Resume a review** look for the room,
source, date and current number of suggestions. Tap once. Check
the original. Add a piece only after comparing it with the list.

1. Save four practice scans. Check the two most recent unfinished
   reviews and expand **More unfinished reviews** for the earlier
   ones. Open the oldest by name and date. A different scan must
   never replace it. Check a partially accepted list after reopening.
2. Scan two rooms with the same name. Match each number and room
   type on the shortcut with the room below it. Keep a chair in
   both rooms. Scan one of those chairs again and confirm only
   once. Check the other suggestion before skipping it.
3. Compare **pieces included**, **set aside** and the number of
   entries in each room. A line of four lamps is four pieces.
   **About** means at least one quantity in that group is estimated.
   A box label adds no piece to these counts. Check **Truck** for
   custody and numbered cartons. A room with entries may still have
   missing pieces or more items to review.
4. Check the phone after an account change, a deletion and a move
   closure. Try the same screens in large text, dark mode, VoiceOver
   and landscape. Check a second device separately. The local review
   may be available only where the scan was made.

The shortcuts require a record that names this move. For an older
record without a move, open the original room and look in **Earlier
reviews**. A file that has not downloaded can still need recovery
before a saved picture or measurement is available.

## Keep the first label in the right move

Use a signed Homer test build and two empty cartons with different
Homer labels created in a disposable test household. Check their
numbers, room and history first. Keep unrelated codes and personal
documents out of view. This exercise is separate from Camera Check.
The A and B practice tags are unsuitable for a real handoff.

1. In Truck, open **Record handoffs by QR or number**. Check the
   person and step. Turn on **Collect several before saving**.
   Only then choose **Start label camera**. A tap in single mode
   can record a handoff immediately. Avoid any such tap here.
2. Show one label twice. Choose **Review** and look for one carton.
   **Back** and **Discard list** should leave the carton history
   unchanged. Confirm the discard. Repeat with **Add by printed
   number** and check again after reopening.
3. With no carton in the list, open the reader with the camera
   pointed at a blank surface. Change **Me** to **Crew** and back.
   Confirm that the camera turns off and stays paused. Repeat for
   the handoff and the collection switch. A permission response or
   an old frame must never restart the reader.
4. With two authorized windows or devices on the test household,
   leave the first reader waiting for a label. Change pickup to
   delivery in the other window. After that update arrives, look
   for the camera to pause and the warning to appear. Try this
   during permission, after permission and with one pending carton.
   Check both screens for accidental additions. A remote update may
   be delayed while offline. Record when the change actually appears.
5. In a fresh attempt choose the current handoff and person again.
   Turn on collection and show only the other label. Check for one
   new entry and no earlier label. Leave the confirmation switch
   off. Discard the list. Close and reopen the move. Verify there
   is still no handoff, condition change or check on the contents.

Stop for an unexpected save, a camera left running or a private
screen left visible. Keep the first result. Do not include QR
payloads, photographs or household identifiers in a report.
