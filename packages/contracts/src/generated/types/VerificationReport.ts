// GENERATED FILE - do not edit.
// Source: schemas/gateway/VerificationReport.schema.json

import type { ArithmeticCheck } from "./ArithmeticCheck";
import type { DateCheck } from "./DateCheck";
import type { FactSpanCheck } from "./FactSpanCheck";

/** The deterministic checks run on a task's output after schema validation (docs/architecture/ai-layer.md, "Structured outputs and verification"): one entry per fact for spans, plus arithmetic and date consistency checks. Empty arrays mean the task's output has nothing of that kind to check (for example classify_document's output has no spans, arithmetic or dates at all). */
export interface VerificationReport {
  /** One span check per fact-bearing field in the output. */
  spans: (FactSpanCheck)[];
  /** Arithmetic consistency checks (for example line items vs total). */
  arithmetic: (ArithmeticCheck)[];
  /** Date consistency checks (for example a window's earliest date not after its latest, or pickup not after delivery). */
  dates: (DateCheck)[];
}
