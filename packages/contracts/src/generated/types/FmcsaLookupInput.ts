// GENERATED FILE - do not edit.
// Source: schemas/gateway/FmcsaLookupInput.schema.json

/** The request body for POST /v1/lookups/fmcsa: looks up a mover's federal registration by USDOT number or MC (motor carrier operating authority) number (docs/glossary.md, US moving terms). Exactly one of `usdot` or `mcNumber` must be non-null - the schema cannot express that cross-field rule on its own (schemas/README.md rule 10 disallows oneOf/not for this), so the route validates it in code and returns 400 when both or neither are given. */
export interface FmcsaLookupInput {
  /** The carrier's USDOT number, digits only (1-8 digits, no punctuation). Null when looking up by `mcNumber` instead. */
  usdot: string | null;
  /** The carrier or broker's MC (motor carrier operating authority) number, digits only (1-8 digits, no "MC-" prefix). Null when looking up by `usdot` instead. */
  mcNumber: string | null;
}
