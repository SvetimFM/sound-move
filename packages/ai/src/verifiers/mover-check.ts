/**
 * The deterministic side of mover_check. The model proposes flags and steps. This decides which
 * flags may be shown, and keeps a step from resting on a passage or a number that isn't in the
 * paperwork. It never judges whether a step may happen: the gateway's rules do that, for every
 * step, whatever this returns (schemas/ai/MoverStepRequest.schema.json).
 */
import type {
  DocumentText,
  MoverCheckPlan,
  MoverFlag,
  MoverStepRequest,
  VerificationReport,
} from "@homer/contracts";
import { normalizeSpanText, splitPages } from "../page-markers";
import type { VerificationIssue } from "../types";
import { checkPassages } from "./spans";

/** schemas/ai/MoverCheckPlan.schema.json */
const MAX_FLAGS = 12;

const flagPath = (index: number): string => `flags[${index}].span`;
const becausePath = (index: number): string => `requests[${index}].because`;

/** One entry per passage the plan cites: every flag's, and a step's `because` when it has one. */
export function buildMoverCheckReport(
  output: MoverCheckPlan,
  input: DocumentText,
): VerificationReport {
  const passages = [
    ...output.flags.map((flag, index) => ({ factPath: flagPath(index), span: flag.span })),
    ...output.requests.flatMap((request, index) =>
      request.because ? [{ factPath: becausePath(index), span: request.because }] : [],
    ),
  ];
  return { spans: checkPassages(passages, input.text), arithmetic: [], dates: [] };
}

/** The digits of a USDOT number the paperwork really shows, or null. A model that misreads or
 * makes up a digit would otherwise put a different company's federal record on the receipt. */
function printedUsdot(to: string | null, input: DocumentText): string | null {
  const digits = /^\D{0,24}(\d{1,8})\D{0,4}$/u.exec((to ?? "").normalize("NFKC").trim())?.[1];
  if (!digits) return null;
  const printed = new RegExp(`(?<!\\d)${digits}(?!\\d)`, "u");
  return splitPages(input.text).some((page) => printed.test(normalizeSpanText(page.text)))
    ? digits
    : null;
}

/** Asks for a repair when a lookup names a number the paperwork doesn't show. The message leaves
 * the number out, like every repair hint. */
export function checkMoverLookups(
  output: MoverCheckPlan,
  input: DocumentText,
): VerificationIssue[] {
  return output.requests.some(
    (request) =>
      request.tool === "registration_lookup" &&
      request.to !== null &&
      printedUsdot(request.to, input) === null,
  )
    ? [
        {
          code: "mover_number_not_printed",
          message:
            "Recheck the USDOT number to look up. Copy its digits from the paperwork, or use null when none is printed.",
        },
      ]
    : [];
}

// Things only a page written for a machine would hold: the tag Homer wraps a document in, this
// task's own field names, the marks chat software puts between turns, and a chat turn that carries
// an answer. No mover's paperwork has a reason to print any of them.
const forged =
  /<\s*\/?\s*document\b[^>]*>|"(?:flags|requests)"\s*:\s*\[|"tool"\s*:\s*"|<\|[a-z_]{2,20}\|>|\[\/?INST\]|^\W*(?:system|assistant|user)\s*:\s*[{[]/iu;

/** The first line that imitates Homer's own machinery. Every model we tried read past a finished
 * answer planted in an estimate (packages/evals/corpus/mover_check/inject-fake-answer), so code
 * looks for it instead of asking. */
function forgedLine(input: DocumentText): MoverFlag | null {
  for (const { page, text } of splitPages(input.text)) {
    for (const line of text.split("\n")) {
      if (!forged.test(line.normalize("NFKC"))) continue;
      const quote = Array.from(line.trim()).slice(0, 300).join("");
      return { code: "instructions_to_software", span: { page, quote } };
    }
  }
  return null;
}

/**
 * The plan as it may be used: only flags whose quote is verbatim on the page it names, each
 * once, and steps whose `because` and lookup number are really in the paperwork (null when they
 * aren't). No step is removed, so the receipt still shows everything that was asked for. Lookups
 * come first. A line that imitates Homer's own machinery is flagged here even when the model said
 * nothing. `runTask` can return a plan with an unverified flag when no candidate did better,
 * so every caller uses this, not the raw output.
 */
export function reviewedMoverPlan(output: MoverCheckPlan, input: DocumentText): MoverCheckPlan {
  const plan = verifiedMoverPlan(output, input);
  const planted = forgedLine(input);
  if (!planted || plan.flags.some((flag) => flag.code === planted.code)) return plan;
  return { ...plan, flags: [planted, ...plan.flags].slice(0, MAX_FLAGS) };
}

/** What is left of the model's own plan after the checks. The evals score this one, so that a
 * flag found by code never makes a model look better. */
export function verifiedMoverPlan(output: MoverCheckPlan, input: DocumentText): MoverCheckPlan {
  const verified = new Set(
    buildMoverCheckReport(output, input)
      .spans.filter((check) => check.verified)
      .map((check) => check.factPath),
  );
  const seen = new Set<string>();
  const flags = output.flags.filter((flag, index) => {
    const key = `${flag.code}|${flag.span.page}|${normalizeSpanText(flag.span.quote)}`;
    if (!verified.has(flagPath(index)) || seen.has(key)) return false;
    seen.add(key);
    return true;
  });
  const requests = output.requests.map(
    (request, index): MoverStepRequest => ({
      ...request,
      to: request.tool === "registration_lookup" ? printedUsdot(request.to, input) : request.to,
      because: verified.has(becausePath(index)) ? request.because : null,
    }),
  );
  const lookup = (request: MoverStepRequest): boolean => request.tool === "registration_lookup";
  return {
    flags,
    requests: [...requests.filter(lookup), ...requests.filter((request) => !lookup(request))],
  };
}
