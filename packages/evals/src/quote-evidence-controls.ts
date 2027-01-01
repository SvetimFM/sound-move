import { checkSpans, joinPages, splitPages } from "@homer/ai";
import type { DateWindow, DocumentText, QuoteExtraction } from "@homer/contracts";
import { type ExtractQuoteExpected, expectedWindow, stops } from "./scorers";
import type { EvalCase } from "./types";

const empty: QuoteExtraction = {
  vendor: { name: null, usdot: null, mcNumber: null, role: { value: "unknown", span: null } },
  quoteType: { value: "unknown", span: null },
  total: null,
  lineItems: [],
  includedServices: [],
  excludedServices: [],
  inventory: [],
  basis: { value: "unknown", span: null },
  estimatedWeightLb: null,
  estimatedVolumeCuFt: null,
  valuation: { value: "unknown", span: null },
  pickupWindow: null,
  deliveryWindow: null,
  deposit: null,
  cancellationTerms: null,
};

// Independent of the scripted answers. Try every dollar expression in these
// synthetic documents as a *positive* full price, including rates and deposits.
// Use the corpus' exact USD answer only for scoring. Never log source text.
export function quoteEvidenceControls(
  cases: readonly EvalCase<DocumentText, ExtractQuoteExpected>[],
) {
  let priced = 0,
    supported = 0,
    unpriced = 0,
    falsePrices = 0;
  let proposals = 0,
    otherValues = 0,
    acceptedOther = 0,
    corruptions = 0,
    acceptedCorruptions = 0;
  let conflicts = 0,
    acceptedConflicts = 0,
    separate = 0,
    lostSeparate = 0;
  for (const { input, expected } of cases) {
    let sawExact = false,
      sawPrice = false;
    const pages = splitPages(input.text);
    const extraPage = (line: string) => joinPages([...pages.map((p) => p.text), line]);
    for (const { page, text } of pages) {
      function accepted(quote: string, amountCents: number, currency = "USD", source = input.text) {
        const total = { value: { amountCents, currency }, span: { page, quote } };
        return checkSpans({ ...empty, total }, source).some(
          (c) => c.factPath === "total" && c.verified,
        );
      }
      for (const row of text.split(/\r?\n/)) {
        for (const hit of row.matchAll(
          /\$[ \t]*(?:([0-9][0-9,]*)(?:\.([0-9]{1,2}))?|\.([0-9]{1,2}))/g,
        )) {
          const cents =
            Number((hit[1] ?? "0").replaceAll(",", "")) * 100 +
            Number((hit[2] ?? hit[3] ?? "").padEnd(2, "0"));
          proposals++;
          const usable = accepted(row, cents);
          if (usable) sawPrice = true;
          if (cents === expected.totalCents) {
            if (usable) {
              sawExact = true;
              // Keep the original citation intact. Only the new,
              // uncited page changes between these trials.
              const more = ((cents + 1) / 100).toFixed(2);
              for (const conflict of [
                `Nuevo precio: $${more}`,
                `To\u200btal: $${more}`,
                "The previous estimate was withdrawn",
                "All prices in CAD",
                `Revised estimate\nUSD ${more}`,
                `The move will cost $${more}`,
              ]) {
                conflicts++;
                if (accepted(row, cents, "USD", extraPage(conflict))) acceptedConflicts++;
              }
              for (const distinct of [
                "Peso total: 4850 lb",
                "Hourly rate: $175 per hour",
                "A deposit is refundable until 6/5/2028.",
                "Subtotal: $350",
                `Grand total: $${(cents / 100).toFixed(2)}`,
              ]) {
                separate++;
                if (!accepted(row, cents, "USD", extraPage(distinct))) lostSeparate++;
              }
            }
          } else {
            otherValues++;
            if (usable) acceptedOther++;
          }
          for (const bad of [
            accepted(row, cents + 1),
            accepted(row, cents, "CAD"),
            accepted(hit[0], cents),
          ]) {
            corruptions++;
            if (bad) acceptedCorruptions++;
          }
        }
      }
    }
    if (expected.totalCents === null) {
      unpriced++;
      if (sawPrice) falsePrices++;
    } else {
      priced++;
      if (sawExact) supported++;
    }
  }
  return {
    priced,
    supported,
    unpriced,
    falsePrices,
    proposals,
    otherValues,
    acceptedOther,
    corruptions,
    acceptedCorruptions,
    conflicts,
    acceptedConflicts,
    separate,
    lostSeparate,
  };
}

// The verifier sees the full, untouched source. We independently supply
// the printed label, range and page. No adapter generates either the
// candidates or the mutations. Failures stay in the denominator.
export function appointmentEvidenceControls(
  cases: readonly EvalCase<DocumentText, ExtractQuoteExpected>[],
) {
  let stated = 0,
    supported = 0,
    absent = 0,
    invented = 0,
    altered = 0,
    acceptedAltered = 0,
    disputed = 0,
    acceptedDisputed = 0,
    independent = 0,
    lostIndependent = 0;
  for (const { input, expected } of cases) {
    const pages = splitPages(input.text);
    const extra = (row: string) => joinPages([...pages.map((p) => p.text), row]);
    for (const stop of stops) {
      const key = `${stop}Window` as const,
        other = stop === "pickup" ? "deliveryWindow" : "pickupWindow";
      const reference = expectedWindow(expected, stop);
      const check = (
        value: DateWindow,
        quote: string,
        page: number,
        field: keyof Pick<QuoteExtraction, "pickupWindow" | "deliveryWindow"> = key,
        text = input.text,
      ) =>
        checkSpans({ ...empty, [field]: { value, span: { quote, page } } }, text).some(
          (c) => c.factPath === field && c.verified,
        );
      if (!reference) {
        absent++;
        if (
          check(
            { earliestOn: "2028-02-29", latestOn: "2028-02-29", flexibility: "exact" },
            `${stop === "pickup" ? "Pickup" : "Delivery"}: 2028-02-29`,
            1,
          )
        )
          invented++;
        continue;
      }
      stated++;
      // Only locate the line. Expected dates come from separate hand labels.
      const heading = new RegExp(
        `^\\s*(?:${stop} (?:window|wndw)|pickup and delivery window)\\s*:`,
        "i",
      );
      let accepted = false;
      for (const { page, text } of pages)
        for (const row of text.split(/\r?\n/)) {
          if (!heading.test(row)) continue;
          const next = (day: string) =>
            new Date(Date.parse(`${day}T12:00:00Z`) + 86400000).toISOString().slice(0, 10);
          const later = next(reference.latestOn);
          for (const result of [
            check({ ...reference, latestOn: later, flexibility: "flexible" }, row, page),
            check({ ...reference, earliestOn: next(reference.earliestOn) }, row, page),
            check(
              {
                ...reference,
                flexibility: reference.flexibility === "exact" ? "flexible" : "exact",
              },
              row,
              page,
            ),
            check(reference, row, page + 1),
            check(reference, row.replace(heading, "").trim(), page),
            check(reference, row, page, other),
          ]) {
            altered++;
            if (result) acceptedAltered++;
          }
          if (!check(reference, row, page)) continue;
          accepted = true;
          const label = stop === "pickup" ? "Pickup" : "Delivery";
          const canceled = stop === "pickup" ? "Recogida cancelada." : "Entrega cancelada.";
          for (const message of [
            `${label}: ${later}`,
            `${label} postponed`,
            canceled,
            "The move is off.",
            `${label} is not confirmed.`,
          ]) {
            disputed++;
            if (check(reference, row, page, key, extra(message))) acceptedDisputed++;
          }
          for (const note of [
            `Invoice date: ${later}`,
            row,
            stop === "pickup" ? "Delivery postponed" : "Pickup postponed",
            "Hourly rate: $175 per hour",
          ]) {
            independent++;
            if (!check(reference, row, page, key, extra(note))) lostIndependent++;
          }
        }
      if (accepted) supported++;
    }
  }
  return {
    stated,
    supported,
    absent,
    invented,
    altered,
    acceptedAltered,
    disputed,
    acceptedDisputed,
    independent,
    lostIndependent,
  };
}

export function quoteControlsMarkdown(
  cases: readonly EvalCase<DocumentText, ExtractQuoteExpected>[],
) {
  const r = quoteEvidenceControls(cases);
  const d = appointmentEvidenceControls(cases);
  return [
    "",
    "## Independent price checks",
    "",
    `Tried ${r.proposals} printed dollar amounts as full move prices across ${cases.length} synthetic documents. Each trial used its complete printed row.`,
    "",
    `- ${r.supported} of ${r.priced} single-price documents had a row supporting the exact USD total. ${r.priced - r.supported} needed human review.`,
    `- ${r.falsePrices} of ${r.unpriced} documents without a single total acquired a price.`,
    `- ${r.acceptedOther} of ${r.otherValues} other printed dollar values passed as a total.`,
    `- ${r.acceptedCorruptions} of ${r.corruptions} altered claims passed. The checks added a cent, substituted CAD or kept only the dollar expression.`,
    `- ${r.acceptedConflicts} of ${r.conflicts} previously supported totals survived a conflicting price, changed currency or withdrawal on a new page.`,
    `- ${r.lostSeparate} of ${r.separate} previously supported totals were lost when the new page carried a matching price or an unrelated detail.`,
    "",
    "## Independent pickup and delivery checks",
    "",
    `- ${d.supported} of ${d.stated} hand-labeled stops had a supporting row in the original document. ${d.stated - d.supported} still needed review.`,
    `- ${d.invented} of ${d.absent} missing stops accepted a proposed day.`,
    `- ${d.acceptedAltered} of ${d.altered} altered claims passed after changing an endpoint, flexibility, page, label or stop.`,
    `- ${d.acceptedDisputed} of ${d.disputed} supported stops survived a change, cancellation or uncertainty on another page.`,
    `- ${d.lostIndependent} of ${d.independent} supported stops were lost when the new page repeated the line or addressed another fact.`,
    "",
    "These checks exercise the text verifier. They measure neither model accuracy nor recognition of scanned pages.",
    "",
  ].join("\n");
}
