import { describe, expect, it } from "vitest";
import {
  buildVendorRegistration,
  isHouseholdGoodsShapeUnrecognized,
  mapAuthorityStatus,
  mapHouseholdGoods,
  parseFmcsaDate,
  parseYesNo,
  unwrapCarrierRecord,
  unwrapEntryList,
} from "../src/mapping";
import {
  RAW_AUTHORITY_ALL_INACTIVE,
  RAW_AUTHORITY_BROKER_ONLY,
  RAW_AUTHORITY_CARRIER_AND_BROKER,
  RAW_AUTHORITY_CARRIER_ONLY,
  RAW_CARGO_WITH_HOUSEHOLD_GOODS,
  RAW_CARGO_WITHOUT_HOUSEHOLD_GOODS,
  RAW_CARRIER_ACTIVE,
  RAW_CARRIER_BROKER,
  RAW_CARRIER_NOT_AUTHORIZED,
  RAW_CARRIER_OUT_OF_SERVICE,
} from "./raw-fixtures";

const CHECKED_AT = "2026-10-09T12:00:00.000Z";

describe("buildVendorRegistration - carrier/broker authority combinations", () => {
  it("maps a carrier-only registration: common authority active, contract and broker none", () => {
    const result = buildVendorRegistration({
      carrier: RAW_CARRIER_ACTIVE,
      authority: RAW_AUTHORITY_CARRIER_ONLY,
      cargoEntries: RAW_CARGO_WITH_HOUSEHOLD_GOODS,
      cargoDataAvailable: true,
      checkedAt: CHECKED_AT,
    });

    expect(result.source).toBe("fmcsa_qcmobile");
    expect(result.usdot).toBe("44110");
    expect(result.legalName).toBe("GREYHOUND LINES INC");
    expect(result.dbaName).toBeNull();
    expect(result.mcNumbers).toEqual(["1515"]);
    expect(result.allowedToOperate).toBe(true);
    expect(result.operatingStatus).toBe("active");
    expect(result.authorities).toEqual([
      { kind: "carrier_common", status: "active" },
      { kind: "carrier_contract", status: "none" },
      { kind: "broker", status: "none" },
    ]);
    expect(result.householdGoods).toBe(true);
    expect(result.outOfServiceOn).toBeNull();
    expect(result.safetyRating).toBe("Satisfactory");
    expect(result.checkedAt).toBe(CHECKED_AT);
  });

  it("maps a broker-only registration: broker authority active, common and contract none", () => {
    const result = buildVendorRegistration({
      carrier: RAW_CARRIER_BROKER,
      authority: RAW_AUTHORITY_BROKER_ONLY,
      cargoEntries: [],
      cargoDataAvailable: false,
      checkedAt: CHECKED_AT,
    });

    expect(result.dbaName).toBe("SUNSET MOVING");
    expect(result.authorities).toEqual([
      { kind: "carrier_common", status: "none" },
      { kind: "carrier_contract", status: "none" },
      { kind: "broker", status: "active" },
    ]);
    expect(result.safetyRating).toBeNull();
  });

  it("maps a carrier-plus-broker registration: both common and broker authority active", () => {
    const result = buildVendorRegistration({
      carrier: RAW_CARRIER_ACTIVE,
      authority: RAW_AUTHORITY_CARRIER_AND_BROKER,
      cargoEntries: RAW_CARGO_WITH_HOUSEHOLD_GOODS,
      cargoDataAvailable: true,
      checkedAt: CHECKED_AT,
    });

    expect(result.authorities).toEqual([
      { kind: "carrier_common", status: "active" },
      { kind: "carrier_contract", status: "none" },
      { kind: "broker", status: "active" },
    ]);
  });

  it("maps a not-authorized registration: allowedToOperate false, every authority inactive", () => {
    const result = buildVendorRegistration({
      carrier: RAW_CARRIER_NOT_AUTHORIZED,
      authority: RAW_AUTHORITY_ALL_INACTIVE,
      cargoEntries: [],
      cargoDataAvailable: false,
      checkedAt: CHECKED_AT,
    });

    expect(result.allowedToOperate).toBe(false);
    expect(result.operatingStatus).toBe("not_authorized");
    expect(result.authorities.every((a) => a.status === "inactive")).toBe(true);
    expect(result.mcNumbers).toEqual([]); // RAW_CARRIER_NOT_AUTHORIZED.mcNumber is null
  });

  it("maps an out-of-service registration: operatingStatus out_of_service, date parsed to ISO", () => {
    const result = buildVendorRegistration({
      carrier: RAW_CARRIER_OUT_OF_SERVICE,
      authority: null,
      cargoEntries: [],
      cargoDataAvailable: false,
      checkedAt: CHECKED_AT,
    });

    expect(result.operatingStatus).toBe("out_of_service");
    expect(result.outOfServiceOn).toBe("2026-03-15");
    // Out of service takes priority over "not authorized" even though allowToOperate is also "N".
    expect(result.allowedToOperate).toBe(false);
  });

  it("fix round 1, item 3: never sets outOfServiceOn when outOfService is not true, even if outOfServiceDate parses", () => {
    const result = buildVendorRegistration({
      carrier: {
        ...RAW_CARRIER_ACTIVE, // outOfService: "N"
        outOfServiceDate: "3/15/2026", // a stale/leftover date that must never surface
      },
      authority: RAW_AUTHORITY_CARRIER_ONLY,
      cargoEntries: [],
      cargoDataAvailable: false,
      checkedAt: CHECKED_AT,
    });

    expect(result.outOfServiceOn).toBeNull();
  });

  it("fix round 1, item 3: also leaves outOfServiceOn null when outOfService is missing entirely", () => {
    const result = buildVendorRegistration({
      carrier: { dotNumber: 1, legalName: "X", outOfServiceDate: "3/15/2026" },
      authority: null,
      cargoEntries: [],
      cargoDataAvailable: false,
      checkedAt: CHECKED_AT,
    });

    expect(result.outOfServiceOn).toBeNull();
  });
});

describe("buildVendorRegistration - household goods yes/no/unknown", () => {
  const base = {
    carrier: RAW_CARRIER_ACTIVE,
    authority: RAW_AUTHORITY_CARRIER_ONLY,
    checkedAt: CHECKED_AT,
  };

  it("is true when a cargo-carried entry mentions household goods", () => {
    const result = buildVendorRegistration({
      ...base,
      cargoEntries: RAW_CARGO_WITH_HOUSEHOLD_GOODS,
      cargoDataAvailable: true,
    });
    expect(result.householdGoods).toBe(true);
  });

  it("is false when cargo-carried data exists but names no household-goods entry", () => {
    const result = buildVendorRegistration({
      ...base,
      cargoEntries: RAW_CARGO_WITHOUT_HOUSEHOLD_GOODS,
      cargoDataAvailable: true,
    });
    expect(result.householdGoods).toBe(false);
  });

  it("is null (unknown) when the cargo-carried call itself had no data on file (a 404)", () => {
    const result = buildVendorRegistration({
      ...base,
      cargoEntries: [],
      cargoDataAvailable: false,
    });
    expect(result.householdGoods).toBeNull();
  });

  it("mapHouseholdGoods matches case-insensitively and ignores unrelated cargo classes", () => {
    expect(mapHouseholdGoods([{ cargoClassDesc: "household goods" }], true)).toBe(true);
    expect(mapHouseholdGoods([{ cargoClassDesc: "HOUSEHOLD GOODS" }], true)).toBe(true);
    expect(mapHouseholdGoods([{ cargoClassDesc: "Building Materials" }], true)).toBe(false);
    expect(mapHouseholdGoods([], true)).toBe(false);
    expect(mapHouseholdGoods([], false)).toBeNull();
  });

  it("fix round 1, item 2: is null (unknown), not false, when entries exist but none have a parseable description", () => {
    const result = buildVendorRegistration({
      ...base,
      cargoEntries: [{ someOtherField: "x" }, { anotherField: "y" }],
      cargoDataAvailable: true,
    });
    expect(result.householdGoods).toBeNull();
  });

  it("mapHouseholdGoods itself: null for that same unparseable-entries case, not false", () => {
    expect(mapHouseholdGoods([{ someOtherField: "x" }], true)).toBeNull();
  });
});

describe("isHouseholdGoodsShapeUnrecognized (fix round 1, item 2)", () => {
  it.each<[readonly unknown[], boolean, boolean]>([
    [[], true, false], // no data available
    [[], false, false], // no entries, but that's not "unrecognized" - see mapHouseholdGoods
    [[{ cargoClassDesc: "General Freight" }], true, false], // parsed fine
    [[{ cargoClassDesc: "General Freight" }, { someOtherField: "x" }], true, false], // at least one parsed
    [[{ someOtherField: "x" }], true, true], // entries exist, none parsed
    [[{ someOtherField: "x" }], false, false], // cargoDataAvailable false short-circuits first
  ])("(%j, %j) -> %j", (entries, available, expected) => {
    expect(isHouseholdGoodsShapeUnrecognized(entries, available)).toBe(expected);
  });
});

describe("buildVendorRegistration - defensive defaults", () => {
  it("defaults legalName to empty string and dbaName/mcNumbers/safetyRating sensibly when absent", () => {
    const result = buildVendorRegistration({
      carrier: { dotNumber: 1 },
      authority: null,
      cargoEntries: [],
      cargoDataAvailable: false,
      checkedAt: CHECKED_AT,
    });
    expect(result.legalName).toBe("");
    expect(result.dbaName).toBeNull();
    expect(result.mcNumbers).toEqual([]);
    expect(result.safetyRating).toBeNull();
    expect(result.allowedToOperate).toBe(false); // the documented safe default
    expect(result.operatingStatus).toBe("not_authorized");
  });

  it("accepts a string dotNumber as well as the documented numeric one", () => {
    const result = buildVendorRegistration({
      carrier: { dotNumber: "44110", legalName: "X" },
      authority: null,
      cargoEntries: [],
      cargoDataAvailable: false,
      checkedAt: CHECKED_AT,
    });
    expect(result.usdot).toBe("44110");
  });
});

describe("mapAuthorityStatus", () => {
  it.each([
    ["A", "active"],
    ["active", "active"],
    ["ACTIVE", "active"],
    // Fix round 1, item 1: Y/T are also active, mirroring the main carrier record's Y/N shape.
    ["Y", "active"],
    ["y", "active"],
    ["T", "active"],
    ["I", "inactive"],
    ["inactive", "inactive"],
    ["P", "pending"],
    ["pending", "pending"],
    ["N", "none"],
    ["F", "none"], // fix round 1, item 1
    ["", "none"], // blank - still genuinely "no record", not an unrecognized value
    [null, "none"],
    [undefined, "none"],
    [42, "none"],
    // Fix round 1, item 1: a non-empty string that matches no known vocabulary is "unknown", not
    // a silently-guessed "none" - this is the behavior change the regression tests below exercise
    // end to end. ("none" and "some-unrecognized-value" below used to map to "none" on 0d831f8.)
    ["none", "unknown"],
    ["some-unrecognized-value", "unknown"],
  ])("maps %j to %j", (input, expected) => {
    expect(mapAuthorityStatus(input)).toBe(expected);
  });
});

describe("parseYesNo", () => {
  it.each([
    ["Y", true],
    ["y", true],
    [" Y ", true],
    ["N", false],
    ["n", false],
    ["", null],
    [null, null],
    [undefined, null],
    ["maybe", null],
  ])("parses %j as %j", (input, expected) => {
    expect(parseYesNo(input)).toBe(expected);
  });
});

describe("parseFmcsaDate", () => {
  it("parses MM/DD/YYYY into ISO YYYY-MM-DD", () => {
    expect(parseFmcsaDate("03/15/2026")).toBe("2026-03-15");
  });

  it("parses a date with no leading zeros", () => {
    expect(parseFmcsaDate("3/15/2026")).toBe("2026-03-15");
  });

  it.each([
    [null, null],
    [undefined, null],
    ["", null],
    ["not-a-date", null],
    ["13/01/2026", null], // month out of range
    ["01/32/2026", null], // day out of range
    ["2026-03-15", null], // already-ISO input is not this function's job to accept
  ])("returns null for %j", (input, expected) => {
    expect(parseFmcsaDate(input)).toBe(expected);
  });
});

describe("unwrapCarrierRecord - envelope shapes (mapping.ts module note: unconfirmed, handled leniently)", () => {
  const inner = { dotNumber: 44110, legalName: "GREYHOUND LINES INC" };

  it("accepts a bare object", () => {
    expect(unwrapCarrierRecord(inner)).toEqual(inner);
  });

  it("accepts a bare array, taking the first element", () => {
    expect(unwrapCarrierRecord([inner])).toEqual(inner);
  });

  it("accepts a { content: [...] } envelope", () => {
    expect(unwrapCarrierRecord({ content: [inner], retrievalDate: "2026-10-09" })).toEqual(inner);
  });

  it("accepts a { content: [ { carrier: {...} } ] } envelope", () => {
    expect(unwrapCarrierRecord({ content: [{ carrier: inner }] })).toEqual(inner);
  });

  it("returns null for an empty array, an empty content array, or a non-object body", () => {
    expect(unwrapCarrierRecord([])).toBeNull();
    expect(unwrapCarrierRecord({ content: [] })).toBeNull();
    expect(unwrapCarrierRecord(null)).toBeNull();
    expect(unwrapCarrierRecord(undefined)).toBeNull();
    expect(unwrapCarrierRecord("not an object")).toBeNull();
    expect(unwrapCarrierRecord(42)).toBeNull();
  });
});

describe("unwrapEntryList - envelope shapes", () => {
  const entries = [{ cargoClassDesc: "Household Goods" }];

  it("accepts a bare array", () => {
    expect(unwrapEntryList(entries)).toEqual(entries);
  });

  it("accepts a { content: [...] } envelope", () => {
    expect(unwrapEntryList({ content: entries })).toEqual(entries);
  });

  it("returns an empty array for anything else", () => {
    expect(unwrapEntryList(null)).toEqual([]);
    expect(unwrapEntryList({})).toEqual([]);
    expect(unwrapEntryList("nope")).toEqual([]);
  });
});
