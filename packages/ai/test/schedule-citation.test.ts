import { readFileSync } from "node:fs";
import type { DateWindow, QuoteExtraction, SourcedDateWindow } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import { joinPages, validatePageSequence } from "../src/page-markers";
import { checkSpans } from "../src/verifiers";

type Stop = "pickup" | "delivery";
type Position = "pickupWindow" | "deliveryWindow";
interface Example extends DateWindow {
  title: string;
  field: Position;
  pages: string[];
  page: number;
  quote: string;
  accepted: boolean;
}
interface Context {
  body: string;
  scope: string;
  fields: string[];
  blocked: string[];
}

function read<T>(file: string): T {
  return JSON.parse(
    readFileSync(new URL(`../../../schemas/${file}.json`, import.meta.url), "utf8"),
  );
}
const citations = read<Example[]>("vectors/appointment-citations");
const surrounding = read<Context[]>("vectors/schedule-context").filter(
  (x) => x.scope === "move" || x.scope === "agreement",
);
const base = read<QuoteExtraction>("fixtures/QuoteExtraction/binding-quote");
function output(
  pickupWindow: SourcedDateWindow | null = null,
  deliveryWindow: SourcedDateWindow | null = null,
): QuoteExtraction {
  return { ...base, pickupWindow, deliveryWindow };
}
const first = "2028-02-29",
  last = "2028-03-07";
function claim(stop: Stop, day: string, page = 1): SourcedDateWindow {
  const label = stop === "pickup" ? "Pickup date" : "Delivery";
  return {
    value: { earliestOn: day, latestOn: day, flexibility: "exact" },
    span: { page, quote: `${label}: ${day}` },
  };
}
const pickup = claim("pickup", first),
  delivery = claim("delivery", last);
const pickupRow = `Pickup date: ${first}`,
  deliveryRow = `Delivery: ${last}`;
function verified(text: string, q: QuoteExtraction = output(pickup)) {
  return checkSpans(q, text)
    .filter((x) => x.verified)
    .map((x) => x.factPath);
}

describe("quoted appointments", () => {
  it("checks the printed role, actual page, year, endpoints, firmness and changes", () => {
    expect(citations).toHaveLength(217);
    expect(citations.filter((s) => s.accepted)).toHaveLength(37);
    for (const {
      field,
      quote,
      page,
      pages,
      earliestOn,
      latestOn,
      flexibility,
      title,
      accepted,
    } of citations) {
      const proposal = output();
      proposal[field] = { value: { earliestOn, latestOn, flexibility }, span: { page, quote } };
      const result = checkSpans(proposal, joinPages(pages)).find((x) => x.factPath === field);
      expect(result?.verified, title).toBe(accepted);
      if (!accepted) expect(result?.reason, title).not.toMatch(/479055|2028/);
    }
  });
  it("reads beyond the cited line, including when no alternative day is stated", () => {
    let checked = 0;
    for (const { fields, blocked, body } of surrounding) {
      const quote = output(
        fields.includes("pickup") ? pickup : null,
        fields.includes("delivery") ? delivery : null,
      );
      const report = checkSpans(quote, joinPages([body]));
      for (const stop of ["pickup", "delivery"]) {
        if (!fields.includes(stop)) continue;
        const row = report.find((x) => x.factPath === `${stop}Window`);
        expect(row?.verified, `${stop} ${body}`).toBe(!blocked.includes(stop));
        expect(JSON.stringify(row)).not.toContain("479055");
        checked++;
      }
    }
    expect(surrounding.length).toBeGreaterThanOrEqual(293);
    expect(checked).toBeGreaterThanOrEqual(584);
  });
  it("holds an impossible trip, allows a shared day and keeps independent facts", () => {
    const header = "Smith Movers LLC\nUSDOT# 1234567";
    const charge = "Total: $2,450.00";
    function review(day: string) {
      return verified(
        joinPages([`${header}\nPickup date: ${day}\n${deliveryRow}`, charge]),
        output(claim("pickup", day), delivery),
      );
    }
    const reverse = review("2028-03-08");
    expect(reverse).not.toContain("pickupWindow");
    expect(reverse).not.toContain("deliveryWindow");
    expect(reverse).toEqual(expect.arrayContaining(["vendor.name", "total"]));
    expect(review(last)).toEqual(expect.arrayContaining(["pickupWindow", "deliveryWindow"]));
    const changed = verified(
      joinPages([`${header}\n${pickupRow}\n${deliveryRow}`, `${charge}\nRecogida cancelada.`]),
      output(pickup, delivery),
    );
    expect(changed).not.toContain("pickupWindow");
    expect(changed).toEqual(expect.arrayContaining(["vendor.name", "total", "deliveryWindow"]));
    expect(review("2028-02-30")).toEqual(
      expect.arrayContaining(["vendor.name", "total", "deliveryWindow"]),
    );
  });
  it("checks the cited page on long inputs and gives up on ambiguous or excessive work", () => {
    for (const size of [1, 24, 25, 1000]) {
      const text = joinPages([...Array<string>(size - 1).fill("Instructions"), pickupRow]);
      expect(verified(text, output(claim("pickup", first, size)))).toContain("pickupWindow");
    }
    for (const suffix of [
      "x".repeat(4096),
      "x\n".repeat(16383),
      Array<string>(4).fill(pickupRow).join("\n"),
    ]) {
      expect(verified(joinPages([pickupRow, suffix]))).toContain("pickupWindow");
    }
    for (const suffix of [
      "x".repeat(4097),
      "x\n".repeat(16384),
      Array<string>(5).fill(pickupRow).join("\n"),
    ]) {
      expect(verified(joinPages([pickupRow, suffix]))).not.toContain("pickupWindow");
    }
    expect(verified(joinPages([pickupRow, ...Array<string>(1000).fill("Notes")]))).not.toContain(
      "pickupWindow",
    );
  });
  it("cannot drop a retraction before the first page or hide it behind a repeated marker", () => {
    const good = joinPages([pickupRow, "Instructions"]);
    expect(verified(good.replaceAll("\n", "\r\n"))).toContain("pickupWindow");
    for (const text of [
      pickupRow,
      `Pickup canceled\n${good}`,
      good.replace("page 2", "page 1"),
      good.replace("page 1", "page 2"),
    ]) {
      expect(validatePageSequence(text, 2)).not.toBeNull();
      expect(verified(text)).not.toContain("pickupWindow");
    }
  });
});
