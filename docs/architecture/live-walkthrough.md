# Live walkthrough · a question about the right view

A resident sees a suggestion to zoom in on the bottom shelf. A later
request about the sofa arrives. A tap on the older card must never agree to
the newer one. This is one of the cases covered by
the live camera checks.
[Guided room review](guided-room.md) starts where this document ends.

## What crosses the network

`GuidedStartView` explains the transfer before a camera is attached. The
room label is `Room`. Existing item names and counts and a compact room
measurement each have their own switch, off for every new walk. A practice
walk in a debug rehearsal uses drawings and a local fake.

`HouseholdStore.openWalkthrough` reads the selected measurement, binds
the choices to a single online permission and checks the household again.
The gateway client checks that permission and the selected scope around
each step. An ordinary quote permission, an unbound walkthrough permission,
a substituted layout or changes to the earlier item list cannot authorize
an upload. Previously saved references begin with `prior-`. Future
observations may use those references in a correction, never claim them
as a new identity. A current room snapshot is required again for review.

The service sees still images, room kind, selected context, recent
suggestions, notes, prompt outcomes and deliberate answers. It never
receives a local keyframe ID. The phone prepares a JPEG with orientation
applied, metadata removed and longest edge at most 1,568 pixels. The
highlight and the review use those same image bytes. Re-encoding does
**not** conceal names on packages, text on a screen, faces or a key
hanging by a door. Keep those out of the picture. Text checks for common
access, address and contact patterns cannot detect every way to express
private information.

## From camera to review

| Moment | Phone behavior |
| --- | --- |
| First view or movement | The camera checks scene change and sharpness. One additional stationary view may settle after a change. A continued hold alone does not generate a repeated series of uploads. Check this view again, a new answer or a requested follow-up can use a fresh hold. |
| Waiting | One worker prepares at most four pending views at once. Camera intake keeps four recent raw samples and protects a deliberate follow-up when ordinary views compete. A replaced view is not a promise of coverage. |
| Sending | Only one recognition step can be in flight. A monotonic clock schedules the next start at least two seconds later. The worker wakes for a waiting view even if the resident never moves again. There is no empty step for an answer by itself. |
| Large frames | Each batch holds up to 5 MiB of encoded frames. The gateway body cap is 6 MiB. The encoder leaves base64 slashes unescaped. A later batch gets its own zero-based indices and lookup table. |
| Paused | The camera stops. An already submitted step can still finish. Unconfirmed choices and views stay in memory. Resume creates a new camera session. Review what arrived omits unsent views. |
| Coverage suggested | The first complete status without open questions or guidance pauses capture. The resident can continue, finish with waiting views or skip those views. Coverage is an estimate. |
| Finishing | Stop sampling and drain accepted work, including a view still in preparation. Pause checks can stop the queue. Already submitted work may complete. |
| Interrupted | No automatic client retry. An unreadable sample is dropped and identified. A failed recognition batch stays available for one deliberate retry per tap. Earlier suggestions remain available for a partial review. Changed permission prevents another upload. |
| Closed | Stop capture, invalidate the worker, release sample bytes and ignore late replies. Going to the background closes an open walk. The device cannot recall an already sent request. |
| Review | Take the buffer once and transfer only evidence referenced by surviving visible items. A missing sample is identified at review. A new scan is required if the room changed. |

The camera stream between the video queue and main actor has a four-sample
limit. The prepared keyframe buffer normally holds 24 and caps at 48 even
when every image has a reference. A persistent review can only begin when
a resident confirms a selection. The app sends no video or audio recording.

## Cards, responses and evidence

The camera stamps samples before image analysis. **Use next view** applies
to the first eligible sample after the tap. Previously accepted samples
cannot be relabeled. A cancel or skip retires the request. A marked
thumbnail is the earlier image referenced by the prompt, never a box
floating over the live feed. The app can show a prompt without a box and
can explain when a sample is unavailable. Pausing gives more space to
inspect it. Each distinct prompt can be announced once. Vibration is an
optional preference on the device.

Choice buttons and typed answers carry the displayed question. Skip
records no invented answer. A blank response, an overlong response or
private-looking text can be corrected in the editor. A repeated question
about the same item stays closed. The same wording can apply to another
item. A late upload or button event cannot silently select a new card.

Since `walkthrough_step` version 2, a response link reaches the prompt only
when that guide appears as completed. A box must have positive area and
fit its actual frame. A correction can refer to an existing item or a
surviving earlier action. Unusual weights and quantities are review
warnings. Each usable line keeps the last contributing attempt’s model,
task version and local run ID when provided. Inferences are identified
as estimates, with their reasoning and no invented photographic source.
A deliberate confirmation without a linked photo records this distinction.
A wholly rejected reply interrupts recognition. An ordinary empty
observation remains valid.

## When a service report is saved

Suppose two suggestions, a desk and a lamp, come from one response.
The family saves the desk without a photo and later saves the lamp with
its photo. The desk preview discloses a service record. The lamp preview
does not count it again. A combined save would also record it once.
None of this changes the mover's price, estimate, receipt or balance.

The stepper keeps a compact, locally identified receipt on each
surviving suggestion. A complete attempt list stays in memory only
while the session has an item from that response. After a correction
only the contributing response remains on the line. A valid final
model name and version can still identify the source even when a
complete report is unavailable. The phone never guesses missing costs.

`GuidedInventory.preview` lists the new reports for this exact
selection. `GuidedWrite` checks the move, contributing items and
attempts and adds `task.run_recorded` in the transaction that saves
the items and selected photos. It has no document ID. A failed write
can be retried. Closing the review cannot create a household record for
answers, skipped lines or steps that contributed nothing. A saved photo
may still show items a resident skipped.

Discarding a scan cannot undo processing on the gateway. The local
usage ledger is a subset. Use gateway metadata to measure total spend,
including attempted, abandoned and failed checks. Provider and gateway
retention need review before using real households.

## Reproduce the checks

Use the pinned toolchain and dependencies. Swift package tests need the
Apple frameworks. These commands need no provider account or real photos.

```sh
swift test --package-path ios/Packages/HomerDomain --filter 'RoomPrompt|Walkthrough|Guided'
swift test --package-path ios/Packages/HomerData --filter 'LiveRoom|GuidedSave|Walkthrough'
swift test --package-path ios/Packages/HomerGateway --no-parallel
(cd packages/ai && pnpm exec vitest run --maxWorkers=1)
(cd packages/evals && pnpm exec vitest run --maxWorkers=1)
ADAPTION_API_KEY='' ANTHROPIC_API_KEY='' node --import tsx packages/evals/src/cli.ts run walkthrough_step --candidates fake:smoke-1
```

The controlled tests use a hand-advanced clock, held image preparation,
a stepper that can fail or deliver a late result, a temporary household,
fictional JPEG metadata and an intercepted transport. The two scripted
corpus rooms check request construction and scoring. Their metrics are
**not estimates of accuracy in real homes**. See
[the device rehearsal](../testing/ios-rehearsal.md#live-prompt-and-camera-rehearsal)
for remaining checks before release.
