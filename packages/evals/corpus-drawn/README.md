# Drawn scenes

Simple drawings of rooms and open cartons, with their answers. They exist so the three image tasks
can be compared on real models without a photo of anybody's home:

```sh
pnpm evals run inventory_from_capture --drawn --candidates adaption:gemma-4-31b-it,adaption:qwen4-35b-a3b
```

`--drawn` also works for `walkthrough_step` and `box_contents_step`. The folders have the same layout
as `corpus/`, which stays as it was: its image cases are tiny placeholders for the scripted replay.

`draw.mjs` made every picture and wrote its labels from the same data. To change a scene, change the
script, run it again, then run `biome check --write`. The `response.json` and `script` fields are placeholders the loaders need;
nothing replays them.

A good score here means a model can read a picture, count, and keep to the format. It says little
about real rooms, clutter or bad light. That needs the private photos described in
`corpus/inventory_from_capture/README.md` and `corpus/walkthrough_step/README.md`.
