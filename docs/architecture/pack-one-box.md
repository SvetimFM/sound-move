# Packing a single box

A housemate has put four of six mugs in Box 8. A towel covers them.
Two mugs still sit on the counter. A good result is a readable label
and an honest record of what remains to be checked.

## From the kitchen to a new label

1. In Packing, choose **Scan or choose a box to pack**. Try **8**,
   **blue mug** or the room. A number finds the printed box tag.
   Names can also match linked items. Records with the same number
   show the room, contents and an ordinal. Tap the optional scanner
   to open a single QR record. Opening it creates no handoff.
2. Compare the actual carton with the record. Check **6 × Blue mug**
   only if all six went inside. For four mugs, leave that line off.
   Type **4 blue mugs, tea towel** or use the two camera descriptions.
   A hand-entered label works offline.
3. For the camera, review what will leave the phone. The list starts
   off. Including it shows the exact eligible lines. Show the mugs,
   pause to answer **Only some**, protect them, and show the towel.
   If recognition stops, retry or keep only the earlier suggestions.
   Type whatever the camera missed.
4. Read the whole preview. Choosing the partial description leaves the
   six-mug inventory line unassigned. Its quantity stays six. Homer
   can’t tell how the set is divided across boxes. It won’t create a
   second inventory line or credit all six toward this box.
5. With the camera descriptions, the proposed text is
   **4 × Blue mug, 1 × Tea towel**. Compare recent views. The first
   photo shows the mugs, the second the towel. Inspect the whole
   chosen picture. Keep one or neither. A separate records photo
   follows the same inspection step and stays out of recognition.
6. Confirm the warnings, then save. Review the new label, fragile
   mark and print control on Box 8. Printing and sealing are separate
   choices. Neither a photograph nor a seal records a pickup, clears
   a condition problem or checks a delivery.

A full box estimate can pause capture. The resident can resume.
No weight range or fullness estimate establishes a safe load.

## What can leave the device

Each recognition request includes a prepared JPEG, a step number, box
number and room kind. A series can carry forward recognized references,
loose descriptions, tip outcomes, selected answers and short notes.
Notes are model context. They never edit the user's label. A fresh pass
uses fresh consent. A continuation after checks must keep the same
choice. Clearing the suggestions also clears their replies, notes and
pictures. Typed text, manual choices and a separate records photo stay.

- An optional plan contains names, quantities, fragile flags and
  estimated weight ranges with confidence. References are temporary,
  one-based and dense over the preview. Ineligible entries stay
  local. Over 80 shareable lines disables plan sharing for this box.
- The request omits household, room, move, item, box, photo and
  session identifiers, private label text and unrelated inventory.
  Text filters reduce incidental disclosures. They cannot inspect
  every private detail in a photograph. Keep papers, faces, access
  codes and addresses out of frame.
- The app checks the temporary grant for this task, plan, box, session
  and household before work, before transport and on return. A changed
  online permission or relevant board record stops the series.
  A repeated box number blocks recognition. Manually matching its
  physical label still permits a manual review.
- Cancelling can discard local suggestions. An earlier request may
  have reached the service. Review gateway and provider handling
  before using real homes. Household sync of an explicitly saved photo
  is independent of recognition.

## State and timing

```text
list → consent → capturing ⇄ paused
                      ↓         ↓
                  interrupted   finish waiting checks
                      ↓         ↓
                   partial → review → save → updated label
```

`CartonRun` owns a copy. It can transfer a review once. Discarding
closes the pass and invalidates its workers. A late reply cannot
replace the checklist. Resuming checks permission again. A terminal
camera or permission failure still offers earlier suggestions.
The live lens and its preview stop during pauses, review and exit.

| Decision | Rule |
| --- | --- |
| New view | Keep change, the first settled frame and requested follow-ups. Ignore repeated steady samples. A follow-up has to come after the tap. |
| Slow service | One request at a time with at least two seconds between starts, including retries and reopening this review. Keep up to four waiting samples beside the active one. Protect requested samples and disclose replacements. |
| Pause | Hold preparation or the waiting queue. A check already sent can return. No new send until resume, retry or explicit finish. |
| Retry | A transport failure can reuse a prepared view. A preparation failure drops that sample. Rebuild the next request with the latest replies. |
| Prompts | A tap refers to one specific card. Repeated prompts with different punctuation or options stay retired. Skip never supplies a question answer. |
| Stop | Pause on the first full estimate. Stop at 20 accepted steps. Failed attempts can cost money even when they add no step. |
| Pictures | Keep the eight most recent checked views. A picture already selected in the checklist survives eviction. Only the selected picture can be saved. |

Replies must refer to the right box, view and plan. The device and
gateway check references, repeated entries, ranges and sensitive text.
A valid empty view advances the series. A wholly rejected result can
be retried. Mismatched counts or names permit a loose description
instead of an inventory link. Selecting both for the same proposed
line is blocked. A loose match to a different line prompts a warning.
Changing the label, linked lines, photos, fragile flag or sealing choice
resets the final acknowledgement.

## The write

`BoxContentsEdit` captures the previewed choices. `confirmCarton`
checks that any selected camera image came from that session and step.
Preparation removes metadata, encrypts the selected bytes and preserves
the acquisition time. It needs the existing household key. If a key
is missing or in conflict, the resident can remove the photo and still
save the label.

The final database write checks the board again. It saves membership
as `box.contents_recorded`, label and fragile changes as
`box.corrected` and any explicitly confirmed seal as
`box.custody_recorded`. It verifies the projected box against the
preview. A saved photo has its own capture record and upload entry.
The guided-room file journal makes an interrupted write recoverable.
A later change to a different carton is allowed so long as it hasn't
taken an item or created a conflict.

A kept camera line cites the matching inference. It cites a saved image
only if the person chose that exact view. The household records one
`task.run_recorded` per distinct contributing response including its
attempts. Multiple suggestions from one step share the same check. A
stable event ID also protects against a retry with a new command ID.
Discarded views, tips, answers and unselected suggestions alone cannot
generate household task records. The saved service record is a subset
of actual processing. It has no effect on moving prices or payments.

## Evidence and release checks

See [Check before packing](check-before-packing.md) for how an existing
label, local draft or description from a check can stop further camera
requests, including while the last views are still waiting. No camera
can certify safety.

See B855–886,
the packing brief and
[device rehearsal](../testing/ios-rehearsal.md#pack-four-of-six-mugs).

| Evidence | What it checks |
| --- | --- |
| `BoxFinderTests`, `CartonDecisionTests` | Repeated numbers, privacy of the plan, stale cards, count and name mismatches, evidence, invalid attempts and changed selections |
| `OnlinePermissionTests`, `GatewayClientTests` | Intercepted payload, purpose, plan, changes during recognition and rejected return |
| `CartonRunTests` | Hand-advanced timing, delayed preparation and replies, permission changes, full estimate, queue bounds, retry, discard and retention |
| `CartonStoreTests` | Temporary household, metadata and encrypted media, failure injection at three write points, restart, unchanged label retry and wrong view |
| `SeattleDemoTests` and `HomerUITests` | The first checks the test data. The UI suite is a separate run on a simulator. Camera, VoiceOver and printing still need hardware. |
| [Scripted replay](../../packages/evals/reports/2026-12-28-box_contents_step.md) | Five fictional cartons, ten responses, seven scripted decisions, exact matches, padding, weight prompts, clarification and attempt totals |

```sh
swift test --package-path ios/Packages/HomerDomain --filter 'Carton|Box|Packing|Walkthrough|Guided|RoomPrompt'
swift test --package-path ios/Packages/HomerData --no-parallel --filter 'Carton|SeattleDemo|Packing|Box'
swift test --package-path ios/Packages/HomerGateway --no-parallel
(cd packages/ai && pnpm exec vitest run --maxWorkers=1)
(cd packages/evals && pnpm exec vitest run --maxWorkers=1)
ADAPTION_API_KEY='' ANTHROPIC_API_KEY='' node --import tsx packages/evals/src/cli.ts run box_contents_step --candidates fake:smoke-1
```

The scripted replay checks the machinery, with fixed replies and
fictional costs. Accuracy, speed, accessibility and safety in real
homes need independent observation and review. No real model is
required to run these checks.
