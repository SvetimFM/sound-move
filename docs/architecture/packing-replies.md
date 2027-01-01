# Private packing advice and the box planner

Acceptance journey B985–1020 · [Local restrictions and personal custody](check-before-packing.md) · [Capture and review principle](decisions/0009-guided-capture-model-leads.md)

## What a packing service can see

The two stateless tasks share a rule. Each count has an accuracy flag. Volume and weight describe **the entire line**. The optional longest dimension is a separate range. The prompt includes available confidence values. A range's method can contain imported text, so only the generic inventory category reaches the service from the reviewed app. The model prompt omits methods, disassembly notes and room names. It uses each room’s position and kind.

The current iPhone request has no image or notes. A pickup window is optional. The absence of a date conveys no claim about when the household plans to move. A professional packing choice directs the service toward questions for the crew. A mixed plan leaves individual assignments unresolved.

Deploy the matching gateway before the app. Task version 2 changes the inputs and prompts. It shares the response schema with version 1. Each phone check applies to either version. A single receipt cannot combine versions.

- `packing_guidance` adds `quantityIsEstimate`. Version 2 service requests reject photos and disassembly notes. A direct legacy request without that field still has the separate bounded, metadata-stripping JPEG path. An uploaded legacy image may reveal information in the pixels. No text filter can remove that risk.
- `plan_packing` adds `quantityIsEstimate` and nullable `dimensionRange`. A reviewed request uses `Room 1`, `Room 2` and fresh per-line UUIDs. The gateway admits at most 200 lines across at most 64 nonempty rooms.
- Before schema validation the gateway upgrades only an entirely old input layout. A prior count is approximate. Missing lengths stay unknown. Partial upgrades, inverted ranges, zero placeholders, duplicate item references and conflicting exact dates fail before generation.
- The gateway cannot prove what a client showed a person. Legacy input fields are recognizable by shape. The reviewed path on the phone must authorize its exact immutable payload independently.

## Accept, repair or return to local tools

Generated types catch most shape errors. Swift also checks scalar lengths, unknown actions and nonfinite values in memory. Both implementations check that references are unambiguous, questions and options are distinct within their scope, text is readable and estimate ranges are ordered. The generated packing patterns from `kit/make-codes.mjs` target common contact details, credentials, transactions, links and harmful directives. Each exposed text field is checked, including option strings and estimate methods. The filters have false positives and false negatives. They cannot prove that an instruction is safe or identify every language, address or personal name.

If an answer fails, only authored feedback, positions and field names may enter the repair request. The original approved prompt is repeated. A final failed repair stays outside the response envelope. Either task can use another configured candidate. An accepted service history has at most eight entries with a single known task version, preceding escalations and a final valid or repaired attempt. The phone rechecks labels and numeric bounds. An inconsistent answer consumes the reported service budget even though the household receives no proposal.

A possible overload, lack of space or mix of heavy and breakable items remains reviewable. Each proposed item must resolve to its room and appear at most once. A loose description is plain text. It cannot create an inventory ID. A question is an invitation to check the situation. Answering is separate from creating cartons or confirming measurements.

## Where the hints came from

The item prompt separates possible shipping restrictions, destination checks and personal custody. [FMCSA's guide to requesting services](https://www.fmcsa.dot.gov/protect-your-move/how-to/subpartB) discusses hazardous materials and perishables. [USDA APHIS guidance for plants and soil](https://www.aphis.usda.gov/plant-pests-diseases/hungry-pests/how-stop-them/think-you-move-plants-or-soil) and [interstate pet travel](https://www.aphis.usda.gov/pet-travel/state-to-state) describes separate destination checks. [Mayflower’s example policy](https://www.mayflower.com/moving-tips/moving-checklists/moving-company-item-restrictions) distinguishes restrictions and things to keep under personal control. It cannot decide what another company will carry.

The [UPS packing guide](https://www.ups.com/assets/resources/smallbusiness/media/packaging-delivery.pdf) and [packaging tips](https://www.ups.com/us/en/support/shipping-support/packaging-tips) inform the wrapping and cushioning suggestions. [U-Haul's office guidance](https://www.uhaul.com/Tips/how-to-pack-an-office-for-moving/) and [furniture guidance](https://www.uhaul.com/Tips/how-to-store-furniture-in-self-storage-27074/) inform the book carton and labeled hardware bag suggestions. Adhesive can harm furniture or release the bag. No recommendation endorses a carrier, certifies lifting limits or replaces manufacturer instructions.

## Repeatable checks

- [Shared examples](../../schemas/vectors/packing-replies.json) contain synthetic inputs, all six card types, two attempts, an intentionally questionable weight, service-generated checks and text mutations. The TypeScript tests regenerate the box report and compare it with the recorded value. The Swift suite reads the same report and changes every free-text path.
- Run `pnpm exec vitest run --maxWorkers=1 packing` in each of `packages/ai`, `services/gateway` and `packages/evals`. Run `swift test --filter PackingReviewTests` in `ios/Packages/HomerDomain`.
- [Item replay](../../packages/evals/corpus/packing_guidance/README.md) and [box replay](../../packages/evals/corpus/plan_packing/README.md) use fictional inputs. The corresponding checked-in reports identify the fake adapter. Scores, cost and timing from replay are unsuitable for a release quality claim.

## From a tap to a saved label

The resident can open **How to pack this** from a room, the packing desk or a fit check. The first screen reads the current household and item. A possible restriction replaces the ordinary steps. A piece already in a carton, packed separately or set aside keeps local guidance. The request controls require an eligible loose item. A plan covers one room or the whole move. The same room selection works for the local planner.

| Step | What must be true | What can change |
| --- | --- | --- |
| Read | The active household still owns the move and item. | Show the on-device steps and an applicable previous suggestion. No permission prompt, photo, upload or write. |
| Prepare | [PackingPreview](../../ios/Packages/HomerDomain/Sources/HomerDomain/PackingPreview.swift) matches the current inventory. A shared move needs an explicit choice for one item. | Only this preview. Start from a general label with no pickup date. |
| Choose | Check the local label against the outgoing one. Protected text stays generalized. Each room is paired with the exact numbered group. | Every change creates a fresh request. Changing scope or responsibility drops the optional fields. |
| Send | A specific tap, active settings revision and current move match the reviewed input. | The gateway receives the approved details. Closing stops waiting and cancels retry permission. A transmission already made cannot be recalled. |
| Receive | The same request is active. The reply passes both contract and content checks. | One usage event. Item advice stays in this app session. A box proposal stays in its review. |
| Edit | A proposed weight or note matches the original carton type and contents. | Moving a line or resizing a box hides hints that no longer fit. Choices under a question stay on that screen. |
| Create | Current move, label numbers, contents, permission and receipt still match. Check the labels and any warnings. | New carton events carry model provenance for a service plan. No item estimate, custody, payment, booking or quote changes. |

[LivePacking](../../ios/Homer/Features/PackingGuidanceSheet.swift) observes the household and move together. A missing owner, deleted move or failed read removes the actionable screen. The phone does not infer an item’s room from whichever screen was open. Suggested dates and competing bookings cannot silently become a pickup window. A single recorded pickup can be selected. The home, room, move, booking and item identifiers are absent from the model input. Authentication still identifies a service session.

[The store](../../ios/Packages/HomerData/Sources/HomerData/OnlineTools.swift) issues one permission bound to the request ID, purpose and full payload. A separate review of the same item with identical facts needs its own permission. The older local image preparation helper cannot produce that binding. Permission checks run across authorization, network retry and reply. A pause followed by resume changes the revision. Only a new preview can use it. Closing a review or starting a replacement revokes the previous permission across all its copies.

[The session](../../ios/Packages/HomerData/Sources/HomerData/PackingSession.swift) allows a pending item request per item and one pending plan per move, shared across windows. A newer request for that subject takes precedence. Reading an existing suggestion and asking for a new one are separate actions. One current household suggestion per item can contribute materials. A mover-only answer contributes none. Carton assignments and completed loose pieces leave the volume estimate. The shopping copy keeps its sources separate so two entries named “Medium boxes” are recognizable as overlapping estimates.

[The writer](../../ios/Packages/HomerData/Sources/HomerData/PackingActivity.swift) reads the authoritative scope and permission again in the same transaction that creates a task record. The event ID derives from the reviewed request ID. Replaying a completed request cannot append a second report. A cancellation observed before commit or an insertion error rolls back the transaction. The event contains move and run references, standard event metadata and bounded service attempt data. There is no prompt, card text, item ID or image in the task record. As with other move events it may sync. Accepting a proposal later records chosen box numbers, item IDs, local summaries and provenance as a separate household action.

A failed, inconsistent or cancelled response produces no accepted-result event. These events therefore cannot establish the total a service provider may have billed. The persistence boundary concerns the household’s copy. It cannot establish what an external operator retained. Disabling online tools invalidates pending operations, transient answers and unsaved online proposals. It leaves earlier confirmed household records intact. Move erasure covers the activity events through the existing removal and tombstone path.

## Phone verification

Run the following from the repository root with Xcode, the pinned dependencies and a disposable simulator for the last step.

```sh
(cd ios/Packages/HomerDomain && swift test --filter 'Packing|Material|checklist')
(cd ios/Packages/HomerData && swift test --filter 'Packing|OnlineTools|BoxLabelStorage|SeattleFileTests')
(cd ios/Packages/HomerGateway && swift test)
pnpm ios:rehearse
```

- [Preview and alias tests](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/PackingRequestTests.swift) compare the selected count, private metadata, measured ranges, aliases, role, window and room with the actual encoded payload. The examples cover changed scope, ambiguous arrangements, deleted lines and alternate language labels.
- [Store and session tests](../../ios/Packages/HomerData/Tests/HomerDataTests/PackingActivityTests.swift) inject a failed SQLite insert, change a note, revoke and regrant, interrupt two concurrent reviews, wipe the household and replay a report. The tests inspect the event data and check carton creation separately.
- [Permission tests](../../ios/Packages/HomerGateway/Tests/HomerGatewayTests/OnlinePermissionTests.swift) exercise the transport stub, including rejection before credential use. [The rehearsal test](../../ios/Packages/HomerGateway/Tests/HomerGatewayTests/PackingRehearsalTests.swift) runs the actual fictional kitchen, scripted advice, activity writer, materials and carton commit on the host.
- [The simulator rehearsal](../testing/ios-rehearsal.md) covers the taps, return path, large text and cancellation. A successful host run or app link alone cannot establish that a control was visible, spoken or usable. Confirm the live provider separately with permission and reviewed synthetic examples.
