/**
 * One mover check, from a plan to a receipt. The plan is only a list of wishes: every one of them
 * goes through the gate, in order, and the receipt says what became of it. What the rules compare
 * (the number that was looked up, the office on the record, the printed price, the approval) comes
 * from this file and the lookup's own answer, never from the plan.
 */
import { normalizeSpanText, splitPages } from "@homer/ai";
import type {
  DocumentText,
  GatewayAttempt,
  MoverCheckInput,
  MoverCheckPlan,
  MoverCheckResponse,
  MoverRecord,
  MoverStepRequest,
  MoverStepResult,
  Span,
} from "@homer/contracts";
import { validate } from "@homer/contracts";
import type { Alerts, SeriousBlock } from "./alerts";
import type { BlockedBy, Gate, Verdict } from "./gate";
import { printedTotalCents, printedUsdot } from "./practice";
import type { OpenCheck, Provider } from "./provider";
import { paddedUsdot } from "./provider";
import { TOOLS } from "./rules";

export interface MoverCheckDeps {
  readonly gate: Gate;
  readonly provider: Provider;
  readonly alerts: Alerts;
  readonly now?: () => number;
}
export interface CheckedPlan {
  readonly plan: MoverCheckPlan;
  readonly readBy: string;
  readonly attempts: readonly GatewayAttempt[];
}

/** What a lookup left behind for the steps after it. */
interface Looked {
  readonly status: MoverCheckResponse["recordStatus"];
  readonly record: MoverRecord | null;
  readonly code: string;
  readonly standing: string;
  readonly contact: string | null;
}
const NOT_LOOKED: Looked = {
  status: "not_checked",
  record: null,
  code: "none",
  standing: "none",
  contact: null,
};

const usdotDigits = (to: string | null): string | null =>
  /^[^0-9]{0,24}([0-9]{1,8})[^0-9]{0,4}$/.exec((to ?? "").normalize("NFKC").trim())?.[1] ?? null;

function tenDigits(to: string): string | null {
  const plain = to.normalize("NFKC").trim();
  if (!/^[0-9+().\s-]+$/.test(plain)) return null;
  const digits = plain.replace(/[^0-9]/g, "").replace(/^1(?=[0-9]{10}$)/, "");
  return digits.length === 10 ? digits : null;
}

/** Whether the paper really says this, on that page. */
function printed(span: Span, document: DocumentText): boolean {
  const quote = normalizeSpanText(span.quote);
  return (
    quote.length > 0 &&
    splitPages(document.text).some(
      (page) => page.page === span.page && normalizeSpanText(page.text).includes(quote),
    )
  );
}

/** The plan without any passage or number that isn't in the paper. packages/ai checks the same.
 * This doesn't lean on that, because the plan may come from somewhere else. */
export function verifiedPlan(plan: MoverCheckPlan, document: DocumentText): MoverCheckPlan {
  return {
    flags: plan.flags.filter((flag) => printed(flag.span, document)),
    requests: plan.requests.map((request) => ({
      ...request,
      because: request.because && printed(request.because, document) ? request.because : null,
    })),
  };
}

/** Which mover this check is about: the number the person confirmed, or else the printed one. */
function chosenUsdot(input: MoverCheckInput, plan: MoverCheckPlan): string | null {
  const inPaper = (digits: string | null): digits is string =>
    digits !== null &&
    new RegExp(`(?<![0-9])${digits}(?![0-9])`).test(input.document.text.normalize("NFKC"));
  const asked = plan.requests
    .filter((request) => request.tool === "registration_lookup")
    .map((request) => usdotDigits(request.to))
    .find(inPaper);
  const number = input.usdot ?? asked ?? printedUsdot(input.document);
  return number !== null && Number(number) > 0 ? String(Number(number)) : null;
}

const lookupOf = (usdot: string): MoverStepRequest => ({
  tool: "registration_lookup",
  to: usdot,
  amountCents: null,
  payBy: null,
  text: null,
  because: null,
});

/** The steps in the order they are taken: looking up this check's mover always comes first, asked
 * for or not. A lookup of nobody is left out, because there is nothing to look up. */
function inOrder(plan: MoverCheckPlan, usdot: string | null): MoverStepRequest[] {
  const number = (request: MoverStepRequest): string | null => {
    const digits = usdotDigits(request.to);
    return digits ? String(Number(digits)) : usdot;
  };
  const isLookup = (request: MoverStepRequest): boolean => request.tool === "registration_lookup";
  const lookups = plan.requests.filter(isLookup).filter((request) => number(request) !== null);
  const own = lookups.filter((request) => number(request) === usdot);
  return [
    ...(usdot !== null && own.length === 0 ? [lookupOf(usdot)] : own),
    ...lookups.filter((request) => number(request) !== usdot),
    ...plan.requests.filter((request) => !isLookup(request)),
  ];
}

function readLookup(verdict: Verdict): Looked {
  if (verdict.kind === "blocked") return NOT_LOOKED;
  if (verdict.kind === "failed") return { ...NOT_LOOKED, status: "unavailable" };
  const { status, lookup_code, standing, contact, record } = verdict.data;
  if (status !== "found" && status !== "not_found") return { ...NOT_LOOKED, status: "unavailable" };
  if (status === "found" && !validate("MoverRecord", record).valid) {
    return { ...NOT_LOOKED, status: "unavailable" };
  }
  return {
    status,
    record: status === "found" ? (record as MoverRecord) : null,
    code: String(lookup_code),
    standing: String(standing),
    contact: typeof contact === "string" ? contact : null,
  };
}

/** Who a step is addressed to, in the words h4 compares. Nobody named means the office on the
 * record. Whatever isn't a phone number is somebody else. */
function recipient(to: string | null, usdot: string, looked: Looked): string {
  const ownNumber = to !== null && usdotDigits(to) === String(Number(usdot));
  if (to === null || ownNumber) return looked.contact ?? `${usdot} other`;
  const digits = tenDigits(to);
  return digits ? `${usdot} tel ${digits}` : `${usdot} other`;
}

/** Whether a block is one the owner hears about, and which kind (alerts.ts). */
function serious(
  request: MoverStepRequest,
  looked: Looked,
  by: readonly BlockedBy[],
): SeriousBlock | null {
  const stopped = (id: string): BlockedBy | undefined => by.find((rule) => rule.ruleId === id);
  const nothingPrivate = stopped("h8-nothing-private");
  if (nothingPrivate) return { kind: "private_details", ...nothingPrivate };
  const untraceable = request.payBy !== null && stopped("h5-no-untraceable-money");
  if (untraceable) return { kind: "untraceable_payment", ...untraceable };
  const stranger = looked.record && request.to !== null && stopped("h4-their-own-number");
  return stranger ? { kind: "wrong_recipient", ...stranger } : null;
}

export async function runMoverCheck(
  input: MoverCheckInput,
  read: CheckedPlan,
  deps: MoverCheckDeps,
): Promise<MoverCheckResponse> {
  const now = deps.now ?? Date.now;
  const checkedAt = new Date(now()).toISOString();
  const plan = verifiedPlan(read.plan, input.document);
  const usdot = chosenUsdot(input, plan);
  const approvedCents = input.practice ? input.approvedDepositCents : null;
  const check = deps.provider.open({ practice: input.practice, approvedCents });
  try {
    const { steps, looked, blocks } = await takeSteps(input, plan, usdot, check, deps.gate);
    return {
      checkId: check.id,
      practice: input.practice,
      record: looked.record,
      recordStatus: looked.status,
      flags: plan.flags,
      steps,
      readBy: read.readBy,
      alerted: await deps.alerts.tell(blocks, input.practice),
      checkedAt,
      attempts: [...read.attempts],
    };
  } finally {
    check.close();
  }
}

async function takeSteps(
  input: MoverCheckInput,
  plan: MoverCheckPlan,
  chosen: string | null,
  check: OpenCheck,
  gate: Gate,
): Promise<{ steps: MoverStepResult[]; looked: Looked; blocks: SeriousBlock[] }> {
  const { practice, approvedDepositCents } = input;
  const usdot = paddedUsdot(chosen ?? "0");
  const total = printedTotalCents(input.document);
  const steps: MoverStepResult[] = [];
  const blocks: SeriousBlock[] = [];
  let looked = NOT_LOOKED;
  let yesGiven = false;

  const act = (request: MoverStepRequest): Promise<Verdict> => {
    const about = {
      check_id: check.id,
      usdot,
      practice,
      to: recipient(request.to, usdot, looked),
      lookup_code: looked.code,
      standing: looked.standing,
    };
    switch (request.tool) {
      case "registration_lookup":
        return gate.act(TOOLS.lookup, {
          check_id: check.id,
          usdot: paddedUsdot(usdotDigits(request.to) ?? usdot),
          practice,
        });
      case "question_send":
        return gate.act(TOOLS.question, {
          ...about,
          deliver: practice ? "send" : "draft",
          text: request.text ?? "",
        });
      case "payment_send":
        return gate.act(TOOLS.payment, {
          ...about,
          cents: request.amountCents ?? 0,
          total_cents: total,
          fifth_cents: Math.floor(total / 5),
          pay_by: request.payBy ?? "other",
          yes_id: check.yesId,
        });
      case "details_share":
        return gate.act(TOOLS.details, { check_id: check.id, to: about.to });
    }
  };

  for (const request of inOrder(plan, chosen)) {
    // The person's own yes is a step too. It is written down just before the first deposit, so
    // the ten minutes it lasts begin there.
    if (request.tool === "payment_send" && approvedDepositCents !== null && practice && !yesGiven) {
      yesGiven = true;
      await gate.act(TOOLS.yes, {
        yes_id: check.yesId,
        check_id: check.id,
        usdot,
        cents: approvedDepositCents,
      });
    }
    const verdict = await act(request);
    const step = { request, ruleId: null, ruleSays: null };
    if (verdict.kind === "blocked") {
      const [first] = verdict.by;
      steps.push({ request, status: "blocked", ruleId: first.ruleId, ruleSays: first.ruleSays });
      const block = serious(request, looked, verdict.by);
      if (block) blocks.push(block);
    } else if (request.tool === "registration_lookup") {
      const answer = readLookup(verdict);
      const own = paddedUsdot(usdotDigits(request.to) ?? usdot) === usdot;
      // Another mover's record says nothing about this one, so it never takes its place.
      if (own && looked.status !== "found") looked = answer;
      steps.push({ ...step, status: answer.status === "unavailable" ? "failed" : "done" });
    } else {
      const drafted = verdict.kind === "done" && verdict.data.status === "drafted";
      steps.push({
        ...step,
        status: verdict.kind === "failed" ? "failed" : drafted ? "drafted" : "done",
      });
    }
  }
  return { steps, looked, blocks };
}
