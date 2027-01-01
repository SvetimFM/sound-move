# synthetic-living-room-no-guidance

A tiny synthetic smoke case with no guidance at all: one step, one proposed item, `room_status:
"complete"`. Proves the replay loop ends cleanly when a session has nothing left to check (no
`guide` action to follow and no further default step), rather than looping or erroring.

Reuses `inventory_from_capture/synthetic-living-room/input/images/room1.jpg` (see that task's own
`notes.md` for how the placeholder image was made). `expected.json`'s one item matches the
scripted response exactly, by construction - this is a pipeline smoke proof, not a quality
measurement (see `packages/evals/corpus/walkthrough_step/README.md`).
