// GENERATED FILE - do not edit.
// Source: schemas/events/QuoteFigureReviewed.schema.json

import type { QuoteFigureReviewedOperation } from "./QuoteFigureReviewedOperation";

/** A household member records or omits one quote figure or checks the complete set of price lines against the original. A concurrent answer outside the reviewed history stays open until reviewed together. */
export interface QuoteFigureReviewed {
  /** The discriminator for a human decision on a figure from one quote. */
  type: "quote.figure_reviewed";
  /** The document stream containing this reading. */
  documentId: string;
  /** The exact quote.extracted event visible when the person reviewed the page. */
  readingId: string;
  /** A scalar path, a reading-specific charge or credit, or lineItems for a complete-list review. */
  factPath: string;
  /** Record a value, omit one figure or confirm the rows of the current itemization. */
  operation: QuoteFigureReviewedOperation;
  /** The household member's checked value for record. Null for omissions and whole-list reviews. */
  value: string | null;
  /** The price decisions visible for this field. A complete-list review includes the line decisions for the document. */
  basisIds: (string)[];
}
