import type { ExtractQuoteEvalReport } from "./extract-quote-eval";
import type { InventoryFromCaptureEvalReport } from "./inventory-from-capture-eval";
import type { PackingGuidanceEvalReport } from "./packing-guidance-eval";
import type { EvalReport } from "./types";
import type { WalkthroughStepEvalReport } from "./walkthrough-eval";

/** Renders an EvalReport as the markdown table docs/architecture/ai-layer.md ("Evals") describes:
 * candidates compared on quality × cost × latency. */
export function renderMarkdownReport(report: EvalReport): string {
  const header = `# Eval report: ${report.task}\n\n`;
  const columns =
    "| Adapter | Model | Cases | Failures | Avg score | Total cost (micro-USD) | Avg latency (ms) |";
  const divider = "|---|---|---|---|---|---|---|";
  const rows = report.candidates.map(
    (c) =>
      `| ${c.adapter} | ${c.model} | ${c.cases} | ${c.failures} | ${c.averageScore.toFixed(2)} | ${c.totalCostMicroUsd} | ${c.averageLatencyMs.toFixed(1)} |`,
  );
  return `${header}${columns}\n${divider}\n${rows.join("\n")}\n`;
}

/** Renders an InventoryFromCaptureEvalReport: item recall/precision, quantity accuracy,
 * volume-range coverage and room-total coverage alongside the usual quality x cost x latency
 * columns (docs/briefs/phase-1c-inventory-task.md, "Evals"). */
export function renderInventoryFromCaptureMarkdownReport(
  report: InventoryFromCaptureEvalReport,
): string {
  const header = `# Eval report: ${report.task}\n\n`;
  const columns =
    "| Adapter | Model | Cases | Failures | Item recall | Item precision | Quantity accuracy | Volume-range coverage | Room-total coverage | Total cost (micro-USD) | Avg latency (ms) |";
  const divider = "|---|---|---|---|---|---|---|---|---|---|---|";
  const rows = report.candidates.map(
    (c) =>
      `| ${c.adapter} | ${c.model} | ${c.cases} | ${c.failures} | ${c.averageItemRecall.toFixed(2)} | ${c.averageItemPrecision.toFixed(2)} | ${c.averageQuantityAccuracy.toFixed(2)} | ${c.averageVolumeRangeCoverage.toFixed(2)} | ${c.roomTotalCoverageRate.toFixed(2)} | ${c.totalCostMicroUsd} | ${c.averageLatencyMs.toFixed(1)} |`,
  );
  return `${header}${columns}\n${divider}\n${rows.join("\n")}\n`;
}

/** Renders a WalkthroughStepEvalReport: the session-replay metrics (docs/briefs/
 * core-1-guided-walkthrough.md, "Eval walkthrough_step": recall/precision at session end,
 * guidance usefulness, repeated prompts, steps/latency/cost per room) alongside the usual
 * cost/latency columns. */
export function renderWalkthroughStepMarkdownReport(report: WalkthroughStepEvalReport): string {
  const header = `# Eval report: ${report.task}\n\n`;
  const columns =
    "| Adapter | Model | Cases | Failures | Item recall | Item precision | Guidance usefulness | Repeated prompts | Steps/room | Total cost (micro-USD) | Avg latency (ms) |";
  const divider = "|---|---|---|---|---|---|---|---|---|---|---|";
  const rows = report.candidates.map(
    (c) =>
      `| ${c.adapter} | ${c.model} | ${c.cases} | ${c.failures} | ${c.averageItemRecall.toFixed(2)} | ${c.averageItemPrecision.toFixed(2)} | ${c.averageGuidanceUsefulness.toFixed(2)} | ${c.averageRepeatedPrompts.toFixed(2)} | ${c.averageStepsPerRoom.toFixed(1)} | ${c.totalCostMicroUsd} | ${c.averageLatencyMs.toFixed(1)} |`,
  );
  return `${header}${columns}\n${divider}\n${rows.join("\n")}\n`;
}
/** Renders a PackingGuidanceEvalReport: the rubric's five independent rates (docs/briefs/
 * core-2-3-packing.md Core 3, "Eval") alongside the usual cost/latency columns. */
export function renderPackingGuidanceMarkdownReport(report: PackingGuidanceEvalReport): string {
  const header = `# Eval report: ${report.task}\n\n`;
  const columns =
    "| Adapter | Model | Cases | Failures | Required warnings | Steps actionable | No prohibited advice | Hazards flagged | Disassembly mentioned | Total cost (micro-USD) | Avg latency (ms) |";
  const divider = "|---|---|---|---|---|---|---|---|---|---|---|";
  const rows = report.candidates.map(
    (c) =>
      `| ${c.adapter} | ${c.model} | ${c.cases} | ${c.failures} | ${c.averageRequiredWarningsPresent.toFixed(2)} | ${c.averageStepsActionable.toFixed(2)} | ${c.noProhibitedAdviceRate.toFixed(2)} | ${c.hazardsFlaggedRate.toFixed(2)} | ${c.disassemblyMentionedRate.toFixed(2)} | ${c.totalCostMicroUsd} | ${c.averageLatencyMs.toFixed(1)} |`,
  );
  return `${header}${columns}\n${divider}\n${rows.join("\n")}\n`;
}

/** Renders an ExtractQuoteEvalReport, which carries span accuracy alongside the usual
 * quality × cost × latency columns (docs/architecture/ai-layer.md, "Evals"). */
export function renderExtractQuoteMarkdownReport(report: ExtractQuoteEvalReport): string {
  const note = report.candidates.some((c) => c.adapter === "fake")
    ? "**Scripted replay.** The fake adapter reads the reference fields and supplies no citations. The score checks the evaluation code. Costs and times are simulated for these rows. Live model accuracy is unmeasured.\n\n"
    : "";
  const header = `# Quote extraction\n\n${note}The six fields include the complete pickup and delivery windows. Each needs both endpoints and the right flexibility. The price tolerance for the field score is $5. Supported totals require the exact USD price and a verified citation. The denominator includes failures. Citation accuracy covers only supplied citations.\n\n`;
  const columns =
    "| Adapter | Model | Cases | Failures | Field score | Verified / cited | Citation accuracy | Supported / priced | Incorrect verified totals | Cost (micro-USD) | Mean latency (ms) |";
  const divider = "|---|---|---|---|---|---|---|---|---|---|---|";
  const rows = report.candidates.map(
    (c) =>
      `| ${c.adapter} | ${c.model} | ${c.cases} | ${c.failures} | ${c.averageFieldScore.toFixed(2)} | ${c.verifiedSpans} / ${c.givenSpans} | ${c.spanAccuracy?.toFixed(2) ?? "Unmeasured"} | ${c.supportedTotals} / ${c.expectedTotals} | ${c.incorrectVerifiedTotals} | ${c.totalCostMicroUsd} | ${c.averageLatencyMs.toFixed(1)} |`,
  );
  const windows = [
    "## Pickup and delivery",
    "",
    "Each reference stop counts once, including failures. Support requires a correct answer and a verified citation. Unexpected windows are proposals for an absent stop, even when held for review.",
    "",
    "| Adapter | Model | Exact / stated | Supported / stated | Incorrect verified | Unexpected |",
    "|---|---|---|---|---|---|",
    ...report.candidates.map(
      (c) =>
        `| ${c.adapter} | ${c.model} | ${c.exactWindows} / ${c.expectedWindows} | ${c.supportedWindows} / ${c.expectedWindows} | ${c.incorrectVerifiedWindows} | ${c.unexpectedWindows} |`,
    ),
    "",
  ];
  return `${header}${columns}\n${divider}\n${rows.join("\n")}\n\n${windows.join("\n")}`;
}
