// GENERATED FILE - do not edit.
// Source: schemas/ai/QuoteService.schema.json

import type { Span } from "./Span";

/** One service a moving quote explicitly says is included or excluded (for example "packing materials", "appliance disconnection", or "shuttle service"). Used for both the included and excluded service lists on QuoteExtraction - which list an instance belongs to is determined by where it is placed, not by a field on this type. */
export interface QuoteService {
  /** A short label for the service, as written or lightly cleaned up from the document. */
  description: string;
  /** Where this service was found in the source document. Null when no specific supporting quote is available. */
  span: Span | null;
}
