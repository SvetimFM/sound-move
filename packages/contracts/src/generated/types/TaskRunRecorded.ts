// GENERATED FILE - do not edit.
// Source: schemas/events/TaskRunRecorded.schema.json

import type { GatewayAttempt } from "./GatewayAttempt";

/** Records every router candidate attempt the gateway made for one task run (docs/architecture/ai-layer.md, 'Cost and latency accounting'), so cost per move is knowable from the event log alone - the gateway itself stores nothing (ADR-0007). Written once per gateway call, right after the response comes back, regardless of what the commit policy later decides about its output. */
export interface TaskRunRecorded {
  /** Discriminator; always "task.run_recorded". */
  type: "task.run_recorded";
  /** The move this task run happened for. */
  moveId: string;
  /** The document this task run was about, when it was document-bound (classify_document, extract_quote). Null for a future task that is not. */
  documentId: string | null;
  /** The task's name (for example "extract_quote"). */
  task: string;
  /** Identifies this one run of the task, shared by every attempt in `attempts`. */
  runId: string;
  /** Every router candidate attempt made while producing this run's result, in the order they were tried. */
  attempts: (GatewayAttempt)[];
}
