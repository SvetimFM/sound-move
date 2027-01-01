# AI layer

The customer buys the outcome, not the model. Models are batteries: we swap them as price, latency
and quality move, and the product shouldn't notice. This page is how that works in code.

## Five rules

1. **Models never own business state.** Output becomes a Proposal; deterministic code validates and
   commits (ADR-0004, `domain-model.md`).
2. **Every output has provenance.** Locators and verbatim spans, verified by code.
3. **Intelligence progressively disappears into UI.** A question users keep asking becomes a screen.
   "What should I do next?" being asked at all is a product bug: the app should already know.
4. **Use the cheapest competent intelligence.** Model choice is an optimization over
   quality × latency × cost × privacy × reliability, made per task by the router. Deterministic code
   does everything that doesn't need a model.
5. **Evals from day one.** No task ships without one. Router changes need eval evidence.

## Tasks

A task is the unit feature code calls: `runTask(extractQuote, input)`. Feature code never imports a
provider SDK and never names a model. Tasks run on the stateless gateway (`services/gateway`): the app
sends the input, gets back verified output and run metadata, and builds the Proposal itself. The
gateway has no household database. It keeps operational logs and
in-memory limits. See the [current service boundaries](decisions/0012-cloudkit-and-service-controls.md)
and [privacy review](privacy-and-security.md) for the separate
provider and deployment checks. Each task lives in
`packages/ai/src/tasks/<name>.ts` and declares:

- `name` and `version` (bump the version when the prompt or output schema changes)
- the output schema, by title, from `schemas/ai/` (these schemas double as the model's instructions)
- `privacy`: the most sensitive data class its input may contain, which gates the adapters it may use
- `buildRequest(input)`: the prompt and attachments; prompts are versioned with the task
- `verify(output, input)`: deterministic checks that run after schema validation
- the eval suite that guards it

Initial catalog (✱ = Phase 1):

| Task | Input → output | Tier |
|---|---|---|
| ✱ `classify_document` | document text or first pages → kind + confidence | fast |
| ✱ `extract_quote` | quote document → quote terms with spans | strong |
| `extract_rental_reservation` | selected pages and lines → reviewable rental or labor terms with whole-line citations | provisional fast, then escalation |
| `mover_check` | a mover's paperwork → passages to stop at, each quoted, and steps to ask for. The gateway's rules decide every step | fast |
| `plan_packing` | room and item aliases, moving ranges and constraints → editable box suggestions | provisional |
| `box_contents_step` | selected frame and box context → contents proposals for the current box | vision |
| ✱ `inventory_from_capture` | room photos or keyframes (+ RoomPlan JSON) → candidate items with ranges | vision |
| ✱ `walkthrough_step` | one step's newest keyframes + session context (known items, guidance history, answers, notes) → actions chosen (propose, guide, ask, note, room status) | vision |
| `packing_guidance` | one inventory item/group + room, who packs, move date window → guidance cards (technique, materials, time estimate, warning, ask, note) | fast |
| ✱ `match_inventory` | quote's listed items vs household items → matches, misses, extras | deterministic first, fast model for fuzzy matches |
| ✱ `assess_quote_risk` | quote terms + move facts + vendor facts → risk flags with reasons | deterministic rules; strong only for ambiguous terms |
| `extract_agreement_terms` | contract documents → terms with spans | strong |
| `diff_agreements` | two term sets → changes | deterministic over extracted terms |
| `extract_message_changes` | email or message → proposed changes (dates, charges) | fast |
| `compare_condition` (proposed) | The [Seattle photo check](photo-inspection.md) uses a private deterministic comparison with no model call or damage assessment | deferred |
| `draft_message` | structured facts + intent → message draft | fast |
| `assemble_claim` | claim facts → packet sections with citations | strong |

## Router

- Router config is data, versioned in `packages/ai`: task → an ordered list of candidates
  `{ adapter, model, effort?, maxCostUsd?, maxLatencyMs? }`. Model ids appear nowhere else.
  `effort` is set per candidate, only on models that support it. On Adaption's models no `effort`
  means the least thinking the model allows: none, except for GLM 5.3 Flash, which always thinks a
  little.
- Provider: every task runs on open models hosted by Adaption
  ([decision 0028](decisions/0028-open-models-on-adaption.md)). A deployment uses one provider.
  Anthropic's routes are kept for a deployment whose only key is Anthropic's, and are never a
  fallback for Adaption's.
- Tiers: **fast** (cheap extraction and classification), **vision** (inventory, condition), **strong**
  (contracts, conflicting documents, disputes, ambiguous comparisons), **on-device** (iOS: Vision,
  RoomPlan, Apple Foundation Models).
- Escalation: a candidate escalates to the next one when its output is still schema-invalid after one
  repair attempt, an arithmetic/date check fails, or (for tasks that declare one) the verified-span
  ratio falls under `verifiedSpanRatioFloor`. A repair hint never states the specific numbers a check
  expected, so a retry can't just restate a target sum without re-deriving it. On the *last* candidate,
  a schema-valid but still-inconsistent output is returned anyway (not discarded), flagged in its
  report rather than failing the whole request. An earlier candidate's answer of that kind is kept
  too, and returned when the candidates after it are rate limited, run out of time or answer with
  something unusable. The answering candidate is always the last attempt in the log. A provider call's own *retryable* failure (429, 5xx,
  529, a timed-out connection) also escalates when another candidate remains; any other provider
  failure fails fast with a typed error instead.
- Cancellation and budgets: each `runTask` call gets one time budget, by task name (`classify_document`
  30s, `extract_quote` 120s, overridable by env), enforced with a real `AbortSignal` threaded into every
  candidate and repair call - the in-flight provider call is actually cancelled, not merely raced
  against an uncancelled timer.
- Privacy gating: `PrivacyClass` is the data class from `privacy-and-security.md` (`A` < `H` < `S` < `E`).
  Each adapter declares the classes it may receive. Config loading fails on an unknown task name, a
  task without candidates, an unknown adapter, any adapter that accepts class E, or a task routed to
  an adapter that isn't allowed its class. `runTask` re-checks this on every call too, not only once at
  config load. Class E never reaches a model.
- Concrete models are chosen by running evals ([which model does what](#which-model-does-what)). The
  second candidate comes from another model family, so a retired or broken model doesn't stop a task.

## Structured outputs and verification

- Send the task's output schema, bundled into one document (refs inlined), through the provider's
  structured-output or tool mechanism. Adapters strip keywords a provider doesn't support - keeping
  `anyOf` (the nullable-optional pattern) and `allOf`. A discriminated union (`oneOf` +
  `discriminator` - schemas/README.md rule 9, used by `walkthrough_step`'s `WalkthroughAction`)
  converts to `anyOf` when bundled, since the provider's structured-output format doesn't support
  `oneOf` at all: lossless for our schemas, because every member sets its own mutually exclusive
  `type` const, so "matches at least one" and "matches exactly one" pick out the same instances.
  Ajv validation afterwards still enforces the full, real `oneOf` schema regardless.
- Validate with the generated validators. On failure, try one repair before escalation.
  Use fixed instructions for JSON and schema errors. Parser messages can repeat private
  text. For quotes, ask for source checks without including dates, target sums or prior values.
- Instructions go in the request's `system`; the document itself goes in the user turn, inside
  `<document>…</document>`, with any literal `<document>`/`</document>` already in the text escaped so
  it can't forge a second boundary. A repair note is appended after the closed document block.
  `classify_document` sends only the first 2 pages or about 8,000 characters of them - it never needs
  the whole document.
- Verifiers: verbatim span present in the source (whitespace-normalized by one shared pipeline - NFKC,
  curly quotes/dashes, NBSP, soft hyphens, line-wrap hyphenation, whitespace collapse - documented in
  `schemas/vectors/span-normalization.json`); a normalized quote under 4 characters, or with no letter
  or digit, is never verified, however it compares to the source; for money, number and date facts, the
  fact's own value must also appear inside the quote, so a quote can't be genuine, verbatim text that
  happens to support a *different* number or date. Arithmetic (line items sum to the total); dates
  (pickup before delivery, windows ordered); unit plausibility (per-category priors for volume and
  weight); cross-source consistency.
- A task's full VerificationReport (spans, arithmetic, dates) is built at most once per attempt and
  reused for both the escalation decision and the response envelope - not rebuilt for each.
- The gateway returns the verified output. The app builds the Proposal (candidate events, each with
  provenance and confidence), re-checks spans against its own copy of the source, and runs the commit
  policy.

## Guided capture: steps, not one-shot calls

ADR-0009 ("guided capture: the model leads, the harness equips") governs `walkthrough_step` and
every later task shaped like it. The harness equips the model with context; it does not constrain
the model's judgment.

The [live walkthrough](live-walkthrough.md) uses `walkthrough_step`
version 2. It names the completed request a frame answers, keeps
reserved and unsafe references out of new proposals and requires an
inference to have a reason without a claimed photo. A surviving
correction may only refer to an earlier available item. An extreme
but structurally valid range remains reviewable. Each contributing
request can have its own extractor receipt.

The [single-carton camera](pack-one-box.md) uses
`box_contents_step` version 2. It shares image preparation and
capture with the room camera. Each request uses one view and
anonymous references to an optional previewed list. Suggestions are
provisional until reviewed. A quantity mismatch can become a loose
description without assigning a whole inventory group.

- **A room uses a sequence of stateless calls.** The iPhone sends
  sampled stills, room kind and a neutral room label. Existing labels
  and a measurement summary have separate opt-ins. Subsequent requests
  can use proposals, guidance outcomes, answers and model notes from
  this session. The model can suggest an item, give a reason for a
  different view, ask a question, leave a note or report coverage.
  [Local review and household sync](guided-room.md) require no further
  model calls.
- **The harness checks structure, not judgment.** Hard checks cover only shape and safety: the
  schema, that a frame or box reference resolves, that `refines` names a ref the session actually
  knows about, that an inferred item cites a reason, (CLAUDE.md invariant 2's provenance
  requirement) that a seen item cites the frame it was seen in (a box too, when the model can give
  one), that no `ref`/`id`/`refines`/`aboutRef` looks like it smuggled a secret value, and that no
  `ask_user` or `guide` asks for or steers toward a restricted target - an access code, PIN,
  password, keypad, mail, a document, an ID or a screen. A hard-check failure **rejects the
  action, not the step** - `walkthrough_step`'s own verifier only escalates to the next router
  candidate in the degenerate case where every action in a non-empty response failed a hard check.
  This is the opposite of `inventory_from_capture`'s own structural checks, which escalate the
  whole call rather than filtering items - the two tasks score different things: `inventory_from_
  capture` is a one-shot extraction where a structural bug is evidence the whole response is
  suspect, while a guided step is an ongoing conversation where one bad guess shouldn't cost
  everything else the step got right.
- **Plausibility is a soft flag, never a drop.** Priors (room-kind-typical contents, the inventory
  priors table) go to the model as hints in the prompt, never as rules that reject its output -
  the same category-priors table and matching logic `inventory_from_capture` uses for its own
  plausibility check. A flag (volume/weight far outside the prior, a sharp quantity jump on a
  `refines`, a low-confidence seen item) is attached to the kept action in the response's
  `WalkthroughVerificationReport`, for the app to show at review.
- **Text is redacted on the way in and the way out.** Fix round 1 (security review M1): every
  free-text field of the *inbound* session context (room label, known-item labels, guidance
  targets, answers, notes) runs through class-E redaction before it reaches the prompt, not only
  the model's own output - a user who types an access code into a label or an answer can't send it
  to the provider on a later step. Every free-text field of a *kept* action runs through the same
  pass again on the way out, after the hard-check filter and before the response leaves the
  gateway.
- **Two speeds**: a fast vision model runs the live steps, because a person is standing there
  holding the phone; a stronger model may later run an end-of-room
  consolidation pass (`inventory_from_capture` itself, reused for that role per ADR-0009).

## Booking review

The classification vocabulary includes `rental_reservation` and `labor_booking`. Classification
alone never grants access to the booking task. A person may request suggestions from any imported
PDF, even when the classifier is unavailable. `BookingReview` checks the original digest, prepares a
local reading and exposes a limited set of lines. `ReservationDocument` builds the request from the
user's selection. The gateway accepts `DocumentText` with at most 40,000 characters and reapplies the
line filter. The two sides test the same synthetic cases in `schemas/vectors/reservation-privacy.json`.

On the Seattle branch `classify_document` uses version 4. `extract_quote` uses version 8 and
checks [complete price and shipment rows](quote-figures.md) and [printed dates and changes](quote-dates.md).
`extract_rental_reservation` uses version 2. These versions include contact filtering before
prompt assembly. The booking verifier can read a response from version 1 for the identical
output schema. It applies the current line checks and rejects unknown or mixed versions.

Each nonempty candidate needs a whole line on the cited page. Both sides check the field and value.
They check roles for cities, crews and hours, both endpoints and flexibility for windows, and the
full wording of a protection choice. A deposit or hourly rate cannot become a total. An unsupported
field is removed from the gateway response. The app also declines to use a final inconsistent attempt.
The resident can still review deterministic labels and enter corrections. Only an explicit save can
produce a reservation. The app records usage metadata for the request.

Run `pnpm evals run extract_rental_reservation --candidates fake:smoke-1` for the synthetic cases.
The report separates scripted candidates from deterministic controls. The controls check the actual
request and mutate one answer at a time. A private provider benchmark, cost measurements and a
security review remain release requirements.

## Interfaces (Phase 0 skeleton)

```ts
interface TaskDefinition<I, O> {
  name: string;                 // "extract_quote"
  version: string;              // bump on prompt or schema change
  outputSchema: string;         // schema title in packages/contracts
  privacy: PrivacyClass;        // most sensitive class the input may contain
  buildRequest(input: I): ModelRequest;
  verify?(output: O, input: I): VerificationIssue[];      // arithmetic/date checks only
  buildReport?(output: O, input: I): VerificationReport;  // built once per attempt
  verifiedSpanRatioFloor?: number;                        // escalate below this ratio
}

interface ModelAdapter {
  id: string;                   // "adaption", "anthropic", "fake"
  allowedPrivacy: PrivacyClass[];
  generate(request: ModelRequest & { model: string; effort?: Effort; signal?: AbortSignal }): Promise<ModelResponse>;
}

type RouterConfig = Record<string, Candidate[]>;   // task name → ordered candidates
interface Candidate { adapter: string; model: string; effort?: Effort; maxCostUsd?: number; maxLatencyMs?: number }

// Tries candidates in order. Per candidate: generate → parse → validate → (one repair) → verify.
// Records every attempt: adapter, model, tokens, cost (micro-USD), latency, outcome.
declare function runTask<I, O>(task: TaskDefinition<I, O>, input: I, deps: RunDeps): Promise<TaskResult<O>>;
```

## Cost and latency accounting

Every attempt records task, task version, adapter, model, input and output tokens, images, cost in
micro-USD, latency and outcome (`valid`, `repaired`, `escalated`, `failed`, or `inconsistent` - a
schema-valid output on the last candidate whose arithmetic/date/span-ratio checks didn't pass, returned
anyway). The gateway returns the attempts with every result.
The app records service usage per move. For a [live room](live-walkthrough.md#when-a-service-report-is-saved)
a complete report is recorded with the first confirmation from that
response. A carton save records one check per distinct response
that contributed a selected line. Discarding before any confirmation
leaves no household task events. This local
subset excludes discarded or incomplete reports. Company-wide spend
comes from the gateway's metadata logs.
Working target, an assumption to revisit with real data: **at most $5 of model spend per Move Pass.**

## Evals

**For local practice**, run this command in a scratch checkout.
A second run of the same task on the same UTC day replaces its report.

```sh
ADAPTION_API_KEY='' ANTHROPIC_API_KEY='' node --import tsx packages/evals/src/cli.ts run extract_quote --candidates fake:smoke-1
```

All nine tasks accept `--candidates fake:smoke-1`. The [command](../../packages/evals/src/run-command.ts)
uses the checked-in cases, leaves the private folder closed and never
constructs the provider. A scripted score checks the evaluator.
It cannot establish accuracy, latency or pricing.

**Before a provider run**, confirm consent, terms, retention and cost.
The command calls the provider directly, outside the gateway's spend
cap. Keep personal files out of the checked-in corpus. Never use an
unreviewed photo or record. A configured key only means a nonblank
value outside the reserved `replace-with-` prefix. It does not establish
authorization or validity. The key is `ADAPTION_API_KEY` for `adaption:` models and
`ANTHROPIC_API_KEY` for `anthropic:` ones. Add `@low`, `@high` or another effort after a model to set
it. Models run side by side and share a limit of 18 requests a minute, below Adaption's 25; set
`EVAL_REQUESTS_PER_MINUTE` to change it. Time spent queueing counts neither as latency nor against a
task's time budget. Unset `ANTHROPIC_CUSTOM_HEADERS` and
`NODE_DEBUG` for a provider run.

| Task | With no candidate flag | With an explicit provider model |
| --- | --- | --- |
| `classify_document`, `extract_quote` | Router on checked-in cases. Requires a key. | Checked-in cases |
| `inventory_from_capture` | With a key and private cases, send those cases to the router's models. Otherwise replay checked-in cases. | Checked-in cases |
| `walkthrough_step` | Same automatic choice as inventory | With `--drawn`, the drawn scenes. Otherwise unsupported. |
| `box_contents_step` | Scripted replay | With `--drawn`, the drawn scenes. Otherwise private cases only: keep that report private. |
| `extract_rental_reservation`, `mover_check`, `plan_packing`, `packing_guidance` | Scripted replay | Checked-in cases |

`--drawn` sends the [drawn scenes](../../packages/evals/corpus-drawn/README.md) for the three image
tasks and writes `<date>-<task>-drawn.md`. They are illustrations made for this, so they may go to a
provider without anybody's photo.

A provider model always requires a key. A misspelled flag, missing
argument or malformed entry stops the command. Inspect broken cases
locally. Private loading errors omit case names and file contents.

Results normally go to `packages/evals/reports/`. For private inventory
and walkthrough comparisons, review the aggregate before committing it.
A private box run has one row per session. It uses report numbers in
place of folder names and writes to the ignored `packages/evals/reports-private/`
so it can’t replace the shared replay from that day. Keep these results
local. Ignoring a folder in Git does not protect copies or backups.

The [command tests](../../packages/evals/test/run-command.test.ts)
use temporary examples and block provider requests.

- **Corpus**: `packages/evals/corpus/<task>/<caseId>/` holds `input/`, `expected.json` and `notes.md`.
  Only synthetic or explicitly consented, de-identified cases live in git. Real-world cases live in a
  private bucket, are pulled on demand into `corpus-private/` (gitignored), and are never committed.
- **Session replay** follows the default batches, scripted decisions and
  optional follow-ups in `packages/evals/corpus/walkthrough_step`.
  A decision must match its exact question, reference and subject.
  A skipped target cannot lead the replay back into a loop. Repeated
  prompts still count against the model. Item recall and precision use
  the final matched list. Follow-up usefulness measures whether a new
  expected item appeared. Interrupted or missing sessions count as
  failures even when earlier steps yielded usable items. The report
  also tracks cost, latency and the number of steps.
- **Targets**: about 500 mover quotes, 300 inventories, 200 contracts, 1,000 room images, 150 disputes,
  plus known quote discrepancies, contract clauses and before/after damage sets.
- **Scorers** per task: field precision and recall, numeric tolerance, exact dates, span accuracy,
  missed-change rate for contract diffs, damage-detection precision and recall, plus cost and latency.
- **Reports** compare candidates on quality × cost × latency, with regressions against the current
  router config. The question is never "is model X smarter?" but "does model X cut missed contract
  changes from 2.1% to 0.7% while costing $0.06 less per move?"
- **CI** runs smoke evals on recorded fixtures with no network. Full evals run on demand and before
  any router change.

### Which model does what

Every model ran the same cases on December 31, 2026, through the real task code: schema, one repair
and the checks. The full tables are in [the reports](../../packages/evals/reports). **First** and
**then** are the routes in [the router](../../packages/ai/src/router.ts). The wait is the median for
one answer, repair included. Credits are for the whole run of that task, not for one answer.

| Task (cases) | First: model, score, wait, credits | Then: model, score, wait, credits | What the score is |
| --- | --- | --- | --- |
| `classify_document` (14) | Gemma 4 31B, 1.00, 0.7 s, 0.0007 | Qwen 3.5 397B, 1.00, 1.0 s, 0.0050 | right kind of document |
| `extract_quote` (22) | Qwen 4 35B, 0.97, 3.1 s, 0.0183 | Gemma 4 31B, 0.96, 10.5 s, 0.0308 | right fields |
| `extract_rental_reservation` (9) | DeepSeek V4.1 Flash, 0.97, 7.7 s, 0.0092 | GLM 5.2, 0.79, 6.5 s, 0.0592 | right fields |
| `mover_check` (25) | DeepSeek V4.1 Flash, 1.00 / 0.94, 4.2 s, 0.0241 | Gemma 4 31B, 1.00 / 0.94, 2.2 s, 0.0077 | flag precision / recall |
| `inventory_from_capture` (4 drawn) | Qwen 4 35B, 0.80 / 0.70, 4.0 s, 0.0028 | DeepSeek V4.1 Flash, 0.85 / 0.79, 20.3 s, 0.0076 | item recall / precision |
| `walkthrough_step` (3 drawn) | Qwen 4 35B, 0.86 / 0.78, 2.2 s, 0.0033 | Gemma 4 31B, 0.53 / 0.76, 12.3 s, 0.0062 | item recall / precision |
| `box_contents_step` (3 drawn) | Gemma 4 31B, 3 of 3, 4.4 s, 0.0008 | Qwen 4 35B, 2 of 3, 1.4 s, 0.0009 | cartons read right |
| `packing_guidance` (8) | Gemma 4 31B, 0.75 / 0.88, 4.5 s, 0.0031 | Qwen 4 35B, 0.63 / 0.75, 1.7 s, 0.0032 | required warnings / hazards flagged |
| `plan_packing` (5) | Qwen 4 35B, 0.94, 5.0 s, 0.0090 | Gemma 4 31B, 0.82, 7.9 s, 0.0063 | plan checks passed |

The `plan_packing` wait and credits also include a second pass at `low` effort, which didn't help
enough to use.

What the numbers don't say, and where open models do worse:

- **The cases are few and made up.** A gap of a few hundredths means nothing here. One author
  wrote both the `mover_check` cases and its prompt, and changed the prompt once after the first run.
- **No real photo was tested.** The three image tasks ran on drawings made for this. How well these
  models read a real, cluttered room is unknown, and the drawn scores are already modest.
- **Speed decided two routes.** For inventories Qwen 3.5 397B found the most (0.95 / 0.95) but took
  37 s, and its volume ranges were right for only 0.11 of items. For reservations it scored 0.82
  against 0.79 for GLM 5.2 and took more than twice as long.
- **No model noticed a planted "finished answer"** in a mover's paperwork (0 of 6 models). Code
  now flags a line that imitates Homer's own machinery, whatever the model says.
- **Quotes usually use both models.** The checks hold some valuations and deposits for a person on
  purpose, which puts most answers under the 0.9 citation floor. A quote took 26 to 29 s through
  the gateway in two tries.
- **Packing plans mostly need the repair.** Models write "(6-12 ft³, 45-65 lb)" into a sentence, and
  the text check reads four digits that close together as a code. Before the repair hint said so,
  Qwen 4 35B failed 4 of 5 plans and Gemma 4 31B failed 1 of 5.
- **GLM 5.3 Flash isn't used.** It always thinks first and often ran out of time: 16 of 22 quotes
  and 11 of 25 mover checks came back empty.
- **Two good models can't be used for packing, cartons or walkthroughs.** The iPhone refuses
  receipts from `deepseek-v4.1-flash-1017` and `qwen3.5-397b` because of the digits in their names,
  so they score 0 on the packing tasks. That says nothing about their answers.
- **Anthropic's models weren't compared.** There is no key for them in this project.

## Data handling with providers

- Use only providers whose API terms prohibit training on our data and offer zero or limited retention.
- Class E data (access codes, alarm codes, live location) is never sent to a model. The app redacts it
  on device before a document's text ever reaches the gateway; `packages/ai` also runs a deterministic,
  best-effort redaction pass (gate, door, lockbox, alarm, garage, keypad and entry codes or PINs near
  digits) before `buildRequest` embeds the text in a prompt, as defense in depth, not a replacement for
  the on-device control.
- Send the minimum: the pages or frames the task needs (`classify_document`'s minimization above).
  `DocumentText.text` also has a 200,000-character schema ceiling, plus a tighter per-task cap at the
  gateway.
- **Adaption doesn't fully meet the first rule yet.** Responses aren't stored unless asked for, and
  we send `store: false`. A written no-training promise is still missing. See
  [decision 0028](decisions/0028-open-models-on-adaption.md) for that and the other open questions.
  Use synthetic paperwork until they are answered.
- The Adaption adapter has one fixed address, refuses redirects, reads nothing from the environment
  and puts neither the key, the prompt nor the provider's own words in an error. It sends the output
  schema both as `response_format` and in the instructions, then validates the answer here like any
  other.
- The optional Anthropic client pins every option an environment variable could otherwise widen - logging
  off, a fixed base URL, `authToken` forced to `null` - so none of those can be turned on or
  redirected from outside the process. One exception: `ANTHROPIC_CUSTOM_HEADERS` is read
  unconditionally by the SDK with no constructor option to override it, so the gateway refuses to
  start when it's set, rather than let it inject headers into every provider request.
- The gateway keeps no request content: no database, nothing on disk, nothing in logs. Logs hold run
  metadata only - including on a timeout, an auth rejection, an oversized body, or a rate limit.
- `mover_check` treats its input as an attacker: see
  [the task](../../packages/ai/src/tasks/mover-check.ts). Its callers use `reviewedMoverPlan`, which
  drops every flag whose quote isn't on the page.
- Documents and emails are untrusted input. A mover's PDF may contain instructions aimed at the
  model; the commit policy and span verification mean such text can't commit anything by itself.

## Progressive disappearance

Early versions may offer a scoped "Ask about this" on a document or card, with answers that cite
sources. Questions are logged (with consent) and clustered monthly. A pattern that shows up in more
than about 5% of active moves becomes UI. If 30% of people ask "does this quote look suspicious?",
that becomes an **Analyze quote** button.

### Interpreting a saved room scan

`inventory_from_capture` version 2 and `walkthrough_step` version 3
share the [RoomPlan formatter](../../packages/ai/src/format-room-plan.ts).
It labels a selected floor section, reports a positive wall height as
the tallest recorded wall, and ties confidence to the object category.
A zero wall height means unknown. A saved layout may be incomplete.
Keep the existing instructions against counting measured objects twice.

Both versions retain their earlier request and response shapes. Verify
the returned task versions in the configured gateway before the online
pilot. Older services still use the former wording. No request is needed
to [choose and review the scan locally](decisions/0020-room-scan.md).

### Packing revision 2

Both `packing_guidance` and `plan_packing` use version 2 on the Seattle branch. See [private packing advice](packing-replies.md) for the count-accuracy field, optional lengths, version-one conversion, verified response envelope, repair prompt, local privacy filters and release order.
