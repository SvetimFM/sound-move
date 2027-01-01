/**
 * Pure mapping from the FMCSA QCMobile API's raw JSON shapes to Homer's own VendorRegistration
 * contract (schemas/common/VendorRegistration.schema.json). No network here - client.ts calls
 * these after fetching. Kept separate from transport so every mapping scenario (carrier-only,
 * broker-only, carrier-plus-broker, not authorized, out of service, household goods
 * yes/no/unknown) can be unit tested directly against recorded fixture JSON, with no fetch mock
 * at all (test/mapping.test.ts).
 *
 * What's confirmed against the official FMCSA developer documentation (fetched directly from
 * https://mobile.fmcsa.dot.gov/QCDevsite/docs/qcApi and .../docs/apiElements - 2026-10-09):
 * the base URL, the nine endpoint paths, the `webKey` query parameter, and the main carrier
 * element list - `dotNumber`, `mcNumber`, `legalName`, `dbaName`, `allowToOperate` (Y/N),
 * `outOfService` (Y/N), `outOfServiceDate` (MM/DD/YYYY), plus the physical-address and
 * vehicle-count fields Homer doesn't need. Error codes 400/401/404/500 are documented there too.
 *
 * What is NOT shown on those pages, and is built instead from the best publicly documented
 * secondary shape (a long-standing open-source QCMobile client) and handled defensively here so
 * a difference in the exact wire shape degrades gracefully instead of throwing:
 * - The response envelope: whether a single-carrier lookup returns the carrier object bare, as
 *   the first element of an array, or wrapped in `{ content: [ { carrier: {...} } ] }`.
 *   `unwrapCarrierRecord`/`unwrapEntryList` below accept any of these.
 * - The `/authority` endpoint's field names (`commonAuthorityStatus`, `contractAuthorityStatus`,
 *   `brokerAuthorityStatus`) and the exact vocabulary of their status strings.
 * - The `/cargo-carried` endpoint's shape (a list of entries with a description field) and
 *   `safetyRating` on the main carrier record.
 * See the PR description for the full confirmed-vs-assumed breakdown.
 */
import type {
  VendorRegistration,
  VendorRegistrationAuthority,
  VendorRegistrationAuthorityStatus,
  VendorRegistrationOperatingStatus,
} from "@homer/contracts";

/** Any raw upstream JSON object - deliberately untyped beyond "an object with string keys",
 * since the exact set of fields FMCSA sends is neither fully documented nor contractually
 * stable. Every read below tolerates a missing, null, or wrongly-typed field. */
export type RawRecord = Readonly<Record<string, unknown>>;

/**
 * Unwraps a single-record response (the main carrier lookup, or the authority endpoint) to the
 * plain object holding its fields, however it's nested - see the module note above for why this
 * is deliberately lenient. Returns null when there is genuinely nothing to unwrap (an empty
 * array, an empty `content` array, or a non-object body) - callers treat that as "no data".
 */
export function unwrapCarrierRecord(body: unknown): RawRecord | null {
  if (body === null || body === undefined) return null;
  if (Array.isArray(body)) {
    return body.length > 0 ? unwrapCarrierRecord(body[0]) : null;
  }
  if (typeof body !== "object") return null;
  const obj = body as RawRecord;
  if (Array.isArray(obj.content)) {
    return obj.content.length > 0 ? unwrapCarrierRecord(obj.content[0]) : null;
  }
  if (obj.carrier && typeof obj.carrier === "object") {
    return obj.carrier as RawRecord;
  }
  return obj;
}

/** Unwraps a list response (cargo-carried) to a plain array of entries, however it's nested -
 * either a bare array or `{ content: [...] }`. Returns an empty array for anything else, rather
 * than throwing, since "FMCSA returned something unexpected here" is not itself a reason to fail
 * a whole lookup when the main carrier record already resolved. */
export function unwrapEntryList(body: unknown): readonly unknown[] {
  if (Array.isArray(body)) return body;
  if (body && typeof body === "object" && Array.isArray((body as RawRecord).content)) {
    return (body as RawRecord).content as unknown[];
  }
  return [];
}

/** Parses an FMCSA "Y"/"N" element (`allowToOperate`, `outOfService`). Case-insensitive, trims
 * whitespace. Returns null for anything else (missing, null, or an unrecognized value) so the
 * caller can apply its own documented default rather than this function guessing one. */
export function parseYesNo(value: unknown): boolean | null {
  if (typeof value !== "string") return null;
  const normalized = value.trim().toUpperCase();
  if (normalized === "Y") return true;
  if (normalized === "N") return false;
  return null;
}

/** Parses FMCSA's documented `MM/DD/YYYY` date format (outOfServiceDate) into the ISO
 * `YYYY-MM-DD` schemas/README.md requires. Returns null for anything that doesn't match - a
 * missing value, an out-of-range month/day, or a shape this hasn't seen - rather than throwing,
 * since a date Homer can't parse is not a reason to fail the whole lookup. */
export function parseFmcsaDate(value: unknown): string | null {
  if (typeof value !== "string") return null;
  const match = /^([0-9]{1,2})\/([0-9]{1,2})\/([0-9]{4})$/.exec(value.trim());
  if (!match) return null;
  const [, monthText, dayText, year] = match as unknown as [string, string, string, string];
  const month = Number(monthText);
  const day = Number(dayText);
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  return `${year}-${monthText.padStart(2, "0")}-${dayText.padStart(2, "0")}`;
}

/** Maps one of the (unconfirmed-shape) authority status strings to Homer's own enum. `Y`/`T`
 * (this field's vocabulary is unconfirmed - module note above - and the main carrier record's own
 * booleans use a Y/N shape, so this status field plausibly reuses it too) are treated as active
 * and `N`/`F` as none, alongside the previously-assumed `A`/`ACTIVE`, `I`/`INACTIVE` and
 * `P`/`PENDING` forms.
 *
 * Fix round 1 (correctness item 1): a value matching none of those used to default silently to
 * "none", the same as a genuinely missing/absent one - conflating "FMCSA has no record of this
 * authority" with "the upstream sent a status this client doesn't understand". That is exactly
 * the confident-wrong-answer failure mode the module's own ASSUMED-vocabulary note warns about, so
 * an unrecognized *value* now reads as "unknown" instead; only a missing, non-string, or blank
 * value - still genuinely "no record" - reads as "none". Callers (FmcsaClient.lookup) check the
 * built `authorities` array for "unknown" to raise the metadata-only `fmcsa_unrecognized_shape`
 * signal (lead principle: which field, never the values). */
export function mapAuthorityStatus(raw: unknown): VendorRegistrationAuthorityStatus {
  if (typeof raw !== "string") return "none";
  const normalized = raw.trim().toUpperCase();
  if (normalized === "") return "none";
  if (normalized === "A" || normalized === "ACTIVE" || normalized === "Y" || normalized === "T") {
    return "active";
  }
  if (normalized === "I" || normalized === "INACTIVE") return "inactive";
  if (normalized === "P" || normalized === "PENDING") return "pending";
  if (normalized === "N" || normalized === "F") return "none";
  return "unknown";
}

/** Builds the fixed, 3-entry `authorities` array every VendorRegistration carries. `authority`
 * is the unwrapped /authority response, or null when that call 404'd - either way every kind
 * resolves through `mapAuthorityStatus`'s own "none" default, so a 404 and a record with no
 * status fields are indistinguishable here, which is the correct reading for both. */
function buildAuthorities(authority: RawRecord | null): VendorRegistrationAuthority[] {
  return [
    { kind: "carrier_common", status: mapAuthorityStatus(authority?.commonAuthorityStatus) },
    { kind: "carrier_contract", status: mapAuthorityStatus(authority?.contractAuthorityStatus) },
    { kind: "broker", status: mapAuthorityStatus(authority?.brokerAuthorityStatus) },
  ];
}

/** A cargo-carried entry's free-text description, under either spelling this hasn't confirmed
 * (`cargoClassDesc` from the secondary-sourced shape, or `cargoClassDescription` defensively). */
function cargoEntryDescription(entry: unknown): string {
  if (typeof entry !== "object" || entry === null) return "";
  const record = entry as RawRecord;
  const desc = record.cargoClassDesc ?? record.cargoClassDescription;
  return typeof desc === "string" ? desc : "";
}

/** True when FMCSA's cargo-carried data exists (not a 404) and is non-empty, but not one entry's
 * description parsed under either spelling this client knows (`cargoEntryDescription`) - fix
 * round 1 (correctness item 2): that combination means the field-name assumption itself is
 * probably wrong (module note above: the /cargo-carried shape is assumed, not confirmed), not
 * that this carrier's entries genuinely say nothing about household goods. Exported so
 * `FmcsaClient.lookup` can raise the same metadata-only `fmcsa_unrecognized_shape` signal item 1's
 * authority-status fix raises (lead principle: which field, never the values). */
export function isHouseholdGoodsShapeUnrecognized(
  cargoEntries: readonly unknown[],
  cargoDataAvailable: boolean,
): boolean {
  if (!cargoDataAvailable || cargoEntries.length === 0) return false;
  return cargoEntries.every((entry) => cargoEntryDescription(entry).length === 0);
}

/**
 * Whether FMCSA's cargo-carried data authorizes household goods. `cargoDataAvailable` is false
 * only when the /cargo-carried call itself 404'd (no data on file at all) - that's one case
 * mapped to null ("unknown"), per schemas/common/VendorRegistration.schema.json's own
 * description. A successful call that lists no household-goods entry (including a genuinely
 * empty list) is a definite "no", not "unknown" - FMCSA answered the question, the answer was no.
 *
 * Fix round 1 (correctness item 2): the remaining case - entries exist but not one of them
 * parsed (`isHouseholdGoodsShapeUnrecognized`) - used to fall through to the same "no" as a
 * genuinely-checked empty answer. That's a confident wrong answer built on an assumption this
 * client never actually confirmed, so it now maps to null (unknown) instead of guessing "no" from
 * data it couldn't read.
 */
export function mapHouseholdGoods(
  cargoEntries: readonly unknown[],
  cargoDataAvailable: boolean,
): boolean | null {
  if (!cargoDataAvailable) return null;
  if (isHouseholdGoodsShapeUnrecognized(cargoEntries, cargoDataAvailable)) return null;
  return cargoEntries.some((entry) =>
    cargoEntryDescription(entry).toLowerCase().includes("household goods"),
  );
}

function firstNonEmptyString(...values: readonly unknown[]): string | null {
  for (const value of values) {
    if (typeof value === "string" && value.trim().length > 0) return value;
  }
  return null;
}

/** The inputs buildVendorRegistration needs, already fetched and unwrapped by client.ts. Kept
 * as one params object (rather than positional arguments) so the many optional/nullable pieces
 * are self-documenting at every call site, including in tests. */
export interface VendorRegistrationInputs {
  /** The resolved main carrier record (never null by the time this runs - client.ts raises
   * FmcsaNotFoundError before calling this when the main lookup itself comes back empty). */
  readonly carrier: RawRecord;
  /** The unwrapped /authority response, or null when that call came back 404 ("no authority
   * data on file" - not a failure of the whole lookup). */
  readonly authority: RawRecord | null;
  /** The unwrapped /cargo-carried entries. Empty both when the call 404'd and when it
   * succeeded with no entries - `cargoDataAvailable` is what tells those two apart. */
  readonly cargoEntries: readonly unknown[];
  /** False only when the /cargo-carried call itself 404'd. */
  readonly cargoDataAvailable: boolean;
  /** This lookup's own timestamp (an ISO-8601 instant with millisecond precision), supplied by
   * the caller rather than read from `Date.now()` here so this function stays pure and
   * deterministic for tests. */
  readonly checkedAt: string;
}

/** Maps one resolved lookup (a carrier record plus its authority and cargo-carried data) to a
 * VendorRegistration. Pure and total: every field defaults safely rather than throwing when
 * upstream omits or malforms something, since a registration lookup that is slightly
 * incomplete is far more useful to the caller than one that failed outright. */
export function buildVendorRegistration(inputs: VendorRegistrationInputs): VendorRegistration {
  const { carrier, authority, cargoEntries, cargoDataAvailable, checkedAt } = inputs;

  const dotNumberRaw = carrier.dotNumber;
  const usdot =
    typeof dotNumberRaw === "number"
      ? String(dotNumberRaw)
      : (firstNonEmptyString(dotNumberRaw) ?? "");

  const mcNumberRaw = carrier.mcNumber;
  const mcNumberText =
    typeof mcNumberRaw === "number" ? String(mcNumberRaw) : firstNonEmptyString(mcNumberRaw);
  const mcNumbers = mcNumberText ? [mcNumberText] : [];

  // Official docs use `allowToOperate`; a secondary-sourced client shape uses `allowedToOperate`
  // - accepted under either spelling (module note above), defaulting to false (not operating)
  // when neither is present or parseable, since that is the safer misreading for a feature whose
  // whole point is flagging movers the user should be cautious of.
  const allowedToOperate =
    parseYesNo(carrier.allowToOperate) ?? parseYesNo(carrier.allowedToOperate) ?? false;
  const outOfService = parseYesNo(carrier.outOfService) ?? false;
  // Fix round 1 (correctness item 3): a parsed date is only meaningful alongside an actual
  // out-of-service order. An upstream record with a stale/leftover outOfServiceDate but
  // outOfService "N" (order lifted, or never set) must not resurface that date -
  // schemas/common/VendorRegistration.schema.json's own description: "Null when the carrier is
  // not out of service", not "null unless some date happens to be present".
  const outOfServiceOn = outOfService ? parseFmcsaDate(carrier.outOfServiceDate) : null;

  const operatingStatus: VendorRegistrationOperatingStatus = outOfService
    ? "out_of_service"
    : allowedToOperate
      ? "active"
      : "not_authorized";

  return {
    source: "fmcsa_qcmobile",
    usdot,
    legalName: firstNonEmptyString(carrier.legalName) ?? "",
    dbaName: firstNonEmptyString(carrier.dbaName),
    mcNumbers,
    allowedToOperate,
    operatingStatus,
    authorities: buildAuthorities(authority),
    householdGoods: mapHouseholdGoods(cargoEntries, cargoDataAvailable),
    outOfServiceOn,
    // Not on the official element list (module note above) - best-effort, passed through
    // verbatim rather than mapped to an enum, since its real vocabulary is unconfirmed.
    safetyRating: firstNonEmptyString(carrier.safetyRating),
    checkedAt,
  };
}
