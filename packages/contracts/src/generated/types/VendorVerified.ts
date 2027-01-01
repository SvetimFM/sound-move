// GENERATED FILE - do not edit.
// Source: schemas/events/VendorVerified.schema.json

import type { VendorRegistration } from "./VendorRegistration";

/** A quote's vendor was looked up against FMCSA by USDOT or MC number (docs/briefs/phase-1d-wiring.md deliverable 1: 'look it up once per vendor and commit vendor.verified with the VendorRegistration and external_api provenance'). Lives on the quote's own document stream, like quote.extracted - one document has at most one quote, and so at most one vendor to verify. At most one of these is ever committed per document: looked up once, not re-checked on every recompute. */
export interface VendorVerified {
  /** Discriminator; always "vendor.verified". */
  type: "vendor.verified";
  /** The document whose quote this vendor belongs to. */
  documentId: string;
  /** The vendor's FMCSA federal registration, as looked up. */
  registration: VendorRegistration;
}
