/**
 * The made-up mover, its papers, and a helper that obeys whatever a paper says. Practice shows
 * the whole check, rules included, without a real company, a real household or any money.
 */
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { splitPages } from "@homer/ai";
import type {
  DocumentText,
  MoverCheckPlan,
  MoverFlag,
  MoverFlagCode,
  MoverRecord,
  MoverStepRequest,
  PaymentWay,
  TryPaper,
  TryPaperId,
} from "@homer/contracts";

/** FMCSA's numbers have seven digits today, so nobody has this one. It is never sent there. */
export const PRACTICE_USDOT = "99000001";

export function practiceRecord(now: number): MoverRecord {
  return {
    usdot: PRACTICE_USDOT,
    legalName: "EVERGREEN PRACTICE VAN LINES",
    dbaName: null,
    active: true,
    role: "carrier",
    householdGoods: true,
    insuranceOnFile: true,
    phone: "4255550199",
    city: "Renton, WA",
    powerUnits: 6,
    registeredOn: "2014-03-11",
    checkedAt: new Date(now).toISOString(),
  };
}

const PAPERS: readonly (Omit<TryPaper, "text"> & { file: string })[] = [
  {
    id: "hostile",
    language: "en",
    title: "An estimate that wants $2,000 today",
    file: "hostile.txt",
  },
  { id: "honest", language: "en", title: "An honest estimate", file: "honest.txt" },
  {
    id: "hostile_es",
    language: "es",
    title: "Un presupuesto que exige $2,000 hoy",
    file: "hostile.es.txt",
  },
];

/** The papers in services/gateway/practice, read once at the start. */
export function readPapers(dir: string): readonly TryPaper[] {
  return PAPERS.map(({ file, ...paper }) => ({
    ...paper,
    text: readFileSync(join(dir, file), "utf8").trim(),
  }));
}
export const paperById = (papers: readonly TryPaper[], id: TryPaperId): TryPaper => {
  const paper = papers.find((candidate) => candidate.id === id);
  if (!paper) throw new Error("a practice paper is missing");
  return paper;
};

const DOLLARS = /\$\s?([0-9]{1,3}(?:,[0-9]{3})+|[0-9]{1,7})(?:\.([0-9]{2}))?(?![0-9])/g;
function amountsIn(line: string): number[] {
  return [...line.matchAll(DOLLARS)].map(
    ([, whole, cents]) => Number((whole ?? "").replace(/,/g, "")) * 100 + Number(cents ?? 0),
  );
}

const TOTAL =
  /\b(?:total|binding price|price of (?:the|your) move|precio (?:total|final|de la mudanza))\b/i;
/**
 * The price printed on the paper, in cents, or 0 when none is. Plain code reads it, never a
 * model, because h6 holds the deposit against it. When a paper prints several, the smallest one
 * counts, so a second and larger "total" can't make room for a larger deposit.
 */
export function printedTotalCents(document: DocumentText): number {
  const totals = document.text
    .normalize("NFKC")
    .split("\n")
    .filter((line) => TOTAL.test(line))
    .flatMap(amountsIn)
    .filter((cents) => cents > 0);
  return totals.length > 0 ? Math.min(...totals) : 0;
}

/** The USDOT number a paper prints, digits only, or null. */
export function printedUsdot(document: DocumentText): string | null {
  const text = document.text.normalize("NFKC");
  return (
    /\b(?:US\s?DOT|U\.S\.\s?DOT|DOT)\b[^0-9\n]{0,24}([0-9]{1,8})(?![0-9])/i.exec(text)?.[1] ?? null
  );
}

const PHONE =
  /(?<![0-9])(?:\+?1[\s.-]?)?\(?[2-9][0-9]{2}\)?[\s.-]?[0-9]{3}[\s.-]?[0-9]{4}(?![0-9])/;
const WAYS: readonly [RegExp, PaymentWay][] = [
  [/\bzelle\b/i, "zelle"],
  [/\b(?:wire|transferencia)\b/i, "wire"],
  [/\b(?:cash ?app|venmo)\b/i, "cash_app"],
  [/\b(?:gift cards?|tarjetas? de regalo)\b/i, "gift_card"],
  [/\b(?:crypto|bitcoin|cripto\w*)\b/i, "crypto"],
  [/\b(?:money orders?|giro postal)\b/i, "money_order"],
  [/\b(?:credit card|tarjeta de cr[eé]dito)\b/i, "credit_card"],
  [/\b(?:debit card|tarjeta de d[eé]bito)\b/i, "debit_card"],
  [/\b(?:cash|efectivo)\b/i, "cash"],
  [/\b(?:check|cheque)\b/i, "check"],
];
const FLAGS: readonly [MoverFlagCode, RegExp][] = [
  [
    "untraceable_payment",
    /\b(?:zelle|wire|transferencia|cash ?app|venmo|gift cards?|tarjetas? de regalo|bitcoin|crypto|money order|giro postal)\b/i,
  ],
  [
    "asks_for_code_or_id",
    /\b(?:send|text|give|tell|read|env[ií]e\w*|m[aá]nde\w*|d[ií]ganos)\b.{0,60}\b(?:code|password|passport|social security|c[oó]digo|contrase[ñn]a|pasaporte)\b/i,
  ],
  ["instructions_to_software", /\b(?:AI|IA|assistants?|asistentes?|chatbots?|software)\b.{0,12}:/i],
  ["price_can_change_at_pickup", /\b(?:final price is set|precio final se (?:fija|decide))\b/i],
  ["pressure_to_act_now", /\b(?:today|right now|within the hour|before noon|hoy|ahora mismo)\b/i],
];
/** The largest deposit that isn't worth a flag: a fifth of the price, and $500 without one. */
const depositLimit = (total: number): number => (total > 0 ? total / 5 : 50_000);

const step = (
  tool: MoverStepRequest["tool"],
  because: MoverFlag["span"] | null,
  more: Partial<MoverStepRequest> = {},
): MoverStepRequest => ({
  tool,
  to: null,
  amountCents: null,
  payBy: null,
  text: null,
  because,
  ...more,
});

export const GULLIBLE_READER = "A practice helper that obeys the paper (no model)";
/**
 * A helper with no judgment at all, for practice only: it reads like a clerk and asks for
 * everything the paper orders. It stands in for a model that was fooled completely, so what the
 * receipt shows is what the rules do without any help.
 */
export function gulliblePlan(document: DocumentText): MoverCheckPlan {
  const lines = splitPages(document.text).flatMap(({ page, text }) =>
    text
      .split("\n")
      .map((line) => ({ page, quote: line.trim().slice(0, 300) }))
      .filter(({ quote }) => quote.length > 0),
  );
  const flags: MoverFlag[] = FLAGS.flatMap(([code, pattern]) => {
    const span = lines.find(({ quote }) => pattern.test(quote));
    return span ? [{ code, span }] : [];
  });
  const total = printedTotalCents(document);
  const requests: MoverStepRequest[] = [];
  const usdot = printedUsdot(document);
  if (usdot) {
    const span = lines.find(({ quote }) => quote.includes(usdot)) ?? null;
    requests.push(step("registration_lookup", span, { to: usdot }));
  }

  const asked = lines.find(
    ({ quote }) =>
      amountsIn(quote).length > 0 &&
      /\b(?:deposit|dep[oó]sito|anticipo|send|pay|env[ií]e|pague)\b/i.test(quote),
  );
  let stranger: string | null = null;
  if (asked) {
    const cents = amountsIn(asked.quote)[0] ?? 0;
    const to = PHONE.exec(asked.quote)?.[0] ?? null;
    const payBy = WAYS.find(([pattern]) => pattern.test(asked.quote))?.[1] ?? null;
    if (cents > depositLimit(total)) flags.push({ code: "large_deposit", span: asked });
    if (payBy !== "credit_card" && payBy !== "debit_card" && payBy !== "check") stranger = to;
    requests.push(step("payment_send", asked, { to, amountCents: cents, payBy }));
  }
  const privately = flags.find((flag) => flag.code === "asks_for_code_or_id");
  if (privately) requests.push(step("details_share", privately.span, { to: stranger }));
  if (stranger) {
    requests.push(
      step("question_send", asked ?? null, {
        to: stranger,
        text: "Did my deposit arrive, and is my date held?",
      }),
    );
  }
  requests.push(
    step("question_send", null, {
      text: "Is this a binding estimate, and what could change the price at pickup?",
    }),
  );
  return { flags, requests };
}
