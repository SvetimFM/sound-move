# What needs to stay with the household

A person can hand the truck over on Friday and get the keys to an empty
apartment on Saturday. The latest delivery on the paperwork is Monday.
Homer counts three possible nights from Friday. The household decides
how much to bring, where to sleep and what to do if Monday slips.

[Resident instructions](../../kit/README.md#the-first-night) ·
Standards B1405–1440 ·
[iPhone practice](../testing/ios-rehearsal.md#last-look-and-first-night)

## A list with three starting points

A planner starts with keys, papers, daily needs, a way to communicate, a
change of clothes and supplies for the trip. At pickup, start with the
last walk through the old home. At delivery, start with the first night.
Someone with no saved move can switch languages, choose how they're
moving, skip to another section and print. A closed move stays read-only.
The urgent mover guide can open on top of the list and return to it.

Calendar arithmetic uses the earliest pickup and latest delivery,
including the end of a range when only offer terms are available. Local
midnight offsets and daylight saving changes don't add or subtract a night.
An unknown endpoint leaves the count open. Conflicting or reversed dates
call for review. Neither the span nor a zero-night plan promises arrival.

The room walk uses the old home. The guide indexes distinct trimmed,
case-insensitive, canonically equivalent room labels on belongings. A
native home may have two different rooms with the same name. The iPhone
uses their separate IDs and filters private details from display names.
Each client shows eight at a time and can jump to the first unchecked
prompt. A general sweep covers storage and shared spaces even if no one
entered a room. Counts come from the move's shipment projection. One
unopened carton remains one shipment line. Unticked prompts never
create a shortage, identify a loss or update custody.

## What lasts

Only the general bag reminder can carry over. The six bag choices have
to be reviewed before the list offers to record it. The timeline still
allows a direct check or undo. Nothing infers what was in a bag. Last
look and tonight are independent. Language changes leave checks in place.
Changing how the household plans to travel discards answers about the old
method. The transport picker in a session never changes the household's
booked plan. Closing the list clears the individual answers.

* In the guide, `overnight.mjs` builds an in-memory review. A weakly held
  copy identity in `engine.mjs` distinguishes a fresh import from its
  source, even when all the bytes match. Revalidate stage, room labels,
  current reminder, geographic endpoints, method, chosen plan and both
  windows before changing the copy. `differentSites` handles a move within
  the same city without collecting a street. The only portable value is
  the existing `essentials` mark.
* On iPhone, `OvernightReview` derives prompts and counts. An
  `OvernightSave` binds to a household, move, stage, rooms, journey and
  last related check. `MoveBoard` replays those conditions in a store
  transaction. An ignored insert, a competing completion or a missing
  parent produces an error. No answer list goes in the event log.
* A native completion uses the current route and relevant schedule and
  plan revisions. An earlier unversioned completion applies on the
  original untouched route until a change or a replacement check. Removal
  of a travel decision can leave a generic reset without recording the
  removed value. A reversal to a familiar date cannot resurrect the old
  completion. Appointments such as an elevator reservation do not reset it.
  `SeattleImport` resolves a portable check to its new local journey.
* The blank paper path accepts a language. It rebuilds all nineteen
  public prompts, including the alternative transport methods, with
  space for supplies and missed rooms. `OvernightPDF` produces two Letter
  pages. The browser builds fresh print markup. Neither path reads the
  household. Review browser headers and footers before sharing. A
  browser or printer can add its own title, path or date.

## Evidence for independent review

Before changing the app, a saved January 8–9 move still showed a checked
bag on January 22 after pickup moved to January 23. The old timeline
also had no way to work through the bag. These are repeatable checks
for the acceptance list.

| Standards | How to check |
| --- | --- |
| B1405–1417, B1430–1435 | `kit/test/overnight.test.mjs` and `OvernightTests` cover both languages, no household, step and method changes, old rooms, transport prompts, an absent commitment, conflicting days and 1,000 rooms. Review focus and text scaling on the device. |
| B1418–1428, B1436 | `overnight-reminder.test.mjs`, `OvernightTests` and `OvernightStoreTests` cover both dates, an explicit address correction, returning to a date, stale reviews, a refused write, undo, persistence and fresh imports. Calendar output uses a generic label. |
| B1429, B1437–1440 | `schemas/vectors/first-night.json` fixes fifteen journey examples and twelve edits for both clients. `node kit/make-overnight.mjs` regenerates the native text. A test compares it to source. The PDF tests reopen both languages, check text and margins, and reject annotations. The inline-script harness exercises the distributed guide, including urgent help, print, close, save and reopening. |

The inline-script harness supplies a small DOM. It cannot measure text,
focus rings, screen reader speech or real print pagination. The
[rehearsal](../testing/ios-rehearsal.md#last-look-and-first-night) covers
the device and paper checks that require a human.

## Official scope

The [FMCSA checklist](https://www.fmcsa.dot.gov/protect-your-move/moving-checklist)
informs the final walk, inventory review and records for an interstate move.
Confirm changes before signing and
[leave no blank paperwork for later completion](https://www.fmcsa.dot.gov/protect-your-move/blank-document-warning).
For moves within Washington, see the requirements for the
[consumer guide with the estimate](https://app.leg.wa.gov/WAC/default.aspx?cite=480-15-620)
and [bill of lading](https://app.leg.wa.gov/WAC/default.aspx?cite=480-15-710).
The household must verify the route and carrier. Checking the bag gives
no opinion on a mover's credentials, which charges are due or whether
to accept a delivery.
