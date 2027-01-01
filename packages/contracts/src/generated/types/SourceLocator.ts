// GENERATED FILE - do not edit.
// Source: schemas/common/SourceLocator.schema.json

import type { BoundingBox } from "./BoundingBox";

/** Where inside a source a fact was found, so the UI can show "why do we believe this?" and code can verify a quoted span against the source text. Every field is null unless it applies to the source's kind. */
export interface SourceLocator {
  /** The 1-based page number within a document. Null for sources that are not paginated. */
  page: number | null;
  /** A human-readable section label within the document (for example "Section 8"). Null when the source has no section structure. */
  section: string | null;
  /** The verbatim span of text the fact was extracted from. Code checks this string is present in the source's extracted text (whitespace-normalized) before a fact can auto-commit. Null for non-text sources such as a capture. */
  quote: string | null;
  /** The 0-based character offset where `quote` begins in the source's extracted text. Null when `quote` is null. */
  charStart: number | null;
  /** The 0-based, exclusive character offset where `quote` ends in the source's extracted text. Null when `quote` is null. */
  charEnd: number | null;
  /** For a video capture, the timestamp in milliseconds of the frame the fact was observed in. Null for sources that are not video. */
  frameMs: number | null;
  /** For a capture (photo) source, where in that image the fact was seen - the same box an inventory candidate item carried before it was confirmed (docs/briefs/phase-1c-inventory-review.md). Null for sources that are not a single image, and for a capture-sourced fact with no specific box (the whole photo is the evidence). */
  boundingBox: BoundingBox | null;
}
