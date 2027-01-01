# synthetic-living-room-roomplan

The same two synthetic placeholder images as `synthetic-living-room/` (see its own notes.md for
how they were generated), but with a `roomPlanSummary` present: a RoomPlan scan that already
measured one sofa. This case exists to prove the corpus and prompt-assembly pipeline for RoomPlan
1 (docs/briefs/roomplan-1-capture-per-room.md, issue #15) - that a structured summary loads,
validates and reaches `inventory_from_capture`'s prompt (`formatRoomPlanSummary`, shared with
`walkthrough_step` since Core 1 W1 at `packages/ai/src/format-room-plan.ts`), telling the model to
skip objects RoomPlan already measured.

`expected.json` deliberately omits the sofa: RoomPlan's own measured candidate for it is built
directly in HomerDomain (`InventoryCandidateFactory.buildMeasured`), never through this task's
output, so the gold answer for *this* task's `items` is exactly what a model should return once it
correctly skips what RoomPlan already covered - the same two items as the no-RoomPlan case. A
model that instead re-reports the sofa is a miss this eval is meant to catch once a real corpus
(`corpus-private/`) exercises it with `ANTHROPIC_API_KEY` set; the two placeholder images here are
not plausible to a real model, so (like `synthetic-living-room/`) this only proves the pipeline
wiring against the `FakeAdapter` smoke path, not real model quality.

The "measured vs photo-estimated volumes on consented real rooms" eval (issue #15's acceptance
criterion) is a follow-up noted on the issue, not built here - it needs real, consented LiDAR
scans paired with real photos of the same room, which only ever live in `corpus-private/`.
