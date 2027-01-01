// GENERATED FILE - do not edit.
// Source: schemas/gateway/TryPapersResponse.schema.json

import type { TryPaper } from "./TryPaper";

/** The answer of GET /v1/try/papers: every practice paper, for a page that needs no sign-in. */
export interface TryPapersResponse {
  /** The papers, in the order to show them. */
  papers: (TryPaper)[];
}
