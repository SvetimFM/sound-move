# synthetic-bedroom-guided

A tiny synthetic smoke case exercising the full guided-prompt path: step 0 sees a bed, asks to
zoom in on the bookshelf (`guide`, kind `zoom_in`), and the replay follows it - serving the
`followUps/zoom-bookshelf/` frames and its scripted response, which reveals the books. The session
then ends (no `steps/step-1/`, and the follow-up step emits no further `guide`).

The two images (`room1.jpg`, `room2.jpg`) are the same generated, abstract placeholders
`inventory_from_capture`'s own `synthetic-living-room/` case uses (see its `notes.md`) - not
photos of a real room, and not meant to be plausible to a real model. `expected.json`'s two items
are an invented gold answer that matches the scripted responses exactly, so the smoke run
(`pnpm evals run walkthrough_step` with no `ANTHROPIC_API_KEY` and no private corpus) scores
perfect recall/precision and "useful" guidance by construction - proving the replay loop's
bookkeeping (known items by ref, guidance history, the follow-up lookup, the usefulness
calculation) wires up correctly end to end, not measuring any model's real walkthrough quality.
That requires real recorded sessions, which only ever live in the gitignored `corpus-private/`
(see `packages/evals/corpus/walkthrough_step/README.md`).

The first step also asks whether the bed is moving. The scripted resident answers
that exact question. The next request includes both that answer and the
reference to the completed bookshelf request. The replay tests inspect the
outgoing prompt and check that a skipped or replaced answer stays out.
