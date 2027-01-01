# Rental walkthroughs in a move

Jules has an afternoon to check two homes. A gray mark runs along the
floor in the Seattle bedroom. A shelf blocks the window. In Bellevue the
carpet also has a mark. Both rooms are Bedroom 2. Someone tore the fabric
on the couch in transit. The household needs three separate accounts.

## The resident's choice

On the first screen open **More moving tools → Check a rental home**.
In a browser plan choose **Plan → Rental walkthrough**. On iPhone choose
**Timeline → Rental walkthrough**. During an outage the separate iPhone
help sheet can open a new public walkthrough. During an edit that sheet
contains help alone. English and Spanish use the same choices.

If the question is about a deduction or an undelivered refund, open
[Check a rental deposit](rental-deposit.md) from the home chooser or
the visit for the home you left. Closing it returns to the same visit.

Choose a direction, then where this home is. The other home's city and
the carrier's operating authority have no bearing on this question. See
up to three steps, a short request in both languages and any local
context. A resident can stop here without creating a record.

Each visit records one room type and a number from 1 to 40. Its day is
optional. It can differ from the time the notes were recorded. Use
**Check this room again** to keep the old visit and record a change.
Check the earlier answers in case the keys have changed hands. Room
findings, photo marks and dates always start fresh.

| What the person records | How it counts |
| --- | --- |
| No response | Unchecked. The area remains visible in the report. |
| No visible issue | One area observed. Nothing is certified. |
| Concern | One area observed. Multiple findings still count as one affected area. |
| Couldn’t check | Obstructed. The resident can describe what got in the way. |
| Not present | Absent. There can be no findings or photo mark. |

A separate photo mark means only that the person reports keeping a photo.
Homer receives no image. A moving company dispute about the couch belongs
in the separate condition and delivery tools.

## Review, save and share

- The draft is in memory. **Keep in draft** edits an area. Leaving that
  edit, clearing a prior answer or replacing a response that has details
  requires an explicit decision. Switching languages or opening public help
  preserves the draft. Closing the guide or terminating the app can lose
  unsaved work.
- **Review room** shows both the notes and the household answers. A
  public session offers a one-room copy. Only a session opened from a
  move offers **Save room to move**. The saved record is visible under
  the household’s access and sync settings or in the active browser tab.
- **Review a personal copy** starts with descriptions off on every visit.
  The preview and explicit print or share action use one exact string.
  A resident must review any text they opt in. The report omits home
  addresses, location category, key status, deposit and checklist answers,
  timestamps, identifiers, other rooms and mover details. The observation
  day is included if given. A browser print shortcut during editing or
  review produces public guidance. Check the browser’s own page headers.
- Saved plans, downloads and household copies can contain private details.
  A resident should keep signed documents and originals separately.
  Removing a visit never edits earlier downloads, printouts or photos.
  No action signs a checklist, sends a message, starts a dispute,
  sets a legal deadline, pays a fee or determines entitlement to money.

## What reaches storage

[RentalWalk](../../schemas/common/RentalWalk.schema.json) contains only
the answers for one home, room and day and one to eleven explicit
[areas](../../schemas/common/RentalArea.schema.json). A concern needs at
least one of eight categories. “Something else” needs a description.
A blocked view can carry a description. A clear or absent area cannot.
Repeated areas or categories are rejected. Free text is bounded to 140
UTF-16 units and three decimal digits. Validation checks Unicode controls,
hidden text, common addresses, contacts and access details in both
languages. These checks catch common mistakes. They cannot identify
every name, secret or address phrased as ordinary text.

The [guide session](../../kit/src/roomvisit.mjs) is tied to the move object
and its opening profile. A frozen review, spent confirmation and immutable
book replacement protect retries. Portable copies use
[version 8](../../schemas/common/SeattleRentalFile.schema.json) with one
to 100 visits in the existing 3 MB limit. Removing the last returns to
the simplest applicable earlier format. The [password envelope](decisions/0013-protected-seattle-copies.md)
is unchanged. A new iPhone import reviews all visits before saving. The
file cannot grant access to any existing household record, set server
timestamps or provide native evidence. Each import builds fresh local
identities. Earlier clients need an update before reading v8.

The [native session](../../ios/Packages/HomerDomain/Sources/HomerDomain/RentalSession.swift)
holds a move, household and both home identities, presence and address
revision IDs. It observes changes throughout review. The store verifies
the basis again inside the write. Independent visits can coexist. The
same review ID always identifies the same entry, including after a restart.
One [event](../../schemas/events/MoveRentalRecorded.schema.json) lives
on its own move-entry stream. Content checks also run on incoming records.
The store removes any custody link from a room report. A deleted entry
or move cannot be recreated by a late replay. Full household removal
uses the ordinary household erasure path.

Walkthroughs affect no booking, utility completion, cargo count, claim,
crew log, charge or calendar. They make no gateway call. The [bilingual
copy](../../kit/src/rentalwords.mjs) generates the Swift labels with
`node kit/make-rental.mjs`. Regenerate shared contact patterns with
`node kit/make-codes.mjs`.

## Public sources

Checked December 27, 2026 in Seattle. The in-product guidance gives
general information. A specific rental, including special housing, may
require advice. Check the current state and local materials before release.

- [RCW 59.18.260](https://app.leg.wa.gov/rcw/default.aspx?cite=59.18.260)
  explains the written agreement, detailed move-in condition and
  cleanliness record, both signatures and dates, the tenant's copy and
  one free replacement request for covered deposits.
- [RCW 59.18.280](https://app.leg.wa.gov/RCW/default.aspx?Cite=59.18.280)
  covers the refund due, explanation and documentation of deductions.
  Its general 30-day rule depends on both termination and vacancy and
  permits mailing within that period. Abandonment has a different trigger.
  No move date or key checkbox starts a timer.
- Seattle’s [deposit checklist](https://www.seattle.gov/rentinginseattle/renters/moving-in/security-deposit-check-list)
  informs the prompt to record omissions. The city's [moving-out guide](https://www.seattle.gov/documents/departments/rentinginseattle/languages/english/searentals_movingout_121718.pdf#page=3)
  supports a walkthrough and photographs before returning keys. The
  [Renting in Seattle help page](https://seattle.gov/rentinginseattle/renters/i-need-help)
  lists 206-684-5700. Seattle contact information appears only for
  a home the person places inside Seattle.

## Test the decision

The journey and release criteria
cover independent devices, false starts, retries and the distinction
between a personal copy and a signed checklist.

```sh
node kit/build.mjs
node --test --test-concurrency=2 kit/test/{rental,bundle}.test.mjs
swift test --package-path ios/Packages/HomerContracts --filter Rental
swift test --package-path ios/Packages/HomerDomain --filter 'Rental|Seattle|Custody'
swift test --package-path ios/Packages/HomerData --filter 'Rental|Seattle|Custody|TruckNote'
```

| Cases | Evidence |
| --- | --- |
| B763–768, B787 | Both engines check all 480 combinations of direction, location, deposit, checklist and keys. [Sixteen examples](../../schemas/vectors/rental-guidance.json) specify exact steps and scripts. |
| B769–774 | The [two-home example](../../schemas/fixtures/SeattleRentalFile/apartment.json), [text checks](../../schemas/vectors/rental-areas.json) and editor tests exercise omitted dates, inaccessible areas and explicit discard. |
| B775–778 | `RentalSessionTests` and `RentalStorageTests` cover fresh and identical entries, a first home appearing during sync, changes and reversions, two writers, deletion arriving first, move erasure and restart. |
| B779–781 | [Eight reports](../../schemas/vectors/rental-reports.json) are matched character for character. Compare all printable mover paperwork with and without rooms. Check the native custody trail and calendar before and after. |
| B782–785 | Compare the saved shapes for v1 through v7. Both decoders reject [56 malformed variations](../../schemas/vectors/rental-rejections.json). Swift opens a [protected browser example](../../schemas/vectors/seattle-rental-locked.json) and imports it as independent moves. |
| B786, B788–789 | [Bundled script tests](../../kit/test/bundle.test.mjs) drive help, disclosure, print, saving, reopening and removal. Repeat the [device checks](../testing/ios-rehearsal.md#rental-walkthroughs) before distribution. |
