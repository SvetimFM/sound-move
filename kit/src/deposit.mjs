import * as DepositWords from "./depositwords.mjs";
import * as E from "./engine.mjs";

export const maximum = 20;
export const freshRow = () => ({ kind: "rowChoose", value: "" });
export const start = () => ({
  place: "elsewhere",
  kind: "unsure",
  statement: "unknownPaper",
  returned: "unknownReturn",
  checklist: "checkUnknown",
  paid: "",
  written: "",
  amount: "",
  lines: [freshRow()],
  complete: false,
});

export const text = (key, lang) => DepositWords.words[key][lang === "es" ? 1 : 0];
export const paperKnown = (sheet) =>
  sheet.kind === "refundable" && ["breakdown", "clearPaper"].includes(sheet.statement);
export const itemized = (sheet) => sheet.kind === "refundable" && sheet.statement === "breakdown";
export const dirty = (sheet) =>
  Boolean(
    sheet.paid ||
      sheet.written ||
      sheet.amount ||
      sheet.complete ||
      sheet.lines.some((x) => x.value || x.kind !== "rowChoose") ||
      sheet.lines.length !== 1 ||
      sheet.returned !== "unknownReturn" ||
      sheet.statement !== "unknownPaper" ||
      sheet.checklist !== "checkUnknown",
  );

export function cents(input, positive = false) {
  if (typeof input !== "string" || input.length > 36 || /[^\d$, .]/u.test(input)) return null;
  let raw = input.trim();
  // Read an ungrouped decimal comma on a phone. A US thousands group
  // always has three digits. Do not guess mixed punctuation.
  if (/^\$?\d{1,7},\d{1,2}$/.test(raw)) raw = raw.replace(",", ".");
  try {
    return E.readUSD(raw, positive)?.amountCents ?? null;
  } catch {
    return null;
  }
}

const pair = ([key, value]) => ({ key, cents: value });
const difference = (key, a, b, keys) => ({
  key,
  detail: keys[a < b ? 0 : a > b ? 1 : 2],
  cents: Math.abs(a - b),
});
const present = (v) => v !== null;
const options = DepositWords.lists;

export function analyze(sheet) {
  const errors = [];
  const repeated = [];
  const fail = (field, message) => errors.push({ field, message });
  const reasonKeys = new Set();
  const number = (field, value, required, positive = true) => {
    if (!required && typeof value === "string" && /^ *$/.test(value)) return null;
    const n = cents(value, positive);
    if (!present(n)) fail(field, positive ? "positive" : "nonnegative");
    return n;
  };
  const refundable = sheet.kind === "refundable";
  const listed = itemized(sheet);
  const known = paperKnown(sheet);
  if (
    !options.places.includes(sheet.place) ||
    !options.kinds.includes(sheet.kind) ||
    (refundable &&
      (!options.statements.includes(sheet.statement) ||
        !options.returns.includes(sheet.returned) ||
        !options.checks.includes(sheet.checklist)))
  ) {
    return { errors: [{ field: "kind", message: "fix" }], repeated, report: null };
  }

  const paid = refundable ? number("paid", sheet.paid, false) : null;
  const written = known ? number("written", sheet.written, false, false) : null;
  const amount = !refundable
    ? null
    : sheet.returned === "received"
      ? number("amount", sheet.amount, true)
      : sheet.returned === "nothing"
        ? 0
        : null;

  let deductions = known ? 0 : null;
  if (listed) {
    if (!Array.isArray(sheet.lines) || sheet.lines.length === 0) fail("lines", "noRows");
    else if (sheet.lines.length > maximum) fail("lines", "rowLimit");
    else {
      const first = new Map(),
        matches = new Set();
      for (const [i, line] of sheet.lines.entries()) {
        const reason = options.charges.includes(line?.kind) && line.kind !== "rowChoose";
        if (!reason) fail(`kind-${i}`, "addNeeded");
        const n = number(`value-${i}`, line?.value, true);
        if (!reason || !present(n)) continue;
        reasonKeys.add(line.kind);
        const key = `${line.kind}/${n}`;
        if (first.has(key)) {
          matches.add(first.get(key));
          matches.add(i + 1);
        } else first.set(key, i + 1);
        deductions += n;
      }
      repeated.push(...[...matches].sort((a, b) => a - b));
      if (sheet.complete !== true) fail("complete", "checkRows");
    }
  }
  if (errors.length) return { errors, repeated, report: null };

  const amounts = [];
  const differences = [];
  const notes = [];
  const questions = [];
  const guidance = [];
  const sources = [];
  const contacts = [];
  const statementAmount = present(paid) && present(deductions);
  const over = statementAmount && deductions > paid;
  const remainder = statementAmount && !over ? paid - deductions : null;
  for (const [key, n] of [
    ["paid", paid],
    ["amountTotal", deductions],
    ["remains", remainder],
    ["refundPrinted", written],
    ["refundReceived", amount],
  ]) {
    if (present(n)) amounts.push(pair([key, n]));
  }

  if (refundable) {
    if (over) notes.push("over");
    if (present(remainder) && present(written)) {
      differences.push(
        difference("compareWritten", written, remainder, [
          "statedLess",
          "statedMore",
          "statedEqual",
        ]),
      );
    }
    if (present(written) && present(amount)) {
      differences.push(
        difference("compareReceived", amount, written, ["gotLess", "gotMore", "gotEqual"]),
      );
    } else if (present(remainder) && present(amount)) {
      differences.push(
        difference("compareDirect", amount, remainder, ["directLess", "directMore", "directEqual"]),
      );
    }
    if (!known) notes.push(sheet.statement === "mixed" ? "separate" : "noCalculation");
    if (!present(paid)) notes.push("missingDeposit");
    if (known && !present(written)) notes.push("noPaperTotal");
    if (!present(amount)) notes.push("waitReturn");
    notes.push("limits");
  } else {
    notes.push(
      sheet.kind === "alternative"
        ? "alternativeNote"
        : sheet.kind === "different"
          ? "differentNote"
          : "unsureNote",
    );
  }

  const has = (...kinds) => kinds.some((k) => reasonKeys.has(k));
  const damage = has("damage", "staff", "carpet");
  if (!refundable) questions.push(sheet.kind === "alternative" ? "askFee" : "askKind");
  else {
    if (!present(paid)) questions.push("askPaid");
    if (!known || !present(written)) questions.push("askPaper");
    if (sheet.statement === "mixed" || over) questions.push("askSeparate");
    if (sheet.checklist !== "checkYes" && (damage || !known)) questions.push("askCopy");
    if (has("damage", "staff")) questions.push("askDamage");
    if (has("carpet")) questions.push("askCarpet");
    if (has("staff")) questions.push("askStaff");
    if (has("rent")) questions.push("askRent");
    if (has("utility")) questions.push("askUtility");
    if (has("another")) questions.push("askAnother");
    if (repeated.length) questions.push("askRepeat");
    if (differences.some((d) => d.key === "compareWritten" && d.cents)) questions.push("askMath");
    if (differences.some((d) => d.key !== "compareWritten" && d.cents)) questions.push("askReturn");
    if (sheet.statement === "missing" || sheet.returned === "nothing") questions.push("askMail");
    if (!questions.length || !present(amount)) questions.push("askStatus");
  }

  if (sheet.place === "elsewhere") guidance.push("unknownLaw");
  else {
    guidance.push("waScope");
    if (refundable) {
      guidance.push("waTime", "waMail");
      sources.push("returnLaw");
      if (damage) guidance.push("waDamage");
      if (has("carpet")) guidance.push("waCarpet");
      if (has("staff")) guidance.push("waStaff");
      if (has("rent", "utility", "another")) guidance.push("waOther");
      if (damage || !known) {
        if (sheet.checklist === "checkNever") guidance.push("waSigned");
        else if (sheet.checklist !== "checkYes") guidance.push("waCopy");
        sources.push("checklistLaw");
      }
    } else {
      if (sheet.kind === "alternative") guidance.push("waFee");
      else {
        guidance.push("waTerms");
        sources.push("writtenLaw");
      }
      if (sheet.kind !== "different") sources.push("feeLaw");
    }
    if (sheet.place === "seattle") contacts.push("seattleHelp");
    if (sheet.place === "county" || sheet.place === "seattle") contacts.push("localHelp");
    contacts.push("waHelp");
  }
  guidance.push("keep", "safe");
  const opening = refundable ? "letterStart" : "letterPayment";
  const report = { opening, amounts, differences, notes, questions, guidance, sources, contacts };
  return { errors, repeated, report };
}

// Use only closed-set prompts and, on a separate opt-in, the reviewed
// totals. No selected city, payer, name, phone, source URL or raw input.
export function request(sheet, lang = "en", include = false) {
  const { report } = analyze(sheet);
  if (!report) return null;
  const t = (key) => text(key, lang);
  const parts = [t(report.opening)];
  if (include === true && report.amounts.length) {
    const rows = report.amounts.map((row) => `${t(row.key)} · ${E.dollars(row.cents)}`);
    parts.push([t("letterNumbers"), ...rows].join("\n"));
  }
  parts.push(report.questions.map((key) => `• ${t(key)}`).join("\n"), t("letterEnd"));
  return parts.join("\n\n");
}
