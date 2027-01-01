// GENERATED FILE - do not edit.
// Source: schemas/common/Extractor.schema.json

import type { ExtractorKind } from "./ExtractorKind";

/** What produced a fact from its source: a model task, a deterministic rule, or a human. Paired with SourceRef inside Provenance. */
export interface Extractor {
  /** The category of extractor. `model` is an AI task run through packages/ai, `rule` is deterministic code, and `human` is a household member's direct input or decision. */
  kind: ExtractorKind;
  /** The name of the packages/ai task that produced this fact (for example "extract_quote"). Null for `rule` and `human`. */
  task: string | null;
  /** The version of the task definition that ran, so a prompt or schema change can be told apart from an older run. Null for `rule` and `human`. */
  taskVersion: string | null;
  /** The model id the router chose for this run (for example "anthropic:claude-sonnet-5"). Null for `rule` and `human`. */
  model: string | null;
  /** The version of the prompt template used, independent of the task's own version. Null for `rule` and `human`. */
  promptVersion: string | null;
  /** The id of the packages/ai run that produced this fact, linking back to its attempt log. Null for `rule` and `human`. */
  runId: string | null;
}
