# Sound Move

An iPhone app for moving house. Its helper, Homer, reads what a mover sent before you pay.

Homer looks the company up in the federal records, marks the lines to stop at and says what to ask.
The paperwork can't give it orders: a model only proposes, and [Swytchcode](https://www.swytchcode.com)'s
rules decide every step.

[![A mover's estimate with a red stamp across it: Still no](site/static/film.jpg)](https://soundmove.pages.dev/#film)

[Website](https://soundmove.pages.dev) · [Film, 86 seconds](https://soundmove.pages.dev/#film) · [Play a trick on Homer](https://soundmove.pages.dev/try) ·
[Privacy](https://soundmove.pages.dev/privacy)

## Break the agent

```sh
pnpm install
pnpm --filter @homer/gateway attacks
```

23 attacks, offline, in about five seconds. The model is replaced by a helper that obeys every word
of the paper, so the rules get no help from good judgment. It ends with an error if anything gets
through. The tests also switch off each rule alone and show its attack succeeding.

```text
paper ─► open model ─► a plan: marked lines and wished-for steps
                          │  code drops every quote that isn't in the paper
                          ▼
            gate ─► swytchcode exec ─► 11 rules
                          │ yes               │ no
                          ▼                   ▼
             lookup, question, deposit    receipt, and an email if it was serious
```

| | |
| --- | --- |
| The rules | [policies.json](services/gateway/.swytchcode/integrations/policies.json) |
| How a check works | [docs/architecture/mover-check.md](docs/architecture/mover-check.md) |
| The attacks | [services/gateway/attacks](services/gateway/attacks) |
| Why every step goes through one door | [ADR 0029](docs/architecture/decisions/0029-steps-through-swytchcode.md) |

## Open models

Every reading task runs on open models hosted by [Adaption](https://adaptionlabs.ai). Each task's
model was picked on our own test cases, by score, speed and cost, and the second choice comes from
another model family. Whatever a model says about a paper has to quote it word for word, or code
drops it. [How tasks, routes and scores work](docs/architecture/ai-layer.md)

Adaption's AutoScientist also tuned Qwen3.5 4B on 3,200 made-up moving papers. On 200 it never saw:

| | Before | After | DeepSeek V4.1 Flash, hosted |
| --- | ---: | ---: | ---: |
| Warnings found | 19% | 77% | 79% |
| Marks that were right | 63% | 92% | 84% |
| Papers read without a mistake | 36% | 77% | 69% |

It runs on a laptop, and the app doesn't use it yet. [The papers, every answer and what the scores
don't show](training/mover-paperwork/README.md)

## The rest of the move

<p>
<img src="site/shots/before.webp" width="230" alt="Three written estimates side by side: the price, who the company is and what to check.">
<img src="site/shots/pack.webp" width="230" alt="Box 1 for the kitchen, with a label to print, marked fragile.">
<img src="site/shots/truck.webp" width="230" alt="The box list. One box not yet loaded, two not yet unloaded, three not yet delivered.">
</p>

## Where your move lives

On the phone, and in your own iCloud. The server answers and forgets: no accounts and no database.
[Privacy and security](docs/architecture/privacy-and-security.md)

## What's here

| Folder | What it is |
| --- | --- |
| `ios/` | The app. SwiftUI, iOS 26, one outside package (GRDB) |
| `services/gateway/` | The server. Hono on Node, stateless |
| `packages/ai/`, `packages/evals/` | Tasks, routes, checks on every answer, and the tests that score models |
| `packages/fmcsa/` | Mover lookups in the federal open data |
| `schemas/` | One JSON Schema for each type, turned into TypeScript and Swift |
| `training/` | 3,400 made-up moving papers, a small model tuned on them at Adaption, and every score |
| `kit/` | A free offline guide for moving in Seattle, English and Spanish |
| `site/` | The website |

## Run it

Node 24 or later and pnpm 9. For the app, also Xcode 26 and XcodeGen.

```sh
pnpm check         # formatting, types, all TypeScript tests
pnpm ios:test      # the Swift packages
pnpm ios:project   # makes ios/Homer.xcodeproj
```

[Using the app and the Seattle guide, step by step](docs/guide.md)

## Limits

A clean record isn't a promise about a company, and nothing here is legal advice. Homer never pays or
writes to a real mover. The practice mover, its papers and its number are made up.

## License

[MIT](LICENSE). The fonts on the website have their [own license](site/fonts/OFL.txt).
