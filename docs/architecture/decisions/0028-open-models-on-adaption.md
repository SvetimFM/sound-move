# 0028. Run every AI task on open models hosted by Adaption

Proposed on December 31, 2026. Changes the provider named in
[0023](0023-provider-consent.md). Its rules about consent stay as they are.

## Context

Homer's tasks are small and well fenced: a schema on the way out, quotes checked against the page,
a person who confirms. Open models can do that kind of work for a small part of the price, and
[Adaption](https://adaptionlabs.ai) hosts several families behind one API. The project has no
Anthropic key.

## Decision

- **Adaption is the provider.** `packages/ai/src/adaption-adapter.ts` is the only code that talks to
  it. The router sends every task to the models that did best on our own evals, and the second
  candidate always comes from another model family.
- **One provider per deployment.** `ADAPTION_API_KEY` set means Adaption and nothing else. The
  Anthropic adapter and its routes stay, and are used only when `ANTHROPIC_API_KEY` is the only key.
  The gateway never falls back from one company to the other, because the app has told the household
  which company reads their paperwork.
- **The gateway needs one of the two keys**, and refuses to start with neither, or with a setup
  placeholder in either.
- **`store: false` goes out with every request**, although not storing is Adaption's default.
- **Spend is counted high.** Adaption bills in credits and doesn't publish what one costs. Homer
  assumes $2 per credit (`ASSUMED_MICRO_USD_PER_CREDIT`), about twice what the same models cost
  elsewhere, so the daily cap stops too early rather than too late.

## What this changes for the household

The disclosure has to name Adaption, and an earlier permission given to Anthropic must not carry
over. [0023](0023-provider-consent.md) says how: a new notice id retires the old grants.

## Open before real households' documents are sent

These come from reading Adaption's public terms and privacy notice (updated February 24, 2026) on
December 31, 2026. They are questions for a contract, not settled facts.

1. **Training.** We found no plain promise that API inputs aren't used for training. The terms give
   a broad licence over "Contributions". [The AI layer](../ai-layer.md#data-handling-with-providers)
   allows only providers whose terms prohibit training on our data. Get that in writing.
2. **Who else sees it.** The privacy notice says the models we use run on Adaption's own isolated
   infrastructure, in a section written about Google user data. Another section says input may be
   shared with AI service providers. Ask which one holds for the API.
3. **Commercial use.** The terms restrict commercial use of materials generated through the service
   on the Free and Builder plans without written permission. A paid Move Pass needs an answer.
4. **Rate.** The current plan allows 25 requests a minute per key. That is a demo, not a launch.

Until then, use synthetic paperwork.

## Alternatives considered

Adaption first with Anthropic as a fallback would survive an outage at either company. It would also
send a contract to a company the household wasn't told about, at the moment nobody is watching.
Naming both companies in the disclosure is possible, and harder to read.

## Consequences

- Models can be retired by the host. The fallback from another family covers one of them at a time.
- The iPhone refuses a receipt whose model name has four digits close together. That rules out
  `deepseek-v4.1-flash-1017` and `qwen3.5-397b` for walkthroughs, cartons and packing until the rule
  changes. `DEVICE_RECEIPT_TASKS` and its test hold that line.
- Scores and routes are in [the AI layer](../ai-layer.md#which-model-does-what). A route changes only
  with a new eval report.
