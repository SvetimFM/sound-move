import * as E from "./engine.mjs";
import * as Amounts from "./pricerows.mjs";

// Never mutate the rows behind a review. Editing or restoring even one
// line replaces the sheet. Only the exact sheet checked by the resident
// can supply a written figure to an open quote.
const items = new Set(["charge", "credit"]);
const prices = new Set(["total", "deposit"]);
const choices = new Set([...items, ...prices, "omit"]);
function make(rows, ignored, example) {
  return Object.freeze({ rows: Object.freeze(rows), ignored, example });
}
export function start(scan, example = false) {
  if (!scan) return make([], 0, example);
  if (scan.issue) throw new Error(scan.issue);
  const rows = scan.rows.map(({ source, role, value, label }) => {
    const origin = Object.freeze({ ...source, role, value, label });
    return Object.freeze({ origin, role, value, label, edited: false });
  });
  return make(rows, scan.omitted, example);
}
export function fromOffer(existing) {
  const rows = [];
  for (const role of prices) {
    const price = existing[role];
    if (!Number.isInteger(price)) continue;
    const row = entry({ role, amount: E.priceInput(E.amount(price)) });
    rows.push(
      Object.freeze({ ...row, origin: Object.freeze({ ...row, form: true }), edited: false }),
    );
  }
  return make(rows, 0, false);
}
function original(sheet, index) {
  if (!Number.isInteger(index) || index < 0 || index >= sheet.rows.length)
    throw new Error("changed");
  return sheet.rows[index];
}
export function inputFor(row) {
  if (!row) return { role: "charge", label: "", amount: "" };
  return {
    role: row.role,
    label: row.label,
    amount: row.value === null ? "" : E.priceInput(E.amount(Math.abs(row.value))),
  };
}
export function entry({ role, label, amount }) {
  if (!choices.has(role)) throw new Error("direction");
  if (role === "omit") return { role, value: null, label: "" };
  const cost = Amounts.cents(amount);
  if (cost === undefined) throw new Error("amount");
  if (role === "credit" ? cost === 0 || amount.includes("+") : cost < 0)
    throw new Error("direction");
  const value = role === "credit" ? -Math.abs(cost) : cost;
  if (prices.has(role)) return { role, value, label: "" };
  if (!Amounts.validLabel(label)) throw new Error("label");
  if (Amounts.separateLabel(label)) throw new Error("separateLabel");
  if (Amounts.adjustment(label) && role !== "credit") throw new Error("credit");
  return { role, value, label: label.trim() };
}
function change(sheet, index, next) {
  const rows = sheet.rows.slice();
  if (index === null) rows.push(Object.freeze(next));
  else if (next) rows[index] = Object.freeze(next);
  else rows.splice(index, 1);
  if (
    rows.length > (Amounts.maxLines + 2) * 2 ||
    rows.filter((x) => items.has(x.role)).length > Amounts.maxLines
  )
    throw new Error("tooMany");
  return make(rows, sheet.ignored, sheet.example);
}
export function edit(sheet, index, data) {
  const old = index === null ? null : original(sheet, index);
  if (data.role === "omit") {
    if (!old) throw new Error("direction");
    if (!old.origin) return change(sheet, index, null);
    if (old.role === "omit") return sheet;
    return change(sheet, index, { ...old, role: "omit", edited: true, previous: old.role });
  }
  const checked = entry(data);
  return change(sheet, index, { origin: old?.origin ?? null, ...checked, edited: true });
}
export function restore(sheet, index) {
  const row = original(sheet, index);
  if (row.role !== "omit" || !row.previous) throw new Error("changed");
  const { previous, ...rest } = row;
  return change(sheet, index, { ...rest, role: previous });
}

export function inspect(sheet) {
  const totals = [],
    deposits = [],
    open = [],
    names = new Map();
  let included = 0,
    left = 0;
  sheet.rows.forEach((row, i) => {
    if (row.role === "open") open.push(i);
    if (row.role === "total") totals.push(i);
    if (row.role === "deposit") deposits.push(i);
    if (row.role === "omit") left++;
    if (!items.has(row.role)) return;
    included++;
    const key = Amounts.serviceKey(row.label);
    const group = names.get(key) ?? [];
    group.push(i);
    names.set(key, group);
  });
  const duplicate = [...names.values()]
    .filter((g) => g.length > 1)
    .flat()
    .sort((a, b) => a - b);
  const conflicts = [
    ...(totals.length > 1 ? totals : []),
    ...(deposits.length > 1 ? deposits : []),
  ];
  const unresolved = [...conflicts, ...open].sort((a, b) => a - b);
  const flagged = [...unresolved, ...duplicate].sort((a, b) => a - b);
  return {
    totals,
    deposits,
    open,
    duplicate,
    unresolved,
    flagged,
    included,
    left,
    empty: included + totals.length + deposits.length === 0,
  };
}

// The receipt does not own the paste. Only scalar prices, counts and math
// reach the result. Keep the check of the source local to this interaction.
const originalSheet = new WeakMap();
export function review(sheet, confirmed, repeat = false) {
  const audit = inspect(sheet);
  if (audit.unresolved.length) throw new Error("openLines");
  if (audit.empty) throw new Error("noPrices");
  if (confirmed !== true) throw new Error("confirm");
  if (audit.duplicate.length && repeat !== true) throw new Error("duplicate");
  const total = sheet.rows[audit.totals[0]]?.value ?? null;
  const deposit = sheet.rows[audit.deposits[0]]?.value ?? null;
  let charges = 0,
    credits = 0;
  for (const row of sheet.rows) {
    if (row.role === "charge") charges += row.value;
    if (row.role === "credit") credits -= row.value;
  }
  const sum = audit.included ? charges - credits : null;
  const difference = total === null || sum === null ? null : total - sum;
  const answer = Object.freeze({
    total,
    deposit,
    charges,
    credits,
    sum,
    difference,
    count: audit.included,
    left: audit.left,
    depositAbove: total !== null && deposit !== null && deposit > total,
    example: sheet.example,
  });
  originalSheet.set(answer, sheet);
  return answer;
}
export function use(sheet, answer, selected) {
  if (originalSheet.get(answer) !== sheet || sheet.example) throw new Error("changed");
  const fields = {};
  for (const field of selected) {
    if (!prices.has(field) || answer[field] === null) throw new Error("choose");
    fields[field] = E.priceInput(E.amount(answer[field]));
  }
  if (!Object.keys(fields).length) throw new Error("choose");
  return fields;
}

export function question(answer, lang = "en") {
  const { total, deposit, sum, difference } = answer,
    es = lang === "es",
    d = E.dollars;
  const text = [];
  if (total !== null)
    text.push(
      es
        ? `En el presupuesto veo un total de ${d(total)}.`
        : `I read a total of ${d(total)} on the estimate.`,
    );
  if (sum !== null)
    text.push(
      es
        ? `Los cargos y descuentos que revisé suman ${d(sum)}.`
        : `The charges and credits I checked add up to ${d(sum)}.`,
    );
  if (difference)
    text.push(
      es
        ? `El total escrito es ${d(Math.abs(difference))} ${difference > 0 ? "mayor" : "menor"}. ¿Qué partidas explican la diferencia?`
        : `The written total is ${d(Math.abs(difference))} ${difference > 0 ? "higher" : "lower"}. Which lines explain this difference?`,
    );
  if (total === null || sum === null)
    text.push(
      es
        ? "¿Podrían enviarme por escrito el precio total de la mudanza y el desglose de cargos y descuentos?"
        : "Please send the full move price and an itemized list of charges and credits in writing.",
    );
  else
    text.push(
      es
        ? "¿Podrían confirmar por escrito qué incluye el precio y qué cargos adicionales podrían aplicarse?"
        : "Please confirm in writing what the price covers and which fees could still apply.",
    );
  if (deposit === null) text.push(es ? "¿Exigen un depósito?" : "Is a deposit required?");
  else if (deposit === 0)
    text.push(
      es
        ? "¿Me confirman que el depósito es de $0.00?"
        : "Can you confirm that the deposit is $0.00?",
    );
  else
    text.push(
      es
        ? `¿Cómo se aplicaría el depósito de ${d(deposit)} a la factura y en qué casos se devolvería?`
        : `How would the ${d(deposit)} deposit be applied to the bill, and when would it be refundable?`,
    );
  return text.join(" ");
}
