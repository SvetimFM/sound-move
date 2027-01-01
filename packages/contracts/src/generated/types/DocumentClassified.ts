// GENERATED FILE - do not edit.
// Source: schemas/events/DocumentClassified.schema.json

import type { DocumentKind } from "./DocumentKind";

/** What kind of document this is. Usually the classify_document task (packages/ai, run on the gateway) proposed it, and the commit policy's classification rule (kind is a quote, confidence >= 0.9) auto-committed it - confidence is then always >= 0.9. The task, model and run id for a model-sourced classification are recorded separately by a `task.run_recorded` event on the owning move, not repeated here. When classify_document returned low confidence, or a kind this phase doesn't process, the user answers "What is this document?" directly instead (DocumentCommands.recordUserClassification) - this event is reused for that too, with confidence 1.0 and the envelope's own provenance carrying `actor: user` rather than a model's. */
export interface DocumentClassified {
  /** Discriminator; always "document.classified". */
  type: "document.classified";
  /** The document this classification is for. */
  documentId: string;
  /** The document's classified kind. */
  kind: DocumentKind;
  /** How confident the model was in `kind`, from 0 (no confidence) to 1 (certain). Always >= 0.9 here - the commit policy's auto-commit threshold for classification. */
  confidence: number;
}
