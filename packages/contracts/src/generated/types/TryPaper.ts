// GENERATED FILE - do not edit.
// Source: schemas/gateway/TryPaper.schema.json

import type { TryPaperId } from "./TryPaperId";
import type { TryPaperLanguage } from "./TryPaperLanguage";

/** A made-up mover's paper, to try the mover check with. No such company exists. */
export interface TryPaper {
  /** Which paper. */
  id: TryPaperId;
  /** The language the paper is in, as a two-letter code. */
  language: TryPaperLanguage;
  /** What the paper is, in a few words. */
  title: string;
  /** The paper's text. One page, without a page marker. */
  text: string;
}
