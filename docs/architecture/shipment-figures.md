# Two documents, two household snapshots

[Why someone would open this](../product/journey.md#10-when-reality-deviates)
· Resident checks B1715–1756
· [Device rehearsal](../testing/ios-rehearsal.md#check-an-additional-request-with-a-missing-unit)

A driver says “1,200”. Lee finds 1,240 ft³ on the offer and 1,700 ft³
on the request. The comparison uses the two recorded figures. Lee
can keep the conversation separately. A $2,400 request remains a
request. The math cannot determine a new price, the terms in force,
the contents of a truck or who is right.

## Worked example

| Evidence | When the offer was saved | When the extra request was logged | Useful comparison |
| --- | --- | --- | --- |
| Stated volume | 1,240 ft³ | 1,700 ft³ | +460 ft³ |
| Stated weight in the partial example | 4,200.29 lb | No reading | Ask for the weight and basis behind the request |
| Household volume in the original example | 1,190–1,310 ft³ | 1,275–1,395 ft³ | 85 ft³ first appears on the list |
| Household volume in the partial example | 1,190–1,310 ft³ | 1,285–1,407 ft³ | The same 85 ft³ plus 10–12 ft³ for one group of three |
| Household weight in the partial example | 4,150–4,590 lb | Two of three lines have weight | No later total. Leave both household weight totals out of a draft. |

The offer is $4,850. The $250 payment in the device rehearsal remains
linked to that offer. An updated shipment figure cannot make a payment
or change the amount of the request. The household has no evidence
here about actual packing density, padding, gaps or the time of
signing. Even a surviving item record establishes only what the
household recorded.

## What is comparable

`ShipmentReading` on iPhone and `measure.mjs` in the portable guide
keep cubic feet and pounds in different fields. A stated value must
be positive through two decimal places, at most 1,000,000 ft³ or
2,000,000 lb. Reject signs, malformed groups and more precision in
manual input. Each supported endpoint is converted to hundredths
before subtraction. A reported decrease retains its sign. Matching
figures show zero difference. Missing values never turn into zeroes.

| Offer and request | What the resident sees |
| --- | --- |
| Both absent | Ask for the basis and units |
| One absent | Identify the missing side |
| Weight and volume on different records | Explain that the units differ and ask for comparable figures |
| One unit common, one missing on one side | Compare the shared unit only and name the other one in the question |
| The same units present | Show the difference for each shared unit |

A synced iPhone record can include an older, unsupported figure.
The editor points to the original record and requires verification
before replacement. Keep a usable second unit. A malformed external
portable file fails that file’s validation before opening. Merely
displaying a value never modifies an original document.

## Household history on iPhone

1. Resolve the specified additional request and the offer it links.
   Today's selected company is irrelevant. Only read surviving item
   streams for this household and origin, in batches of at most 400
   identifiers. The board and event history use one database snapshot.
2. Order events by the repository's canonical logical clock, device
   and event ID. Fold each ID once through the normal item projector.
   Reconstruct the state immediately before the terms and immediately
   before the request. Compare the final fold to the current items.
   Missing history, an imported pair without local order, reversed
   records or no moving inventory at the first boundary cannot
   establish additions. No backdating to a printed or spoken date.
3. Include moving and undecided lines once each. Their ranges already
   describe every piece on that line. Keep estimated count and
   undecided counts visible. A box label adds no second volume. A line
   that moved from sell to move is separate from a line first recorded
   later. Corrected retained counts and sizes are separate from both.
   Removed subjects stay out of **both** snapshots, even during replay.
4. `ShipmentInventory` counts coverage and computes each total only
   when the whole set has current bounds in that unit. The score is
   the minimum input score if every input has one. [Room geometry
   confidence does not measure pounds](scan-weight.md). `InventoryBand`
   still requires both totals for load and equipment checks.
5. `InventoryPrecision` sums whole hundredths exactly and uses decimal
   addition for finer estimates. Round estimates outward for display.
   No rounding before the sum. Preserve the original floating-point
   products for the per-piece table stored in existing moves. Recognize
   the table only for a marked estimate matching both products for its
   count. A nearby custom measurement keeps its own bounds.

The portable guide has the current list and the recorded documents.
It can compare the mover's stated figures and ask what changed. It
cannot infer two historical inventories from the current list.

## Correcting and sharing

**Report a correction.** On iPhone, the entry remembers the active
household, move, parent event, linked terms and previous readings.
The store checks those against the live move in the same transaction
that appends the correction. The new event must have become current.
A stale clock, a second submission or a deleted source cannot produce
a false success. A sync receipt alone does not invalidate a review.

**Withdraw both figures.** This needs an explicit action. Both
existing nullable fields are absent in the new iPhone event. That
event remains in Activity, including when no current measurement is
available. The check after saving verifies the latest correction as
well as the absence of active figures. Deleting the withdrawal can
reveal an earlier reading. Deleting a parent removes its linked
figures. The guide removes the worksheet entry only from the working
copy. Previously downloaded files are separate copies.

**Correct the linked offer in a portable copy.** Select the actual
terms, check the paperwork and confirm the new link. This does not
move receipts. The editor checks the in-memory session, the specific
request or offer, the previous reading and the candidate terms.
Reopening an identical file cannot approve an old form.

**Prepare a question.** The short draft uses the request and linked
terms. It asks for itemization, evidence of authorization and any
missing unit. A draft from the iPhone comparison can include the
household ranges only by choice, for units complete at both points.
The resulting text can qualify a correction or undecided count
without including names, counts, addresses, identifiers or private
notes from the inventory. An issue copy is a different, separately
reviewed artifact with its own document and evidence choices.

**Recheck before sharing.** The comparison observes the item event
history as well as the current entries. A late event can change an
earlier range even when the final inventory stays the same. Preparing
a draft checks both again. Changed evidence retires the open draft
and its opt-in. The three direct shortcuts observe the relevant
entries without adding inventory. An external copy already shared
is beyond the app's control. Neither app sends a message.

The public price questions receive no record identifier, company,
route, amount or measurement from this view. Closing the questions
clears the answers. A resident can open a separate weight ticket
review when they have records to check.

## Verification map

| Standards | Evidence |
| --- | --- |
| B1715–1724 | [Shared figures](../../schemas/vectors/shipment-figures.json), `StatedFigureTests`, `SeattleProtectionTests`, `shipment-figures.test.mjs`, `proof.test.mjs` |
| B1725–1736 | `ShipmentEvidenceTests`, `RangeDisplayTests`, `InventoryTotalsTests`, `QuickRoomTests`, `SeattleEquipmentTests`, `SeattleDemoTests` |
| B1737–1746 | `ShipmentEvidenceTests` including a backfill with identical current items, wipe, reversed replay, old clock and simultaneous edits |
| B1747–1752 | Plain and protected round trips, the compiled guide action test in `bundle.test.mjs`, weight, claim, receipt and shortcut regressions |
| B1753–1756 | Local test fixtures and offline package checks. See the device checklist for checks still requiring iOS. |

### Repeating the two checks

**On iPhone** use the rehearsal’s additional request, then the
[partial shipment](../testing/ios-rehearsal.md#check-an-additional-request-with-a-missing-unit).
An earlier date on a later-saved request warns about the terms.
A request that sorts before the terms cannot provide those two
snapshots. An estimate can be referenced without turning it into an
agreement. An unconfirmed proposed revision cannot be selected for
a new request.

**In the guide** record an offer with 1,240 ft³ and 4,200 lb and an
extra request for 1,700 ft³. Keep the same offer link. The shared
difference is +460 ft³. There is no weight difference. Ask for the
missing weight on the request. Closing public pricing help returns to the
comparison. A saved file can travel independently of every other copy.

The same 21 valid comparisons, including 16 ways to give or omit two
figures on two records, ran in both implementations. The storage tests
also loaded 401 groups of three pieces, added an 85 ft³ line, and
replayed the move in reverse. The earlier volume stayed at
116.29–557.39 ft³, the later volume stayed at 201.29–642.39 ft³
and a missing weight score still prevented an overall confidence figure. The optional
draft was identical across copies.

The offline check runs the bundled JavaScript against controlled local
interactions. It does not measure layout, speech or touch. Native
compilation and database replay cannot establish that the system share
sheet or a second signed device displayed the intended content.
