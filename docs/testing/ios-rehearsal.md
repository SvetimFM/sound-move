# Rehearsing a move in the iOS Simulator

Use `pnpm ios:rehearse` on a Mac with Xcode 26 or later, an available iOS 26+ iPhone simulator,
XcodeGen, Python 3 and access to the Swift package cache or registry. The script generates the
project from [project.yml](../../ios/project.yml), picks a booted iPhone in preference to another
available one, and runs [HomerUITests](../../ios/HomerUITests/HomerUITests.swift) serially in
English. Use a spare simulator reserved for synthetic data. No gateway key, Apple account,
signing team, live claim, message, clipboard input or physical print job is needed.

```sh
pnpm ios:rehearse build-for-testing
xcrun simctl list devices available
HOMER_UI_DEVICE="<simulator UDID>" pnpm ios:rehearse
```

Before launching a simulator, [inspect the compiled app and test bundle](ios-resources.md#rehearsal-product).
The script copies the example only when the local config is absent.
The rehearsal target has no gateway configuration. Results are in
`ios/.derived-data/rehearsal/Logs/Test` or `$HOMER_BUILD_ROOT/rehearsal/Logs/Test`. Open the
latest `.xcresult` in Xcode to inspect each named screenshot and failure. A compile or link alone
does not count as a successful rehearsal. On an iPhone, expect one
tablet exercise to skip. [Cover both destinations](#cover-the-iphone-and-ipad-together)
to check all declared methods.

## Check the ten release criteria first

A short run selects twelve existing UI tests against the
first ten criteria.
The examples are separate households. Preview the exact list without
generating a project, choosing a simulator or touching a local config.

```sh
pnpm ios:rehearse move-list
```

Use an iOS 26+ iPhone simulator set aside for rehearsal. On a shared
Mac set the simulator explicitly. Without an ID the launcher prefers
an already booted iPhone, which may be running another project.

```sh
HOMER_UI_DEVICE="<spare simulator UDID>" pnpm ios:rehearse move
```

The command limits Xcode to one build job and runs the cases
serially. The [selector](../../scripts/ios_move.py) checks the names
against [the test file](../../ios/HomerUITests/HomerUITests.swift)
before passing [target, class and method](https://developer.apple.com/library/archive/technotes/tn2339/)
to Xcode. The run prints a fresh result bundle path under the rehearsal
directory. Keep screenshots and results private.

| Criteria | What to inspect |
| --- | --- |
| B1, B4 | Follow the next task in large type after relaunch and check two possible pickup days. |
| B2, B3 | Find the disputed carrier among three bids and check earlier terms after a changed agreement. |
| B5, B6 | Save a single room suggestion, review a packing plan, find the unchecked pieces and recover a missing one. |
| B7, B8 | Distinguish a demand from a receipt and require a new review of a changed letter and PDF. |
| B9, B10 | Find the repair after restarting. Cancel an erasure and remove only the selected move. |

Use the recorded bundle to review the same results again.

```sh
python3 -B scripts/ios_move.py check "/path/to/Homer.xcresult"
```

Only the short run has this exact set of cases. The check reads
`xcrun xcresulttool get test-results tests` and requires one destination,
the Homer UI bundle and one passing result per selected method. A
skip, expected failure, missing method, unrelated case, duplicate,
unrecognized report or failed build cannot count as a completed run.
Inspect the original results in Xcode for actual failures. If the tool
format changes, compare the report against the current
`xcrun xcresulttool get test-results tests --schema`.
[Launcher tests](../../scripts/test_ios_move.py) use synthetic results
and stand-ins for the build commands. Run them with
`python3 -B scripts/test_ios_move.py`.

A short run leaves the rest of the suite and the real-device checks
below open. It uses fictional inputs and cannot prove camera behavior,
a successful claim, financial safety or a supplier's identity.

## Cover the iPhone and iPad together

The rotation test [skips on an iPhone](../../ios/HomerUITests/HomerUITests.swift).
A successful Xcode command on a phone can leave the tablet path open.
For one result per current method, use the optional
[two-device run](../../scripts/ios_pair.py). The preview reads the test
source without choosing a device, creating settings or asking Xcode to build.

```sh
pnpm ios:rehearse pair-list
```

There are currently 183 phone exercises and one tablet exercise.
Pick two different spare iOS 26+ simulators reserved for practice.
Run this from a stable checkout with space for both result bundles.
Do not choose a simulator that someone is using for another task.

```sh
xcrun simctl list devices available
HOMER_UI_DEVICE="<iPhone simulator UDID>" HOMER_UI_IPAD="<iPad simulator UDID>" pnpm ios:rehearse pair
```

The launcher checks both installed device types and IDs before
generating a project. It uses the simulator-only scheme, one job
and explicit [test selectors](https://developer.apple.com/library/archive/technotes/tn2339/).
The iPhone runs first. A failed build or test command stops the run.
Xcode may leave both simulators running. Open each result in Xcode
and look at the screenshots. On the tablet, check that the same
unexpected charge remains on screen in all four orientations and
that the Privacy sheet can be opened and dismissed each time.

Keep the printed `pair.…` folder private. A complete pair contains
`iPhone.xcresult`, `iPad.xcresult` and `pair.json`. Check it again
without booting a simulator from the same source revision.

```sh
python3 -B scripts/ios_pair.py check "/path/to/pair.directory"
```

The record is created only after both commands succeed and both
test trees show the selected methods exactly once on the intended
devices. Check failures, skipped tests, missing methods, unexpected
tests and repeated attempts in the original reports. A new skip in
the Swift source needs an explicit decision about its destination.
A new Xcode report format may require a reader change. Never edit
the reports to make them pass.

The local check compares the simulator IDs, digests of both reported
trees and a digest of the app and UI test sources, package manifests,
package source folders, project specification and Python readers.
It can catch swapped or stale files. It cannot authenticate a test
run, check attachment contents or establish which system libraries,
build settings or signing inputs were used. Keep the actual commit,
Xcode and OS versions with the results. A tablet rotation check leaves
the full set of tablet journeys and real hardware checks open.

Run `python3 -B scripts/test_ios_move.py` and
`python3 -B scripts/test_ios_pair.py` for stand-ins and synthetic
result trees. These tests make no request to CoreSimulator.

## What runs

The simulator-only scheme builds the same app code with `HOMER_REHEARSAL` and a separate bundle
ID. It excludes the share extension, production signing entitlements and gateway configuration.
An app launch needs Debug, two fake-service flags and a valid test UUID. It uses a new temporary
directory per test, reusing the directory across relaunches within that test. Push registration
and production inbox access are off. With `--homer-seed-inbox` the rehearsal uses the same
batch writer in a separate temporary directory, with a synthetic PDF and text. It checks
payment help before setup and an independent extra request, duplicate warning and discard.
The extension itself still needs a signed test from a sharing app. The test notification
center never touches system permissions or
schedules a real alert. The in-memory test key store cannot exercise access to protected blobs
after relaunch. No test of real Keychain, App Attest or iCloud is implied.

| Exercise | What to inspect |
| --- | --- |
| Unavailable storage at large text sizes | Reach WA and interstate help, recover or retry, no false save |
| iPad rotation | Run in a full-size tablet simulator window. Rotate the same dispute through both landscape and both portrait directions. Open Privacy after each turn. On a phone this one exercise is skipped |
| No service configured | Import a practice PDF in the isolated app with `--homer-without-service`. Relaunch in the same mode. Look for local reading, no online analysis and no retry. Pause in Privacy. Relaunch with the scripted client, check the pause, resume and check that no PDF is allowed. |
| Pause online tools | Pause before creating a move. Confirm across a relaunch and a trip through Your moves. Cancel resume, then resume without restoring a PDF permission |
| Stalled household lookup | An explicit local choice persists across restart and never opts into cloud uploads |
| Unplanned charge from first launch | Request and itemization draft survive reopening, paid amount remains zero |
| Erase a move | Review twice, cancel the first time, keep a separate $2,400 request, erase the last move and start again after reopening |
| Shortlist and request | One public number, fake lookup, explicit city choice, both printable pages, still no contact |
| From a prospect to a written offer | A phone discrepancy stays visible on a broker offer and after relaunch |
| Independent company check and shipment difference | Correct mover, amount, difference and privacy of the generated request |
| Handoff checks | Open from the truck, simulate copying the reference, reopen from issues and verify a clean screen. No clipboard access |
| Offline files | Two generated photos plus one estimate outside the practice delta cursor. Check for two matches, request only the PDF from the simulated account, open it and confirm the table still needs a delivery check. Run the [signed-device procedure](../architecture/offline-files.md#evidence-and-device-follow-up) separately |
| Photo comparison | Inspect the generated tabletop pair in the top right, cancel and verify one unchecked. Save a separate damage report with the existing delivery photo |
| Selective claim preview | Read the proposed copy, go back without sharing |
| Private packing preview | Launch the packing example. Select the six bowls and choose a role. Include a name and pickup, cancel, and reopen. Both switches start off. Ask for the scripted cards, mark a choice and return to the supply list. Confirm the order and source labels with VoiceOver. |
| Box proposal | Open the same example in dark mode. Check three eligible lines and the excluded wallet. A shared plan can ask about the whole move. Check numbers and weights, then approve. The Create action stays disabled until the review switch is on. |
| Stop a delayed review | Use the rehearsal-only delay for both packing requests. Cancel each one. Confirm that the item checklist and on-device planner remain available. Run the large-text case separately with a keyboard. |
| Packing and delivery | One box and two loose pieces, closing with two unchecked leaves them visible |
| Choose a method | Switch from a selected mover to a rental, cancel and repeat. Check the retained deposit and extra request |
| Trip worksheet | Before setup, compute two loads and one return. Check a possible overrun at 149–242 minutes. Close and check for a clean slate |
| Optional stop search | Seattle and Chicago city previews only. The rehearsal cannot contact Apple Maps. The invoice dispute stays open |
| Bring in a list | Start an empty move, review and discard a sample, restore a skipped row, edit a fragile flag, require fresh confirmation and check six items and one carton after restart. Re-import needs duplicate approval. Cancel the second copy |
| Review the move list | Select 247 pieces, cancel, confirm, undo and check delivery is unchanged |
| Group recovery | Look up the sticker on six chairs and preserve the count of one damaged during recount |
| Recovery | Report missing, receive the same piece and see no remaining open report |
| Work after delivery | Log completed service, accept the next date, and check the entry after restart |
| Home inventory | Start empty, select one room, require separate serial confirmation and inspect the PDF |
| Change pickup from Tuesday to Wednesday | Start on leap day, inspect the clarification without sharing, compare both weeks and the elevator warning. Keep save disabled until delivery is corrected and the change is reviewed. Check both dates after restarting |
| Phone reminders | No initial prompt. Simulate a warranty choice, find the timeline and turn it off |
| Equipment in dark mode at the largest Dynamic Type size | Space assumptions, label and clipping audit |

To check tablet layout, supply an iPad simulator UDID explicitly. The automatic
selection uses phones. Run in the largest available tablet window, then manually
try narrow and short windows. Check the attached images against the pending
charge and label. Also run the [camera checks](ios-resources.md#orientation-interruption-and-image-handling)
on hardware. The simulator cannot cover live frames or lens rotation.

## Release checks to record separately

Run on a small phone and a large one. Record the device, OS, commit and actual test results.
Inspect the screenshots at full size. Repeat the urgent and dispute paths with VoiceOver,
Switch Control, Increase Contrast and the largest text size. Move the keyboard over fields,
dismiss it, cancel sheets, rotate a supported device and check focus after errors and dismissals.
Confirm that system link previews and the share sheet are always reached deliberately.

On a disposable test household in a signed build, check camera denial, an interrupted capture,
locked storage, low disk space, offline launch, account switching, delayed push, loss of
connectivity during a document import, revocation of permissions and deletion across devices.
Use only authored fixtures. Leave the signed-service release gate open until those runs exist.

## Large handoff

Use `--homer-seed-seattle-247` with the isolated rehearsal flags. This case has 201 individual
archive volumes in 21 cartons, plus six chairs, twelve lamps, 24 prints and four stools. The
cartons are counted separately. Find `B-003` in mover stickers. Check that the lookup returns
the six chairs without changing either count. Search for Dining in the truck list and receive
the two remaining chairs while preserving the one reported damaged. Restart the app.

| Observation | Initial | After chair recount |
| --- | ---: | ---: |
| Item pieces received | 242 | 244 |
| Of those, damaged | 2 | 2 |
| Reported missing | 2 | 1 |
| Unchecked item pieces | 3 | 2 |
| Cartons received | 20 | 20 |

The package-level `SeattleLargeMoveTests` also simulate a second device missing a file, replay
the events in reverse order, close the move, locate the last carton, check its contents
separately, resolve the damage and verify the next move can offer 247 pieces for review.
Use a physical device for reading printed tags, camera permission changes and QR scanning.

## Loading and parking

`testStreetUseForAStopBeforeCreatingAMove` opens the city question without a move,
switches languages, checks a container in a paid space, and reopens the cleared form.
With VoiceOver, check the pickup and delivery actions separately on a two-Seattle move.
Use March 15, 2027 at 0800 for unpaid curb parking. The 72-hour reference should be
March 12 at 0700. Try the repeated 0130 on November 7. Expect an error with no clock
results. Change to a private driveway. The dates must disappear. Return to the plan
without opening links or calling the city. Neither checkmark should be set.
See [the decisions and agency links](../architecture/seattle-curb.md).

## From a blank screen to a rental

Start the fresh rehearsal without a move seed. Run
`testPlanFirstAtLargeTypeWithoutCitiesOrDates` and
`testSameDayNeedsAnExactPickupEachTime`. Repeat on a small phone and an iPad.

1. Open **First step → Plan my move**. **Make my plan** should stay disabled
   until a method is chosen. Try **Rental truck**, change who packs and
   the priority, then start with no date. Check the rental label and open
   the next action. Return, quit and relaunch. Check the label, method,
   packing and priority in Timeline.
2. Start fresh. Set pickup only four days away. Try changing **Exact** to
   **Around this date**, leaving and returning to that day, and turning
   pickup off and on. Each change clears the same-day toggle. Confirm both
   again and collapse the section. With VoiceOver, listen for pickup and
   delivery with the year. End the session in the phone's evening.
3. Open an extra charge, delivery report and the crew clock. Confirm the
   dates before saving. Cancel each and check the original fields. In a
   separate run drop the dates in a report. Verify no hidden method,
   price or date comes from the unfinished plan.
4. Open a completed setup and change only delivery. Check **Your moves**
   and the timeline, then confirm a date in the calendar preview. No
   appointment, call, request or payment should occur outside Homer.
5. While editing and again in an urgent sheet, switch households in a
   test environment. A former draft must never enter the other household.

## Four days before pickup

Use a fresh rehearsal ID, fake sync and `--homer-seed-seattle-four-days`.
Run `testShortNoticeMoveInLargeTypeKeepsItsNextCheckAfterRelaunch`. Check
largest text, dark appearance, VoiceOver and keyboard separately.

1. Expect **Confirm transport, help and equipment**. Open **Timeline**.
   Check the first three preparations. Switch to date order and back.
   Check transport. Keyboard focus should move to access. Reopen the same
   store without the seed. The access check should still lead.
2. Open pickup parking, then dismiss it. In **Trip, appointments and exports**
   record an elevator on a different day. Check that the disagreement is
   visible with the trip details collapsed. Correct the appointment without
   moving the truck. Confirm the same three topics return if transport
   is unchecked again.
3. Finish the list and reopen one item. No belongings should be marked
   packed, loaded or delivered. Confirm VoiceOver announces the task, state
   and timing, including after moving from Completed to the open list.
4. Use the 247-piece rehearsal separately. Turn on largest text. Check
   that a long room name and the last tasks are reachable and do not clip.

[Compare the portable guide and native exercises](../architecture/short-notice.md).

## Two utility dates

Use `testUtilityHelpSeparatesWaterFromPowerAndBothHomes` and then try it with
VoiceOver and accessibility text sizes. Open **Utilities & suspicious bills**
before creating a move. Read the independently sourced phone number without
dialing. Use a renter, electricity supplied by City Light, a building-managed
electric account and SPU water. Compare **See my checklist** in both languages.
Switch homes. The previous provider and renter answers should disappear.

In a rehearsal move with the truck on Sunday, January 10, 2027, add January 8
at the new home and January 13 at the old one. Back out before saving, then
review and save both. Try a separate ordinary appointment on January 9.
Check and reopen the day and the planning reminder independently. Edit only
the new day, remove that correction and confirm another review is needed.
Inspect an upcoming calendar preview. With two offline devices, enter
different service days for a home. Reconnect. Resolve the conflict explicitly.
No provider messages, account data or payments should appear. See
[the example and sources](../architecture/utility-days.md).

## A later agreement

`testAgreementReviewIsASeparateVersion` opens the $4,850 offer in the dispute
fixture. The proposed $5,220 version starts unconfirmed. The clarification draft
includes prices and leaves out a synthetic access code. Toggling a cash request
invalidates review even after undo. Cancel recording an agreed version. The
deposit and the separate extra request must be unchanged.

For a physical check use an original with a unique labeled total on page two,
a similar subtotal, a repeated entry, an internal page link and an external
link to an inert test domain. Test the source buttons before and after saving,
zoom in, turn the device and use VoiceOver. Check an image-only copy and repeat
after removing the source on another device. An external PDF link must stay
closed. See [the expected behavior](../architecture/check-an-agreement.md).

## After delivery

Use `--homer-seed-seattle-home` in the rehearsal app. Six café plates and one refrigerator arrived.
One plate was reported damaged. The separate washer brings the home count to eight. Find the
overdue refrigerator service and confirm the six-month suggestion is based on the actual visit.
The kitchen copy contains seven pieces. Check the optional serial confirmation, back out
without sharing, add an appliance and verify the old delivery still has seven pieces.

On a dedicated signed test device, check the first prompt only after an explicit save, denial,
revocation, time-zone changes, tapping a notification with the app closed and removal after
opt-out. The only notification text should be the generic preview. See the
[household design](../architecture/after-delivery.md).

## The first minute in Seattle

Start a fresh rehearsal with no camera, Files, location, calendar or gateway permission.
Check **Goods held or price changed?**, both Spanish buttons and the incoming inbox on a
small phone with the largest accessibility text size. Try the four choices under
**First step**. On a new move, the list should open in one step from the home prompt.
Go back from review without approving it. The prompt should still be there.

Use `testStartWithTheFullRouteAndAQuoteAtLargeType`,
`testChooseCommonPiecesInTheFirstRoom`, `testChoosingAWalkthroughDoesNotOpenTheCamera`
and `testUseMyListReviewCancelRestoreThenCheckTheTruckAfterRestart`. Also try the wrong
case of a blank state, a mismatched state, an existing destination and an incomplete
full street address. Check that a failed submission preserves the resident’s input.
No sample or date should be preselected as a household fact. Once a room exists,
**Open room** must show the choice of capture methods before asking for a camera.
Test a second room, a due pickup and an explicit switch to delivery separately.

### Browser comparison

Open `kit/layout-check.html` next to the built guide. In Safari at 320 × 600,
enter **Federal Way, Washington to Portland, OR** in From. Choose Make my plan
before accepting the pair. Neither state should change. Accept the pair, change
the method to a rental, choose March 12, 2028 and collapse the details. Try the
missing-chairs example. Cancel exit once and then exit. Check method, stops and date.
Open **Bring in a list**, try sample rows, go back to the source, review again,
skip the chairs and cancel. Check that the setup survives. Now try this separate list.

```text
Office:
2 x Desk lamp
Hall:
Mirror
Shelf
```

Mark the mirror fragile, skip the shelf and approve. Expect three pieces in two rooms
on the same rental, with no chair or carton and no implied packing. At 375 × 820
start a blank plan. At 1024 × 840 try a $1,989.77 extra request without any setup.
Plan should lead directly to the breakdown draft without counting a payment.
These browser actions were observed using Safari controls and accessibility text.
The screen capture returned gray web content, so a visual review remains separate.

## Protected file exercise

All material in this exercise is fictional. Never use a personal or account password.
The public test phrase for [the practice file](../../schemas/fixtures/SeattleProtectedCopy/known.json)
is `Practice only 🌲 · Mudanza del café`. Use it with that file alone.

1. In a fresh copy of the guide, choose **Try an example → Find missing chairs**.
   Open **Files → Open a copy** and select the practice file. Try an incorrect phrase.
   Expect a cleared password field and no revealed records. Type again, open **Help
   at the truck**, then return. Check for an empty field. No call is necessary.
2. Use the practice phrase and press Return. Review the Seattle–Tacoma route,
   $7,250.01 request, $5,335.02 offer and partial delivery. Cancel. Confirm the
   fictional chair move still has four of seven pieces received. Reopen and
   deliberately confirm the replacement. Review the reports and company warnings.
3. **Save copy** should offer protection. Try mismatched phrases including a final
   space. Both fields should clear. Return on the first field moves to the second,
   then Return prepares a protected copy. Cancel before downloading. Check the
   separate plain-file warning and go back. Entries should remain blank.
4. On a test machine that can save files, repeat with a fresh fictional phrase
   and finish a download. Try checking an older file first. Check the actual new
   file, edit one cent and verify the earlier check no longer applies. Reopen in
   a separate clean guide. Review print preview during unlock. Close both guides
   and remove the practice downloads. Repeat a plain save on a trusted test device.
5. In a disposable Homer rehearsal household, start setup without creating a move.
   Open the practice file through **Open a Homer Seattle copy**. Enter an incorrect
   phrase, interrupt by opening truck help, background the phone and return. Verify
   no phrase survives. Use the public phrase and inspect the review. Cancel and
   check setup. Try again and explicitly save as a new move. Confirm the report,
   partial delivery, checks awaiting review, receipts and separate item counts.
   Repeat with the fresh non-demo file from step 4. The chair example itself
   must be refused on iOS.

Safari's 320 × 600 local guide was exercised via its accessibility tree, including
the picker, accented password, wrong input, help detour, preview, replacement,
cancellation, mismatched save, keyboard preparation and plain-file warning.
An early standalone build omitted an async export. The repaired script also has
a regression test comparing every named export. Download and byte-check behavior
was tested with a local event adapter and real Web Crypto. The Apple reader and
household guards ran in Swift tests. Real browser filesystem downloads, print
preview and a signed-device handoff remain separate manual checks.

## Hourly charge exercise

Run **testTimeOnTheBillRequiresAChoiceAndKeepsTheWorkMinutes** in the
rehearsal target. Before creating a move, open the rate calculator and
compare the [three time choices](../architecture/hourly-charges.md).
Verify each result and the custom increment field on a small phone, at
large type and on an iPad. Closing and reopening should give an empty rate.

In local Safari at 320 × 600, the unselected rule blocked a result. With
61 work minutes, 0 extra travel, a $180 crew rate and a 60-minute minimum,
the observed totals were $180, $183 and $225. Changing the rule removed
the old calculation. Switching away from custom increments and back
required entering the increment again. At 55 billing miles within Washington,
the guide offered time questions. At 56 it switched to weight and distance.
These are observed browser interactions. A linked simulator test still
requires execution on a functioning simulator.

## Crew time exercise

Use [the comparison and practice files](../architecture/crew-time.md).
The rehearsal tests include these three paths.

1. `testCrewTimeBeforeSetupAndAfterRestart` starts the device clock with
   no route or mover, terminates and relaunches the rehearsal and checks
   the same open mark. Open a draft, include the observed totals, cancel
   and check that the next preview has no selections.
2. `testEarlierStartAndFinishWithoutAProfile` enters 09:05 on a past day.
   Add a missed finish at 12:30. The log must show 205 minutes, including
   after leaving and returning. Try a correction while the phone is offline.
3. `testCompareBothCrewVersionsAndChooseDetailsForTheRequest` uses
   `--homer-seed-seattle-crew` with the fake-service flags. The corrected
   finish is in the first version. The second counts waiting and keeps the
   earlier 12:28 finish. A choice requires acknowledging both versions.
   Continue the first, compare $540–$585 with $630, then inspect the
   redacted request and the private pages without sharing.

On a small phone, repeat in light and dark modes with VoiceOver and large
text. At an elevator, open urgent help over the time charge and come back.
Confirm that changing the time rule, bill or finish replaces any stale price.
Check what happens when the phone sleeps during an interval. Confirm that
the screen returns after a mark and that a saved shift survives relaunch.
At a repeated Seattle time, explicitly choose the first and second occurrence.
Try separate UTC offsets for a move across time zones. Finish one shift
while a second remains open. Review each separately. Confirm that a draft
does not contain the time of day or a figure from another shift.

The real 320 × 600 Safari exercise used a morning offset of six hours,
03:05 to 06:30 in Seattle on the exercise day. The bill showed 210 minutes
and $630. An out-of-order restart reduced the recorded break to 15 minutes.
Changing a 06:28 finish yielded 205 minutes and kept the earlier reading.
Help and return preserved an unfinished bill and computed a $45–$90
difference. The default request omitted the amounts. The private preview
included the correction. A second crew reminder survived a switch to Money.
A same-minute tap left only the start. Repeat the [protected file
exercise](#protected-file-exercise) with the shift file and review both
logs before allowing the rehearsal to import it. These browser observations
and native component tests do not cover iPhone hardware.

### Carry an hourly line from planning

Run `testCompareTheCrewUsingATermFromPlanning` with the rehearsal
target. The separate `--homer-seed-seattle-hours` scenario has 61 minutes
observed and a plan for two workers. The person reviewing the log must enter
the actual count. Cancel once, then enter 0 additional travel and 3 workers.
Check the written terms and save. The comparison should show $179.95–$179.96.
Check that an unrelated payment or an edited worksheet leaves the saved
rate alone. Change the move or remove the worksheet during an open preview.
The stale terms must be rejected without a partial write.

In Safari at 320 × 600, opening the fictional
[hourly move](../../schemas/vectors/seattle-hourly.json) offered no hourly
line until **Compare costs → Rental with help → Review sources** was
completed. A loading shift from 06:00 to 07:01 then offered line 4 only.
Unloading was absent. Cancel preserved the log. The travel and count fields
started blank. A preview without a count showed only 65 minutes. Entering
three people produced the expected price. A premature save kept the count
but asked for review. The confirmed shift and draft kept the selected
figure. The worksheet title and exact clock times stayed out of the request.

### Review the mover’s inventory

Run `testCountsFromBothPagesStayInTheFormUntilSaved`. The rehearsal-only
`--homer-seed-seattle-counts` route includes a two-page synthetic PDF on
a $4,850 estimate. From Movers, open Practice Movers, compare the written
list and read the saved PDF. Expect 4 instead of 6 chairs on the first
page and 18 instead of 34 cartons on the second. Check the original page.
Keep the excluded sectional separate from a loveseat. One lamp appears
in a list with two possible household matches. Confirm a zero for the
sectional, review the others and try applying before approval. Cancel
once. Verify that only a separate save changes the comparison. Check
the default correction text, inspect the version with item names and
dismiss without sharing.

In the browser, open the [saved comparison](../../schemas/vectors/seattle-counts.json).
This fictional practice household has 247 pieces in 205 rows, with the
one discrepancy on Gold Desk. To repeat the import, remove just this
practice comparison, then open **Check counts & services → Read the
mover’s list** and choose the [reversed TSV](../../kit/samples/offer-counts.tsv).
Expect 204 matches, one shortfall at line 203 and no unused rows.
Approval applies all answers to the form. Check **Different counts** and
save. Inspect the request with and without names. Import the copy on
iPhone. Correct the one count and verify that the 205 entries still
represent 247 pieces. No boxes are numbered and the carton total must
remain unknown. Leave real names and addresses out of this practice run.

In Safari at 320 × 600, the reversed file identified Gold Desk and the
line number, the last spreadsheet row matched the first item, and the
filter showed just one row after applying. Removing the names again left
the price request in place. The separate [two-lamp example](../architecture/compare-inventory.md)
kept the living room lamp open when the office lamp was matched. An
omission cleared a previous approval. A real multi-page test PDF exercised
the local reader and text selection in the storage suite. The rehearsal
still needs to run on a simulator and the PDF and accessibility checks
on a signed device.

### Two offers and a disputed payee

Use `--homer-seed-seattle-bids` with the isolated rehearsal and fake services.
The independent form example is under **Try an example → Spot a disputed
offer** in the browser. No actual office or registration is represented.

1. In **Movers**, expand the count. Four versions contain two apparent
   providers with qualifying written totals. There’s a separate explanation
   for proposal #4.
2. **Compare two offers** should open with #1 and #2. Follow the denied
   carrier callback on B. Open the source, then return. Check the delivery
   date conflict under the additional checks. Inspect the UTC or FMCSA
   destination without navigating in automated tests.
3. Confirm a $570 lower quote and an $80–$530 higher subtotal. Swap A and B.
   Both differences reverse. #1 stays in the plan. Check loose items,
   the two carton plans, the shuttle charge, assembly and elevator.
4. Choose **Questions for A**. Check that only the amount on #2 and its
   separate charge appear. No item names, room, callback history or
   competitor belongs in this editable draft. Close it without sharing.
5. Choose #3 for A. Its record has no favorable check. The warning points
   to #2 as possibly related. Choose #4 and verify the same source is
   labeled earlier. Verify the full table and return to Movers.
6. Repeat with VoiceOver, accessibility text and dark mode. Remove a
   selected source from a second test device and check that a pending
   preview cannot be shared. Recheck the selections on return to foreground.

`testEarlierConcernComesBeforePriceAndTravelsWithTheVersionOnSwap` and
`testBidConcernAtLargestSizeDoesNotHideTheSource` cover the local UI path.
The actual store is exercised independently in `SeattleDemoTests` and
`SeattlePlannerTests`. A compiler check cannot certify touch targets,
accessibility announcements or cross-device behavior.

## Try a smaller load

Use the isolated rehearsal build with `--homer-seed-demo-fit` and
`--homer-screenshot-make-everything-fit`. The direct launch flags
belong to debug builds only. Use fictional records throughout.

1. Confirm the studio, 270–360 ft³ and 20–210 ft³ over. Try another home
   size. Cancel, reopen and confirm the original. Try the three suggested
   groups. The remaining table and ten boxes occupy 85–120 ft³.
   The other three groups occupy 185–240 ft³. Go back, clear the trial,
   dismiss it and reopen. Look for any inadvertent change.
2. Review again. Leave one choice empty and check that saving is
   unavailable. Choose storage, donation and sale in order. Save.
   Confirm **Moving list updated** and read each group in **Set aside**.
   Put one back, go back to Rooms and check the new total. Set the
   remaining lines aside and return the last one. The link should stay
   available throughout.
3. At the largest text size use VoiceOver to find the trial, hear the
   amount change and distinguish two identical names. Check keyboard
   dismissal, room and line number, choice labels, the running total,
   the back action and the heading after saving. Repeat in Dark Mode.
4. In a separate test household, use the
   [four-line example](../architecture/space-at-home.md#work-the-studio-example).
   Enter a second estimate. Try a new count, a box link, a packed group
   and an older quote that still lists the mattress. Open and cancel
   the generic question. Check that no company, item or notes appeared.
5. With two signed devices, keep the trial open on one while correcting
   an item or the destination on the other. Wait for the change. Check
   that the old review cannot overwrite it. Repeat with another move
   using the same origin. In a clean household repeat the successful
   case offline and verify all three choices after sync.

### Change one home

1. Relaunch with only `--homer-seed-demo-fit` on a fresh rehearsal
   identity. Check urgent help and the next task above **Will it fit?**
   Open the shortcut and expand **Home sizes**. The destination has a
   studio. **Moving from** has no size. Select three bedrooms there
   and then skip. Check the original estimates again.
2. Record three bedrooms and basement storage for **Moving from**.
   Check 600–850 ft³ for this home. The estimate for the destination
   should still read 150–250 ft³ with 20–210 ft³ over. Close and reopen.
   Confirm the two different records. Verify the address is absent from
   both controls and from the question for the mover.
3. Set **Moving to** to two bedrooms and check 400–600 ft³. Open a
   temporary trial with a studio, cancel and reopen. Confirm the new
   recorded size. Repeat with the largest text and VoiceOver. Hear
   the correct home, selection, save result and confidence. Return
   focus to the relevant control when dismissing a sheet.
4. In a second test household with two moves, make the first destination
   the second origin. Check the affected move count and cancel. Change
   the set of moves from the other device before saving a fresh attempt.
   Wait for sync. The old save must fail. Reopen the editor. Verify the
   same change through a fresh review with the correct affected moves.
5. Move to pickup. The planning shortcut leaves the overview. Open
   Rooms and keep access to records. The earlier planning editor should
   no longer authorize a write.

## Read three offers

Use the same four-entry example and compare the
[expected figures](../architecture/three-offers.md#work-the-example).
Record the device, build, text size and any clipping or misplaced focus.
Use only fictional data.

1. Open **Movers → Compare three offers**. The first actionable issue
   leads to the carrier on #2. Open the saved check, start a recheck and
   cancel. Check the original on C and return. Read the provider count,
   the $570 difference and the $80–$530 reversal. Confirm that the $900
   deposit is separate on B and C.
2. From **Change offers**, choose #4 for B. Listen for the new number
   and the warning. Inspect the **earlier** carrier evidence on #2.
   Return and compare the service exclusions and the elevator booking.
   Confirm that no room, appointment label or private note appears.
3. From **Compare two offers**, swap A and B, then **Add a third offer**.
   Check for #2, #1 and #3 in that order. Open A and C, read why #3
   becomes B and draft questions for A. Confirm $4,280 and the shuttle,
   with no other price or company name. Cancel and return twice.
   The three and the starting pair should each keep their own order.
4. Repeat in a narrow window and with the largest text size, dark mode
   and VoiceOver. Use the headings to reach the primary concern, the
   subtotal method and the count disclosures. Check each menu option by
   number. Read a long name and a large price range without sideways
   scrolling. A change needs to be announced without losing the active
   choice. Confirm the back button returns to the same selection.
5. On an isolated second device add a fifth offer and sync. The open
   three should stay put. Open a menu and remove a preceding record on
   that device. A stale menu or numbered target must never open a
   replacement. Restart only after confirming the new list. Check again
   with just two records remaining and a draft open. Verify #1 stays in
   the plan unless that specific record was removed.

The three new UI tests cover the direct dispute, the round trip through
a private draft, and access to the disputed office at large type.
Rehearse the menu, assistive technology and two-device steps manually.

## A weight mistaken for the total and a reversed credit

Use the isolated signed HomerRehearsal build with `--homer-fake-sync`,
`--homer-fake-gateway`, `--homer-seed-seattle-figures` and
`--homer-screenshot-quotes-section`. It generates and imports a fictional
one-page estimate from Orchard Example Transport. The fake adapter
intentionally cites the weight as the dollar total and the cubic feet,
and loses a minus sign. The app still reads the PDF and runs its own
text and image checks. If recognition fails, there can be extra open rows.

1. On **Total**, expect **Check the original** with no trusted price.
   Open the row. The cited weight is 4,850 lb. Find the full printed
   total in the PDF before typing `4850`. The preview is $4,850.00.
   Save. The card labels the household entry. The separate weight and
   volume rows still have their own results.
2. Open **Line 2**. The printed credit subtracts $300 from packing.
   Enter `300` with Charge selected. Check for guidance on the sign.
   Choose **Credit**. Check the negative preview before saving.
   Reopen and edit it. Credit remains selected. Cancel the edit.
3. If service and fuel were both read, the three lines add to $4,850.
   Otherwise check each open charge on the page first. Make the credit
   $250 and inspect the $50 difference. Restore $300. Check the household
   entry and separately verify the written zero deposit.
4. **Questions to send** should include a question about shipment units
   while the volume is undecided. Close without sharing the draft.
   Correct the volume to 350 cu ft, then try leaving it out. Reopen the
   PDF and check that the wording there never changed.
5. Repeat with the largest text, dark mode and VoiceOver. Confirm that
   the direction, units, error, amount preview and remove confirmation
   are announced and all controls are reachable above the keyboard.
   Interrupt the sheet with a change on another test device. Saving must
   require a fresh review.

`testCheckAPriceWithoutUsingTheWeightOrChangingTheSignOfACredit` and
`testFigureCorrectionAtLargestSizeKeepsAmountsAndUnitsSeparate` drive
the local UI. The second test enters 350.125 cu ft to exercise precision
and then removes it. Compiling them cannot validate interactions or OCR.

### Two people worked offline

Add `--homer-seed-offline-prices` to the figure rehearsal above, keeping
both fake services enabled. This uses the same test page. It records
two different totals against one version of the document and adds a
$95 parking fee twice. The example also has household entries for any
of the three service rows that needed review.

1. Check that **Household entries differ** links to the original page.
   Both $4,850 and $5,850 should appear as entries in the editor. The
   proposed total is still separate. There is no cost range based on a
   guess. Enter `4850` after checking the PDF and save.
2. Open the complete list check. Verify that the two added lines are
   present and the action is disabled until you check the box. Close
   without approving. The original has no parking fee. Leave out each
   added line and check the $4,850 line sum. Reopen either to edit it.
3. Add **Handling** for $25 as a practice correction. Check that the
   printed total is $25 below the new sum. Leave this practice row out
   again. Reopen and check the same answers after quitting the app.
4. With real test accounts on two phones, edit the same line in
   airplane mode, reconnect in either order and repeat the decision.
   Save on another device while the list is open. The older sheet
   needs a fresh review. Also exercise removal, a missing page and
   the separate deposit. Repeat with VoiceOver and large type.

`testEarlierFiguresStayOpenUntilTheHouseholdRechecksTheOriginal` covers
the synthetic disagreement, duplicate fees, omitted rows and a new fee.
It does not exercise iCloud, physical phones or access to a real quote.

## A revised total in a picture

Use `--homer-fake-sync`, `--homer-fake-gateway`,
`--homer-seed-seattle-figures`, `--homer-seed-printed-revision`
and `--homer-screenshot-quotes-section` on an empty isolated build.

The Juniper Example Transfer fixture is a two-page PDF. Its first total
of $4,850 appears in both the selectable text and the fake response.
Page two has a text heading and a separate picture of **Grand total
$5,850**. The heading alone exceeds the text fallback threshold.
Both pages must reach the separate image check.

1. Check the Total row before opening it. The two competing prices
   should hold the amount for review. If the device misses the image
   and offers the first total as a match, record the device, system
   version, accessibility setup and screenshot as a recognition failure.
   A text-layer match alone cannot establish which total applies.
2. Open the source. Use Next page, read the revised price and return
   to the cited line. Choose page two in the list, zoom and scroll.
   Confirm the counter follows the view, and editing the amount doesn't
   send the reader back to the first page.
3. On this practice quote, record `5850`. Check the household label.
   Reopen and remove it. The PDF still contains both printed amounts.
   On real estimates ask the mover to identify the applicable signed
   version and explain the difference before choosing a figure.
4. Repeat with large type, dark mode and VoiceOver. Check previous and
   next at each end, the current and cited page, the selected page in
   the list, and the ability to return to the amount above the keyboard.
   Stop online processing in the middle of another import. No late result
   should appear. Close and reopen with the network off.

The UI case `testAnUncitedPageCanChangeTheQuoteAndTheReaderCanReturnToTheFirstPage`
uses real page rendering and the device recognizer. It is separate from
package tests that substitute recognized text for a controlled comparison.

### Comparing the saved estimate without online access

Run this separately from the quote model. In **Movers & agreements**,
check another agreement using the same two-page file. With the network
off, check for a warning on the total. Open the indicated original page.
Repeat in the reservation reader. An unreadable image must not create a
new price. If all pages are clear, confirm that the unchanged labeled
total and the independently stated deposit still have source links. Change
either one manually and inspect the saved sources again. Reopen a prior
version and ensure it still points to its own original.

Paste this practice message in the app and via the share sheet. In the
portable guide, use **Check a quote → Paste an estimate or agreement**.

```text
Company: Example Movers
Total: $4,850
Deposit: $200
Pickup: June 17, 2027
El precio cambió a $5,800
Sin depósito
```

Expect the company and date, with both amounts open. Inspect the share
sheet preview before keeping it. Reopen the temporary copy, compare it
with the original and discard it. In the guide, look for lines 2 and 5,
then 3 and 6. **Check charges & credits** should show two lines to review.
Close the worksheet, enter `5800.01` and `0` and check the entries.
Edit the total to `5800`. Require a fresh review. A saved quote for
$5,800 with $0 requested must not select a mover or add a payment.
Protect the copy and reopen it without restoring the earlier prices.

## Two phone numbers

These are fictional records. Do not call any number in the exercise. Use a
test clipboard and the [listing vectors](../../schemas/vectors/mover-listing.json).
`testMoverListingDirectionsFollowTheRouteWithoutReadingTheClipboard`
exercises only the directions in the storage-blocked rehearsal. The
system paste control, VoiceOver order and real copying from another app
still need a device check.

1. Start **Check a mover** before setup. Choose Washington and a carrier.
   Enter Río Example Moving LLC, HG000719 and 2065550139 on the offer.
   Copy the `raw.wa` value after changing the 207 row status to Canceled
   and the bars to tabs. Leave Active in Basic Information. Preserve
   every column. Open **Use a UTC listing** and paste. The preview should
   show 206-555-0138 and Canceled. No fax, representative, secondary
   phone, email, postal address, UBI or USDOT should appear.
2. Review and select **Use the copy for blank fields below**. Type
   2065550139 as the independent phone. Continue. Both typed phone
   values now agree but that line should read **The copy conflicts**.
   The restriction and conflict appear before the comparisons. No
   digits of the phone numbers are shown. No confirmation is set.
   Change to Spanish and expect **La copia no coincide**.
3. Go back, remove the listing and continue. Only the manually entered
   phone remains on the agency side. Name and permit are incomplete.
   The earlier finding still needs attention. Close the check.
4. Start a second check in Spanish for an interstate carrier. Use `raw.us`
   with the substitution in the broker example. Compare a one-digit
   phone difference. Continue in English and confirm the broker role
   yourself, then record an office denial. The denial comes before the
   copied role and phone conflicts. Revisit the phone and correct it.
   The unchecked source and unanswered callback should return. Look
   for the earlier concern as well as the current role mismatch.
5. Replace the selection with two companies or with only a header. No
   earlier suggestion can fill a blank. With VoiceOver, reach the failure
   text, manual fields, removal and close. Reopen and check the default
   route and empty form. Ensure the exercise has no effect on a move,
   saved file, print view or external agency URL.

The narrow Safari exercise uses the same 320 × 600 frame as the other
guide checks. Try a number containing a line break in one manual field.
Expect an empty field with a readable correction and an invalid comparison
until corrected. A tabbed single permit row is still supported. Use only
synthetic records for automated testing and for any recorded screenshots.

## Two people check the pickup date

Add `--homer-seed-seattle-figures --homer-seed-offline-dates --homer-screenshot-quotes-section`
to the isolated rehearsal flags. The Juniper example has pickup on
February 29, 2028 on page one and March 1 in a picture on page two.
The fake gateway returns no suggested dates. The seed applies
two independent human entries made from the same original.

1. Open **Pickup window**. Inspect both household answers, go to page
   two using the bookmarked pages and select March 1. Check that no
   page is attached yet. Link page two. Review unchanged delivery
   on March 4. Save. Reopen and use the bookmark to see the picture.
2. Choose **Leave out of drafts**. Cancel and discard. The March 1
   entry remains. Repeat and save. Check a new offer draft. Delivery
   remains and pickup is blank. The current move calendar has not moved.
3. Start again without the offline dates flag. Choose **Date range**.
   A visible calendar is not a confirmed day. Choose the same date twice.
   Check the instruction about **One day**, then reset. Add a pickup
   day explicitly, edit delivery and leave it out. Save together.
4. Check Dynamic Type, VoiceOver, increased contrast and both light
   and dark appearance. Verify the stop and the end of the range are
   distinguishable. Check scroll, zoom, discard, reset and return focus.
   Repeat with the original unavailable and on a short phone.

On signed devices, change different stops while offline. Check a pair
that becomes impossible when combined, followed by a simultaneous
correction. Sync a third edit late. Keep an offer draft open across the
sync and check approval expires. Verify the saved bid, scheduled
elevator, earlier messages and already checked amounts separately.
Revoke document processing permission and repeat. Delete the document,
bring a late phone online and verify the decisions stay deleted.

The fixture exercises the same commands in an isolated store. It cannot
establish the result of the signed-device or accessibility checks.

## Find an item during delivery

1. Use the 247-piece Seattle move. At the truck confirm 242 of 247
   pieces and 20 of 21 cartons received. Search for **Box 21** and
   open **Find box contents without recording**. Open that carton.
   There is one book. It has its own checks.
2. Return to the truck. Clear the filters. Open the lookup and search
   **volume 158**. The book has one explicit link. **B-003** belongs in
   **Look up mover stickers**. Dismissing search leaves counts untouched.
3. On two isolated rehearsal phones, pack a mug in Box 7 twice using
   different boxes. After syncing, try **Check links**. Inspect each
   record. With two labels in the frame in **Read a Homer label**, only
   a tap should open a carton. Recheck the printed number and room.
   Moving the camera, backing out and looking at photos must leave
   custody unchanged. Do not use the recording scanner for this test.
4. Deny camera access. Use the printed number, then a combining accent
   in the room name. Rotate with the keyboard visible and navigate
   each link using VoiceOver and accessibility sizes. Try removing
   the displayed carton from the second phone. The first must stop
   showing the old record when the update arrives.

The single-device data test runs in the standard storage suite. The
XCTest path starts with
`testFindTheLastArchiveCartonWithoutRecordingReceipt`. The camera,
household invitation, delivery of remote changes and screen-reader
checks require real devices.

## Two cartons marked 7

With `--homer-fake-sync --homer-fake-gateway --homer-seed-seattle-labels`
in a fresh rehearsal, start at the truck. Search **Box 7**. Both
cartons and all eight pieces should be unchecked. One-tap receipt
should be absent on both cartons. Select the blue tape in the private
lookup and compare the kettle with the other carton's coffee filter.
Use the new number preview. Cancel once. Reopen and confirm. Box 8
must be the blue one. Search **Mug**. The six mugs still have two
links. The XCTest path is `testRenumberTheBlueCartonWithoutCountingTheMugs`.

On a separate development household, use disposable paper labels
with the same printed number and distinct codes.

- Compare the QR codes before and after a reprint. The blue carton’s
  original and new labels must still lead to its own record. Turn the
  other carton away before recording. Check the room and fragile mark.
- Hold both codes in the single-tap view without touching them. Nothing
  should change. Tap one QR. Check the person and handoff. A second
  tap should explain that the handoff was already recorded.
- In collection mode, point at both codes, pause and remove one.
  No handoff should be recorded. Resume then start again. Change one
  of the selected records on another phone while reviewing. Confirm
  there is no partial write. Repeat with airplane mode, background
  and foreground, manual entry, denied camera and accessibility sizes.
- A held, missing or damaged carton belongs in the condition form.
  Open it without renumbering. Check the required physical match.
  Inspect the loss and earlier handoff after correcting the report.
  Record receipt of a carton. Its linked items still need their own
  checks. Do not use production data, accounts or real mover contacts.

## Continue a batch by number

Use B2613–2632
and the [carton rules](../architecture/match-a-carton.md#handing-over-boxes).
In the isolated rehearsal, run
`testPrintedNumberNeedsAMatchAndASeparateSaveBeforeItCanRecordDelivery`
and `testAnUnavailableLabelCameraLeavesThePaperListAndRemovalAvailable`.
The label reader in that target is deliberately unavailable. The
first test accepts one of two records marked 7. The second removes
it. Both check the result after relaunch.

With a signed device and invented data, print three new labels
from the **current test move**. Keep a fourth, unrelated label to
try. The [pixel check](../architecture/helper-handout.md#verification)
verifies only the generated pages. Its temporary labels belong to
another move and must not match.

1. In **Box manifest → More** or at the truck, choose **Record
   handoffs by QR or number**. No permission prompt yet. Choose
   the point and person. In single-tap mode, show two labels to
   the camera. A deliberate tap should record only the selected
   box. Try the unrelated label and a non-Homer code.
2. In **Collect several before saving**, scan two fresh boxes. Turn a
   print sideways and try it again. Interrupt the session. Reopen the
   app. The two cartons should remain in review with the reader off.
   Try again with access denied. **Add by printed number** should
   need no permission. Compare 7, 70, 007, B-007 and an unused number.
3. Make a mixed list. Enter a scanned number, then a fresh one.
   Compare two similarly numbered cartons and check the correct tape.
   Confirming a different row or editing the number clears the first
   match. Two indistinguishable records need a QR or inspection in the
   manifest. A mover sticker goes through its own reader.
4. Tap **Done** on the number sheet. Check the count. Switch back to
   the camera with an explicit start. Remove a stray carton in review.
   Return to the list and confirm that the prior check cleared. While
   reviewing, change an unselected sibling’s description on another
   test device. The mixed list should fail together on receiving the
   change. Repeat without editing, save and reopen offline.
5. Compare the actor, handoff and checked cartons. No item inside a
   carton should be received automatically. Use the finder to open
   the box and the sticker camera to read a mover label. Neither
   action records custody. Repeat with VoiceOver, larger text, dark
   appearance, tablet rotation and a keyboard.

## Check one contents link

Restart the two-label rehearsal without renumbering. Run
`testRemoveOneDisputedLinkWithoutAssertingAnotherLocation`. Open the
blue record and select the six mugs. The screen must show **Green tape**
as another record and the kettle among the links that will stay.

- Cancel once. Edit the note with the keyboard open, then verify
  that an earlier confirmation clears. Try larger text and VoiceOver.
  Check that “Review link for Mug × 6” and “Remove link” can be
  reached without reading a QR or granting access to the camera.
- Remove the link. Search for the kettle and mugs separately. Neither
  the carton nor its contents should gain a delivery check. The
  green carton must still list the mugs. Inspect the receipt after
  another device updates this record.
- On test phones sharing a disposable household, repeat while offline.
  Remove the other link on the second phone. After sync, check both
  phones for the unassigned group. Try two edits on the **same**
  carton, then compare the winning list with the actual contents.
- Start a new contents review with a real photo. Change the chosen
  group's assignment on the other phone. Let the update arrive before
  saving. Rejection must keep the draft open and leave no orphan
  photo in the room. Reopen, repeat without a competing edit, force
  quit and check the saved image, room, description and evidence.

## Count a room by hand

Start a clean estimate in the isolated app. Add Front room with
the living-room suggestions. Run
`testSixChairsAndFourCartonsCanBeCountedBeforeTakingPictures`.
Check six taps on **Chair**, four typed in **Moving box**, and the
four proposed numbers. Change the fragile mark for the chairs.
Approval must clear. Go back and return to review before adding.
Relaunch at the truck. All six pieces and four boxes should be unchecked.

Repeat with VoiceOver and accessibility sizes, keyboard entry, rotation,
camera access denied and no connection. Switch suggestions and item
language after one count. The room and selected label must stay put.
Correct a count above 500. Try similar names and keep or remove one.
A dismissal with unfinished counts should offer a way back. On a
second development device, change a carton number before the review
saves. Check that recovery offers a fresh set of numbers and requires
approval again. Use [the 247-piece exercise](../architecture/count-a-room.md)
to compare the work with the guide.

## Review before calendar export · B719–737

Run `testInspectTheCalendarBeforeSharingAtLargeType`. On a device with
calendar permissions off, start a same-day move four days from today.
Review the list with VoiceOver at the largest text size. Include earlier
dates, include names, inspect the labels and choose Done without sharing.
Reopen with both switches off.

Use a disposable household and fictional data for the following checks.

1. With a three-day pickup that started yesterday, check the last day and
   year in the preview. Include an elevator hold, a truck return, an expired
   reminder and a completed check. Verify both parking stops are distinct.
2. Keep the sheet open on one device. Change a date on a synced device. On
   receipt, expect sharing to pause until you review the new calendar. Both
   choices should reset. Try the same across midnight and after switching
   time zones. Disconnected, concurrent revisions require a timeline decision.
3. Save the generic file to a local test directory. Check for personal
   names or locations. Compare its contents with every preview row. Import
   into an isolated test calendar. Verify no invitation, no requested alarm,
   and the three-day window still covers its final day. Check any calendar
   defaults separately. Remove the test file, calendar and fictional data.

The synthetic file tests are [documented here](../architecture/calendar-windows.md).

## Crew and vehicle

Use the rehearsal app and fictional data only. Leave the production app,
real contacts and live company records alone.

- `testPublicTruckCheckWithoutAHouseholdDoesNotEchoACompanyOrLoseADenial`
  launches without storage in dark mode at the largest text size. Start
  from Spanish help, provide a household truck and flag payment pressure.
  A confirmation entered before an independent call should reset when
  the source changes. An office denial should stay visible through a
  later answer and a detour to public help. There is no save button.
- `testTruckCheckReviewsTheExactNoteWithoutPreservingNumbers` opens
  the disputed-offer sample, enters an unexpected vehicle and payee,
  previews a denial, goes back and confirms another response. The
  receipt opens Activity. No entered name or number belongs in the note.

On a device, repeat the [arrival check](../architecture/arrival-check.md)
with VoiceOver, larger type, a narrow window and a hardware keyboard.
At each step reach Close and the phone shortcut. Read all the carrier and
truck labels with and without a suggested name. Open the unit number
section, switch language and dismiss the keyboard. Confirm the office
denial is announced, navigate back, and verify the earlier report and
the new one can be distinguished.

Keep the preview open on a test device while the other changes a route,
selects a different offer or saves a carrier discrepancy. After sync,
expect a fresh comparison before a new note. On one device save, dismiss,
reopen Activity, delete only the note and verify deletion after both devices
sync. Check the original offer, crew logs and the independent check still
exist. Repeat the public path offline. Do not call the agencies as a test.

## Rental walkthroughs

Use the [two-home example](../architecture/rental-walkthrough.md) with fictional
details and no live calls. Keep both the original and a second review.

- `testPersonalWalkthroughWithoutStorageInSpanishAndEnglish` starts from
  Spanish help with a storage error and the largest text size. Choose a
  lost checklist and two concerns. Open help again, return, check the
  photo mark and confirm there is no household save. Review a personal
  copy and dismiss it.
- `testRoomDescriptionsRequireFreshConsentAndVisitsSurviveRelaunch` starts
  in a move. Cancel a day choice, set a date and clear it. Record an
  obstructed entryway and opt into the description for one preview.
  Repeat the visit without that description, reopen, remove only the
  later visit, and check the first still says what blocked the view.

On iPhone and iPad with VoiceOver, test both directions and languages
offline. Start without choosing a day. With a keyboard open reach Close,
Back, help, the keyboard dismissal and the last control. Try a date
near a time zone change and return to the chosen room. Check the spoken
state for each area and the return to its row after editing. Include an
unavailable window, an absent appliance and a floor with two concerns.
A name or access code does not belong in a description. Try the example
of a rejected code and correct it. Check the first copy without
descriptions and cancel the share sheet without sending anything.
Confirm Back and a new visit both reset the description toggle.

With two test devices, change the home while a review is open on the
other device. After sync, check that the first review cannot save or
attach to the new home. Repeat with the other account and a deleted
move. Keep two independent reports of the same room. Delete one and
verify only that one disappears after both devices sync. Check timeline,
cargo, charge and claim records separately.

The Safari rehearsal on December 28 used a local guide at 320 × 600,
375 × 820 and 1024 × 840. The small Spanish pass exercised language and
urgent help, rejected text, the optional and required prompts, and a
preview with the description off again. The compact pass saved two
different checks and removed one. On the wide screen the same entryway
went from blocked to seen. The two recording times remained distinct.
Removing the later visit preserved the earlier time and count. No real
move was used. Browser print content was tested in the bundled-script
harness. Check system print preview, actual keyboard layout, screen
reader order, and the iPhone steps above on hardware before distribution.

## Guided room review

Criteria B790–816 cover iPhone
camera sessions, household records and the return to earlier scans.
[One room, one decision at a time](../architecture/guided-room.md)
describes the data flow. These tests use generated stills, sample
inventory and a temporary household. Running Swift package tests
does not exercise the camera or grant online permission.

| Criteria | Automated exercise | Additional device checks |
| --- | --- | --- |
| B790, B809, B812 | `GuidedSaveTests` exercises independent item and measurement choices, authenticated lookup, missing file and permit invalidation. | Try a private room name and each switch combination. Inspect the fixture request. Switch online recognition off in review. |
| B791–794, B808 | `GuidedInventoryTests` and `GuidedSaveTests` compare events, local rows, files and upload requests after a single choice, cancellation, transfer and move deletion. | Preview a full photo, decline the link and discard the rest. Check an earlier photo review. |
| B795–799 | `GuidedInventoryTests` and `StoredInventoryTests` cover estimates, personal corrections, repeats, measurement precedence, provenance and the 500 limit. | Put an object at the edge of a portrait photo. Check its outline after rotation. |
| B800–801 | `GuidedSaveTests` saves one frame across decisions. `StoredInventoryTests` groups observations. Check sample timestamps, JPEG metadata, distinct boxes and an omitted link. | Confirm after midnight and inspect the reopened record. |
| B802–806, B810 | `GuidedSaveTests` uses local revisions, late saves after removal, SQLite failures, cancellation, prepared-file recovery and concurrent callers. | Switch local households during preparation. Repeat with two test devices and real household sync. Check after device lock and forced termination. |
| B807, B811 | `GuidedSaveTests` covers a damaged photo, legacy pointer, moving between reviews and a conflicting edit. | Unavailable remote original and empty result. Retry, return to Rooms and check actual totals. |
| B813–815 | `StoredInventoryTests` and `GuidedInventoryTests` exercise selection bounds, stale groups and later decisions. Three UI tests below cover the fictional room. | Run on phone and tablet. Check VoiceOver, long labels, maximum Dynamic Type and contrast in light and dark mode. |
| B816 | Re-run all affected package and UI suites from the release candidate. | Record a separate security and correctness review before distribution. |

### Simulator exercise

Use the isolated `HomerRehearsal` target, with a fresh practice ID,
fake sync and fake gateway. Its Swift UI tests supply all launch
arguments. A practice run without both fake services cannot open the
test store. The practice control in the room grid exists only in a
debug rehearsal build. It uses an illustrated sample in place of
camera input. Check that no camera, real account or provider prompt
appears.

1. `testReviewASyntheticRoomAndDiscardEverySuggestion` previews one
   suitable group, returns, edits eight boxes to seven, skips the
   inferred coats, stays once and then leaves. Relaunch and check that
   the original photo remains with no new review.
2. `testSaveOnlyOneLineAndReopenItsPhotoAfterClosingTheRest` keeps only
   the blue sofa and its sample. Check the saved review after relaunch
   in dark mode. No remaining suggestion should be confirmable.
3. `testOptionalPhotographAndAnInferenceAtLargeText` omits a photo
   and confirms a separate inference. Reopen, check the absent photo
   label and the reason for the estimate. Verify the save buttons fit
   the available width and the outline never obscures its subject.

### Physical devices

Use only a consenting test household in a staged space. Start with
online tools paused. With recognition allowed, open the explanation
and close it without camera permission. Try denial, an absent camera
and dismissal while permission is being requested. Include a
measurement, then retry without it. Review without connectivity and
check that a confirmation can enter the ordinary household sync queue.
Try shared evidence and deletion on another device. No actual home,
location code, claim or outside recipient belongs in this rehearsal.

## Live prompt and camera rehearsal

Use the [live walkthrough checks](../architecture/live-walkthrough.md)
and B817–849 in the release bars.
The HomerRehearsal target uses local fixtures. Camera prompt rehearsal
requires `--homer-seed-demo-capture --homer-screenshot-captures
--homer-fake-gateway --homer-fake-sync` plus one of the following flags.

| Flag | What to try |
| --- | --- |
| `--homer-practice-walkthrough` | Complete four scripted steps. Look for a pause after the coverage estimate. Finish and confirm a selection. |
| `--homer-practice-prompt` | Stop at the shelf and cabinet. Check the outlined thumbnail. Choose an answer and request a follow-up. Show next sample. Pause and exercise the manual list. |
| `--homer-practice-answer` | Pause to type. Try an invented access instruction, edit the error, commit a short count and resume explicitly. Try Cancel and Skip on separate runs. |

The UI suite contains `testFollowAMarkedViewAndAnswerWithoutOpeningTheCamera`,
`testPrivateTypedAnswerIsEditableAndLeavesSamplingPaused` and
`testPausedWalkthroughCanSwitchToTheSameRoomListAtLargeText`. These
require actual UI execution. Type checking them is only a build check.

### On a phone or tablet

1. Check for camera access only after Start. Deny it. From the message,
   open a list in the same room. In a second run authorize the camera
   and point at a made-up scene with bland objects.
2. Confirm orientation before moving, after a quarter turn and with
   rotation lock. Compare an earlier marked thumbnail with the live
   camera pointed elsewhere. Repeat with a tall frame and a box near
   the bottom right. Check the outline inside the photo.
3. Keep the scene still for several minutes. Use a local test transport
   or the controlled test double to count calls. Do not bill a real
   account for a load test. No stream of identical recognized views
   should continue after the initial change and settling view.
4. Check VoiceOver and the largest Dynamic Type setting on a narrow phone
   and a split tablet. Reach the last chip and both matching labels. Each
   new request should announce once, including after turning the device.
   Vibration starts off on a fresh install and can be switched separately.
5. Pause a pending view. Cover the lens, resume, close, try Background
   and reopen. Verify the old feed cannot supply a later room. A camera
   interruption must have a way to return to counting by hand.
6. Pause checks while finishing. Try reviewing only earlier replies after
   an error. Revoke online permission in another window if available.
   Check a local save and relaunch. Only the confirmed group and its
   selected photos should be present. No rejected draft, private answer,
   raw image, GPS field or entire video should become a saved record.

## Pack four of six mugs

Use [the Box 8 exercise](../architecture/pack-one-box.md) and B855–886.
The `HomerUITests` harness provides the separate test UUID and
`--homer-fake-sync --homer-fake-gateway`. Add
`--homer-seed-seattle-carton --homer-practice-carton`. In Packing, use
**Scan or choose a box to pack**. Search by **8** and **blue mug**.
Opening the list should leave camera access untouched.

- `testCartonCameraRehearsalSavesTheVisiblePortionAndEarlierPhoto`
  starts practice with the plan. Inspect the one shared line. Pause,
  choose **Only some**, mark the tip done and resume. Show the next
  drawing. The full estimate should pause capture. Review the two
  loose descriptions with the earlier mug picture. Check that the
  seal is off, the full group leaves this box, and the label can be
  printed after saving. Do not actually print.
- `testCartonDiscardRestoresChecklistWithoutCameraOrNewRecords`
  checks the default plan setting, large type, skipped prompts and
  discard. Expect the original checklist, with no proposed photo.
- `testManualBoxReviewResetsAcknowledgementAfterAnotherEdit` changes
  the seal after acknowledgement. Saving must wait for another
  review. Cancel and confirm the discard.

On a development phone with separate consent and an approved test
service, repeat with a real empty carton and props. Check the following.

1. Compare the picker with two boxes numbered 7. Read both QR labels.
   Make sure neither records custody. Deny camera access. Find the
   same records manually. Try a label from another household.
2. Rotate the phone and change text size. With VoiceOver enabled,
   check prompt announcements, controls and the optional vibration.
   Interrupt with an incoming call, put the app in the background,
   return, then compare the checklist with its state before the pass.
3. Disconnect after the first response. Keep earlier suggestions or
   retry. On a second phone, move a planned item and wait for sync.
   The first phone must stop using that plan. Check behaviour after
   turning online tools off and on again.
4. Take a separate photo, inspect the corners and back out. The
   previous choice must still be present. Choose a different picture
   and save. Check the label and actual picture after relaunch and
   household sync. Remove the capture and verify deletion separately.

Practice uses drawings and synthetic results. Compiling the tests
cannot establish any of these physical outcomes.

## King County cleanout

**B887–916** cover a lookup separate from move records.
`testCleanoutWorksInSpanishWithoutStorageAndForgetsSelections` and
`testCheckBeforePackingAndReturnToTheSameBoxList` use the rehearsal
target. Run them in addition to the domain tests. Run the following
checks on a phone and in both orientations on a tablet.

1. With storage blocked, enter through **Ayuda en español**. Find
   **Pintura, pilas y más**. Emergency directions and a phone number
   should be readable before the products. Use VoiceOver to check
   pronunciation and focus. Leave calls, links and sharing unactivated.
2. Select latex paint, a vehicle battery and personal sharps. Check
   each result. No county trip should appear. Switch to English, edit
   the list and add oil paint. Look for the line explaining which
   items the county hours cover. Open the interpreter prompt and the
   home collection conditions. Inspect the text preview. Check that
   only selected products are named there.
3. With reviewed hours, check a Wednesday, Saturday and Sunday on
   Seattle dates. Compare site addresses and shifts with the linked
   [directory](../architecture/king-county-cleanout.md). Later than the
   review window, only a fresh-check message should appear in place
   of hours and addresses. Never change a personal device clock. Use
   the domain examples for the year boundary and stale device dates.
4. Repeat with Very Large Text, VoiceOver, Increase Contrast and an
   external keyboard. Reach every control, listen for selection state
   and close. Focus should return to the caller. Reopening starts
   empty. Repeat from **More moving tools** during setup with a city
   entered, and from Packing in a seeded move. The draft and box list
   should be unchanged. Check the event list and a local export for
   stray choices. No camera, GPS or online consent prompt is expected.
5. Check the matching HTML on a narrow screen and in print preview.
   On the small standalone file, block scripts before opening and
   verify both contact lists. Use fictitious entries. Cancel print
   preview and close the test copy.

## Check before packing

Three additional XCTest scenarios are for HomerRehearsal with scripted
data. No live credential, real photo or potentially dangerous object is
needed. For the [decision rules and sources](../architecture/check-before-packing.md),
also run the domain, store and browser cases.

1. `testIndependentPackingCheckNeedsNoHouseholdOrOnlineTools` opens the
   Spanish tool from urgent help when household storage is unavailable.
   Open the emergency topic, switch to English and check the battery
   topic at large text. Close back to the startup error.
2. `testCorrectingAPaintBrushKeepsTheBatteryOutsideBoxPlanning` imports
   two fictional lines in Garage, checks the private count and bilingual
   names and edits Paint to Paint brush. Reopen and verify one exception
   and one ordinary piece. Check the inventory still lists both.
3. `testTypedBoxConcernPausesCameraAndStillAllowsAManualRecord` enters
   a fictional concern in the loose description on box 8. Look for urgent
   help, no request for another view and an available manual record after
   acknowledgment. Cancel and discard the edit. Reopen the unchanged
   carton and verify the ordinary controls return.

On a device run VoiceOver, dark mode, largest text and a landscape phone.
Listen to the first action before the source links. Check focus on
return from the county lookup and language switch. Reveal the names,
switch away and verify they collapse. Disable online tools and check the
one-item instructions with household, shared and mover responsibilities.
Confirm a scheduled room does not reappear after a crew-only handoff.
Use synthetic entries for both the manual label and any saved photo.
Check the label and share sheet independently before distributing anything.
Record device results separately from compilation and domain tests.

## One carton for a helper

Use HomerRehearsal, fake sync and the fake gateway with
`--homer-seed-seattle-carton`. The fictitious inventory has six
mugs and one carton. See the [copy and label checks](../architecture/helper-handout.md#verification).

1. `testBriefingConfirmsTheUndecidedCartonAndDropsChoicesOnClose`
   opens **Packing & labels → Prepare a crew briefing**. Confirm
   there is no preview until choosing the carton with all six mugs.
   Select custom rooms, check “0 loose pieces · 1 box” and view
   the one-page PDF. Close the preview. Check the room switch
   is off and the carton needs a fresh decision. Repeat in Spanish.
2. `testBriefingAtLargeTypeAndInTheDarkNeverLaunchesAShareByItself`
   reaches both actions, checks large type in dark mode and closes
   without opening a transfer.
3. On a phone and iPad repeat with VoiceOver, largest text, dark and
   light, portrait and landscape. Listen to the marker, quantity,
   estimated flags and reason for holding a line. Use a second window
   or test device to edit the quantity while previewing. Check that
   the copy closes. Background and switch households at each step.
4. Check native text and PDF activities with a test destination under
   your control. Cancel without sending. Reopen and verify the copy
   has no destination or added names until you select them again.
   Try an unsupported address and a note with a fictional access
   code. Neither should appear. Inspect a saved test PDF in Files.
5. Print a synthetic label at actual size on 4 × 6 paper. Scan
   upright, rotated and in dim light on the supported cameras.
   Verify a matching room marker and the same QR under both languages
   and after a relabel. Test an unknown carton in a separate test home.
   Check that only the explicit custody action records pickup. Confirm
   duplicate numbers stop label sharing until resolved.

Keep device and paper evidence separate from the host PDF pixel tests.

## Review box removal

Only use a disposable test household. Keep real claim evidence intact.

- `testSharedNumberRequiresAMatchAndCancellingKeepsBothBoxes` starts
  with the two cartons marked 7 in the rehearsal app. Select the blue
  tape, check that the action is disabled, match and then cancel at
  the alert. Reopen with a fresh switch and return to two records.
- `testRemoveOnlyThePracticeCartonWithoutRemovingTheSixMugs` uses the
  seeded carton. Check the private summary, erase only the test record
  and relaunch. All six mugs must still be in Rooms.
- Repeat with VoiceOver, keyboard navigation, both appearances, the
  largest text size and an interrupted connection. A new QR scan or
  sticker change in a second test window must invalidate a pending
  choice. Try another household and background the first window. No
  previous confirmation can remain active.
- With a dedicated two-device test account, first retain a separate
  condition report and sample picture. Allow sync to finish, then
  disconnect one device and add a late sticker there. Remove the box
  on the other test device. Reconnect and check both sides for the
  missing carton, missing tag history and retained picture and report.
  Check that a printed QR is now unknown. A case that only replays
  envelopes through SQLite does not complete this test.

## One claim about several losses

Use only disposable, fictional data in the separate rehearsal app. No
external account or message is needed for either UI test.

- `testAClaimInEitherLanguageDoesNotNeedAnOpenHousehold` starts with
  unavailable storage, Spanish public help and the largest text size.
  Try an incomplete service, continue with a Washington mover, switch
  language and enter a sample name. Cancel closing and confirm the name
  remains. Discard and reopen. The worksheet must be empty.
- `testMixedLossesRequireFreshReviewOfTheLetterAndTheSpecificPDF` uses
  `--homer-seed-seattle-letter` with fake sync and gateway. Open Issues.
  Use **Consider for a claim**. Each included line needs a deliberate name
  and amount. The six chairs have three present, one of them damaged, two
  missing and one still unchecked. $42.13 for the group and $100.04 for
  the table total $142.17. Ignore the $250 charge and the separate value
  estimates. Select only the second page of the fictional PDF. Check the
  different carrier names. Approve, switch languages and verify approvals
  are off. Check the PDF before enabling the share control. Return to the
  worksheet without sharing. Both reports must still be open.

Repeat on a phone and tablet in both orientations. Check Dynamic Type, VoiceOver,
hardware keyboard, dark and light appearances. Check that typing a count replaces
the initial zero and an invalid entry returns focus to the correct field. Use
before and after photos of a test object, an unrelated picture, a rotated page,
a page with a dummy access code and a missing source. Review every legible detail
in the output. Turn on the final PDF check, leave the screen and open the
preview again. The final check must be off. Try a fresh job while a second
test device changes a report, removes a photo or corrects a delivery count.
Dismiss any activity sheet without sending. Confirm the letter and underlying
records are covered in the app switcher. Erase the test household and confirm
that its worksheet cannot reappear. Record device evidence separately from
the host tests in [the design note](../architecture/loss-letter.md).

## Reviewing a handoff with work left

For [B1105–1140](../architecture/working-at-the-truck.md) run
`testTruckSearchAndReviewOfRemainingLinesPreservesTheStage` and
`testMoneyKeepsPaymentsAndRequestsSeparateWithToolsCollapsed` on an
iPhone simulator. The rehearsal dispute seed has $250 in net payments.
The browser bill example has $200 after refunds. Both have $2,400 in
extra requests.

1. With VoiceOver and large text on a small phone, start the 247-piece
   example. Confirm the whole-load count is a heading. Jump to search,
   enter Box 21, dismiss the keyboard and open the stage review.
   Verify Cancel keeps the filter. Repeat and show all unchecked lines.
   Listen for the updated filter and result count. No stage should change.
2. Expand **Charges, weight & delivery problems**. Navigate to a weight
   question, open help above it and cancel both. Check focus and
   disclosure state. Try **Crew, notes & files** for the handoff
   reference, photo and receipt recovery. Check that a running clock
   stays visible with both sections collapsed.
3. On two connected test phones, open a review on A. On B exchange
   the statuses of two boxes with no net count change and wait for the
   update on A. Try the original action. Check the stale message,
   reread the lines, reopen the review and confirm just once. Repeat
   with a journal note as the only change. A note should allow the save.
4. On the Money page check the three totals, the payee check and
   payment help. Compare the selected terms, find the receipt scanner,
   then jump to **Your ledger**. Confirm VoiceOver focus, newest entry,
   keyboard access, contrast, targets and no clipped labels in both
   appearances. Repeat in landscape and at larger text sizes.
5. Install fresh and use **Already at delivery?** with a single box.
   Cancel once, then proceed. Review the box history. There must be
   no invented pickup or checkmark. Confirm an empty move offers a
   way to add a first belonging and has no orphan search button.

In desktop Safari repeat the layout checks with keyboard navigation and
at 200% zoom. Check every line remains reachable and no sticky shortcut
covers a focused input. Try an empty list, then an active filter and
then a different example. Check language labels, print preview, a saved
copy and a restart separately. Record platform, version, size and
assistive technology with results.

## Saving a condition photo

Run `testConditionSelectionCanBeReplacedCancelledSavedAndReopened`
alongside `testInspectingPhotosDoesNotRecordACondition`. The first test
uses `--homer-practice-condition` with fake sync and a fake gateway in
the isolated debug rehearsal. It substitutes two generated tabletop
pictures for the camera and Photos buttons. Loading, comparing, choosing,
dismissing, saving and reopening use the regular condition editor.

1. Compare the fictional clear library photo with the one marked at the
   top right. Replace one, remove it, then cancel. The table should still
   be unchecked. Reopen, use the camera sample for a damage report and
   restart. Check the source and saved time. No permission is needed.
2. On a signed test phone use a nonpersonal test image. Deny camera,
   cancel the picker, try an unavailable photo and a large photo. The
   editor must never save a previously removed choice. Save a note alone.
3. With VoiceOver, large text and low connectivity, compare two images
   as sync acknowledges earlier records. Continue. Now change a count
   on the other device and wait for it to arrive. Confirming a stale edit
   must keep the newer report.
4. Test loss of key availability, storage pressure and interruption
   around a save using disposable households. Check the record after
   restart, the copy on a second device and the signed device's
   protection while locked. If the record was saved but refresh failed,
   the sheet must explain how to reopen without asking for another save.
   Verify removal on both phones. See the
   [storage tests](../architecture/photo-inspection.md#saving-while-another-phone-checks-the-truck)
   for the five injected database failures and journal recovery.

## Same broker, different carrier

Use the isolated fake account and `--homer-seed-seattle-bids`.
`testRevisedBidOpensTheEarlierNamedCarrierAndKeepsThePlan` covers
the normal-size path. Repeat with VoiceOver, the largest text and dark
mode. [Expected evidence](../architecture/disputed-call.md).

1. In Movers open offer 4. Check the proposal names Fictional Bay.
   The button should identify the carrier check from offer 2 and the
   later context from offer 4. Open it. Check Fictional Ferry, the
   $4,280 estimate, the recorded office dispute and the $5,475 proposal.
2. **Recheck this carrier** must start with Fictional Ferry on the
   earlier offer. Confirm empty answer fields, no ability to switch
   parties on this targeted path and an unchecked resolution. For
   the carrier’s paperwork, type `US DOT 000004`. For the independent
   record, type `Fictional Ferry` and `USDOT 0000004`. Check the
   difference and the earlier office dispute. Cancel.
   Close the source and verify the proposal and original selection.
3. In the same practice app, open offer 2 and choose it for planning.
   Go back to home. Check for one link to the warning, even with a
   conflicting date. Start pickup, then delivery. Verify the count or
   pending release action as well as that warning. Repeat from Money.
   Enter a second call without closing the earlier one. Check the
   source still shows the original office dispute.
4. Rehearse an independent check on the fictional carrier. Compare
   `US DOT 0000004` with `USDOT 0000004`. For this exercise use
   `206-555-0133` on both sides. Enter a positive service and callback
   answer and acknowledge the earlier concerns. Change the paperwork.
   The favorable choices and resolution must reset. Try a restriction
   and a dispute and change it again. Those answers should remain.
   Reopen with the exercise values and deliberately resolve the
   discrepancy. Check the changed list. On another practice device,
   remove or resolve the disputed record while the review is open.
   The stale path must not point at a neighbor or target the wrong call.
   Resume an unfinished entry before saving to check for a stale warning.
   Do not contact the real regulator or a business in this exercise.

## Deposit on an earlier version

Run `testAgreementReviewIsASeparateVersion` and
`testMoneyKeepsPaymentsAndRequestsSeparateWithToolsCollapsed`. The
dispute seed has one $250 receipt, no recorded permit and a separate
$2,400 request. A new version with incomplete company details must warn
before saving. The original keeps its deposit.

1. Use a disposable household. Save an estimate for Fictional Ferry
   as a carrier at $4,850 with HG00026. Record $250 paid on that estimate.
   Choose a revision with HG-00026, record a $50 refund on that new
   version and log an additional request for $2,400. Expect a $200 net.
2. Revise the latest version again and change only one digit to HG00027.
   Look for a warning before saving. From a second phone record a small
   refund on the original. Recheck once it reaches this phone. The old
   confirmation should clear. Undo the small refund, refresh and review
   again. A payment against a different bid should leave review alone.
3. Confirm the fictional revision. Switch the planning choice to #3.
   Check the labels in Money, the bill comparison and the old issue's
   supporting records. The original request still has its own two
   eligible receipts. A new request on #3 has neither. Review both drafts
   without sending them. Delete the middle version. Reopen on both
   phones and confirm no link was restored.
4. Repeat with VoiceOver and large text. Read each version in the picker,
   the notice and the ledger. Confirm it's possible to record an
   unassigned payment even if an office dispute is unresolved.

## Return to an offer

Run the fictional bids move with the largest Dynamic Type setting,
VoiceOver and a hardware keyboard. Repeat with a second device when
a disposable shared household is available. Do not contact anyone.

1. In Movers find **In plan · #1** before the other three entries. Leave
   the list and return. Check for one copy of each offer. Use
   **Find an offer** and enter #12, clear, then #2. Only the $4,280
   estimate should appear. A search for Juniper finds two versions.
   Check #4 names Bay and cannot set the reference. Open the earlier
   concern and verify it still belongs to Ferry on #2.
2. In #2 open the named carrier check. Verify the carrier and company
   have distinct fields. Cancel. Open **Use for planning** and find
   the independent office warning before the selection. Cancel and
   return to #1. Confirm its price, receipts and dates have not moved.
3. Start that review again. From the second device record a payment,
   change the delivery date or record a new discrepancy. After sync,
   the old confirmation must stop working. Close and reopen to see
   the changed fields. Repeat with a new chair instead. Verify the
   chair alone does not prevent the switch.
4. Choose #3, leave the list and return. It appears first, still #3.
   Review **Clear planning selection** and confirm. Check the method
   and original ledger. Without a reference, #4 appears first and
   states it is a proposal. Return to #1 and save a manual revision
   with a shipment size. Check that exact revision opens and that no
   price, payment or booking changes automatically.
5. Delete an unrelated older entry from the second device while
   looking at search results. A stale button must never open a new
   occupant of the same number. Verify deleted records are unavailable.
   Cancel a removal and verify the named version remains. Close the
   search and start a fresh search to check that prior words are gone.
   Verify touch targets, focus order, scrolling and VoiceOver labels.

The isolated UI exercises are
`testLookUpTheSpecificCarrierCheckWithoutChoosingTheOffer`,
`testSwitchAndClearDeliberatelyAfterReview` and
`testRevisedBidOpensTheEarlierNamedCarrierAndKeepsThePlan`. See
[offer search and the switch review](../architecture/offer-search.md).

## Review one independent company listing

Use a separate test device or a disposable simulator, fictional entries
and the [recorded check guide](../architecture/using-a-listing.md).
The UI test `testCompanyCheckOpensOnlyTheRightDirectoryAndLeavesTheOtherPartyBlank`
checks the disclosure and cancellation without touching the clipboard.
Run the following with VoiceOver, large text and a hardware keyboard.

1. Use the delivery sample. Open the Washington company check on the
   second version. Inspect the source link and exact party. Dismiss the
   disclosure. No automatic paste or permission prompt should appear.
2. In a disposable clipboard, use the `raw.wa` text from
   `schemas/vectors/mover-listing.json`. Replace the company with
   Fictional Ferry and the permit with HG00026. Use the system paste
   button. Check the name, permit, primary number and term. Toggle
   phone comparison. Disable Save until use or removal. Fill three
   blanks, enter a conflicting offered phone and change one permit
   digit. Verify all warnings. Cancel and check that no event appears.
3. Repeat with a duplicate, an overlong selection, an absent primary
   phone and a suspended permit. Do not substitute a fax. Check that
   the suspended status blocks use and that a second paste cannot
   replace it. Dismiss, then enter the observation manually. Previous
   denials should remain visible.
4. In the interstate comparison sample open #2 and the named carrier.
   Use `raw.us` with Fictional Ferry in both places and USDOT digits
   0000004 throughout. Check that the printed carrier number is
   still empty. Enter that number from the carrier document separately.
   Check a one-zero difference, then the correct number. Compare a
   known incorrect return number. Keep the disagreement open.
5. Switch parties and close the sheet during a delayed paste. Reopen
   it and verify that the old completion cannot enter the new draft.
   With two signed test devices, change the route and restore it, or
   record another answer about this party. Verify stale saving stops
   after sync. Confirm a saved event has only the reviewed public
   fields and comparison results. Check the app switcher, export,
   print and accessibility focus separately. Record the OS, language,
   text size and any failed step without retaining a real clipboard.

## Inside a carton

On the 247-piece delivery use **Box 1**. One book has a bent cover,
one was reported missing and one more is awaiting a check. Inspect
the carton. Verify the room, handoff, description and separate counts.
Only the unchecked book has a switch. Clear a selection, cancel a
second one and return. All three observations should remain as before.
Check the intact book and save. The total moves from 242 to 243 pieces
received and stays at 20 of 21 cartons. Reopening should show no
available lines. Review the existing loss and damage without editing.
The automated path is
`testCheckOnlyOneIntactBookAndLeaveTheCartonAndTwoReportsAlone`.

Also try two identically named lamps, a full line of six cups, a
partially tagged group and a quantity marked as estimated. At the
largest text size and with VoiceOver, confirm you can identify each
lamp, compare all stickers, hear the selection and get to a separate
count without losing other choices. Save a photo of the real issue
in the fictional move. After changing a linked item on a second
device while the first inspection is open, verify a stale selection
cannot overwrite the newer observation. A server receipt alone should
let the household finish.

The simulator run is a release check. Building the screens and
type-checking the test suite do not exercise gestures or VoiceOver.

## Find a piece after delivery

On a fresh 247-piece move enter **Unpack and check**. Three pieces and
one carton are unchecked. Try **Caja #001**, record only the intact book
and keep the query. Inspect all matching lines to see the unchanged
reports. Switch to sticker lookup and try **B-03** followed by **B-003**.
Only the second value leads to the six dining chairs. Cancel the count,
return to the truck and check both totals. Repeat at the largest text
size. Check scroll position, button labels, keyboard dismissal, urgent
help and VoiceOver order. With two devices, try making a conflicting
assignment while the review is open. Recheck before saving.

Close the move with work remaining. Type **201** as part of **volume
201** in Home. The unfinished inventory line should open in the same
search. Record its receipt and keep Box 21 unchecked. Find the book in
its room. In the home example, find the refrigerator by the earlier
living room label or its private serial. Search that same serial in
unpacking and expect no match. Find the plates by the new room and
original label. Take the move back to pickup and check that a pending
delivery edit cannot save.

The two focused test methods are
`testUnpackByLabelAndReturnToTheSameCartonAfterCheckingOnePiece` and
`testAConfirmedKitchenCanStillFindTheOldLabelWithoutSendingPrivateTermsToUnpacking`.
The [offline rehearsal and fixtures](../architecture/unpacking-at-home.md)
also work without the simulator.

## What came home in the car

Use a fresh rehearsal household with fake sync and a fake gateway for
each launch. The fixture is a four-line list. It has one desk, a
camera, two reading lamps and a rug. No camera permission is needed.

1. Launch with `--homer-seed-seattle-kept-pickup`. In **Truck**, read
   the count of one loaded piece and four off the load. Filter to those
   lines. Find the camera. Start a return to the shipment list and
   cancel. The count stays at one. Repeat and save. Expect one of two
   loaded. Clear filters and find the camera. A blank pickup editor
   must wait for the resident to choose an observation.
2. Launch with `--homer-seed-seattle-kept-home`. In **Home → Unpack and
   check**, turn on sticker search. Enter **B-003**. Use the off-load
   results and compare both stickers. Try to confirm one lamp. Save
   must stay disabled. Change the count to two and confirm again.
   Expect the same query, two pieces brought home separately and one
   of two received on the shipment.
3. Find the lamps in Home. Open the separate arrival, withdraw the home
   check and return. The room result disappears. The query and shipment
   count stay put. Open Activity and compare both decisions. Review
   erasure and cancel.
4. Under **Issues**, read the actual rug damage and the contradictory
   pickup. No claim action should use that line. Open **Review pickup**,
   leave without saving, and verify the warning remains. Only after
   checking the evidence, put it back on the shipment list and confirm.
   Expect the count to stay the same, the original frayed edge report
   to remain and the inquiry action to return.
5. Repeat with VoiceOver, a hardware keyboard and the largest text
   setting. Listen for the selected choice, count and reason when a
   save is unavailable. Open urgent help and return. Rotate a tablet.
   The sheet must preserve the choice, query and entered number.

See [the shared files and automated tests](../architecture/brought-home.md).
A build or a test against a local database alone cannot verify these
screen interactions.

## Last look and first night

Use `testSpanishFirstNightNeedsNoMoveAndHelpKeepsTheLastLook`,
`testPracticeBagReminderOnlyAfterExplicitReviewAndColdStart` and
`testLastLookReadsOnlyTheOriginAndCannotLoadAnyPieces` as the starting
points. Repeat with a keyboard, VoiceOver, the largest text size and a
small phone in both appearances.

1. From **More moving tools**, open the Spanish list with no move.
   Read the first question, mark it, open urgent mover help and return.
   Switch languages. Confirm focus stays in the list and the checked
   value is announced. Change the transport method under **Last look**.
   Check a prompt, change methods and confirm the old transport answers
   aren't being counted. Close and reopen. Every answer should be clear.
2. In the Seattle four-day practice move, open the bag from the schedule.
   Review five bag prompts, then a prompt in **Tonight**. Saving the bag
   should still be unavailable. Return to the missing bag item, check it,
   undo and check again. Save, terminate, reopen and enter from **Truck**.
   Expect the reminder to be done and a clean list of prompts. Undo the
   reminder in the timeline. No status on a carton or carrier should change.
3. In the kept-at-pickup rehearsal, open the last look. Confirm only
   origin rooms appear. Check a room and carrier line. Compare **Truck**
   before and after. No load, delivery, stage or money entry should change.
4. With a Friday pickup and Monday delivery, expect three nights. Check
   the bag and move only delivery to Tuesday. Expect four nights and a
   reopened reminder. A second appointment about parking alone mustn't
   do this. Try a disputed change or unknown date. Don't infer a reunion.
5. Review the two-page share preview without sending it. Check English
   and Spanish at 100% scale on Letter. Confirm all nineteen checkboxes
   are blank. Look for a supply note on the first page and room lines
   on the second. No badges, dates, addresses, personal answers, names
   or inventory should appear. Check the browser's print preview too,
   with the browser's own headers and footers disabled.

## Mail and address changes

[Decision and source register](../architecture/address-changes.md).
Use fictional plans, switch on Airplane Mode and avoid following links,
calling or completing a real request. Use a dedicated test household.
The local suites exercise decisions and database writes. The following
UI and live sync exercises still need a supported simulator or phones.

* `testSpanishMailOptionsKeepTemporaryAnswersWhileReadingHelp`
* `testMailProgressKeepsOnlyTheGeneralStepsAcrossLaunches`
* `testAddressReviewCanBeDiscardedWithoutCompletingAnything`

1. Before setup, open **Correo y cambio de dirección** at the largest
   text size in dark mode. Reach the private address and surprise charge
   options directly. Check for an offline phone number. Return to the
   same control. Use the section menu to reach the household question.
   Choose the case where somebody with the same last name stays.
   Switch languages, check the explanation and close. Reopen with no
   choices retained. The control that takes you to a step must never
   toggle it.
2. In the four-day sample, open the address reminder, mark the postal
   review, tick an individual sender, look at state instructions and
   mark the records step. Back out once and choose to keep reviewing.
   Save and terminate the app. Reopen the move and check that only two
   general steps remain, the senders section opens and its individual
   boxes are blank. Save the third step. Undo one. Confirm the calendar
   and agenda follow the one reminder and reveal no answers.
3. Check the whole row from the timeline. Decline replacing a partial
   review, reopen and confirm the saved steps. Accept replacement and
   check that no specific step is attributed to the whole check. Reopen
   the reminder. Shift January 8 to January 23, change a home, undo an
   appointment and switch back to the original day. Confirm old marks
   stay cleared. An unchosen carrier's quote must leave them alone.
   Close a move and confirm that help still works and no steps can change.
4. Compare VoiceOver order, keyboard traversal, switch controls, large
   text, light and dark at a small iPhone width. Read the help, return,
   jump to each question and try a different answer. Confirm language,
   selection, scope, external site announcement, step count, unsaved
   changes and focus on return. Check 320 CSS pixels, 200% text zoom
   and keyboard only in a desktop browser. In both clients print in
   both languages. Check 16 blank boxes, space for notes, no private
   selections and no clipping. Disable browser headers and footers.
5. On two signed test devices, verify the same household move first.
   Disconnect both. On A save only Mail. On B save Senders and Records.
   Reconnect and wait for both versions to appear on each. No combined
   completion or time winner. Review the alternatives on B, make a
   different selection on A, wait for sync and attempt the old save on
   B. Expect a stale warning. Reopen and explicitly choose what to
   retain. Wait for convergence, relaunch, recheck both timelines, then
   repeat choosing to keep no steps. Exercise delayed delivery and
   deletion while offline, a supported account switch with a sheet open,
   and an older client with a pending general check. Confirm a failure
   never writes through to the other household or hides an unrecognized
   record. Log versions, OS, sequence and outcome without identifiers.

## Check charges

Use a small iPhone in airplane mode. Rehearse B1541–1600 in dark and light
appearances at the largest accessibility size, with VoiceOver, hardware
keyboard and the software keyboard. Use fictional prices.

1. On a fresh start go to **More moving tools → Revisar los cargos**.
   Try the example. Jump to the comparison, review it and find the $95
   difference. Switch languages. Return, edit a line and leave the example.
   Check that an earlier selection is unchanged and no move was created.
2. Enter a fee of $99.99, a written total of $100 and a deposit of $120.
   Dismiss the keyboard. Check that the comparison still needs confirmation.
   Read the one-cent gap and the separate warning. Go back, cancel closing,
   then discard. Reopen. Check the empty worksheet.
3. Try packing twice at $25 and a written price of $25. Check just the
   ordinary confirmation. Verify that comparison stays unavailable.
   Confirm repeats, compare, then exclude one repeat and compare again.
   Restore it. Both decisions must be needed again.
4. Paste many lines of `Labor $65 per hour`, then `Packing $42` and
   `New bid $300`. Find the question without paging through the rates.
   Exclude it, locate undo on that page, restore and correct it to a
   $45 total. Verify the original line number, the $3 difference and
   that VoiceOver lands near the changed line. Repeat with a misplaced
   `por hora`, an apartment number and two conflicting deposits.
5. Start from **Money** in an existing move. Check a large total,
   a missing total, a known zero and more credits than charges. Verify
   that the longest amounts wrap in full. Switch apps while entering a
   selection, editing a line and reading a result. No details should
   appear in the switcher. Return and verify the same state. Close.
   Check the existing agreement, ledger, balance and move after relaunch.

Automated device scripts are `testSpanishPriceExampleNeverCreatesAQuote`,
`testPriceCheckUsesADepositOnlyForComparison` and
`testRepeatedPriceLinesCanBeLeftOutAndRestored`. Record compile status,
execution and manual findings independently.

## Find a moving topic

These cases use fabricated data. The helper runs in English so that the
Spanish button and the in-session language switch can both be exercised.

- `testUnexpectedRentalAndMissingOfficeBeforeSetup` uses the largest
  text in dark mode with storage blocked. Find a company whose website
  has no address. Open **Warning signs before you pay** and switch to
  Spanish. Read all four prompts without having to open them again.
  Close and check that the search starts empty. Try *Llegaron en un
  camión alquilado* for the unfamiliar crew script, then *No nos dejan
  salir* for the safety instruction. Typing alone must open nothing.
- `testSpanishTopicKeepsTheUnsubmittedMoveAndClosesWithAnEmptyField`
  starts with an unfinished city, uses **Buscar ayuda** and switches
  languages twice. Close the public mail review. The city must still
  be editable and the search must be empty.
- `testUrgentQuestionArrivesAtTheRightActionWithoutOpeningAHousehold`
  blocks access to the household. Check a danger phrase, a held load, a
  code already shared and a higher price. Return from each sheet. Opening
  the lookup and typing must never activate phone or web links.
- `testHelpRestoresOnlyTheCurrentSearchAfterAnInterruptionThenClearsItOnExit`
  starts with the four-day move. Leave for the Home Screen while editing.
  Check the text on return, then the charge and mail paths. Close and
  re-enter. Restart and confirm that there is no saved search.

With VoiceOver, enable the software keyboard, use the largest text size
and try an external keyboard in a separate pass. Match a topic while a
results announcement is pending. Switch languages. Listen for a count
or fallback and no earlier query. Check that Return advances focus with
no immediate action and that the next press opens only the chosen tool.
Try the bottom row in landscape. Repeat after blocking storage, choosing
a second move, closing the move and opening the app in Spanish. Check
that the app switcher hides the field. A successful type check alone
does not establish any of these outcomes.

## Rent and housing help

Use the [source review and reading paths](../architecture/housing-help.md).
Use fictional searches. Do not contact a provider during a rehearsal.

- `testRenterGuideKeepsAnUnfinishedRouteThroughLanguageAndTopicChanges`
  opens the directory in Spanish with a partially entered city at the
  largest type size. Skip to the topics, open landlord notices, go to
  court help and change languages. Check both EDRA events. On reopening
  the directory, check the menu and verify the original city on return.
- `testFindShelterWithoutStorageOrAnAutomaticCall` opens the lookup
  with blocked storage. The emergency reminder should be first. Open
  housing, switch to Spanish and verify family intake, the 211 fallback,
  YouthCare, the interpreter request and the two-sided handout. Reopen
  the lookup to confirm it no longer contains the question.

Check on an iPhone in short landscape and iPad split view. Repeat at
200% and the largest accessibility size. With VoiceOver, verify the
title, scope and conditional safety wording are read before the contact
actions. Read each number digit by digit. Verify the English interpreter
request is spoken in English in the Spanish view. Try a device without
a dialer. Check language focus, return to the previous topic row, Escape,
the close action and app switcher cover. Check a closed move. Open the
share preview, confirm both PDF pages match the reviewed general
handout, then cancel. Confirm neither a move nor a previous search
appears on a public page. Rehearsal compilation alone cannot establish
these results.

## Late or missed pickup

For [B2197–2248](../architecture/missed-pickup.md) run
`testLatePickupShortfallWithoutStorage` and
`testUncertainHandoffOffersNoSecondPickupAndRestoresTheDraft`.
Use the separate rehearsal app. Do not contact an agency, carrier,
building, bank or emergency service.

1. With storage blocked, use the Spanish search example in the English
   directory. Find the first action before answering a question.
   Confirm both phone numbers remain reachable and the safety
   instruction is first. Start the plan with the network off. Test
   an earlier pickup, uncertain custody and nothing collected. Only
   the last path should offer a schedule check.
2. Choose a substitute. Switch languages. Listen for Spanish, then the
   English office and building scripts. Read each at the largest text
   setting, in dark and light appearances. Check keyboard focus,
   wrapping, scroll reach and VoiceOver order. Include landscape iPad
   with a hardware keyboard and a small portrait iPhone.
3. Use 90 minutes left, 40 until ready and 60 to load and clear.
   Expect 50 minutes to work and a shortfall of 10. Test the number
   pad’s **Next** and **Done**. Clear the wait. Expect a latest start
   within 30 minutes. Paste two digits on separate lines. The error
   must retain both lines and never join the digits. Check that an
   invalid paste is announced and can be corrected.
4. Recalculate, open the app switcher and return. Inspect the snapshot
   for private information. The worksheet should be empty. Switch
   language with a new entry while active. Keep the entry, change the
   words, and then go back. Verify the minutes and result clear.
5. With a $397.45 payment request unfinished, open public help from
   the phone symbol. Check the uncertain path. Follow the withheld
   goods action and verify focus. Reopen and repeat with both payment
   actions and an unfamiliar crew. Return to the request. Check the
   exact value, no payment and no booking or stage change.

In the portable file, repeat the times above a delivery observation.
Try Escape twice, printing, reopening and a keyboard-only language
switch at 320 CSS pixels and high zoom. Inspect print previews in both
languages with browser headers off. Only public information should
appear. Also try the basic instructions with scripting off. Record
browser, OS, assistive technology, results and limitations separately.

## A new estimate at the truck

For [B1655–1690](../architecture/estimate-changes.md), run
`testRevisedWrittenEstimateAtTheTruckWhenStorageIsBlocked` and
`testChangedPriceOnASeparateScreenKeepsTheUnfinishedRequestPrivate`
in HomerRehearsal. Use a phone and a tablet, the largest text size,
VoiceOver and a hardware keyboard. Make no calls or payments.

1. Block household storage. Search for **Revised Written Estimate**.
   Enter the highlighted price section. Read the safety instruction
   first. Verify both official numbers can be reached without choosing
   a route. Choose an interstate shipment, partly loaded, with a new
   form to sign. Check the words about earlier agreement, then change
   languages. Read the English request in the Spanish answer. Inspect
   wrap, scrolling, language and contrast in dark mode.
2. Use **Volver un paso** to try the cubic-foot question. Confirm
   the formula prompt refers only to pricing by weight. Return to
   the price section, check focus, reopen and verify no choices
   survived. Choose the held-goods action. Check that both sections
   are expanded and VoiceOver lands on the held-goods section.
3. In a separate run enter a $721.17 charge. Leave the editor open.
   Start a Washington check from the phone symbol. Verify the
   signatures question references the start of extra work. Change
   to **Another situation or unsure**. No state or federal rule
   should be attributed to that trip. Background and foreground the
   app. No draft or question should show in the switcher. Close help,
   check the unchanged field and save once.
4. With a practice move open, repeat the check. Verify a prior route
   does not preselect a trip and public answers produce no incident,
   message, new charge or payment. Try rapid repeated taps and tab
   navigation. A replaced question cannot accept a second choice.

### Decline an online request

`testDeclineOnlinePDFReviewAndReturnToTheOriginalAtLargestSize`
imports a synthetic shared PDF, declines the practice request and
checks for local actions. The rehearsal has no published destinations
or live service. Test [the named recipient and upgrade](../architecture/decisions/0023-provider-consent.md)
separately on a controlled build.

### Try scanning before setup

The two `testScannerCheck` cases open the check before creating a
move. One runs the native sample path with whatever services the
simulator has. Expect a report for each example, even if Apple
cannot process one here. A result page means the interaction ended.
Check the individual readings separately. The other case checks
the manual options at the largest size. Neither requests permission.
Use [a physical device](room-scan.md#check-scanning-without-a-move)
to inspect the permission, RoomPlan and live reading indicators.

### Check which photos stay

The three `testRoomPhoto` methods launch the isolated simulator app
with `--homer-practice-roomphoto` and no service. One synthetic photo
is already saved. Walk through a broken file, retry, choose a different
picture, discard and relaunch. Check that the count stays at one.
Repeat at the largest type size with a save. Confirm two pictures
after relaunch, no new review, and no preselected photo under
**Find items**. The third method uses `--homer-practice-tally` to
discard a temporary picture count without adding a household file.

For the real camera, library, encrypted upload and checks on another
device use [the room record exercise](room-scan.md#keep-a-picture-or-just-count).

### Count in a picture

The three `testPhotoCount` methods use `--homer-practice-tally`
with fake sync and gateway on the simulator. The picture consists
of two chair symbols and a moving box. Try tapping both chairs,
repeating the same mark, adding a second carton with the button,
undoing, leaving and returning. Try just the buttons at the largest
size. Use [the hardware checks](room-scan.md#count-in-a-photo) for
the real picker, VoiceOver, rotation and backgrounding.

### Check two pages of paperwork

The two `testPaperwork` methods use `--homer-practice-paperwork` with
fake sync and gateway in the isolated simulator build. No Photos or
camera choice should appear. The generated pickup and delivery sheets
go through the real image processing, PDF generation and local save.

1. Change the order. Check the first page and zoom the next. Edit,
   restore the order and check again. Go back from page 2. Confirm
   both pages. Verify the count, save and reopen **View saved copy**.
   Read both headings. Pickup should precede delivery.
2. In dark mode with the largest text, leave the first decision to
   review again. Return to editing, rotate, remove and cancel. Keep
   editing, then cancel again and discard. Reopen the editor with no
   pages, PDF review, save or just-saved action.
3. Follow [the physical device exercise](room-scan.md#check-the-document-camera)
   on signed hardware. Capture, permission and interruption need a
   separate result.

### Check a printed inventory

The five `testPrintedList` methods use `--homer-practice-paperlist`
with fake sync and gateway on the simulator. The image and readings
are fixtures. Try two matching items, a hard-to-read number, a
missing number and an access-code line. Confirm that acceptance,
correction, cancellation and duplicate handling agree with the
[paper-list checks](room-scan.md#read-a-paper-inventory). For
the real camera, picker and recognition use a signed build.

The two manual exercises use the same generated picture without
entering recognition. Turn the page four times, move the enlarged
strip, type one entry, correct it, remove another and check that
nothing was added automatically. In dark mode with the largest text,
remove the only typed entry to get back to the preview. Type again
and discard. The original three-room spreadsheet must still be
available. For the display and keyboard checks, see
[typing from paper](room-scan.md#type-from-the-page).

### Read quantities from a mover’s list

The two `testOfferPaper` methods combine the practice paper reader
with `--homer-seed-seattle-counts`. The generated page has a separate
quantity column. Simulated recognition supplies 77 and 78, the row
numbers. Both Count fields must start empty. Use the quantities 4 and
18, cancel one confirmation, then return to the offer text. Check the
two differences and three unanswered lines. Approve, apply and save
separately. Repeat at the largest text size, declining replacement
once and discarding a new page once. The earlier text must survive.
Use [a physical estimate](room-scan.md#check-an-estimate-on-paper)
before drawing conclusions about recognition, focus or camera behavior.

### Preview an Apple room scan

The three `testRoomSurvey` methods use `--homer-practice-roomscan`
in the isolated Debug rehearsal with a fake gateway. They open a room
with a photo, use a constructed result, choose one of two identical
chairs, leave a fridge, check a fixed feature and exercise discard,
retry, optional layout, confirmation and reopening. The retry case first supplies a camera failure.
Check the manual route, absence of a Save button, a new attempt and
a separate interruption before finishing. These screens use supplied
outcomes. The rehearsal never requests a real camera.
They cannot establish camera performance or measurement accuracy.
In the rehearsal, listen for the object type and dimensions in order.
Check that **Floor bounds** opens with the saved layout. The note
should say that some of the rectangle can be unusable.

Use [the hardware sheet](room-scan.md) for permission changes,
interruption and a real measurement on each class of device. Release
remains blocked until those results are recorded.

### Check a room scan and a weight estimate

Use a fresh, isolated HomerRehearsal household. The two
`testSyntheticSofaScan` cases use `--homer-seed-demo-roomplan` and
`--homer-screenshot-inventory-review`. The existing fixture passes a
constructed sofa and table through storage and review. It does not
use the camera.

1. In normal type and large dark type, check that the sofa's high
   confidence refers to the object type. The label should have no percentage.
   Its separate pounds row should say
   estimated from size and category with confidence unknown. Open
   **Review this line**, verify the same distinction and save just the
   sofa. Return through **Earlier reviews**. Expect one saved and one
   remaining. Check what VoiceOver reads for each unit.
2. In **Earlier reviews**, edit the saved sofa's count without
   replacing its original measurements. Verify no current range
   survives that change. Assign it to a box manually. Expect an
   unknown weight and a warning. Review new household totals and
   reopen the list. Verify the carton, equipment comparison, crew sheet
   in each language and optional packing consent preview. Keep online
   suggestions off. No mover measurement or payment should appear.
3. With permission on a LiDAR phone and tablet, scan a real room in
   the local test household. Compare the dimensions to a tape measure.
   Test a different material with similar dimensions. Check that
   neither weight claims a measurement. Review capture deletion
   separately. On a device without LiDAR, verify that the manual
   and photo flows are accessible and the scan option stays hidden.

See [the evidence rules](../architecture/scan-weight.md) for legacy
records and B1691–1714.

### Check an additional request with a missing unit

Use the isolated iPhone rehearsal, fake sync and fake gateway. The
usual **Seattle dispute** case still gives the scenario in
B12. Launch
`--homer-seed-seattle-partial` for the second case. Its invented offer
states 1,240 ft³ and 4,200.29 lb. Its request adds $2,400 and states
1,700 ft³. There are three moving lines when the request is logged.
Two have recorded weight ranges.

1. From **Money**, choose **Compare with the original inventory**.
   Read the linked company, recorded payment and both sets of figures.
   Verify +460 ft³ and the note about missing pounds. Select **Check
   a price change**. It must ask about the trip even though the saved
   move goes to Chicago. Switch languages, close and reopen. No earlier
   answer should survive and no amount should enter the questions.
2. Verify 1,190–1,310 ft³ followed by 1,285–1,407 ft³. The volume of
   the three bags is a single 10–12 ft³ range. The later household
   weight must say **Incomplete**. No box or estimated count can
   supply the missing pounds. Review the changes and compare them
   with the linked offer yourself.
3. Prepare the short draft. Then come back and opt in to volume
   estimates. The expanded draft should include the earlier and
   later ft³ ranges, the stated offer pounds and a question about
   weight at the request. Check that the household weight range,
   address, item names and room labels are absent. Dismiss and
   verify that the switch is off again.
4. Add 4,200.28 lb for the request and verify a difference of
   −0.01 lb as well as +460 ft³. Withdraw the request figures by
   checking **Remove both stated figures** and tapping **Remove**.
   The linked offer, $250 payment, $2,400 request and the earlier
   readings in Activity should remain. A new draft should omit both
   withdrawn figures. Check the warning before deleting the withdrawal.
5. With two isolated signed test devices, leave the draft open on
   one. Change a figure on the other and wait for that household
   update. The old draft should retire. Repeat with a figure editor
   open. A second save must not overwrite a newer correction. Repeat
   with a changed reference and a removed charge. Check the direct
   draft from Home, Money and an issue separately.
6. On a narrow phone with large dark type and VoiceOver, check the
   ordering of both quantity fields, negative and positive signs,
   recorded line counts, missing inputs, opt-in, close and return.
   Repeat in portrait and landscape on a tablet. Do not share a draft.

The authored tests include
`testOnlyACompletePairedVolumeCanEnterTheDraftAtAccessibilitySize`
and `testPrivateRequestStartsAnEmptyPublicCheckAndCanCorrectOrWithdrawOneFigure`.
A type check does not exercise input, rendering, announcements or sync.
[See the calculation and failure cases](../architecture/shipment-figures.md).

## Trips and rates in two languages

Use the rehearsal app with a new local household. Record the phone,
OS, type size, appearance, hardware keyboard and VoiceOver setting.
Use fictional places and amounts. Leave cloud sync off.

1. Before setup open **Buscar ayuda** and try *devolver el camión*.
   Choose two loads, 11 miles, handling at 45 to 55 minutes, 30
   extra minutes and 90 available. Leave the drive blank. At the
   largest type size, use the time button from the keyboard. Confirm
   33 miles, 120–140 minutes counted and a warning about being at
   least 30 minutes short. Listen to the label for each high.
2. Switch the result to English. Add a 10–20 minute drive each way
   and allow 180 minutes. Check 30 minutes to spare at the short end
   and 20 minutes over at the long end. Check that one load hides the
   different return. Clear, close and reopen. Verify a clean form.
3. Open *tarifa por hora*. The first rule needs a choice. Enter $180
   for the whole crew, nearest 15 minutes, 100 minutes of work, 12
   extra travel minutes and a 120 minute minimum. The result must read
   112, 105 and 120 minutes in order. Listen for $360. Switch language.
   Change the unit to hourly per worker. All previous quantities must
   clear. Enter $60 for each of three workers with the same times.
4. Try a decimal comma, a missing minimum, a reversed high and a
   blank travel time. Correct each without leaving. Try 55, 56 and a
   fractional mileage for the whole Washington shipment, then switch
   to interstate. The last selection must have no Washington mileage
   recommendation. The temporary check must have no apply button.
5. In the fictional dispute, open trips from the schedule. The map
   preview should make the requested places visible. In rehearsal,
   an attempted lookup should explain the offline limit in Spanish.
   Enter 35 minutes of driving, 20 of handling, 15 extra and 70
   available. Verify no margin, no schedule change and the original
   money record. Reopen a saved cost line and verify its time rule.
6. In a network-capable development build, use two different public
   buildings. Confirm that opening the sheet makes no map request.
   Request matches, review the suggested places and request directions.
   Change a stop during each wait. Leave and return. Repeat offline.
   Manual inputs must still work. Check phone portrait and landscape,
   small and large text, and focus after clearing and dismissing.
   Do not enter a household's addresses or access codes in a rehearsal.

The automated screen cases are
`testDeadlineAlreadyMissedBeforeTheDriveHasAnEstimate`,
`testAChangeOfLanguageNeverClearsTheRateOrTheRule` and
`testATripCanBePlannedWhenTheMapIsUnavailableInSpanish`.
Type checking leaves these interactions unobserved. See the
[examples and scope](../architecture/trips-and-rates.md).

## Move a scanned chair to the computer list

Run `testReviewAMeasuredChairFromAnEmptyComputerListAndSelectAgain`
with the practice scan, then try the same decisions manually on a test
device. Use one practice chair. For the manual run, keep any other
recognition results outside the saved selection. Log missed detections
separately. The rehearsal uses supplied measurements.

1. Save and confirm the chair. Restart offline. In **Rooms & inventory**
   check that one piece is included. Choose **Take a list to a computer**.
   The undecided chair should explain why nothing can go into the file.
2. Choose **Review what’s moving**. Return without confirming, then
   try again. Select the ready line, confirm, undo and confirm again.
3. Choose **Back to list**. Check for zero of one selected with both
   name switches off. Use **Select moving lines only**. The first
   preview should say **1 × Piece 1**. Allow just item names, review
   again and look for **1 × Chair**. Stop before preparing a file.
4. Repeat with a group. Change the count of one chair to six and
   check the size for that count. Keep a table under review. Leave
   another piece set aside. Check the names and counts in each room,
   then in all rooms. Changing an unrelated item in another window
   should invalidate the old file review. A closed move cannot use
   the new shortcut.

Use VoiceOver to check the empty state, return and selection order.
Try the largest text size, keyboard navigation, a swipe to dismiss,
and interruption during item editing. Report a wrong or hidden
selection even if the file has not yet been written.

## Take a list to a computer

Use a rehearsal household, two test locations in Files, a trusted computer
and the latest blank guide. Use only invented labels and a test password.
The [format and round trip](../architecture/decisions/0018-taking-a-list.md)
have separate package checks. Record the following results from actual hardware.

1. In **Rooms & inventory** use **Bring in a list → Try sample rows**. Confirm the
   six chairs, donation and carton. In **Take a list to a computer**, check
   the default substitutions, then allow names. Expect six loose pieces
   and one carton. Include the donated bed separately and verify it stays
   off the truck. Switch rooms, return and review the actual file text.
2. Try large Dynamic Type, a narrow phone, VoiceOver and dark appearance.
   Check the spoken distinction between the original name and the exported
   name. Move through the toggles, confirmation, password and Files with
   the keyboard. No status may need color alone. Try a help detour and
   background the app with a password partially entered.
3. Try two different passwords and a valid pair. Cancel Files, then save
   a new list to a test folder. Check the suggested filename. No original
   notes, locations or names should appear in the filename. Use **Start
   another list**. Recheck identical lines and set the same password again.
   Each saved file should match only its own output. Where
   the provider forbids rereading, try **Choose the list to check**.
4. Change a line from another signed-in test device before tapping Save.
   Repeat during an account change. Expect a fresh review. Once the picker
   has the file, check the provider’s own retention and deletion behavior.
5. On the computer start with **Open a copy**, switch to Spanish, then
   unlock. At 320 CSS pixels verify keyboard focus, file controls, scrolling
   and the duplicate review at high zoom. Cancel once. Keep an unsaved
   quote and try again. Exclude a row. Confirm additions and recheck the
   price comparison. The new carton has its own label and no handoff.
6. Save and check the changed plan. On another rehearsal phone try each
   file in the wrong picker. A protected list belongs in **Rooms & inventory →
   Bring in a list → Open a protected list**. An entire guide plan belongs
   in **Your moves → Open a Homer Seattle copy**. Test the list with a
   partially typed source. Close and reopen the app after acceptance.
   Check that no duplicated group was added without confirmation.
7. With permission to use only these practice devices, delete the test
   records and remove practice files from any provider used. A deletion
   in Homer cannot recall a download.

The UI rehearsal `testPlanningListReviewChangesNamesWithoutChangingThePhoneCount`
stops before a file destination. It cannot validate a real provider, device
transfer, accessibility or data recovery.

## Payment help in Spanish

Choose a rehearsal build with fictional data. Never paste a real
message or use a personal account. Do not dial, submit reports or open
a real payment app for this check.

1. Before setup, turn on VoiceOver and choose **Ayuda en español → Me
   exigen dinero o un código → Revisar la solicitud de pago**. The
   immediate step should precede the optional activity. Read the office
   question in Spanish and English. Verify a natural language change
   at the English question.
2. Try *Pague ya en efectivo. Dime el código.* Verify that the excerpt
   disappears and there is a word match with no selection. Select cash,
   switch to English, check the selection and switch back. Repeat with
   an unrelated sentence, a quote warning against transfers and a long
   phrase. Inspect the whole checklist. The tool cannot certify a sender.
3. Switch to recovery. Confirm the provider step is first. Open both
   gift card and device access, change language and recheck both sections.
   Find identity exposure, a request for a fee and the way back to help
   for a held shipment. With connectivity off, read every step. Close
   the sheet. Reopen and check that all choices have cleared.
4. At the largest text size start a new $82.14 request. Open help over it
   and choose the payment already made path. Move to the other language,
   then the new request path. Confirm there is no excerpt field, the
   underlying amount is inaccessible and closing both sheets restores
   the unfinished amount. Cancel the charge. Verify no ledger change.
5. Use two versions of a fictional offer with a disputed carrier. From the
   later offer, switch languages. The disputed check must identify the
   original company and make its record available. Type a fictional
   excerpt and background the app. Return to an empty field. Leave via
   the record and return. Verify the review was cleared.

The UI cases `testSpanishPaymentChecksKeepChoicesOutOfTheLedger` and
`testPaymentRecoveryOverARequestDoesNotReplaceTheDraft` cover portions
of this exercise. Compiling them does not test focus, language, the
keyboard or live presentation. A real device check remains necessary.

## Shared PDFs across households

Use fictional estimates, test accounts, dummy addresses and a test
device. Keep each original. Do not send anything, approve a payment
or grant online analysis. Compare with
[how the phone keeps a reviewed PDF](../architecture/importing-pdfs.md).

### Isolated app

- `testTwoIdenticalPDFsWaitSeparatelyAndADamagedOneCanBeDiscarded`
  opens the three files staged by `--homer-seed-inbox-pdfs`. Review
  the destination, save the first PDF, check the duplicate and restart
  with large text. The damaged third copy needs a separate discard.
- `testFailedImportAlertClearsIndependentlyOfTheInbox` adds
  `--homer-seed-demo-quarantined-import` for the same run. Dismiss the
  failed read on the move. The pending files are still there.
- `testSharedPaymentHelpBeforeSetupDiscardsOnlyThisCopy` and
  `testOneMessageSeparateDecisionsAndDuplicateCheck` use a filtered
  message and a PDF. Check payment help before setup and confirm only
  one additional request. Return to the same message and check for the
  duplicate warning.

### Signed device and share host

1. In Files, keep two copies of one fictional estimate under different
   names. Share both and a test message with suggestions for more money.
   Use one PDF with a real web link. Cancel a batch once. Open Homer
   before making a move. Only the kept batch should appear. No link
   should open. A good estimate, a locked file and a truncated copy
   should never start a browser or a password dialogue on review.
2. Create two moves between the same cities. Close the first. Check
   the short reference in the move list and the destination shown
   before saving. In VoiceOver, spell out each reference and verify
   that the closed state is spoken. At maximum text size, reach the
   disclaimer and the separate discard button.
3. With the PDF open, change the pickup date on the other phone and
   let it sync. Revisit the inbox. Reopen the right move before saving.
   Repeat with the dates editor for the shared message already open.
   The old review cannot apply to a different destination.
4. Try discovery and switching households on a disposable **unsynced**
   household. Check the removal alert once with a readable summary
   and once with the counts unavailable. Cancel first. Confirm a switch
   only on the disposable setup. The inbox should still require a
   decision for each item. No new household gets a document on launch.
5. Try the first copy in airplane mode. Restart with the same household,
   open the saved PDF on this phone and compare every page. The other
   identical share is still pending. Open it and confirm the duplicate.
   Check for just one document. Repeat on a phone with the record and
   no local bytes. Confirm the restore receipt and check the existing
   online preference is unchanged.
6. With a test provider that can deny reads, interrupt a selection,
   restart and unlock the device. Repeat while the app is suspended.
   Keep the original and check the exact pending copy after each failure.
   An unreadable original should offer a replacement or manual entry.
   Any temporary retry needs another explicit selection.
7. With three failed imports and a critical test quote issue, find the
   operating-status warning by name. Expand the remaining list, read
   questions on the matching quote and clear a later warning without
   dismissing an older one. Discard one PDF and check that the other
   pending entries and all saved records remain.

## Rental deposit after moving out

Use fictional paperwork in airplane mode. The two XCTest paths are
`testMissingRentalStatementFromSearchWithNoHousehold` and
`testRefundArithmeticAndDraftConsentFromAnUnfinishedVisit`. Rehearse
first on the smallest supported phone and again with larger accessibility
text and VoiceOver. Also rotate a tablet in split view.

1. Start without available household storage. Search for *no me devuelven
   el deposito del alquiler*. Switch to Spanish. Enter the refund check
   and select Seattle, a refundable deposit and no statement. Leave the
   amount blank. Open urgent help and return. Check for the Seattle number
   and the timing explanation. Review a request without figures or names.
   No amount switch is offered. Cancel closing, then discard.
2. Open a rental walkthrough. Choose the home you are leaving and Seattle.
   Open the deposit check before beginning a room. Verify that the location
   starts unknown. Enter $1,800 paid, $160 for carpet cleaning, $120 for a
   repair and $95 for utilities. Compare the written $1,375 with $1,275
   received. Continue without confirming the list. Focus should move to the
   checkbox. Confirm the list. Check $375 in deductions, $1,425 remaining,
   $50 less on paper and $100 less received than stated.
3. Inspect the text before sharing. Turn on amounts and then switch language.
   Verify they disappear from the draft. Turn them back on and open the
   system share sheet. Cancel without selecting a recipient. Go back and
   change the actual receipt. Confirm the list again. The fresh request
   starts without figures. Background and resume. Check the app switcher
   for private information. Return to the previous visit and verify Seattle
   is still chosen.
4. Try two equal cleaning charges, 20 rows, a blank ninth amount and
   two amounts pasted together on separate lines. Check the spoken row
   number and message. Correct, remove and cancel removing different rows.
   With an unclear statement, a fee instead of a deposit or an unknown
   place, compare against [the reference](../architecture/rental-deposit.md).
   No automatic contact, record, refund prediction or computed deadline.

## Saved on this device

Use `testSavedPaymentWaitsForAReadAndIsStillSingleAfterRelaunch` and
`testVisitReadFailureClearsTheReviewAndKeepsOneVisit`. The optional
`--homer-interrupt-display` argument affects only the isolated simulator
rehearsal. In one move workspace it interrupts the first two reads that
follow an eligible save. It does not alter the write, the storage engine
or the background observer. Omit the flag on relaunch.

1. Start with the fictional dispute move. **Money** shows $250 paid
   and $2,400 requested. Log a payment of $46. Confirm the editor goes
   away and **Payment entry saved** is readable. The old totals and
   buttons should be out of the touch and VoiceOver order.
2. Open public help, switch to Spanish, return and choose **Reload move**.
   The phone should say that it still cannot open the move. Repeat at
   the largest supported text size in landscape.
3. Choose **Reload move** again. Look for $296 paid, $2,400 requested
   and a single new $46 entry. Quit and reopen. Look for the same totals.
   In a separate run add a genuine second receipt for $46. Expect $342.
4. Try a rejected amount and a stale offer separately. The editor must
   keep the entry available for correction. An error cannot qualify
   as a saved receipt.
5. Start a rental walkthrough in a fresh four-day move. Record a door
   condition and interrupt the read. Check that the form and sharing
   controls are gone and the close action is available. Reopen the
   visits after the second reload. Expect one visit. Repeat in Spanish.
6. Try a crew start, an issue update, a date from a reviewed message and
   a scanned page in fresh workspaces. Verify each from the log after
   reloading. Repeat with an actual account switch on signed test phones
   separately. Never use this simulator flag as evidence about iCloud,
   Keychain, a device losing power or camera permissions.

The [storage boundary](../architecture/saved-change.md) describes when
this notice applies. Use `MoveSaveStatusTests`, `RentalSessionTests` and
`SavedMoveTests` in the package runs. Keep compiler checks, storage tests
and observations on the device separate.

## B2269–2300 · Phone guide without a household

Run `testPhoneGuideAndBothBlankWorksheetsAreAvailableWithoutStorage`
in HomerRehearsal. Confirm the three public links in large text and
dark mode on a narrow phone and an iPad. Then try the following by hand.

1. In the blocked-storage build, expand **Seattle PDF**. Tap the phone
   option, inspect the single public attachment, then cancel. Remain on
   the same screen. No call, browser or new household should appear.
2. Save to Files on the device. Check [all reader steps](../../kit/paper/README.md#reader-checks).
   Try both blank worksheets too. Confirm the housing handout is still
   available inside rent help.
3. Open help over a half-written charge. Save the phone copy in the
   other language. The PDF should open at the beginning with no selected
   topic or private content. Close help and verify the fields are unchanged.
4. Check `scripts/check-ios-resources.py --app` against both unsigned
   builds and the actual signed candidate. Check the physical attachment
   separately. Local project and resource checks cannot exercise a share
   sheet, a viewer, speech or a recipient's device.

## B2301–2332 · More than one Washington permit

Use the fictional fixture from [the source notes](../architecture/using-a-listing.md#several-207-rows-on-one-utc-page).
For an isolated clipboard trial run the following from the checkout and
copy the printed table into Notes on a test device. The program prints
the selection only. It does not read or replace the system clipboard.

```sh
node --input-type=module <<'NODE'
import { readFileSync } from "node:fs"
const data = JSON.parse(readFileSync("schemas/vectors/utc-permits.json"))
const item = data.cases.find(row => row.title === "prefix")
const text = item.edits.reduce((s, [a, b]) => s.replaceAll(a, b), data.source + item.end)
console.log(text.replaceAll("|", "\t"))
NODE
```

1. Try the independent mover check without a household. Choose Washington
   and a carrier. Enter **CC000719** on the offer. Expand the UTC listing
   and paste the table deliberately. The first row's canceled status
   stays next to CC000719 even though the second says Active.
2. Change only the prefix to HG. Confirm the second row carries the
   paperwork label. Drop the leading zeros. Neither row should match.
   Check reading order in English and Spanish at the largest type size.
   Try the three- and six-row examples. A temporary permit needs date
   review. There must be no fill toggle or tappable permit.
3. Check the later steps with VoiceOver. The pending question remains.
   Permit numbers from the copy stay on the details page. Replace the
   copy with unrelated text or two records. Check removal, cancellation,
   a route change and a second worksheet.
4. Start an invented Washington offer from a broker with a different
   carrier. In the carrier check, compare the preview before and after
   entering that carrier's paperwork. Try a repeated paste and a stale
   review. No saving or filling occurs until the rows are set aside and
   the resident makes a manual decision. A denial remains a concern.
5. Repeat in an actual desktop browser with the downloaded guide. Test
   keyboard paste and a blocked clipboard, then print help with a private
   selection open. Check the output. Do not send anything or call a company.

## B2333–2352 · The day on an FMCSA page

Use the **us** selection in [the fictional records](../../schemas/vectors/mover-listing.json).
These checks still need a device and a real system paste. Run with
VoiceOver, accessibility text sizes and a secondary language.

1. Start a temporary interstate check for a carrier. Paste the US
   selection with the data date changed to **3/4/2026**. Listen for
   March 4. Change languages. Expect **4 de marzo de 2026**. Compare the
   same day in the results. Go back, remove the copy and try Washington.
   Check for leftover information. Try closing during a paste.
2. Try a later date than today's local date and listen for the clock
   reminder. Remove the date line and leave an arbitrary date in the
   address. Expect the missing date question. Try February 29, 2025,
   then two date lines. No fill action should be available in either
   case. Repeat the invalid day with a negative authority statement.
   Listen for both concerns.
3. On an invented interstate offer check, compare the registered company,
   a broker and a distinct carrier. Try different written numbers and
   mismatched phone digits. The data day cannot resolve any discrepancy.
   The date, pasted address and phone digits must be absent after saving
   and reopening. Check that the event time describes when you recorded
   your answers. Review the [source and limits](../architecture/using-a-listing.md#date-on-a-federal-record).

## B2353–2388 · Prepare for an agency call

Use the fictional examples in [the call guide](../architecture/agency-call.md).
Do not call anyone to run this exercise.

1. Open **Help at the truck** while a delivery editor is unfinished.
   Find the language request and **Calling an agency**. Say the opening
   out loud for a simple delay. Find the document number question.
   Switch languages, dismiss and check that the editor is unchanged.
   Compare the browser with scripting disabled.
2. Record a late delivery before setup. Try this in
   `testAgencyCallUsesOneReportAndForgetsTheChecklist`. Open the
   incident, prepare a call and check the date question. The underlying
   name and private note should be out of sight. Reveal the USD figures
   and listen to each label. Mark only a receipt and switch languages.
   The receipt should remain selected. Clear it and check keyboard,
   switch and VoiceOver focus. Choose a paper, leave the app and return.
   Check the original notes again. The figures and marks should be hidden.
3. On a second report try a refusal, location update, correction and
   partial delivery. Change linked terms, the route and selected service
   or delete the report on another device. The old sheet must become
   unusable once the change arrives. Check for earlier figures in
   accessibility text. Try a closed report, an old version and an
   imported guide. Check the ledger independently after each visit.
4. Verify that the public and private routes are usable in landscape,
   with large text and at 320 CSS pixels. Check offline, in a dark
   appearance and with a physical keyboard. Press Escape and verify the
   return target. Inspect browser print preview with figures showing.
   No call sheet or background report belongs on paper. No data
   should leave the device from a local interaction.

## B2389–2404 · A later call after a correction

Run `testLaterContactKeepsTheCorrectedReportOnHome` on the rehearsal
app. Then use a report with two corrections and an unrelated phone
note. Verify the [expected prompts](../architecture/delivery-problems.md#which-account-am-i-reading)
when the app restarts, when a second report opens and when it closes.

1. Listen to the delivery heading without opening the original. No
   earlier assertion or figure should be spoken as current. Open
   **Original report before correction** and compare the earlier
   words with the follow-ups.
2. Check that the request, call, follow-up and status buttons identify
   the local report. Add two office contacts in the same minute.
   Check the numbers in the deletion dialog. Cancel the first removal.
3. Try each correction separately. With two corrections the dialog
   should explain that one will remain. Delete one and reopen the
   draft. Compare the warning for the surviving correction. Delete
   it only in this rehearsal. Confirm the changed draft and the
   unchanged ledger and piece count.
4. Repeat with large text, dark appearance and VoiceOver. On the
   second phone add a note before confirming removal on the first.
   Check that the old revision cannot delete a changed entry.

## B2405–2420 · Two reports with the same title

Use `testTheSecondaryReminderTargetsTheEarlierReport`. Enter two delays
with different demands during the same minute. Open the older reminder
under Needs your attention. Verify that only the earlier report is in
view. Close that report, return to **All issues** and check focus. Use
the main action to review the second report. Remove it and confirm
that the older report's controls remain out of reach until you choose
the list.

Repeat the trip with a damaged piece and a charge. On a second device
replace a missing report with a receipt before following its reminder.
Check that no new claim can be started for the old observation. Try a
household change and switch back. Listen for both local report numbers
in VoiceOver and verify the landing position after returning to the list.

## B2421–2452 · Find a report

Use `testFindAnOlderDeliveryInALongList` to save five reports.
Interrupt two reads just after saving the fifth report. Reload twice.
In **Issues**, confirm that Report 5 opens exactly once and that
**All issues** shows only summaries. Record a sixth problem during
a search for the first one. Check the explanation on return. Find **Report 1** by number. Check the recording
time and amount before touching a remedy or follow-up.

Use `testTheLedgerOpensItsOwnDispute`. Check the $2,400 extra
request directly from Money. Add a second request with the same
amount and a different reason. Try both links again. Also follow a
delivery contact from history and verify that the right report opens.

1. Select **Open**, open Report 1 again and resolve it. Check that
   **All issues** explains the change in filters and returns to that
   report. A submitted report should appear in the unresolved total
   and under **Submitted**. Try an empty result and clear it.
2. Use a fictional file with 13 or more reports, one with at least 17
   follow-ups and outcomes. Correct the earliest note. Add an ordinary
   contact. Confirm that the earlier figures stay out of the draft,
   including when viewing only later contacts. Jump to the correction.
   Page through outcomes and check that the follow-up stays visible.
3. On a second phone add a note while the first is confirming removal.
   Check for a fresh review. Remove the last note on the oldest page.
   Repeat with a whole report. Never accept a different removal target.
4. Repeat with VoiceOver and accessibility text sizes. Listen for
   local report numbers and the status filter. Press Search on the
   keyboard. Verify the landing place after paging, adding a report,
   clearing the filter and returning to the same report. Leave Issues,
   switch household and verify that the previous query is gone.

## Resume one scan without a camera

In the phone rehearsal,
`testResumeOnePendingChairFromRoomsAfterRestartWithNoScanner` opens
the local practice room. Leave just the second chair selected. Save
the measurements, close the review without adding anything and quit
the rehearsal app. Relaunch the same fictional household with online
services disabled, large text and dark mode. Choose **Rooms & inventory**.

* Under **Resume a review**, check the Living room, the source **Room
  measurement** and one pending suggestion. There should be no piece
  count from that scan yet. Return once without making a decision.
* Open that review again. Confirm the chair and close. Expect **1 piece
  included**. Reopen at normal text size. The review shortcut should be
  gone. Check that the chair still exists.
* Repeat by hand with VoiceOver. Test two rooms with the same name.
  Verify the room number and type, scan date, source, count, button hint
  and return position. After deleting a source in a separate test,
  check that a delayed tap cannot open another scan.

This exercise uses the sample scanner only for the first launch. The
other launches use neither a scanner flag nor an online recognition
service. The [device exercise](room-scan.md#resume-a-review) adds the
checks for a real sensor, VoiceOver and interruption.

## Open the mover check in one state

For looking at a state, or filming it, start a Debug build with the fake
services and one of these. Release builds contain none of it.

| Option | What opens |
| --- | --- |
| `--homer-mover-check=start`, `paste`, `number` | The first choices, the text field, the number field |
| `--homer-mover-check=sent` | An invented letter, before anything is sent |
| `--homer-mover-check=running --homer-mover-hold` | The running screen, for ten minutes |
| `--homer-mover-check=hostile`, `careful` | The hostile paper with the helper that believes everything, and with the one that doesn't |
| `--homer-mover-check=honest`, `approved` | The fair paper, before and after a yes to $300 |
| `--homer-mover-check=not-found`, `no-answer`, `no-number` | The three answers when there is no record |
| `--homer-mover-check=offline --homer-mover-offline` | No connection |
| `--homer-mover-check=paused` | Online tools paused. The pause stays after the app closes |

Add `--homer-spanish` for Spanish, and `--homer-mover-scroll=` with `stopped`,
`record`, `flags`, `ask`, `steps` or `footer` to move a receipt to that part.

The UI suite taps the same screens the way a person would:
`testHomerChecksAMadeUpMoverAndARuleStopsTheDeposit`,
`testAFairDepositWaitsForAnExactYes` and
`testAMoverCheckOfflineOrPausedKeepsThePaperAndOffersAnotherWay`.
