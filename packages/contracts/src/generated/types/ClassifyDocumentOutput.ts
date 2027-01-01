// GENERATED FILE - do not edit.
// Source: schemas/ai/ClassifyDocumentOutput.schema.json

import type { DocumentKind } from "./DocumentKind";

/** The output of the classify_document task: what kind of document this is, and how confident the model is. Pick the single best-fitting kind; use "other" only when none of the specific kinds fit at all. */
export interface ClassifyDocumentOutput {
  /** The document's kind. */
  kind: DocumentKind;
  /** How confident the model is in `kind`, from 0 (no confidence) to 1 (certain). */
  confidence: number;
}
