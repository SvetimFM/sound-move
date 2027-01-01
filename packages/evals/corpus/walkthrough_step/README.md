# Recording real walkthrough sessions for walkthrough_step

The two synthetic cases below (`synthetic-bedroom-guided/`, `synthetic-living-room-no-guidance/` -
see each one's own `notes.md`) prove the session-replay eval pipeline runs end to end. They are not
a quality measurement. Real quality numbers need real recorded walkthroughs, which - like every
other task's real-world cases (`packages/evals/corpus/README.md`) - never go into git. Put them in
`packages/evals/corpus-private/walkthrough_step/<case>/` instead (gitignored by the repo root's
`.gitignore`, pulled or placed there by you, never committed, never pushed).

## Layout (identical to the committed corpus above, just under `corpus-private/`)

```text
corpus-private/walkthrough_step/<caseId>/
  meta.json               { "roomKind": "<RoomKind>", "roomLabel": "<string>",
                            "roomPlanSummary": <RoomPlanSummary or null, optional> }
  expected.json           { "items": [{ "label", "category", "quantity" }, ...] } - the room's
                           ground-truth items, checked against the session's final known-item set.
  steps/step-0/            the session's first frame batch - always visited first.
    images/*.jpg           keyframes, JPEG, long edge at most 1568px (same limit the gateway
                            enforces for a WalkthroughFrame). Loaded in filename-sorted order.
    response.json          the WalkthroughStepOutput this node "returns" for the offline replay
                            (see below) - a hand-authored, schema-valid script, not a real
                            model's output.
  steps/step-1/, step-2/, ...
                            further default frame batches, visited in order whenever the
                            previous node's response had no `guide` action the replay could
                            follow (no matching `followUps/` entry for its kind+target).
  followUps/<slug>/
    meta.json               { "kind": "<WalkthroughGuidanceKind>", "target": "<string>" } -
                             exactly matching a `guide` action's own `kind`/`target` for the
                             replay to recognize this as that prompt's answer.
    images/*.jpg, response.json
                             same shape as a default step - the frames and scripted response
                             served instead of the next default step when that guide is followed.
```

## Running it

Once you have at least one case here and `ADAPTION_API_KEY` is set:

```sh
pnpm evals run walkthrough_step
```

This automatically prefers `corpus-private/walkthrough_step/` with the real provider
adapter over the committed smoke cases (replaying the real session against a real model step by step,
following whichever `guide` actions it actually emits - not the scripted responses above, which
only drive the offline smoke path) and writes the aggregate comparison report to
`packages/evals/reports/<date>-walkthrough_step.md` - commit that report, never the frames or
`expected.json` it was computed from (see `packages/evals/.gitignore` and
`docs/architecture/privacy-and-security.md`). Pass `--candidates adapter:model,...` to compare
specific candidates instead of the router's own default list.

A node can include a fictional `replies.json` array alongside `response.json`.
Each entry must match the displayed question's `id`, `question` and
`aboutRef` (including null). Its `answer` is an exact option, a short
text response when there are no options, or null for Skip. Missing decisions
supply no answer. Never add private details or record an actual address.
Only the first frame in a follow-up carries the completed guide ID.

A repeated request still counts against the model, even when the resident
would never see it again. Reports count missing sessions, stopped requests
and the step limit as failures. Item scores retain any partial observations
that reached review. A perfect scripted score checks bookkeeping only.
