# Domain model

Homer's state is a ledger of events about one **Household**. It lives on the user's devices and in
their iCloud (ADR-0007). Everything the app shows is a projection of that ledger and can be rebuilt
from it. This page fixes the shapes everything else
depends on: streams, the envelope, provenance, proposals. Entity field lists are a *sketch*; they
become schemas in `schemas/` when the phase that needs them is built.

## Why a ledger

The moat is knowing how the household changed: old state → transport → new state, and everything
after. Disputes need a chronology. AI output needs an audit trail. So we store what happened, not
just what is (ADR-0003, ADR-0007).

## Streams

| Stream | Identity | Lifetime | Holds |
|---|---|---|---|
| `household` | householdId | forever | members, homes, rooms |
| `move` | moveId | one move | dates, preferences, plan, vendors, quotes, agreements, commitments, milestones, custody, exceptions, expenses |
| `move_entry` | individual entry ID | until deleted | one reviewed offer, booking, check, measurement, incident or other move fact |
| `item` | itemId | forever, across moves | identity, attributes, observations, location, disposition history |
| `document` | documentId | until deleted | receipt, classification, extracted text, versions, and its encrypted blob |
| `capture` | captureId | until deleted | one photo or scan: where and when it was taken, its evidence hash, and its encrypted blob |
| `claim` | claimId | one dispute | items, evidence, chronology, submission, outcome |
| `box` | boxId | until deleted | a labeled moving box: number, room, contents summary, fragile, optional capture/item ids, custody history |

Items get their own streams on purpose: an item outlives the move that recorded it. House Genie starts
from the same items, so the handoff needs no migration.

## The working record of a move

`MoveBoard` is a consistent read of the household's move, homes, possessions, boxes, documents,
captures and surviving `move_entry` streams. It orders events by the existing hybrid logical clock.
It ignores other households, other moves, tombstoned records and duplicate streams. A payment is a
separate event from a request for money. A measurement names its associated agreement or demand.
An agreement can point to a specific older offer. A new booking can supersede a previous booking
without changing the move date. Concurrent revisions remain visible until the household resolves
them. Completion keys follow those facts, so a new commitment can expose an old conflict.

`rental_reservation` and `labor_booking` are document classifications. They carry no price or dates.
A person saves `move.reservation_recorded` after reviewing the booking. It refers to the source
document if one is available. The first provenance entry represents the person making the decision.
Unchanged suggestions may retain page and line references and a rule or model run. Edited fields
lose the old suggestion attribution. A linked PDF and reviewed terms have independent lifetimes.
Removing the PDF removes access to its source. The interface offers separate deletion of the terms.

An item count change invalidates unreviewed group totals. `item.packing_set` re-establishes the
quantity and its packing ranges together. A box scan says where the box went. It cannot move all
its associated items into the received count. `BoxInspection` takes an explicit selection and
checks the box membership and item statuses again in a write transaction.

`home.address_set` allows a city-only start and later correction. `move.home_item_recorded`
records the settled room, appliance details, warranty and care plan after confirmed receipt or a
separate purchase in the destination home. `move.home_service_recorded` adds completed work.
See [After delivery](after-delivery.md) for version conflicts, corrections, erasure, reminders,
and the privacy boundary for home inventory copies. Closing the move preserves open issues.

## Event envelope

Every event is stored as an `EventEnvelope` (`schemas/events/EventEnvelope.schema.json`).

| Field | Meaning |
|---|---|
| `id` | Event id (uuid), derived deterministically from the command id and index so retries are idempotent |
| `householdId` | The household, and so the CloudKit record zone, the event belongs to |
| `streamType`, `streamId` | Which aggregate |
| `hlc` | Hybrid logical clock timestamp from the writing device. Events are ordered by (`hlc`, `deviceId`, `id`). |
| `deviceId` | The device that wrote the event |
| `event` | The payload: a `HomerEvent`, a discriminated union on `type` (e.g. `move.created`) |
| `schemaVersion` | Version of the payload schema. Older versions are upcast on read. |
| `actor` | Who caused it: `user`, `ai`, `system`, or `counterparty` (e.g. a mover's email) |
| `provenance` | One or more `Provenance` records. Required, never empty. |
| `proposalId` | Set when the event was committed from a Proposal |
| `causationId`, `correlationId` | The command or event that caused it; the flow it belongs to (defaults to the root command's id). Both are always set. |
| `occurredAt` | When it happened in the world (device time for offline captures) |
| `recordedAt` | Cloud record creation time when available, otherwise null |
| `custodyLink` | Optional continuity check for this device and move. Unlinked and older events have no original check. |

The device time and the later cloud record creation time can be hours apart.
The latter timestamps storage only. See [ADR 0011](decisions/0011-handoff-record.md)
for the covered event types, versioned bytes and how to compare an offline reference.

A document's id (and the command id of the `document.received` command that introduces it) is
content-derived, not random: `DeterministicID.deriveFromSHA256` HMACs the document's plaintext
SHA-256 with a key, so re-importing the exact same file - the first attempt or a crash retry -
always derives the same id, which is what makes `append()`'s "an id it has already seen is a
no-op" actually dedupe retried imports. The HMAC key is not the household's AES-GCM blob key
(`HouseholdKeyStore`/`BlobCipher`) itself but a separate key derived from it with HKDF-SHA256 under
its own label (`homer.id.v1`), so the household key never serves two purposes. Folding the household
id in keeps two households' copies of the same file from landing on the same id. Because the key is
held only by this household's devices, nothing that sees both households' ids (sync transport, a
CloudKit zone listing, or the unencrypted `doc-<documentId>` record name) can link the two copies.

## Ordering and concurrent edits

Two devices can append to the same stream while offline, and there is no central counter. Events are
ordered by (`hlc`, `deviceId`, `id`), and reducers must give the same result for that order on every
device. When a synced event sorts before events already applied, the stream's projections are
rebuilt. Conflicting facts, such as two different date windows, resolve to the later event, and the
earlier one stays visible in history.

Event types are named `<noun>.<past-tense phrase>`: `move.created`, `move.date_window_changed`,
`item.added`, `item.corrected`, `custody.pickup_started`.

## Provenance

```text
Provenance
├── source       SourceRef: kind (document | capture | user_input | external_api | derived), id
│   └── locator  page, section, verbatim quote, char range, video frame (ms)
├── extractor    kind (model | rule | human), task, task version, model, prompt version, run id
└── confidence   0–1; null for human input and deterministic rules
```

- A fact from a document carries `locator.quote`, a verbatim span. Before commit, code checks that
  the span exists in the document's extracted text (whitespace-normalized). No verified span means
  the fact can't auto-commit.
- A derived fact (e.g. "expected final cost") cites the facts it came from (`kind: derived`) and the
  rule or task that derived it.
- The UI can always answer "why do you believe this?" by following provenance. Tap "Delivery
  deadline: June 28" → "Section 8, Bill of Lading", with the span highlighted. This matters most in
  adversarial situations.

## Proposals and the commit policy

AI never writes events (ADR-0004).

```text
input (document / capture / message)
  → task run on the gateway (packages/ai) → schema-valid output
  → verifiers (spans, arithmetic, dates, units, cross-source)
  → in the app: Proposal { candidates: [{ event, provenance, confidence }], risk, task, model, runId }
  → spans re-checked against the app's own copy of the source
  → commit policy (app domain package; deterministic, versioned, tested)
       ├── auto_commit   → events with actor = ai, proposalId set
       ├── needs_review  → a card; the user accepts, edits or rejects → events with actor = user
       └── reject        → kept for audit and evals; nothing committed
```

- **Policy inputs**: event type, confidence, verification results, risk, and whether the user has
  already seen a conflicting fact.
- **Starting policy**: nothing that changes money, dates, obligations, custody or claims auto-commits
  without a verified span. Items proposed from captures are always reviewed, in batches.
- **Proposal statuses**: `pending`, `committed`, `edited`, `rejected`, `superseded`, `expired`.
- Proposals are kept. They are the audit trail, and a user's edit (what the model said vs what was
  true) is the most valuable eval data we will get, used only with consent.

**Advice is not a fact, and never becomes a Proposal.** `packing_guidance` (Core 3) is the first
task whose output asserts nothing about the household - no item, date or amount - only suggestions
shown directly as cards (technique, materials, a time estimate, a warning, a question, a note). It
skips the diagram above entirely: no Proposal, no commit policy, no event. The app caches the
result keyed by a fingerprint of the item facts the prompt used (`PackingGuidanceCachePolicy`),
regenerating only when those facts change - a session-scoped cache, not a ledger entry, so deleting
an item or the whole household needs no special-case cleanup for it.

**Guided capture flows (ADR-0009)** use a sequence of stateless
`walkthrough_step` calls. `WalkthroughSessionEngine` retains only session
state between steps. At **Finish room**, `GuidedInventory` holds an
in-memory proposal and `GuidedReview` holds the corresponding sample
bytes. Each chosen group produces a [confirmed-only local
record](guided-room.md) and item events. A single photo can support
multiple observations. `StoredInventory` handles subsequent edits and
earlier photo and measurement reviews. An inferred candidate keeps its
reason, even after an explicit confirmation. The item shown in Rooms
comes from the live event projection.

## Entities (sketch)

| Entity | Key fields |
|---|---|
| Household | name; members (userId, role: owner or member) |
| Home | address, kind, floor, elevator, stairs, parking and access notes (codes are class E and live elsewhere), area range, timezone. Area range, bedrooms and storage notes (garage, basement, storage unit) come from `home.size_set` (phase 2b, "Make everything fit") - a follow-on event on the household stream, like `home.added`, from a small skippable "How big is...?" card with bands to tap. `nil`/absent until the user sets it; the capacity estimate never guesses in its place. |
| Room | home, name, kind, dimensions (from RoomPlan when available) |
| Item | label, category, quantity (groups like "~35 books"), brand, model, serial, dimension range, packed volume range, weight range, declared and replacement value, fragility, disassembly notes, current home and room, status (active, sold, donated, discarded, lost), warranty, disposition (move, sell, donate, storage, discard, undecided; default undecided, which counts as moving) |
| ManifestEntry | move + item; packing (self, mover); priority. Disposition itself is implemented directly on Item for now (`item.disposition_set`, phase 2b), not here - see docs/glossary.md's naming note under "Data class" for why. |
| Observation | items, capture, custody point (survey, pickup, in_transit, delivery, post_move), condition (summary; damage region, kind, severity), taken at |
| Capture | blob path, media type, SHA-256, taken at (device clock), device |
| Move | origin and destination homes, date window, status, preferences (price↔hassle, date flexibility, packing), plan, selected vendor, estimates (volume, weight and cost ranges) |
| Vendor | name; role (carrier, broker, container, labor, storage, truck_rental); USDOT and MC numbers; FMCSA authority status and when it was checked |
| Document | kind (quote, estimate, order_for_service, bill_of_lading, inventory, invoice, receipt, email, message, insurance, warranty, other); channel (share sheet, email forward, upload, camera); SHA-256; pages; extracted text; encrypted blob (the PDF itself, synced through CloudKit the same way a capture's blob is) |
| Quote | document, vendor, type (binding, nonbinding, binding_not_to_exceed, hourly), total, line items, included and excluded services, listed inventory, volume or weight basis, valuation, pickup and delivery windows, deposit, cancellation. Every field carries provenance. Analysis: expected final range, inventory match, risk flags. |
| Message | quote document, vendor name, subject, body, which questions were kept, recipient email (only when stated), drafted at, sent at. Lives on its quote document's own stream (`message.drafted`/`message.sent`), not a stream of its own - one document can have many, oldest first, its own negotiation history. |
| Agreement | vendor, documents, terms (same shape as quote terms), signed on, supersedes; diff against earlier representations |
| Commitment | deadline, obligation or right; due; responsible party; verbatim source |
| Milestone | kind, planned window, status |
| Exception | kind (unexpected_charge, date_change, missing_item, damage, unresponsive_vendor, …), detected from, recommended actions, status |
| Expense | amount, category, paid on, payee, document |
| Claim | vendor, items, evidence, chronology, requested remedy, deadlines, status |
| Box | number (the short human label, "Box 14"), home, room, contents summary, fragile, capture ids (a contents photo), item ids, custody history by `BoxCustodyPoint` (packed, loaded, unloaded, delivered, opened - docs/briefs/phase-2d-diy-and-container-moves.md part 2d-2). A DIY/container move's own custody record, distinct from a carrier move's `CustodyPoint` (survey/pickup/in_transit/delivery/post_move) - scan-driven, one box at a time, never carrying location (class E stays on the device; there is no field for it to leak through even by mistake). These events link to the handoff record when the box has a unique owning move. A printed label's QR code encodes only the box's opaque id (`"homer:box:<id>"`) - never its contents, household or address. |
| Card | projection only: what needs attention now, built from proposals, exceptions and commitments |

Move status: `draft → planning → booked → in_transit → delivered → closed`. `disputed` can follow
`delivered` and returns to `closed`.

## Projections

- Tables the app reads: `households`, `members`, `homes`, `rooms`, `items`, `manifest_entries`,
  `moves`, `vendors`, `documents`, `quotes`, `agreements`, `commitments`, `milestones`,
  `exceptions`, `expenses`, `claims`, `cards`, `proposals`, `boxes`.
- Local SQLite tables in the app, updated in the same transaction as the event append by Swift
  projectors: pure functions that turn an event plus current rows into row changes.
- Rebuildable by replaying events, which also happens when a synced event lands out of order.
- Never synced. Only events (and blobs) go to CloudKit; every device projects for itself.

## Moves and House Genie share one model

`move.closed` copies nothing. Items already belong to the household, and their location becomes the
destination home. The welcome-home reveal is a projection over the same ledger. From then on House
Genie appends to it: purchases, repairs, warranties, maintenance, and eventually the next move.

## Estimates, units, time

- Ranges everywhere: `VolumeRange { lowCuFt, highCuFt, confidence, method }`, and the same pattern for
  weight and money.
- Money: `Money { amountCents, currency }`. Never floats for money.
- Instants: UTC ISO-8601, named `…At`. Calendar dates: `YYYY-MM-DD` in the home's timezone, named
  `…On`. A move's dates are a `DateWindow { earliestOn, latestOn, flexibility }`.

## Versioning

Until the first App Store release, payloads change in place (update the fixtures). After release, a
released event payload never changes in place: a change bumps `schemaVersion` and adds an upcaster in
the app's domain package that turns raw vN JSON into vN+1. Only the current schema lives in
`schemas/`; older versions survive as fixtures (`schemas/fixtures/<Type>/v<N>/`) that test the
upcasters.

## Privacy deletion

Deletion takes effect in one local log transaction. An outbox tracks the record and
blob deletions still due to iCloud. Devices learn the change as they sync. A pending
deletion keeps sync status open. A file purge must match the household, stream,
event and payload actually committed by the database.

[Whole-move erasure](move-removal.md) uses a move marker and individual subject
markers. The move’s two home IDs identify just the matching rows in the shared
household log. Reusing either home in another move blocks the action.

Deleting a photo removes the capture content and projection and schedules the
encrypted file for deletion. It also purges capture observations, including links to items and times.

Deleting a document removes its events, projection, proposals and encrypted blob the same way, on
every device, leaving only the content-free `subject.deleted` tombstone - the same full physical
deletion every other subject gets (fix round 1, M2, security review). An earlier version of this
paragraph kept the document's event history (received, classified, extracted, reviewed) on the
reasoning that the PDF bytes were the only "content" a user expects gone; that was wrong -
classification, extraction and review events all carry verbatim document content (quoted spans,
amounts, dates, the mover's identity), so they're exactly what the privacy-deletion exception to
"the log is append-only" exists for, same as a photo's own events.

An item removal begins with an exact preview. It is different from a change in
disposition, which retains all records. The store checks the item, related event IDs,
review batches and evidence again in the transaction. A content-free
`subject.deleted` on the item stream retires the entire stream. System tombstones
remove direct condition reports, packed status, issue updates, values and home
records. The same rule applies to a late child record whose parent is gone. Any
selected photos follow the independent capture deletion path.

Scan batches can contain an old name, a room note or merged suggestions. Clear the
related batches, including other suggestions on those same images. Other confirmed
items survive. Inventory-based quote analyses carry sorted contributing IDs in
derived provenance. Remove affected analyses, and conservatively drop unversioned
ones when there is no contributor list. A fresh comparison can use the remaining
inventory. The original quote is independent evidence.

Box membership history matters even after something was moved to another box.
A privacy removal deletes the original creation event if it carried a contents
summary. A deterministic, summary-free replacement preserves its order, number,
room, ID, QR and links. Delete text corrections including their old values. A fresh
local label records the removal IDs seen when it was written. It is therefore safe
to accept it even if it arrives before the deletion. A late label from a device that
had yet to see that removal cannot restore the text. Projected box contents and
observations omit removed items. Structural records such as stage snapshots may
retain dangling ID references. See ADR-0007.

Deleting a box (docs/briefs/phase-2d-diy-and-container-moves.md part 2d-2) follows a document's own
shape, not a capture's: there is no paired `*.deleted` event, since a box has no blob of its own (a
contents photo is a separate capture subject, deleted independently) - the single `subject.deleted`
tombstone is the whole command, and `HouseholdStore.append`'s reaction to seeing it purges every
other event already on the box's stream (`box.added`, any `box.corrected`/`box.custody_recorded`).

## Box numbering: offline collisions

A box's number (`BoxManifest.nextNumber`) is picked locally - one past the highest number this
device's own projection of the home's boxes already has - with no reservation scheme coordinating
numbers across devices. Two phones packing the same home at once, before either one's `box.added`
has synced to the other, can each read the same "highest number so far" and both mint "Box 14."
This is a known, accepted limitation (phase 2d-2 fix round 1, finding 2): a reservation scheme
would need a device to claim a number from somewhere both phones could see before either device
has synced, which doesn't exist without a server our architecture (ADR-0007: iCloud-only state, no
server database) doesn't have.

The mitigation is detection, not prevention: `BoxManifest.duplicateNumberGroups` groups a home's
boxes by number and reports every number two or more boxes share, once both devices' events have
synced and landed in the same projection. The box manifest screen surfaces each group as "Two boxes
are labeled Box 14. Renumber one," with a one-tap action (`AppEnvironment.renumberBox`,
`BoxManifest.boxToRenumber` for which of the group's boxes moves) that commits a `box.corrected` on
the number to the next free number and offers to reprint that box's label. Until the user taps it,
the two boxes' custody histories still track correctly by `boxId`, not by number - the collision is
cosmetic (two labels reading the same number) rather than a correctness issue in what's recorded.

### Comparing the same work

`move.requirements_set` records physical access and service topics for the move, including
explicit unknowns. It contains no building name, address, phone or access instructions. Changing
one home in the route editor clears that end's physical constraints. Any explicit additional
services and the other end survive. A positive carry distance prompts a question. Homer does
not impose its own fee threshold.

`move.scope_recorded` applies to one specific offer. It keeps reviewed counts keyed to inventory
IDs. A missing answer is distinct from an explicit zero. Numbered boxes, inventory carton counts
and a household plan are alternatives. The screen makes the user choose if two sources could
overlap. Contents travel inside the carton and do not also count as loose lines. The comparison
uses the moving and undecided lines today, excluding donations and sales. It never duplicates
their private labels in the offer stream. An optional local paste matches only unique labels
with explicit counts. It fills empty fields on request and the resident separately confirms
the worksheet. A newer estimate starts without the previous version's assertions.

A scope subtotal adds the entered low and high separate charges for the current topics to the
base price in cents. A credited deposit never gets added again. Missing fees and exclusions
remain visible and block a savings conclusion on a reviewed offer. The older document price
range now describes a planning scenario. It cannot bound a bill. Its percentage assumptions
are heuristic and have no legal force. A volume scenario needs a range for every moving line.

## Dates reviewed by the household

The date window on the move is its starting point. The current plan uses the surviving
pickup and delivery records. A draft, schedule and calendar read the same dates. A date
message stays on the device. Only explicitly accepted dates can be saved. A matching line
number and a flag for a suggested year can accompany those dates. Correcting a suggestion
drops the link. The booking, offer and reservation IDs for the preview must still match
at the time of the write. Both changes, if requested, share one database transaction.

Each pickup or delivery has one active slot. Independent permits can coexist.
Concurrent replacements in a slot stay visible. The latest is a planning assumption
until the household chooses. The decision records the exact alternatives shown. A later
unseen edit can reopen the question. The calendar waits for a decision. Replacing a date
leaves earlier bookings, the original paperwork and completed tasks intact.

## Starting another move

A household may need to move again while a previous claim remains open. The source is
its delivery or closed record. Each received inventory line is an individual choice.
A delivered box does not establish what happened to its contents. Exclude missing,
unchecked, set-aside and unresolved damaged lines. A previously damaged item can be
selected individually after resolution and requires fresh sizing. The screen groups
items by their settled room with the earlier room as fallback. A user can change
the new room name and type. Only a city and state are offered as the next origin.

The reviewed command makes new home, room, move and inventory IDs in a single
transaction. It copies an allowlist of item facts. It retains an ID-only source in
derived provenance. Each copy becomes independent. Later correction or removal
on one move does not silently change another. The new timeline, paperwork, payments,
packing, tasks, condition, warranty and claim history start empty.

The transaction checks the received inventory and the list of existing follow-on
moves again. A second submission must review any new plan first. If two devices
made separate copies while disconnected, both remain available for review after
sync. No route or payment decision is inferred from recency.

## Counting groups at handoff

`move.condition_recorded` can record preparation before loading, a complete pickup count
or a complete delivery count on an inventory line. Earlier single-line records remain readable.
Each counted observation has an expected quantity from the reviewed inventory. Pickup stores
how many are loaded. At delivery count damaged pieces inside the received count, then subtract
received and missing from expected to get the number unchecked. A six-chair group with four here,
one damaged and one missing has one chair unchecked. It has two affected pieces in one report.
Saving a count replaces the current totals at that phase. It never adds a delta.

`Reconciliation` keeps item pieces and cartons separate. A carton handoff updates that one QR
identity. An explicit `BoxInspection` can mark the entire quantity of each selected line. Partial
groups use the individual count editor. If quantities change, the earlier observations stay in
history and require a recount. Only completely received groups join settled rooms. Any unresolved
damage also prevents a later copy. A corrected note on a continuous report preserves the original
incident ID. A change in affected quantities begins a separate report and keeps earlier resolutions
and value estimates out of the next draft.

A `ConditionReview` identifies the item or carton, room, move, household, phase, selected party,
current observations, sticker versions and related issue revisions. Rebuild it in the database
transaction before committing the new report. A media save writes the encrypted file first.
Its capture, upload marker, observation and any paired QR handoff all commit together. A failing
write rolls back those rows and the caller removes the new file. Before, pickup and delivery
photos are three independent, optional choices. Display and export verify the selected local copy.
The recorded time describes when Homer saved the photo. It cannot authenticate when the scene occurred.

## Paper stickers and Homer QR labels

`move.tags_recorded` is a full, explicitly confirmed list on one item line or carton. Each update
includes the current quantity and the earlier versions it replaces. Sibling updates and numbers
claimed by different lines stay ambiguous until checked. A later correction names all visible heads.
A late sibling can reopen review. A quantity change also calls for review. Clearing a list keeps
the earlier assignment history. Erasing all versions uses the move-entry tombstones. Removing an
item or box also purges sticker records that arrive before or after that subject's deletion.

Sticker numbers retain leading zeroes. Input accepts a short optional letter or color prefix
and one to six ASCII digits. Never paste a code for a door, alarm or lockbox. A bare number
cannot reveal its intended use. The camera processes a tap on a [VisionKit](https://developer.apple.com/documentation/visionkit/scanning-data-with-the-camera)
text or linear-barcode result, discards unsupported input, and asks for review. There is no
frame upload, image save or custody action in sticker lookup. Only the separate QR workflow can
batch-record Homer box handoffs. Stickers never appear on a Homer box label or in a claim by default.
