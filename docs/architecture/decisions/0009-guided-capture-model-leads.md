# 0009. Guided capture: the model leads, the harness equips

Status: Accepted · Date: 2026-10-12 · Amends ADR-0004 for capture flows

## Context
The core experiences are AI-led capture flows:
- walking a room on video while Homer says where to look next;
- turning an inventory into packed, labeled boxes;
- guiding someone who packs themselves.

Phase 1's capture task (`inventory_from_capture`) is one-shot: photos in, a fixed candidate list out,
hard plausibility checks. That shape constrains the model exactly where it is most useful: deciding
what it hasn't seen yet, asking for a closer look, inferring what a closed closet probably holds, and
saying why. The owner's direction (2026-10-12): the harness should enhance and guide the model in these
flows, not constrain it.

The gateway must stay stateless (ADR-0007), and nothing a model produces is committed without the user
(invariant 1).

## Decision
- **Steps, not one-shot calls.**
  - A capture flow is a sequence of stateless steps.
  - Each step sends the newest keyframes plus a compact session context, kept and returned by the app:
    - what's already known (proposed, confirmed, or measured by RoomPlan);
    - every earlier guidance prompt and its outcome (done, skipped, pending);
    - the user's answers;
    - the model's own notes from earlier steps (its memory).
  - The model returns a list of **actions it chooses**.
- **A broad, extensible action vocabulary.**
  - `propose_item`: an observed or inferred item, with ranges, confidence, method, the frame and box
    it saw it in, and an optional refinement of an earlier proposal.
  - `guide`: zoom in, open, look inside, under or behind, step back, pan, better light, or other. Each
    has a target in words, a reason in words, and optionally a frame and box.
  - `ask_user`: a question with tap options, such as "Is this cabinet coming with you?"
  - `note`: memory the model wants back next step.
  - `room_status`: coverage, the areas still to check, and a one-line summary.
  - New action types can be added later. Older apps ignore types they don't know (generated
    `.unrecognized` cases).
- **The harness equips.** Room-type priors, typical contents per room, RoomPlan measurements and
  coverage go to the model as **hints in context**, never as rules that reject its output. Packing
  flows get box sizes and materials the same way.
- **The harness checks structure, not judgment.**
  - Hard checks only for shape and safety: the schema, bounds, that frame and box references resolve,
    and class E redaction of any text.
  - Plausibility outliers become **soft flags** shown at review ("seems large for a lamp"), never
    silent drops.
  - Inferred items carry method `inferred` and the model's reason, and review shows them as
    "Homer's estimate".
- **Commits stay human.** No step commits anything. The user confirms in review (batch confirm,
  correct, merge, reject), exactly as today. Invariants 1, 2 and 7 hold:
  - provenance for a seen item is the frame capture it cites, with a box too when the model can
    give one;
  - an inferred item cites its reason;
  - every estimate is a range.
- **Two speeds.** A fast vision model runs the live steps. A stronger model may run an end-of-room
  consolidation pass to dedupe, merge and fix quantities. Both are router entries chosen by evals;
  feature code asks for a task, never a model.
- **Privacy.**
  - Frames are downsampled, stripped of metadata, and have their orientation baked into the pixels
    before upload. Video is never stored.
  - Only keyframes that support a confirmed item are kept, as encrypted captures (evidence).
  - The model is instructed not to transcribe text beyond what identifies an item. Its text output
    goes through class E redaction.
  - Live location is never sent.

## Alternatives considered
- **Keep one-shot extraction and add rules for prompts** (the RoomPlan "check over here" table): it's
  predictable, but the rules can't see what the camera saw. We keep the table as a hint instead.
- **A free chat with the model during capture**: maximum flexibility, but invariant 6 (UI, not chat)
  and a phone held up in a room both argue for prompts and taps, not typing. `ask_user` gives the
  model a voice without a text box.
- **Server-side session state**: simpler steps, but it breaks ADR-0007. The app carries the context,
  which is small (items, guidance, notes).

## Consequences
- New tasks: `walkthrough_step`, then packing tasks on the same pattern. Each needs an eval that
  replays recorded sessions: frame sequences with a ground-truth item list, scored on recall,
  precision, how useful the guidance was, latency and cost per room. A consented private corpus
  (`packages/evals/corpus-private/`) holds real walkthroughs; synthetic ones go in git.
- Cost per room is bounded by step cadence (only on scene change), frames per step, and the gateway's
  per-task budgets and daily cap.
- Review shows soft flags and inferred items, so the review UI grows a little.
- `inventory_from_capture` stays for the photo flow and becomes the consolidation pass.
