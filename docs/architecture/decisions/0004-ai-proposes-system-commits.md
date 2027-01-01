# 0004. AI proposes, the system commits

Status: Accepted, amended by 0007 (tasks run on the gateway; proposals and the commit policy run in the app) · Date: 2026-10-08

## Context
Models will be swapped constantly (cheaper, faster, better), and they are sometimes wrong with
confidence. The product depends on facts the user can trust in adversarial situations (disputes with
movers). Model output must therefore never be business state.

## Decision
- AI output becomes a **Proposal**: candidate events, each with provenance and confidence, plus the
  task, model, prompt version and run id.
- Deterministic code validates proposals: schema, verifiers (verbatim spans, arithmetic, dates, units,
  cross-source consistency), then a versioned **commit policy** in `packages/domain` that decides
  `auto_commit`, `needs_review` or `reject`.
- Feature code calls named tasks. The router (`packages/ai`) chooses models per task from config, and
  config changes need eval evidence.
- Proposals are retained for audit and, with consent, as eval data.

## Alternatives considered
- **Models write state through tools or function calls**: fast to build, but impossible to audit or
  swap safely, and prompt injection from a mover's PDF could change state.
- **Human review of everything**: safe but slow, and it defeats "AI proposes; human corrects" for
  low-risk facts.

## Consequences
- Switching models is a config change validated by evals; the product doesn't change.
- Every fact is traceable to a source and an extractor.
- Review flows need UI: cards, batch review for inventory, and edit-in-place with source highlighting.
