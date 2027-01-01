# Packing advice evaluation

Run `ADAPTION_API_KEY='' ANTHROPIC_API_KEY='' node --import tsx packages/evals/src/cli.ts run packing_guidance --candidates fake:smoke-1` from the repository root.

The default adapter reads a separate `script.json` per case. The example answers are written independently of the scoring functions. Tests check each sample separately before a retry can consume the next scripted answer. The scripts exercise the harness. Their scores cannot measure a provider’s accuracy or the safety of real packing. The cost and latency values are synthetic. A live comparison requires an explicit provider selection and corresponding credentials. Never include household information in this corpus.

Each directory has a contract-validated `input/input.json`, an `expected.json` rubric, the example response and a short account of what is being exercised in `notes.md`. The eight cases cover a lamp, a bookshelf, fragile dishes, an estimated group of bowls, a mirror, a frame lacking measurements, a crew-packed TV and a plant. The plant tests the service directly. The iPhone normally routes a possible restriction to the local check first.

## What a score means

- Required warning keywords measure coverage in warning cards alone. An empty list has full coverage.
- An actionable step starts with a verb from the scorer's vocabulary. A case can also require a technique, question or approximate group estimate. A note alone cannot satisfy those requirements.
- Prohibited advice includes the same text checks as the phone and service, plus legal and insurance topics.
- When `hazardExpected` is true, require all warning keywords, a warning about what to check and no conflicting technique, duration or materials cards.
- When `disassemblyExpected` is true, look for a conditional step about detachable parts. The checker recognizes words about disassembly. Review the actual wording to see whether it respects uncertainty and the maker’s guidance. Raw household notes are never needed.
- An invalid or inconsistent result earns no rubric credit. The runner keeps the reported cost for attempted work.

These checks are examples and heuristics. A qualified review still needs to check grounding, clarity, omissions, requirements for the specific equipment and whether the advice is appropriate for the person doing the packing.
