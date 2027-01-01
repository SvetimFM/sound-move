/** Replies recorded from data.transportation.gov on 2026-12-31, with the columns this source asks
 * for. No network here. */
import { validate } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import { FmcsaNotFoundError, FmcsaUpstreamError } from "../src/errors";
import { CENSUS_COLUMNS, FmcsaOpenData, parseOpenDataDate } from "../src/open-data";

const ALLIED = {
  dot_number: "76235",
  status_code: "A",
  legal_name: "ALLIED VAN LINES INC",
  phone: "2604292511",
  phy_city: "FORT WAYNE",
  phy_state: "IN",
  power_units: "1056",
  add_date: "19740601",
  safety_rating: "S",
  crgo_genfreight: "X",
  crgo_household: "X",
};
const ALLIED_AUTHORITY = [
  {
    docket_number: "MC015735",
    dot_number: "00076235",
    common_stat: "A",
    contract_stat: "A",
    broker_stat: "A",
    common_app_pend: "N",
    contract_app_pend: "N",
    broker_app_pend: "N",
    hhg_chk: "Y",
    bipd_file: "05000",
  },
  {
    docket_number: "FF009490",
    dot_number: "00076235",
    common_stat: "N",
    contract_stat: "A",
    broker_stat: "N",
    hhg_chk: "N",
    bipd_file: "01500",
  },
];
// An active USDOT number with an order out against it.
const STOPPED = {
  dot_number: "4501738",
  status_code: "A",
  legal_name: "VISIONARY ARTS LOGISTICS LLC",
  phone: "4699185267",
  phy_city: "DALLAS",
  phy_state: "TX",
  power_units: "1",
  add_date: "20251202",
};
const ORDER = { dot_number: "4501738", oos_date: "2026-12-29" };

type Reply = unknown[] | { status: number } | "network-error" | "hang" | string;
function source(tables: { census?: Reply; authority?: Reply; orders?: Reply }, more = {}) {
  const calls: URL[] = [];
  const fetchImpl = (async (input: unknown, init?: RequestInit) => {
    const url = new URL(String(input));
    calls.push(url);
    const table = url.pathname.includes("az4n-8mr2")
      ? "census"
      : url.pathname.includes("6eyk-hxee")
        ? "authority"
        : "orders";
    const reply = tables[table] ?? [];
    if (reply === "network-error") throw new TypeError("fetch failed: secret detail");
    if (reply === "hang") {
      return new Promise<Response>((_, reject) => {
        init?.signal?.addEventListener("abort", () => reject(new DOMException("x", "AbortError")));
      });
    }
    if (typeof reply === "string") return new Response(reply, { status: 200 });
    if (!Array.isArray(reply)) return new Response("no", { status: reply.status });
    return new Response(JSON.stringify(reply), { status: 200 });
  }) as typeof fetch;
  return { client: new FmcsaOpenData({ fetchImpl, requestTimeoutMs: 30, ...more }), calls };
}

describe("FmcsaOpenData.record", () => {
  it("reads who a mover is from the three tables", async () => {
    const { client } = source({ census: [ALLIED], authority: ALLIED_AUTHORITY });
    const record = await client.record("76235");
    expect(validate("MoverRecord", record).valid).toBe(true);
    expect(record).toMatchObject({
      usdot: "76235",
      legalName: "ALLIED VAN LINES INC",
      active: true,
      role: "both",
      householdGoods: true,
      insuranceOnFile: true,
      phone: "2604292511",
      city: "Fort Wayne, IN",
      powerUnits: 1056,
      registeredOn: "1974-06-01",
    });
  });

  it("never asks for an officer, an email address or a street", async () => {
    const { client, calls } = source({ census: [ALLIED] });
    await client.record("76235");
    expect(calls).toHaveLength(3);
    for (const url of calls) {
      expect(url.searchParams.get("$select")).toBeTruthy();
      expect(decodeURIComponent(url.search)).not.toMatch(/officer|email|street|fax|mailing/);
    }
    expect(CENSUS_COLUMNS).not.toContain("company_officer_1");
  });

  it("leaves out an officer or an address that comes back anyway", async () => {
    const more = { ...ALLIED, company_officer_1: "PAT EXAMPLE", email_address: "pat@example.com" };
    const { client } = source({ census: [more], authority: ALLIED_AUTHORITY });
    const said = JSON.stringify([
      await client.record("76235"),
      await client.lookup({ usdot: "76235", mcNumber: null }),
    ]);
    expect(said).not.toMatch(/PAT EXAMPLE|pat@example/);
  });

  it("is not active while an out-of-service order stands, and is once it was rescinded", async () => {
    const standing = source({ census: [STOPPED], orders: [ORDER] });
    expect((await standing.client.record("4501738")).active).toBe(false);
    const over = source({ census: [STOPPED], orders: [{ ...ORDER, rescind_date: "2026-12-30" }] });
    expect((await over.client.record("4501738")).active).toBe(true);
  });

  it("goes by the authority for household goods, not by what a company says it carries", async () => {
    const saysSo = source({ census: [ALLIED], authority: [{ ...ALLIED_AUTHORITY[1] }] });
    expect((await saysSo.client.record("76235")).householdGoods).toBe(false);
    const inactive = { ...ALLIED_AUTHORITY[0], common_stat: "I", contract_stat: "N" };
    const lapsed = source({ census: [ALLIED], authority: [inactive] });
    expect((await lapsed.client.record("76235")).householdGoods).toBe(false);
    const none = source({ census: [ALLIED], authority: [] });
    expect((await none.client.record("76235")).householdGoods).toBeNull();
  });

  it("has no phone number when the record has half of one, and no name that is a number", async () => {
    const { client } = source({ census: [{ ...ALLIED, phone: "429251", dba_name: "4252510911" }] });
    expect(await client.record("76235")).toMatchObject({ phone: null, dbaName: null });
  });
});

describe("FmcsaOpenData - not found and not reachable are two answers", () => {
  it("says not found when FMCSA has no row, and remembers it", async () => {
    const { client, calls } = source({ census: [] });
    await expect(client.record("9999999")).rejects.toBeInstanceOf(FmcsaNotFoundError);
    await expect(client.record("9999999")).rejects.toBeInstanceOf(FmcsaNotFoundError);
    expect(calls).toHaveLength(3);
  });

  it.each([
    ["a server error", { status: 503 }, true],
    ["too many requests", { status: 429 }, true],
    ["a refusal", { status: 403 }, false],
    ["no network", "network-error", true],
    ["no answer in time", "hang", true],
    ["something that isn't JSON", "<html>", false],
    ["something that isn't a list", '{"error":true}', false],
    ["a reply that is too long", `["${"x".repeat(70_000)}"]`, false],
  ] as const)("says unavailable after %s", async (_name, reply, retryable) => {
    const { client } = source({ census: reply as Reply });
    const error = await client.record("76235").catch((e: unknown) => e);
    expect(error).toBeInstanceOf(FmcsaUpstreamError);
    expect((error as FmcsaUpstreamError).retryable).toBe(retryable);
    expect((error as Error).message).not.toMatch(/secret detail|https?:|76235/);
  });

  it("does not guess when only the out-of-service table is down", async () => {
    const { client } = source({ census: [ALLIED], orders: { status: 500 } });
    await expect(client.record("76235")).rejects.toBeInstanceOf(FmcsaUpstreamError);
  });

  it("refuses an answer about another number", async () => {
    const { client } = source({ census: [{ ...ALLIED, dot_number: "11" }] });
    await expect(client.record("76235")).rejects.toBeInstanceOf(FmcsaUpstreamError);
  });

  it("stops asking when the minute's budget is gone", async () => {
    const { client, calls } = source({ census: [ALLIED] }, { maxUpstreamGetsPerMinute: 3 });
    await client.record("76235");
    await expect(client.record("4501738")).rejects.toMatchObject({ retryable: true });
    expect(calls).toHaveLength(3);
  });
});

describe("FmcsaOpenData.lookup", () => {
  it("answers what POST /v1/lookups/fmcsa answers, and finds a mover by MC number too", async () => {
    const { client } = source({ census: [ALLIED], authority: ALLIED_AUTHORITY });
    const byMc = await client.lookup({ usdot: null, mcNumber: "15735" });
    expect(validate("VendorRegistration", byMc).valid).toBe(true);
    expect(byMc).toMatchObject({
      source: "fmcsa_open_data",
      usdot: "76235",
      mcNumbers: ["15735"],
      operatingStatus: "active",
      householdGoods: true,
      safetyRating: "Satisfactory",
    });
    expect(byMc.authorities.map((a) => a.status)).toEqual(["active", "active", "active"]);
  });

  it("puts an out-of-service order first", async () => {
    const { client } = source({ census: [STOPPED], orders: [ORDER] });
    expect(await client.lookup({ usdot: "4501738", mcNumber: null })).toMatchObject({
      operatingStatus: "out_of_service",
      allowedToOperate: false,
      outOfServiceOn: "2026-12-29",
      householdGoods: null,
    });
  });

  it("asks once and answers from memory after that", async () => {
    const { client, calls } = source({ census: [ALLIED], authority: ALLIED_AUTHORITY });
    await client.record("76235");
    await client.lookup({ usdot: "076235", mcNumber: null });
    expect(calls).toHaveLength(3);
  });
});

it("reads both ways the tables write a date, and nothing else", () => {
  expect(parseOpenDataDate("20140311")).toBe("2014-03-11");
  expect(parseOpenDataDate("2026-12-29")).toBe("2026-12-29");
  expect(parseOpenDataDate("20140231")).toBeNull();
  expect(parseOpenDataDate("yesterday")).toBeNull();
});
