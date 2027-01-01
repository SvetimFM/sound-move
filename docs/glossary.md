# Glossary

Use these words in code, schemas and UI copy exactly as written here.

## Homer terms

| Term | Meaning |
|---|---|
| **Household** | The persistent unit: people, homes and possessions over time. Owns everything. Survives moves. |
| **Member** | A user in a household (owner or member). |
| **Home** | A physical residence or storage location with an address and access facts. |
| **Room** | A space within a home. |
| **Item** | One possession, or a counted group ("~35 books"). Persists across moves. |
| **Capture** | A raw photo, video, scan or RoomPlan file, with its hash and device time. |
| **Observation** | A dated statement about one or more items, from a capture: presence, condition, location, custody point. |
| **Move** | One transformation of a household from an origin home to a destination home. |
| **Manifest** | The move's per-item decisions: disposition (move, storage, sell, donate, discard, undecided), packing, priority. |
| **Plan** | The chosen way to do the move (method, services, storage), with the user's preferences. |
| **Packing guidance** | Model-chosen, item-specific advice for packing one item or group: technique steps, materials, a time estimate, a warning, a question, or a note. Shown as cards, cached locally and regenerated when the item changes - never a committed fact. |
| **Packing timeline** | The dated, ordered checklist of which room to start packing when, from the move date and which rooms have moving items. Rarely used rooms first, kitchen and bathroom last. |
| **Materials checklist** | The shopping list of packing materials: generated guidance materials summed across items, plus a box-count estimate from moving volume. |
| **Vendor** | A company involved in the move: carrier, broker, container, labor, storage, truck rental. |
| **Document** | Any ingested artifact: quote, contract, bill of lading, email, receipt, inventory sheet, photo of paperwork. |
| **Quote** | Structured terms extracted from a vendor's offer, plus our analysis. |
| **Agreement** | The terms the user actually signed, diffed against what was represented before. |
| **Commitment** | A deadline, obligation or right taken from an agreement or message. |
| **Message** | A drafted or sent email to a vendor about the move, such as "Questions to send this mover" (journey stage 6). Homer drafts it; the user's own mail app sends it. Negotiation history is every message on one quote, oldest first. |
| **Mover check** | One look at a mover before paying: their paperwork or a USDOT number goes in, and a receipt comes back. No move has to exist, and the household's records don't hold it. |
| **Mover receipt** | What a mover check shows: what to do, the step a rule stopped, who the company is on the federal record, what to stop at, what to ask, and what Homer did. |
| **Made-up mover** | The practice company and its papers. Always labelled, never contacted, and no money exists there. |
| **Milestone** | A dated step on the move timeline. |
| **Custody event** | A change in who physically holds the goods: pickup started or finished, item loaded or unloaded, delivery started or finished. |
| **Exception** | Reality deviating from expectation: unexpected charge, date change, missing item, damage. |
| **Card** | A "needs your attention" item with one to three actions. |
| **Claim** | A packet and process for loss or damage: items, evidence, terms, chronology, requested remedy. |
| **Event** | An immutable fact in the ledger, wrapped in an envelope. |
| **Stream** | The events of one aggregate (a household, move, item, document or claim). |
| **Projection** | A local table derived from events, which the app reads. Never synced. |
| **Record zone** | The CloudKit zone that holds one household's event records and blobs. |
| **HLC** | Hybrid logical clock: orders events across devices without a central server. |
| **Gateway** | Our stateless server: runs AI tasks on what the app sends and stores nothing. |
| **Proposal** | AI-suggested events awaiting the commit policy or the user. |
| **Commit policy** | Deterministic rules that decide `auto_commit`, `needs_review` or `reject` for a proposal. |
| **Provenance** | Where a fact came from (source and locator), who or what extracted it, and how confident it is. |
| **Span** | A verbatim quote from a source document, verified by code to exist in it. |
| **Task** | A named AI job with schemas, a prompt, verifiers and an eval (e.g. `extract_quote`). |
| **Router** | Config that maps each task to ordered model candidates. |
| **Tier** | fast, vision, strong, or on-device. |
| **Eval** | A scored run of a task over a corpus, comparing quality, cost and latency. |
| **Walkthrough** | Journey stage 2's guided capture: the user walks a room on camera, the model leads with live recognition, guidance and questions, and the harness checks structure only (ADR-0009); the user reviews and confirms as today. |
| **Keyframe** | One still frame kept from a walkthrough's live video, on scene change or a hold-still, never blurry. Transient (in memory only, never on disk) until the user confirms the item it backs, then persisted as an encrypted capture like any photo. |
| **Guidance** | A `walkthrough_step` prompt telling the user where and why to look next (zoom in, open, look inside/under/behind, step back, pan, adjust light, hold still), with an outcome (pending, done, skipped). |
| **Basis** | Whether an inventory candidate was `seen` (the model observed it directly) or `inferred` (a reasoned guess, with a reason, about something not directly seen - for example a closed closet's likely contents). Shown at review as "Homer's estimate" when inferred. |
| **Move Pass** | The $49.99-per-move paid product. |
| **House Genie** | The ongoing household product the move hands off to. |
| **Data class** | E (ephemeral), S (sensitive), H (household) or A (aggregate); see privacy-and-security.md. |

**Naming note (phase 2b, "Make everything fit")**: `docs/product/journey.md` stage 2 lists
`manifest.disposition_set` as the event that records an item's disposition. There is no
`ManifestEntry`/`manifest` stream yet (domain-model.md's `Streams` table has none, and
`ManifestEntry` is still only a sketch under Entities) - items carry their own disposition
directly instead, on the item's own stream, as `item.disposition_set`
(`schemas/events/ItemDispositionSet.schema.json`). Journey.md's name describes a future
move-scoped `ManifestEntry` (move + item, so the same item could carry a different disposition
on a later move); `item.disposition_set` is the simpler shape that exists today, where disposition
is a property of the item itself. Revisit the name if a later phase actually needs
move-scoped history for it.

## US moving terms

Engineering context, not legal advice. Product copy that relies on these must be checked against
current regulations. Interstate household-goods moves are regulated by the FMCSA (49 CFR Parts 371,
375 and related). Intrastate moves follow state rules, which differ.

| Term | Meaning |
|---|---|
| **FMCSA** | Federal Motor Carrier Safety Administration. Registers interstate movers and brokers. |
| **USDOT number** | Federal identifier for a carrier. |
| **MC number** | Operating authority number for interstate for-hire carriers and brokers. |
| **Carrier** | The company that actually transports the goods and has custody of them. |
| **Broker** | Arranges a move with a carrier but does not transport goods. Must disclose broker status, and may give an estimate only on a carrier's behalf under a written agreement with that carrier. |
| **Binding estimate** | A guaranteed price for the listed goods and services. Added goods or services can change it. |
| **Non-binding estimate** | The final price depends on actual weight and services. At delivery the mover can require no more than 110% of the estimate; the rest is billed later (30 days). |
| **Binding not-to-exceed** | The customer pays the lower of the binding estimate and the actual weight-based charge. |
| **Order for Service** | The document authorizing the mover to move the goods. |
| **Bill of Lading** | The contract and receipt for the shipment. The key terms document. |
| **Inventory (mover's)** | Itemized list with condition codes, signed at pickup and at delivery. |
| **Weight ticket** | Scale tickets showing the truck's empty (tare) and loaded (gross) weight. |
| **Released Value Protection** | Minimum liability at no extra charge: $0.60 per pound per article. Not insurance. |
| **Full Value Protection** | The mover repairs, replaces or pays current replacement value, possibly with a deductible. Costs extra. Not insurance. |
| **Accessorial charges** | Extra services: shuttle (a smaller truck when the big one can't reach), long carry, stair carry, elevator, bulky items, packing and unpacking, appliance service, storage-in-transit (SIT). |
| **Delivery window (spread)** | The date range in which delivery may happen. |
| **Claim deadline** | A loss or damage claim must be filed in writing within 9 months of delivery. The carrier must acknowledge it within 30 days and pay, decline or make a firm offer within 120 days. |
| **Arbitration program** | Interstate movers must offer a dispute-settlement (arbitration) program for loss and damage claims. |
| **"Your Rights and Responsibilities When You Move"** | The FMCSA consumer booklet movers must provide. |
