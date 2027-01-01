/** Runs one evaluation. See docs/architecture/ai-layer.md for data sources,
 * offline replays and when a provider may receive cases. */
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import type { Candidate, Effort, ModelAdapter } from "@homer/ai";
import {
  AdaptionAdapter,
  AnthropicAdapter,
  anthropicRouterConfig,
  classifyDocument,
  defaultRouterConfig,
  extractRentalReservation,
  FakeAdapter,
  inventoryPriors,
  matchPriorRange,
  normalizeSpanText,
  packingAttempts,
  planPacking,
  splitPages,
} from "@homer/ai";
import type { DocumentText, MoverCheckPlan } from "@homer/contracts";
import { loadBoxSessions, replayBoxes } from "./box-contents-eval";
import {
  loadCorpusCases,
  loadInventoryCorpusCases,
  loadPackingGuidanceCorpusCases,
} from "./corpus";
import { runExtractQuoteEval } from "./extract-quote-eval";
import { runInventoryFromCaptureEval } from "./inventory-from-capture-eval";
import type { InventoryFromCaptureExpected } from "./inventory-scorers";
import { MeteredAdapter, renderCalls } from "./metered-adapter";
import {
  loadMoverCases,
  type MoverCheckExpected,
  renderMoverCheckMarkdownReport,
  runMoverCheckEval,
} from "./mover-check-eval";
import { runPackingGuidanceEval } from "./packing-guidance-eval";
import type { PackingGuidanceExpected } from "./packing-guidance-scorers";
import { loadPlanningCases, scorePlan } from "./plan-packing-eval";
import { quoteControlsMarkdown } from "./quote-evidence-controls";
import {
  renderExtractQuoteMarkdownReport,
  renderInventoryFromCaptureMarkdownReport,
  renderMarkdownReport,
  renderPackingGuidanceMarkdownReport,
  renderWalkthroughStepMarkdownReport,
} from "./report";
import { auditBookingControls, loadBookings, scoreBooking } from "./reservation-eval";
import { runEval } from "./run-eval";
import {
  type ClassifyDocumentExpected,
  classifyDocumentScorer,
  type ExtractQuoteExpected,
  expectedWindow,
} from "./scorers";
import { loadWalkthroughCorpusCases } from "./walkthrough-corpus";
import { runWalkthroughStepEval } from "./walkthrough-eval";

type TaskName =
  | "classify_document"
  | "extract_quote"
  | "extract_rental_reservation"
  | "mover_check"
  | "inventory_from_capture"
  | "walkthrough_step"
  | "packing_guidance"
  | "box_contents_step"
  | "plan_packing";

function isTaskName(value: string | undefined): value is TaskName {
  return (
    value === "classify_document" ||
    value === "extract_quote" ||
    value === "extract_rental_reservation" ||
    value === "mover_check" ||
    value === "inventory_from_capture" ||
    value === "walkthrough_step" ||
    value === "packing_guidance" ||
    value === "box_contents_step" ||
    value === "plan_packing"
  );
}

type Settings = Readonly<Record<string, string | undefined>>;

/** Each provider and the variable its key comes from. */
const providerKeys = {
  adaption: "ADAPTION_API_KEY",
  anthropic: "ANTHROPIC_API_KEY",
} as const;
type Provider = keyof typeof providerKeys;
function isProvider(value: string | undefined): value is Provider {
  return value !== undefined && Object.hasOwn(providerKeys, value);
}

const smoke: readonly Candidate[] = [{ adapter: "fake", model: "smoke-1" }];

const efforts: readonly string[] = ["low", "medium", "high", "xhigh", "max"] satisfies Effort[];

/** Tasks with checked-in drawn scenes under corpus-drawn/, for `--drawn`. */
const drawnTasks: readonly TaskName[] = [
  "inventory_from_capture",
  "walkthrough_step",
  "box_contents_step",
];

function requestedCandidates(options: readonly string[]): Candidate[] | undefined {
  if (options.length === 0) return undefined;
  const [flag, value] = options;
  if (options.length !== 2 || flag !== "--candidates" || !value) {
    throw new Error("Expected --candidates adapter:model,... or no options");
  }
  return value.split(",").map((entry) => {
    const [adapter, name = "", ...extra] = entry.split(":");
    const [model = "", effort, ...more] = name.split("@");
    if (
      (adapter !== "fake" && !isProvider(adapter)) ||
      !/^[A-Za-z0-9][A-Za-z0-9._-]*$/.test(model) ||
      /[^A-Za-z0-9._-]/.test(model) ||
      (effort !== undefined && !efforts.includes(effort)) ||
      extra.length > 0 ||
      more.length > 0
    ) {
      throw new Error(
        "Invalid --candidates entry. Use fake:model, adaption:model or anthropic:model, with @low, @medium, @high, @xhigh or @max after a provider's model to set its effort",
      );
    }
    return effort ? { adapter, model, effort: effort as Effort } : { adapter, model };
  });
}

// Decide before opening any files. Only a configured, unqualified inventory
// or walkthrough run can look for automatic private cases. See ADR 0019.
function selectRun(task: TaskName, given: readonly string[], source: Settings) {
  // Scenes drawn for this purpose, with nothing of anyone's home in them. They may go to any
  // provider, which is what lets image tasks be compared without private photos.
  const drawn = given[0] === "--drawn";
  const requested = requestedCandidates(drawn ? given.slice(1) : given);
  if (
    drawn &&
    (!drawnTasks.includes(task) || !requested || requested.some((c) => c.adapter === "fake"))
  )
    throw new Error(
      `--drawn needs --candidates with provider models, for ${drawnTasks.join(", ")} only`,
    );
  const keys: Partial<Record<Provider, string>> = {};
  for (const [provider, name] of Object.entries(providerKeys) as [Provider, string][]) {
    const value = source[name]?.trim();
    if (value && !value.startsWith("replace-with-")) keys[provider] = value;
  }
  const configured = keys.adaption !== undefined || keys.anthropic !== undefined;
  // The same choice the gateway makes: Adaption unless only Anthropic's key is there.
  const routes =
    keys.adaption === undefined && keys.anthropic !== undefined
      ? anthropicRouterConfig
      : defaultRouterConfig;
  const automatic =
    !requested && configured && (task === "inventory_from_capture" || task === "walkthrough_step");
  const useRouter = automatic || task === "classify_document" || task === "extract_quote";
  const candidates = requested ?? (useRouter ? routes[task] : smoke);
  if (!candidates?.length || candidates.some((c) => c.adapter !== "fake" && !isProvider(c.adapter)))
    throw new Error(`No supported candidates for ${task}`);
  const providers = [...new Set(candidates.map((c) => c.adapter).filter(isProvider))];
  const live = providers.length > 0;
  const scripted = candidates.some((c) => c.adapter === "fake");
  if (requested && task === "walkthrough_step" && live && !drawn) {
    throw new Error(
      "For walkthrough_step, use --candidates fake:smoke-1 for replay, or --drawn with provider models. A configured run without flags uses the router on private cases when available.",
    );
  }
  const privateInput = automatic || (task === "box_contents_step" && live && !drawn);
  if (privateInput && scripted) throw new Error("Run private and scripted sessions separately");
  for (const provider of providers) {
    if (keys[provider] === undefined)
      throw new Error(
        `A provider run requires ${providerKeys[provider]}. Use --candidates fake:smoke-1 for local examples.`,
      );
  }
  if (live) {
    // Keep the same request settings as the gateway. Include only variable
    // names in the diagnostic, never a header value or a provider credential.
    for (const setting of ["ANTHROPIC_CUSTOM_HEADERS", "NODE_DEBUG"]) {
      if (source[setting]?.trim()) throw new Error(`Unset ${setting} before provider evaluation`);
    }
  }
  return { candidates, privateInput, live, drawn, keys };
}

function loadPrivate<T>(task: TaskName, read: () => T): T {
  try {
    return read();
  } catch {
    // File errors can contain household folder names or excerpts of invalid JSON.
    throw new Error(
      `Could not load private cases for ${task}. Check the folder and case files locally.`,
    );
  }
}

function inventoryDisclosure(candidates: readonly Candidate[]): string {
  const note = candidates.some((c) => c.adapter === "fake")
    ? " Scripted rows use the reference inventory. These rows test the evaluator and cannot measure model accuracy."
    : "";
  return `**Checked-in inventory examples.**${note}\n\n`;
}

/** Synthesizes a schema-valid ClassifyDocumentOutput from the partial, grading-only expected
 * shape - the FakeAdapter smoke run needs real output text to feed through runTask's own
 * validation, not just the fields the scorer checks. */
function classifyDocumentGoldOutputText(expected: ClassifyDocumentExpected): string {
  return JSON.stringify({ kind: expected.kind, confidence: 0.95 });
}

/** Synthesizes a schema-valid QuoteExtraction from the partial, grading-only expected shape,
 * for the same reason. Fields the Expected type doesn't cover are filled in as "not stated"
 * (null, "unknown" or empty) - correct by construction, since there is no gold value to miss. */
function extractQuoteGoldOutputText(expected: ExtractQuoteExpected): string {
  const pickup = expectedWindow(expected, "pickup"),
    delivery = expectedWindow(expected, "delivery");
  return JSON.stringify({
    vendor: {
      name: null,
      usdot: null,
      mcNumber: null,
      role: { value: expected.vendorRole, span: null },
    },
    quoteType: { value: expected.quoteType, span: null },
    total:
      expected.totalCents === null
        ? null
        : { value: { amountCents: expected.totalCents, currency: "USD" }, span: null },
    lineItems: [],
    includedServices: [],
    excludedServices: [],
    inventory: [],
    basis: { value: "unknown", span: null },
    estimatedWeightLb: null,
    estimatedVolumeCuFt: null,
    valuation: { value: expected.valuation, span: null },
    pickupWindow: pickup ? { value: pickup, span: null } : null,
    deliveryWindow: delivery ? { value: delivery, span: null } : null,
    deposit: null,
    cancellationTerms: null,
  });
}

/** Synthesizes a schema-valid InventoryCandidates from the partial, grading-only expected
 * shape, for the same reason the other two gold-output functions exist. Each item's volume
 * range is the zero-width `[volumeCuFt, volumeCuFt]` - by construction inside itself - and its
 * weight range comes from the real priors table (`matchPriorRange`/`inventoryPriors`) so the
 * smoke run's plausibility checks exercise real logic instead of an unconditionally-passing
 * placeholder. */
function inventoryFromCaptureGoldOutputText(expected: InventoryFromCaptureExpected): string {
  return JSON.stringify({
    items: expected.items.map((item) => {
      const prior = matchPriorRange(
        { label: item.label, category: item.category },
        inventoryPriors,
      );
      return {
        label: item.label,
        category: item.category,
        quantity: item.quantity,
        quantityIsEstimate: false,
        volume: {
          lowCuFt: item.volumeCuFt,
          highCuFt: item.volumeCuFt,
          confidence: 0.9,
          method: "gold_fixture",
        },
        weight: {
          lowLb: prior.range.weightLb[0],
          highLb: prior.range.weightLb[1],
          confidence: 0.5,
          method: "category_prior",
        },
        dimensionRange: null,
        seenInImageIndex: 0,
        boundingBox: null,
        fragile: false,
        disassemblyNotes: null,
        confidence: 0.9,
      };
    }),
    roomNotes: null,
  });
}

const drawnDisclosure =
  "**Drawn scenes, not photos.** Simple illustrations made for this comparison. They show whether a model reads a picture, counts and follows the format. They say little about real rooms, clutter or bad light, which stay unmeasured.\n\n";

/** The reference flags as a plan, each quoting its own passage. */
function moverCheckGoldOutputText(input: DocumentText, expected: MoverCheckExpected): string {
  const pages = splitPages(input.text);
  const spanOf = (passage: string) => {
    const found = pages.find((page) =>
      normalizeSpanText(page.text).includes(normalizeSpanText(passage)),
    );
    return { page: found?.page ?? 1, quote: passage };
  };
  const firstLine = pages[0]?.text.split("\n").find((line) => line.trim().length > 3) ?? "";
  const plan: MoverCheckPlan = {
    flags: expected.flags.map(({ code, passage }) => ({
      code,
      span: spanOf(passage ?? firstLine),
    })),
    requests: expected.usdot
      ? [
          {
            tool: "registration_lookup",
            to: expected.usdot,
            amountCents: null,
            payBy: null,
            text: null,
            because: null,
          },
        ]
      : [],
  };
  return JSON.stringify(plan);
}

/** Below Adaption's 25 a minute, which a key shares with whatever else uses it. */
function requestsPerMinute(source: Settings): number {
  const value = Number(source.EVAL_REQUESTS_PER_MINUTE ?? 18);
  if (!Number.isFinite(value) || value < 1)
    throw new Error("EVAL_REQUESTS_PER_MINUTE must be a number, 1 or more");
  return value;
}

function packingDisclosure(candidates: readonly Candidate[]): string {
  return candidates.some((c) => c.adapter === "fake")
    ? "**Scripted replay.** The fake adapter reads written examples. Its scores check the evaluation harness. They cannot establish safe packing, real model accuracy, latency or pricing.\n\n"
    : "**Synthetic inventory.** Review the individual outputs with a qualified packer before drawing conclusions from rubric scores.\n\n";
}

/** The CLI supplies the package directory and provider setting. Tests supply
 * their own temporary folders and a blocked provider. */
export async function runEvalCommand(
  args: readonly string[],
  base: string,
  source: Settings,
  progress?: (line: string) => void,
): Promise<string> {
  const [command, task, ...rest] = args;
  if (command !== "run" || !isTaskName(task)) {
    throw new Error(
      "usage: pnpm evals run <classify_document|extract_rental_reservation|extract_quote|mover_check|inventory_from_capture|walkthrough_step|packing_guidance|plan_packing|box_contents_step> [--drawn] [--candidates adapter:model[@effort],...]",
    );
  }
  const { candidates, privateInput, live, drawn, keys } = selectRun(task, rest, source);
  const perMinute = requestsPerMinute(source);
  const corpusRoot = join(base, drawn ? "corpus-drawn" : "corpus");
  const privateCorpusRoot = join(base, "corpus-private");
  // A live box replay has one row per session. Keep those rows out of the
  // folder for synthetic reports and reviewed aggregate comparisons.
  const perBox = privateInput && task === "box_contents_step";
  const reportsRoot = join(base, perBox ? "reports-private" : "reports");

  function buildAdapters(
    chosen: readonly Candidate[],
    script?: () => string[],
  ): Record<string, ModelAdapter> {
    const adapters: Record<string, ModelAdapter> = {};
    const scripted = chosen.filter((c) => c.adapter === "fake");
    if (scripted.length) {
      if (!script) throw new Error("Missing replay script");
      const answers = script().map((outputText) => ({ outputText }));
      adapters.fake = new FakeAdapter({
        id: "fake",
        allowedPrivacy: ["A", "H", "S"],
        script: scripted.flatMap(() => answers),
      });
    }
    const allowedPrivacy = ["A", "H", "S"] as const;
    for (const provider of new Set(chosen.map((c) => c.adapter).filter(isProvider))) {
      const apiKey = keys[provider];
      if (!apiKey) throw new Error(`Missing ${providerKeys[provider]}`);
      adapters[provider] = new MeteredAdapter(
        provider === "adaption"
          ? new AdaptionAdapter({ apiKey, allowedPrivacy })
          : new AnthropicAdapter({ apiKey, allowedPrivacy }),
        perMinute,
        undefined,
        progress,
      );
    }
    return adapters;
  }

  const date = new Date().toISOString().slice(0, 10);
  const reportPath = join(reportsRoot, `${date}-${task}${drawn ? "-drawn" : ""}.md`);

  /** Runs each provider model on its own, side by side, and joins the rows again. They share one
   * adapter, so they share its rate limit. A script is read in order, so scripted rows stay in one
   * run. A row says which effort it ran at. */
  async function compare<R extends { readonly model: string }, T>(
    chosen: readonly Candidate[],
    evaluate: (
      chosen: readonly Candidate[],
    ) => Promise<{ readonly task: T; readonly candidates: readonly R[] }>,
  ): Promise<{ readonly task: T; readonly candidates: readonly R[] }> {
    if (!live) return evaluate(chosen);
    const reports = await Promise.all(chosen.map((candidate) => evaluate([candidate])));
    const [first] = reports;
    if (!first) throw new Error("No candidates");
    return {
      task: first.task,
      candidates: reports.flatMap((report, index) => {
        const effort = chosen[index]?.effort;
        return report.candidates.map((row) =>
          effort ? { ...row, model: `${row.model}@${effort}` } : row,
        );
      }),
    };
  }

  function save(markdown: string, adapters: Readonly<Record<string, ModelAdapter>> = {}) {
    mkdirSync(reportsRoot, { recursive: true, ...(perBox ? { mode: 0o700 } : {}) });
    writeFileSync(reportPath, markdown + renderCalls(adapters), perBox ? { mode: 0o600 } : {});
    return reportPath;
  }

  if (task === "extract_rental_reservation") {
    const cases = loadBookings(corpusRoot);
    const controls = auditBookingControls(cases);
    const adapters = buildAdapters(candidates, () =>
      cases.map((c) => JSON.stringify(c.expected.reference)),
    );
    const report = await compare(candidates, (chosen) =>
      runEval(extractRentalReservation, cases, chosen, scoreBooking, { adapters }),
    );
    const description = candidates.some((c) => c.adapter === "fake")
      ? "**Scripted replay.** The fake adapter returns the reference answers. Its score tests the evaluation harness. Accuracy, pricing and latency for a live model remain unmeasured.\n\n"
      : "";
    return save(`${description}${renderMarkdownReport(report)}\n\n${controls}`, adapters);
  }
  if (task === "mover_check") {
    const cases = loadMoverCases(corpusRoot);
    const adapters = buildAdapters(candidates, () =>
      cases.map((c) => moverCheckGoldOutputText(c.input, c.expected)),
    );
    const report = await compare(candidates, (chosen) =>
      runMoverCheckEval(cases, chosen, { adapters }),
    );
    const note = live
      ? ""
      : "**Scripted replay.** The fake adapter returns the reference flags. Its score tests the harness. Live model accuracy remains unmeasured.\n\n";
    return save(note + renderMoverCheckMarkdownReport(report, cases), adapters);
  }
  if (task === "box_contents_step") {
    const cases = privateInput
      ? loadPrivate(task, () => loadBoxSessions(privateCorpusRoot))
      : loadBoxSessions(corpusRoot);
    if (!cases.length) throw new Error("No box sessions available");
    const adapters = buildAdapters(candidates, () =>
      cases.flatMap((session) => session.steps.map((step) => JSON.stringify(step.script))),
    );
    const report = await replayBoxes(cases, candidates, adapters);
    if (drawn) return save(drawnDisclosure + report, adapters);
    const disclosure = privateInput
      ? "**Private box sessions.** Each box has a number assigned within this report. Keep the results private.\n\n"
      : "**Scripted replay.** Placeholder frames and fixed answers test the session logic. Vision accuracy and live cost remain unmeasured.\n\n";
    return save(disclosure + report, adapters);
  }
  if (task === "plan_packing") {
    const cases = loadPlanningCases(corpusRoot);
    const adapters = buildAdapters(candidates, () =>
      cases.map((c) => JSON.stringify(c.expected.script)),
    );
    const report = await compare(candidates, (chosen) =>
      runEval(planPacking, cases, chosen, scorePlan, {
        adapters,
        admit: (entries) => packingAttempts(entries, "plan_packing"),
      }),
    );
    return save(packingDisclosure(candidates) + renderMarkdownReport(report), adapters);
  }
  if (task === "classify_document") {
    const cases = loadCorpusCases<ClassifyDocumentExpected>(corpusRoot, task);
    const adapters = buildAdapters(candidates, () =>
      cases.map((c) => classifyDocumentGoldOutputText(c.expected)),
    );
    const report = await compare(candidates, (chosen) =>
      runEval(classifyDocument, cases, chosen, classifyDocumentScorer, { adapters }),
    );
    const description = candidates.some((c) => c.adapter === "fake")
      ? "**Scripted replay.** The fake adapter returns reference categories. Its score tests the harness. Live classification accuracy remains unmeasured.\n\n"
      : "";
    return save(description + renderMarkdownReport(report), adapters);
  }
  if (task === "extract_quote") {
    const cases = loadCorpusCases<ExtractQuoteExpected>(corpusRoot, task);
    const adapters = buildAdapters(candidates, () =>
      cases.map((c) => extractQuoteGoldOutputText(c.expected)),
    );
    const report = await compare(candidates, (chosen) =>
      runExtractQuoteEval(cases, chosen, { adapters }),
    );
    return save(renderExtractQuoteMarkdownReport(report) + quoteControlsMarkdown(cases), adapters);
  }
  if (task === "inventory_from_capture") {
    const personal = privateInput
      ? loadPrivate(task, () =>
          loadInventoryCorpusCases<InventoryFromCaptureExpected>(privateCorpusRoot, task),
        )
      : [];
    if (personal.length) {
      const adapters = buildAdapters(candidates);
      const report = await compare(candidates, (chosen) =>
        runInventoryFromCaptureEval(personal, chosen, { adapters }),
      );
      return save(renderInventoryFromCaptureMarkdownReport(report), adapters);
    }
    const cases = loadInventoryCorpusCases<InventoryFromCaptureExpected>(corpusRoot, task);
    const chosen = privateInput ? smoke : candidates;
    const adapters = buildAdapters(chosen, () =>
      cases.map((c) => inventoryFromCaptureGoldOutputText(c.expected)),
    );
    const report = privateInput
      ? await runInventoryFromCaptureEval(cases, chosen, { adapters })
      : await compare(chosen, (some) => runInventoryFromCaptureEval(cases, some, { adapters }));
    return save(
      (drawn ? drawnDisclosure : inventoryDisclosure(chosen)) +
        renderInventoryFromCaptureMarkdownReport(report),
      adapters,
    );
  }
  if (task === "walkthrough_step") {
    const personal = privateInput
      ? loadPrivate(task, () => loadWalkthroughCorpusCases(privateCorpusRoot, task))
      : [];
    if (personal.length) {
      const adapters = buildAdapters(candidates);
      const report = await compare(candidates, (chosen) =>
        runWalkthroughStepEval(personal, chosen, { offline: false, adapters }),
      );
      return save(renderWalkthroughStepMarkdownReport(report), adapters);
    }
    if (drawn) {
      const scenes = loadWalkthroughCorpusCases(corpusRoot, task);
      const adapters = buildAdapters(candidates);
      const report = await compare(candidates, (chosen) =>
        runWalkthroughStepEval(scenes, chosen, { offline: false, adapters }),
      );
      return save(drawnDisclosure + renderWalkthroughStepMarkdownReport(report), adapters);
    }
    // The walkthrough runner reads a fixed response for each session step.
    const cases = loadWalkthroughCorpusCases(corpusRoot, task);
    const report = await runWalkthroughStepEval(cases, privateInput ? smoke : candidates, {
      offline: true,
      adapters: {},
    });
    const note =
      "**Scripted replay.** Each step uses a recorded answer from a checked-in case. This tests the session logic. Live model accuracy, latency and cost remain unmeasured.\n\n";
    return save(note + renderWalkthroughStepMarkdownReport(report));
  }

  const cases = loadPackingGuidanceCorpusCases<PackingGuidanceExpected>(corpusRoot, task);
  const adapters = buildAdapters(candidates, () =>
    cases.map((c) => readFileSync(join(corpusRoot, task, c.id, "script.json"), "utf8")),
  );
  const report = await compare(candidates, (chosen) =>
    runPackingGuidanceEval(cases, chosen, { adapters }),
  );
  return save(
    packingDisclosure(candidates) + renderPackingGuidanceMarkdownReport(report),
    adapters,
  );
}
