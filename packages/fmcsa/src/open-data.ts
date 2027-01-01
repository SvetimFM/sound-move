/**
 * FMCSA's own open data on data.transportation.gov, as a second source beside QCMobile
 * (client.ts). It needs no key, so mover lookup works in a release without FMCSA_WEB_KEY.
 *
 * Three public tables, read on 2026-12-31 (docs/architecture/mover-check.md has the field notes):
 * - the company census (az4n-8mr2), one row per USDOT number;
 * - operating authority (6eyk-hxee), one row per docket, USDOT padded to eight digits. This is
 *   where "authorized for household goods" is, in `hhg_chk`, beside whether that authority is
 *   active. The census only says what a company told FMCSA it carries;
 * - out-of-service orders (p2mt-9ige). An order without a `rescind_date` is in effect.
 *
 * Every request names the columns it wants. The census also has officers' names and email
 * addresses, and those are never asked for.
 */
import type {
  FmcsaLookupInput,
  MoverRecord,
  VendorRegistration,
  VendorRegistrationAuthority,
  VendorRegistrationAuthorityStatus,
} from "@homer/contracts";
import { validate } from "@homer/contracts";
import { LruCache } from "./cache";
import { FmcsaNotFoundError, FmcsaUpstreamError } from "./errors";
import type { RawRecord } from "./mapping";
import { discardBody, readCappedJson, roundDownToHour } from "./transport";

const DEFAULT_BASE_URL = "https://data.transportation.gov/resource";
const CENSUS = "az4n-8mr2";
const AUTHORITY = "6eyk-hxee";
const OUT_OF_SERVICE = "p2mt-9ige";

const DEFAULT_REQUEST_TIMEOUT_MS = 6_000;
const DEFAULT_MAX_CACHE_ENTRIES = 1_000;
const DEFAULT_CACHE_TTL_MS = 24 * 60 * 60 * 1000;
const DEFAULT_NOT_FOUND_CACHE_TTL_MS = 10 * 60 * 1000;
// A census row with these columns is about 1 KB, and the busiest carrier has a few dozen dockets.
const DEFAULT_MAX_RESPONSE_BYTES = 64 * 1024;
const DEFAULT_MAX_UPSTREAM_GETS_PER_MINUTE = 60;
const BUDGET_WINDOW_MS = 60_000;
const MAX_ROWS = 50;

const CARGO_COLUMNS = [
  "genfreight",
  "household",
  "metalsheet",
  "motoveh",
  "drivetow",
  "logpole",
  "bldgmat",
  "mobilehome",
  "machlrg",
  "produce",
  "liqgas",
  "intermodal",
  "passengers",
  "oilfield",
  "livestock",
  "grainfeed",
  "coalcoke",
  "meat",
  "garbage",
  "usmail",
  "chem",
  "drybulk",
  "coldfood",
  "beverages",
  "paperprod",
  "utility",
  "farmsupp",
  "construct",
  "waterwell",
  "cargoothr",
].map((name) => `crgo_${name}`);
/** The only census columns that are ever requested. No officer, email, fax or street. */
export const CENSUS_COLUMNS: readonly string[] = [
  "dot_number",
  "status_code",
  "legal_name",
  "dba_name",
  "phone",
  "phy_city",
  "phy_state",
  "power_units",
  "add_date",
  "safety_rating",
  ...CARGO_COLUMNS,
];
const AUTHORITY_COLUMNS = [
  "docket_number",
  "dot_number",
  "common_stat",
  "contract_stat",
  "broker_stat",
  "common_app_pend",
  "contract_app_pend",
  "broker_app_pend",
  "hhg_chk",
  "bipd_file",
];
const OUT_OF_SERVICE_COLUMNS = ["dot_number", "oos_date", "rescind_date"];

export interface FmcsaOpenDataOptions {
  readonly baseUrl?: string;
  readonly fetchImpl?: typeof fetch;
  readonly now?: () => number;
  readonly requestTimeoutMs?: number;
  readonly maxCacheEntries?: number;
  readonly cacheTtlMs?: number;
  readonly notFoundCacheTtlMs?: number;
  readonly maxResponseBytes?: number;
  readonly maxUpstreamGetsPerMinute?: number;
}

/** What POST /v1/lookups/fmcsa needs of a source. FmcsaClient and FmcsaOpenData both have it. */
export interface RegistrationSource {
  lookup(
    input: FmcsaLookupInput,
    signal?: AbortSignal,
    onUnrecognizedShape?: (fields: readonly string[]) => void,
  ): Promise<VendorRegistration>;
}

interface Rows {
  readonly census: RawRecord;
  readonly authority: readonly RawRecord[];
  readonly outOfServiceOn: string | null;
  readonly checkedAt: string;
}

function text(value: unknown): string | null {
  return typeof value === "string" && value.trim().length > 0 ? value.trim().slice(0, 500) : null;
}

/** Another name to go by. Some records have a phone number in this column, and that's no name. */
function tradeName(value: unknown): string | null {
  const name = text(value);
  return name && /\p{L}/u.test(name) ? name : null;
}

/** `20140311` or `2014-03-11` as a calendar date, or null for anything that isn't one. */
export function parseOpenDataDate(value: unknown): string | null {
  const match = /^([0-9]{4})-?([0-9]{2})-?([0-9]{2})(?:T.*)?$/.exec(text(value) ?? "");
  if (!match) return null;
  const on = `${match[1]}-${match[2]}-${match[3]}`;
  const date = new Date(`${on}T00:00:00.000Z`);
  return Number.isNaN(date.getTime()) || date.toISOString().slice(0, 10) !== on ? null : on;
}

/** Ten digits, or null. A number that isn't a whole US number is no number to suggest calling. */
function officePhone(value: unknown): string | null {
  const digits = (text(value) ?? "").replace(/[^0-9]/g, "").replace(/^1(?=[0-9]{10}$)/, "");
  return /^[2-9][0-9]{9}$/.test(digits) ? digits : null;
}

function cityAndState(row: RawRecord): string | null {
  const city = text(row.phy_city);
  const state = text(row.phy_state);
  if (!city) return null;
  const name = city.toLowerCase().replace(/(^|[\s.'-])([a-z])/g, (all) => all.toUpperCase());
  return (state ? `${name}, ${state}` : name).slice(0, 200);
}

function count(value: unknown): number | null {
  const digits = text(value);
  if (!digits || !/^[0-9]{1,7}$/.test(digits)) return null;
  return Number(digits) <= 1_000_000 ? Number(digits) : null;
}

const active = (row: RawRecord, kind: "common" | "contract" | "broker"): boolean =>
  text(row[`${kind}_stat`]) === "A";
const carries = (row: RawRecord): boolean => active(row, "common") || active(row, "contract");

function authorityStatus(
  rows: readonly RawRecord[],
  kind: "common" | "contract" | "broker",
): VendorRegistrationAuthorityStatus {
  const seen = rows.map((row) => text(row[`${kind}_stat`]));
  if (seen.includes("A")) return "active";
  if (rows.some((row) => text(row[`${kind}_app_pend`]) === "Y")) return "pending";
  if (seen.includes("I")) return "inactive";
  return seen.every((status) => status === "N" || status === null) ? "none" : "unknown";
}

/** Whether it may carry household goods: an active carrier authority that covers them. Null when
 * FMCSA has no authority on file for it at all, which is so for movers that stay in one state. */
function authorizedForHouseholdGoods(rows: readonly RawRecord[]): boolean | null {
  if (rows.length === 0) return null;
  return rows.some((row) => text(row.hhg_chk) === "Y" && carries(row));
}

function insuranceOnFile(rows: readonly RawRecord[]): boolean | null {
  const filed = rows.map((row) => text(row.bipd_file)).filter((v) => v && /^[0-9]+$/.test(v));
  return filed.length === 0 ? null : filed.some((amount) => Number(amount) > 0);
}

function role(rows: readonly RawRecord[]): MoverRecord["role"] {
  const carrier = rows.some(carries);
  const broker = rows.some((row) => active(row, "broker"));
  if (carrier && broker) return "both";
  return carrier ? "carrier" : broker ? "broker" : "none";
}

const SAFETY_RATINGS: Readonly<Record<string, string>> = {
  S: "Satisfactory",
  C: "Conditional",
  U: "Unsatisfactory",
};

function toMoverRecord({ census, authority, outOfServiceOn, checkedAt }: Rows): MoverRecord {
  return {
    usdot: String(Number(text(census.dot_number))),
    legalName: text(census.legal_name) ?? "",
    dbaName: tradeName(census.dba_name),
    active: text(census.status_code) === "A" && outOfServiceOn === null,
    role: role(authority),
    householdGoods: authorizedForHouseholdGoods(authority),
    insuranceOnFile: insuranceOnFile(authority),
    phone: officePhone(census.phone),
    city: cityAndState(census),
    powerUnits: count(census.power_units),
    registeredOn: parseOpenDataDate(census.add_date),
    checkedAt,
  };
}

function toRegistration(rows: Rows): VendorRegistration {
  const { census, authority, outOfServiceOn, checkedAt } = rows;
  const allowed = text(census.status_code) === "A" && outOfServiceOn === null;
  const kinds: readonly ["common" | "contract" | "broker", VendorRegistrationAuthority["kind"]][] =
    [
      ["common", "carrier_common"],
      ["contract", "carrier_contract"],
      ["broker", "broker"],
    ];
  const dockets = authority
    .map((row) => /^MC0*([0-9]{1,8})$/.exec(text(row.docket_number) ?? "")?.[1])
    .filter((docket): docket is string => docket !== undefined);
  const rating = text(census.safety_rating);
  return {
    source: "fmcsa_open_data",
    usdot: String(Number(text(census.dot_number))),
    legalName: text(census.legal_name) ?? "",
    dbaName: tradeName(census.dba_name),
    mcNumbers: [...new Set(dockets)],
    allowedToOperate: allowed,
    operatingStatus: outOfServiceOn ? "out_of_service" : allowed ? "active" : "not_authorized",
    authorities: kinds.map(([column, kind]) => ({
      kind,
      status: authorityStatus(authority, column),
    })),
    // The cargo a company told FMCSA it carries. No cargo at all means nobody said.
    householdGoods: CARGO_COLUMNS.some((column) => text(census[column]) !== null)
      ? text(census.crgo_household) === "X"
      : null,
    outOfServiceOn,
    safetyRating: rating ? (SAFETY_RATINGS[rating] ?? null) : null,
    checkedAt,
  };
}

export class FmcsaOpenData implements RegistrationSource {
  private readonly options: FmcsaOpenDataOptions;
  private readonly now: () => number;
  private readonly cache: LruCache<string, Rows>;
  private readonly notFound: LruCache<string, true>;
  private budgetLeft: number;
  private budgetResetAt: number;

  constructor(options: FmcsaOpenDataOptions = {}) {
    this.options = options;
    this.now = options.now ?? Date.now;
    const maxEntries = options.maxCacheEntries ?? DEFAULT_MAX_CACHE_ENTRIES;
    this.cache = new LruCache({
      maxEntries,
      ttlMs: options.cacheTtlMs ?? DEFAULT_CACHE_TTL_MS,
      now: this.now,
    });
    this.notFound = new LruCache({
      maxEntries,
      ttlMs: options.notFoundCacheTtlMs ?? DEFAULT_NOT_FOUND_CACHE_TTL_MS,
      now: this.now,
    });
    this.budgetLeft = options.maxUpstreamGetsPerMinute ?? DEFAULT_MAX_UPSTREAM_GETS_PER_MINUTE;
    this.budgetResetAt = this.now() + BUDGET_WINDOW_MS;
  }

  /** The record a mover check shows. Throws FmcsaNotFoundError when FMCSA has no such number and
   * FmcsaUpstreamError when it can't be asked, so a caller never mixes the two up. */
  async record(usdot: string, signal?: AbortSignal): Promise<MoverRecord> {
    return this.checked<MoverRecord>("MoverRecord", toMoverRecord(await this.rows(usdot, signal)));
  }

  async lookup(
    input: FmcsaLookupInput,
    signal?: AbortSignal,
    onUnrecognizedShape?: (fields: readonly string[]) => void,
  ): Promise<VendorRegistration> {
    const usdot = input.usdot ?? (await this.usdotForDocket(input.mcNumber as string, signal));
    const registration = this.checked<VendorRegistration>(
      "VendorRegistration",
      toRegistration(await this.rows(usdot, signal)),
    );
    if (registration.authorities.some((authority) => authority.status === "unknown")) {
      onUnrecognizedShape?.(["authorityStatus"]);
    }
    return registration;
  }

  private checked<T>(schema: string, value: T): T {
    if (validate<T>(schema, value).valid) return value;
    throw new FmcsaUpstreamError("fmcsa open data did not fit Homer's own contract", false);
  }

  private async usdotForDocket(mcNumber: string, signal?: AbortSignal): Promise<string> {
    if (!/^[0-9]{1,8}$/.test(mcNumber)) throw new FmcsaNotFoundError();
    const key = `mc:${Number(mcNumber)}`;
    if (this.notFound.get(key)) throw new FmcsaNotFoundError();
    const docket = `MC${String(Number(mcNumber)).padStart(6, "0")}`;
    const rows = await this.get(AUTHORITY, { docket_number: docket }, ["dot_number"], signal);
    const usdot = text(rows[0]?.dot_number);
    if (usdot && /^[0-9]{1,8}$/.test(usdot) && Number(usdot) > 0) return String(Number(usdot));
    this.notFound.set(key, true);
    throw new FmcsaNotFoundError();
  }

  private async rows(usdot: string, signal?: AbortSignal): Promise<Rows> {
    // A leading zero is only padding. A number that can't be one never reaches a URL.
    if (!/^[0-9]{1,8}$/.test(usdot) || Number(usdot) === 0) throw new FmcsaNotFoundError();
    const number = String(Number(usdot));
    const cached = this.cache.get(number);
    if (cached) return cached;
    if (this.notFound.get(number)) throw new FmcsaNotFoundError();

    const [census, authority, orders] = await Promise.all([
      this.get(CENSUS, { dot_number: number }, CENSUS_COLUMNS, signal),
      this.get(AUTHORITY, { dot_number: number.padStart(8, "0") }, AUTHORITY_COLUMNS, signal),
      this.get(OUT_OF_SERVICE, { dot_number: number }, OUT_OF_SERVICE_COLUMNS, signal),
    ]);
    const company = census[0];
    if (!company) {
      this.notFound.set(number, true);
      throw new FmcsaNotFoundError();
    }
    // An answer about somebody else is worse than none.
    const other = [...census, ...authority, ...orders].some(
      (row) => Number(text(row.dot_number)) !== Number(number),
    );
    if (other) throw new FmcsaUpstreamError("fmcsa open data answered for another number", false);
    const standing = orders.filter((order) => text(order.rescind_date) === null);
    const checkedAt = new Date(roundDownToHour(this.now())).toISOString();
    const dates = standing
      .map((order) => parseOpenDataDate(order.oos_date))
      .filter(Boolean)
      .sort();
    if (standing.length > 0 && dates.length === 0) {
      throw new FmcsaUpstreamError(
        "fmcsa open data had an out-of-service order without a date",
        false,
      );
    }
    const rows: Rows = {
      census: company,
      authority,
      outOfServiceOn: dates.at(-1) ?? null,
      checkedAt,
    };
    this.cache.set(number, rows);
    return rows;
  }

  private spend(): void {
    const nowMs = this.now();
    if (nowMs >= this.budgetResetAt) {
      this.budgetLeft =
        this.options.maxUpstreamGetsPerMinute ?? DEFAULT_MAX_UPSTREAM_GETS_PER_MINUTE;
      this.budgetResetAt = nowMs + BUDGET_WINDOW_MS;
    }
    if (this.budgetLeft <= 0) {
      throw new FmcsaUpstreamError("fmcsa open data budget exhausted for this instance", true);
    }
    this.budgetLeft -= 1;
  }

  /** One table, one try and one more after a failure that may pass. */
  private async get(
    table: string,
    where: Readonly<Record<string, string>>,
    columns: readonly string[],
    signal: AbortSignal | undefined,
  ): Promise<readonly RawRecord[]> {
    const query = new URLSearchParams({
      ...where,
      $select: columns.join(","),
      $limit: String(MAX_ROWS),
    });
    const url = `${this.options.baseUrl ?? DEFAULT_BASE_URL}/${table}.json?${query}`;
    for (let attempt = 0; ; attempt += 1) {
      this.spend();
      try {
        return await this.once(url, signal);
      } catch (error) {
        const again = error instanceof FmcsaUpstreamError && error.retryable && attempt === 0;
        if (!again || signal?.aborted) throw error;
      }
    }
  }

  private async once(url: string, signal: AbortSignal | undefined): Promise<readonly RawRecord[]> {
    const timeout = AbortSignal.timeout(
      this.options.requestTimeoutMs ?? DEFAULT_REQUEST_TIMEOUT_MS,
    );
    let response: Response;
    try {
      response = await (this.options.fetchImpl ?? fetch)(url, {
        method: "GET",
        redirect: "error",
        headers: { Accept: "application/json" },
        signal: signal ? AbortSignal.any([timeout, signal]) : timeout,
      });
    } catch {
      throw new FmcsaUpstreamError("fmcsa open data request failed (network or timeout)", true);
    }
    if (response.status !== 200) {
      await discardBody(response);
      throw new FmcsaUpstreamError(
        `fmcsa open data answered with status ${response.status}`,
        response.status === 429 || response.status >= 500,
      );
    }
    const body = await readCappedJson(
      response,
      this.options.maxResponseBytes ?? DEFAULT_MAX_RESPONSE_BYTES,
    );
    const isRow = (row: unknown): row is RawRecord =>
      typeof row === "object" && row !== null && !Array.isArray(row);
    if (!Array.isArray(body) || !body.every(isRow)) {
      throw new FmcsaUpstreamError("fmcsa open data did not answer with a list of rows", false);
    }
    return body;
  }
}
