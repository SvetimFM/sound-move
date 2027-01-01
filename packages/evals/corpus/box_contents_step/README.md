# One-box replay

Five synthetic sessions exercise ten steps through the router. Each
uses a tiny placeholder from the synthetic bedroom walkthrough. The
scripted adapter supplies known observations. These cases exercise
review, carry-over, scoring and privacy boundaries. They cannot predict
recognition quality, real provider charges or safe packing.

Run the offline checks from the repository root.

```sh
(cd packages/evals && pnpm exec vitest run test/box-contents.test.ts)
ADAPTION_API_KEY='' ANTHROPIC_API_KEY='' node --import tsx packages/evals/src/cli.ts run box_contents_step --candidates fake:smoke-1
```

## Reading a case

`planned` describes what the family expected to pack. `expected` lists
what was actually put inside the box. In `incomplete-set`, four glasses
are inside while the plan still calls for six. The first step asks
whether all six were packed. The answer is No. The second step gets
that answer and the completed tip. Seeing four never raises the count
to six. A question with a null answer is skipped.

Only matching prompts can consume `decisions`. Each tip or question
can be closed once. The report shows how many scripted choices applied.
The count can be lower for another adapter that asks different questions.
No answer is made up to follow an unmatched path. A failed request
keeps its step position and any returned processing cost.

Recall and precision use one-to-one matches on normalized labels,
quantities, box, frame validity and planned references. The advice check
looks for English wording associated with the requested action or a count
question. A safety review still needs a person. Measure actual vision
performance only on a consented, independently labeled corpus in the
private folder with real per-step JPEGs and an explicit adapter flag.
Keep those images out of source control. A provider run writes its
per-session results in `packages/evals/reports-private/`. Keep this
folder private too. Report numbers follow the order of the case folders
in that run and do not identify the same box across different runs.
