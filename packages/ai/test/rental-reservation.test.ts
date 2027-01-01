import { readFileSync } from "node:fs";
import type { DocumentText, RentalReservationExtraction } from "@homer/contracts";
import { validateFirstError } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import {
  buildReservationReport,
  classifyDocument,
  extractQuote,
  extractRentalReservation,
  joinPages,
  reservationDocument,
  reviewedReservation,
} from "../src";
import { bookingLine, cityOnly } from "../src/reservation-privacy";

function cite<T>(value: T, quote: string, page = 1) {
  return { value, span: { page, quote } };
}
function day(value: string) {
  return { earliestOn: value, latestOn: value, flexibility: "exact" as const };
}
const first = [
  "Vendor: U-Haul",
  "Service: truck",
  "Equipment: 15 ft truck",
  "Pickup city: Seattle",
  "Truck pickup address: 110 Apple Ave, Seattle, WA 98103",
  "Return city: Bellevue, WA",
  "Pickup date: 2027-06-17",
  "Return date: 6/21/2027",
  "Truck entry code: 2211",
  "Email: example@example.com",
  "Coverage: Safemove declined",
  "Call customer at 206-555-0156",
].join("\n");
const second = "Total: $1,440.20\nDeposit: $90.00\nReservation ID: TEST81234";
const source: DocumentText = { text: joinPages([first, second]), pageCount: 2 };
const good: RentalReservationExtraction = {
  vendor: cite("U-Haul", "Vendor: U-Haul"),
  kind: cite("truck" as const, "Service: truck"),
  equipment: cite("15 ft truck", "Equipment: 15 ft truck"),
  fromCity: cite("Seattle", "Pickup city: Seattle"),
  toCity: cite("Bellevue", "Return city: Bellevue, WA"),
  startWindow: cite(day("2027-06-17"), "Pickup date: 2027-06-17"),
  endWindow: cite(day("2027-06-21"), "Return date: 6/21/2027"),
  total: cite({ amountCents: 144020, currency: "USD" }, "Total: $1,440.20", 2),
  coverage: cite("Safemove declined", "Coverage: Safemove declined"),
  workers: null,
  hours: null,
};

describe("rental and labor reservations", () => {
  const vectors = JSON.parse(
    readFileSync(
      new URL("../../../schemas/vectors/reservation-privacy.json", import.meta.url),
      "utf8",
    ),
  ) as { cases: { input: string; keep: boolean }[] };
  it.each(vectors.cases)("minimizes $input", (row) => {
    expect(bookingLine(row.input)).toBe(row.keep ? row.input : null);
  });
  it("uses affirmative booking lines and keeps page references through a second pass", () => {
    const input = reservationDocument(source);
    expect(reservationDocument(input)).toEqual(input);
    expect(input.text).toContain("[[page 2]]\nTotal: $1,440.20");
    expect(input.text).not.toMatch(/110|Apple|98103|2211|example@|0156|TEST81234/);
    const request = extractRentalReservation.buildRequest(source);
    expect(request.prompt).toContain("Pickup city: Seattle");
    expect(request.prompt).not.toMatch(/110|Apple|98103|2211|example@|0156|TEST81234/);
    expect(request.responseSchema?.title).toBe("RentalReservationExtraction");
    expect(extractRentalReservation.privacy).toBe("S");
    expect(request.attachments).toBeUndefined();
    for (const task of [classifyDocument, extractQuote]) {
      const prompt = task.buildRequest(source).prompt;
      expect(prompt).not.toMatch(/Apple|98103|2211/);
      expect(prompt).toContain("Pickup city: Seattle");
    }
    expect(classifyDocument.buildRequest(source).system).toContain("labor_booking");
  });
  it("keeps misplaced contact details out of classification, quote and booking prompts", () => {
    const fields = JSON.parse(
      readFileSync(new URL("../../../schemas/vectors/public-fields.json", import.meta.url), "utf8"),
    ) as { contact: string[] };
    const safe = ["Company: Fictional Movers", "Pickup city: Federal Way", "Total: $1,240.50"];
    for (const contact of fields.contact) {
      if (contact.includes("\n")) continue;
      const line = `Company: ${contact}`;
      const pdf = { text: joinPages([[line, ...safe].join("\n")]), pageCount: 1 };
      for (const task of [extractQuote, classifyDocument, extractRentalReservation]) {
        const { prompt } = task.buildRequest(pdf);
        expect(prompt).not.toContain(contact);
        for (const kept of safe) expect(prompt).toContain(kept);
      }
    }
    const records = [
      "Service window: 2028-02-28 - 2028-02-29",
      "WA permit: HG123456789012",
      "MC 123456 / USDOT 1234567",
      "Total: $4500",
    ];
    for (const task of [classifyDocument, extractQuote]) {
      const prompt = task.buildRequest({
        text: joinPages([records.join("\n")]),
        pageCount: 1,
      }).prompt;
      for (const row of records) expect(prompt).toContain(row);
    }
  });

  it("validates amounts, endpoints, crew roles and complete supporting lines", () => {
    expect(validateFirstError("RentalReservationExtraction", good).valid).toBe(true);
    const report = buildReservationReport(good, source);
    expect(report.spans).toHaveLength(9);
    expect(report.spans.filter((v) => !v.verified)).toEqual([]);
    expect(report.dates).toHaveLength(3);
    expect(reviewedReservation(good, report)).toEqual(good);
    expect(cityOnly("Federal Way")).toBe(true);
    expect(cityOnly("Pine St")).toBe(false);
    expect(cityOnly("Queen Anne Ave N")).toBe(false);
  });
  it("cannot turn real snippets into unsupported values, hide a decline or cross pages", () => {
    const bad: RentalReservationExtraction = {
      ...good,
      vendor: cite("U-Haul", "Vendor: U-Haul", 2),
      equipment: cite("26 ft truck", "Equipment: 15 ft truck"),
      kind: cite("labor" as const, "Service: truck"),
      coverage: cite("Safemove", "Coverage: Safemove declined"),
      startWindow: cite(day("2027-06-21"), "Return date: 6/21/2027"),
      endWindow: cite(day("2027-06-17"), "Pickup date: 2027-06-17"),
      fromCity: cite("Bellevue", "Return city: Bellevue, WA"),
      toCity: cite("110 Apple Ave", "Truck pickup address: 110 Apple Ave, Seattle, WA 98103"),
      total: cite({ amountCents: 9000, currency: "USD" }, "Total: $1,440.20", 2),
    };
    const report = buildReservationReport(bad, source);
    expect(report.spans.every((v) => !v.verified)).toBe(true);
    expect(report.dates.some((d) => !d.passed)).toBe(true);
    expect(extractRentalReservation.verify?.(bad, source)).not.toEqual([]);
    expect(Object.values(reviewedReservation(bad, report)).every((v) => v === null)).toBe(true);
    expect(JSON.stringify(report)).not.toContain("Apple");
  });
  it("never uses a subtotal, deposit, hourly rate, negative or malformed amount as a positive price", () => {
    for (const [line, yes] of [
      ["Total: USD 85", true],
      ["Total charges: $85.00", true],
      ["Total: $85,00", false],
      ["Total: -$85", false],
      ["Deposit: $85", false],
      ["Subtotal: $85", false],
      ["Total: $85 per hour", false],
      ["Total: $85.00 CAD", false],
      ["Total: $85.00 plus fees", false],
      ["Total: 85", false],
    ] as const) {
      const out = { ...good, total: cite({ currency: "USD", amountCents: 8500 }, line) };
      const checked = buildReservationReport(out, { text: joinPages([line]), pageCount: 1 });
      expect(checked.spans.find((s) => s.factPath === "total")?.verified, line).toBe(yes);
    }
  });
  it("rejects mixed services, conflicting amounts and a shortened window", () => {
    const line = "Pickup window: 2027-06-17 to 2027-06-18";
    const input = {
      text: joinPages([line, "Total: $1,440.20\nTotal: $720.00\nService: truck or trailer"]),
      pageCount: 2,
    };
    const out = {
      ...good,
      startWindow: cite(day("2027-06-17"), line),
      kind: cite("truck" as const, "Service: truck or trailer", 2),
    };
    const clean = reviewedReservation(out, buildReservationReport(out, input));
    expect(clean.total).toBeNull();
    expect(clean.startWindow).toBeNull();
    expect(clean.kind).toBeNull();
    const valid = {
      ...out,
      startWindow: cite(
        {
          earliestOn: "2027-06-17",
          latestOn: "2027-06-18",
          flexibility: "flexible" as const,
        },
        line,
      ),
    };
    expect(
      buildReservationReport(valid, input).spans.find((s) => s.factPath === "startWindow")
        ?.verified,
    ).toBe(true);
  });
  it("separates labor hours from crew size and drops uncited claims", () => {
    const line = "3 movers for 4 hours";
    const input = { text: joinPages([line]), pageCount: 1 };
    const out = {
      ...good,
      workers: cite(3, line),
      hours: cite(4, line),
      coverage: { value: "Guaranteed", span: null },
    };
    const clean = reviewedReservation(out, buildReservationReport(out, input));
    expect(clean.workers?.value).toBe(3);
    expect(clean.hours?.value).toBe(4);
    expect(clean.coverage).toBeNull();
    const swapped = { ...out, workers: cite(4, line), hours: cite(3, line) };
    expect(buildReservationReport(swapped, input).spans.every((s) => !s.verified)).toBe(true);
  });
});
