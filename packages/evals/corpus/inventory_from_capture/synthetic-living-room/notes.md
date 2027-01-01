# synthetic-living-room

A tiny synthetic smoke case (docs/briefs/phase-1c-inventory-task.md: "a tiny synthetic smoke
case committed (simple generated images are fine) to prove the pipeline"). The two images are
generated, abstract placeholders - a flat wall/floor split with a centered darker rectangle
suggesting one piece of furniture - made with Python's `struct` module (a hand-built BMP) piped
through macOS `sips` to get a real, valid baseline JPEG. They are not photos of a real room and
are not meant to be plausible to a real model; `expected.json`'s two items are an invented gold
answer used only to drive the FakeAdapter smoke path (`pnpm evals run inventory_from_capture`
with no `ANTHROPIC_API_KEY` set and no private corpus present).

This case exists to prove corpus loading (including reading each image's real pixel dimensions
straight from its JPEG bytes - packages/evals/src/jpeg.ts), `runTask`, scoring and report
rendering all wire up correctly end to end - not to measure any model's real inventory quality.
That requires real room photos, which only ever live in the gitignored `corpus-private/` (see
`packages/evals/corpus/inventory_from_capture/README.md`).
