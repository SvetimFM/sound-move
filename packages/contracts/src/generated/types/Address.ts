// GENERATED FILE - do not edit.
// Source: schemas/common/Address.schema.json

/** A postal address for a home. Lines and locality are free text; country is a strict ISO code so downstream logic (tax, carrier rules) can branch on it reliably. */
export interface Address {
  /** The primary street address line (street number and name, or a PO box). */
  line1: string;
  /** A secondary line: apartment, suite or unit number. Null when there is none. */
  line2: string | null;
  /** The city or locality name. */
  city: string;
  /** The state, province or region name or code (for example "CA"). */
  region: string;
  /** The postal or ZIP code, as written locally. */
  postalCode: string;
  /** The ISO 3166-1 alpha-2 country code, two uppercase letters (for example "US"). */
  country: string;
  /** The geocoded latitude in decimal degrees. Null until the address has been geocoded. */
  latitude: number | null;
  /** The geocoded longitude in decimal degrees. Null until the address has been geocoded. */
  longitude: number | null;
}
