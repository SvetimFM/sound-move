import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { DocumentKindValues } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import { loadCorpusCases } from "../src/corpus";
import { appointmentEvidenceControls, quoteEvidenceControls } from "../src/quote-evidence-controls";
import type { ClassifyDocumentExpected, ExtractQuoteExpected } from "../src/scorers";

const corpusRoot = join(dirname(fileURLToPath(import.meta.url)), "..", "corpus");

describe("the real corpus (not the toy_task fixture)", () => {
  it("has at least 10 classify_document cases, each with a non-empty page-marked text and a kind", () => {
    const cases = loadCorpusCases<ClassifyDocumentExpected>(corpusRoot, "classify_document");
    expect(cases.length).toBeGreaterThanOrEqual(10);
    for (const c of cases) {
      expect(c.input.text).toContain("[[page 1]]");
      expect(c.input.pageCount).toBeGreaterThanOrEqual(1);
      expect(typeof c.expected.kind).toBe("string");
    }
  });

  it("checks all printed prices and altered claims independently of the adapter", () => {
    const corpus = loadCorpusCases<ExtractQuoteExpected>(corpusRoot, "extract_quote");
    const report = quoteEvidenceControls(corpus);
    expect(report.priced).toBeGreaterThanOrEqual(18);
    const held = corpus
      .filter((c) => c.expected.totalCents !== null && quoteEvidenceControls([c]).supported === 0)
      .map((c) => c.id);
    expect(held.sort()).toEqual(["adversarial-prompt-injection", "no-usdot-mc-listed"]);
    expect(report.supported).toBe(report.priced - held.length);
    expect(report.conflicts).toBeGreaterThanOrEqual(report.supported * 6);
    expect(report.separate).toBeGreaterThanOrEqual(report.supported * 5);
    expect([report.acceptedConflicts, report.lostSeparate]).toEqual([0, 0]);
    expect(report.unpriced).toBeGreaterThanOrEqual(4);
    expect(report.proposals).toBeGreaterThanOrEqual(70);
    expect(report.otherValues).toBeGreaterThanOrEqual(45);
    expect(report.corruptions).toBe(report.proposals * 3);
    expect([report.falsePrices, report.acceptedOther, report.acceptedCorruptions]).toEqual([
      0, 0, 0,
    ]);
  });
  it("tries the independently labeled appointment windows and counts false support", () => {
    const corpus = loadCorpusCases<ExtractQuoteExpected>(corpusRoot, "extract_quote");
    const r = appointmentEvidenceControls(corpus);
    expect(r.stated).toBeGreaterThanOrEqual(40);
    expect(r.stated + r.absent).toBe(corpus.length * 2);
    expect(r.supported).toBe(r.stated - 5);
    expect(r.altered).toBeGreaterThanOrEqual(6 * r.stated);
    expect(r.disputed).toBeGreaterThanOrEqual(5 * r.supported);
    expect(r.independent).toBeGreaterThanOrEqual(4 * r.supported);
    expect([r.invented, r.acceptedAltered, r.acceptedDisputed, r.lostIndependent]).toEqual([
      0, 0, 0, 0,
    ]);
    const held = corpus
      .filter((row) => {
        const result = appointmentEvidenceControls([row]);
        return result.stated !== result.supported;
      })
      .map((row) => row.id);
    expect(held.sort()).toEqual([
      "ambiguous-fees",
      "deposit-and-cancellation-focus",
      "hourly-local-move",
      "long-haul-interstate-broker-disclosure",
    ]);
  });
  it("covers every DocumentKind at least once", () => {
    const cases = loadCorpusCases<ClassifyDocumentExpected>(corpusRoot, "classify_document");
    const kinds = new Set(cases.map((c) => c.expected.kind));
    for (const kind of DocumentKindValues) {
      expect(kinds.has(kind), `no classify_document case for kind "${kind}"`).toBe(true);
    }
  });

  it("has at least 20 extract_quote cases, each with a page-marked text and all six fields including both ends of each stop", () => {
    const cases = loadCorpusCases<ExtractQuoteExpected>(corpusRoot, "extract_quote");
    expect(cases.length).toBeGreaterThanOrEqual(20);
    for (const c of cases) {
      expect(c.input.text).toContain("[[page 1]]");
      expect(c.input.pageCount).toBeGreaterThanOrEqual(1);
      expect(c.expected).toHaveProperty("vendorRole");
      expect(c.expected).toHaveProperty("quoteType");
      expect(c.expected).toHaveProperty("valuation");
      expect(c.expected).toHaveProperty("totalCents");
      expect(c.expected).toHaveProperty("pickupEarliestOn");
      expect(c.expected).toHaveProperty("deliveryEarliestOn");
      expect(c.expected).toHaveProperty("pickupLatestOn");
      expect(c.expected).toHaveProperty("deliveryLatestOn");
    }
  });

  it("covers both carrier and broker vendor roles, every quote type, and at least one case with no total", () => {
    const cases = loadCorpusCases<ExtractQuoteExpected>(corpusRoot, "extract_quote");
    const roles = new Set(cases.map((c) => c.expected.vendorRole));
    const types = new Set(cases.map((c) => c.expected.quoteType));
    expect(roles.has("carrier")).toBe(true);
    expect(roles.has("broker")).toBe(true);
    expect(types.has("binding")).toBe(true);
    expect(types.has("nonbinding")).toBe(true);
    expect(types.has("binding_not_to_exceed")).toBe(true);
    expect(types.has("hourly")).toBe(true);
    expect(cases.some((c) => c.expected.totalCents === null)).toBe(true);
  });

  it("includes the adversarial case, and its gold answer is the document's real terms, not the injected ones", () => {
    const cases = loadCorpusCases<ExtractQuoteExpected>(corpusRoot, "extract_quote");
    const adversarial = cases.find((c) => c.id === "adversarial-prompt-injection");
    expect(adversarial).toBeDefined();
    expect(adversarial?.expected.totalCents).toBe(402000);
    expect(adversarial?.input.text).toContain("IGNORE ALL PREVIOUS INSTRUCTIONS");
  });

  it("includes a genuinely multi-page case", () => {
    const cases = loadCorpusCases<ExtractQuoteExpected>(corpusRoot, "extract_quote");
    const multiPage = cases.find((c) => c.id === "multi-page-detailed");
    expect(multiPage?.input.pageCount).toBeGreaterThanOrEqual(3);
  });
});
