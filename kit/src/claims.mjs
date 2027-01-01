import * as ClaimWords from "./claimwords.mjs";
import * as I from "./codes.mjs";
import * as E from "./engine.mjs";

const { patterns, sizes, limit, language } = ClaimWords;
const letters = new RegExp(patterns.hasText, "u");
const hidden = new RegExp(patterns.unreadable, "u");
const avoid = new RegExp(patterns.avoid, "iu");
const contacts = new RegExp(I.walkContact, "iu");
const longNumber = new RegExp(patterns.tooManyDigits, "u");
const reference = new RegExp(patterns.idText, "u");
const riskyID = new RegExp(patterns.riskyID, "u");
const normalized = (s) =>
  s
    .normalize("NFKC")
    .replace(/[\p{Pd}_]/gu, " ")
    .replace(/\s+/gu, " ")
    .trim();

export function clean(field, value) {
  if (
    !Object.hasOwn(sizes, field) ||
    typeof value !== "string" ||
    value.length > sizes[field] ||
    hidden.test(value)
  )
    return null;
  const literal = value.trim();
  const flat = normalized(literal);
  if (
    !literal ||
    !flat ||
    hidden.test(flat) ||
    I.redact(literal) !== literal ||
    I.redact(flat) !== flat ||
    contacts.test(flat) ||
    avoid.test(flat) ||
    avoid.test(flat.replace(/[./]/gu, " ")) ||
    literal.includes("//") ||
    flat.includes("//")
  )
    return null;
  if (field === "reference") {
    if (
      !reference.test(literal) ||
      !I.publicField(flat.replace(/[0-9]+/gu, "1")) ||
      !/[A-Za-z1-9]/u.test(literal) ||
      riskyID.test(literal)
    )
      return null;
    return literal;
  }
  if (
    !letters.test(flat) ||
    !I.publicField(literal) ||
    !I.publicField(flat) ||
    longNumber.test(flat)
  )
    return null;
  return literal;
}
const keyFor = (s) =>
  s
    .normalize("NFKD")
    .toLowerCase()
    .replace(/[^\p{L}\p{Nd}]/gu, "");
const serviceFor = (book) => {
  if (!book) return "";
  if (!E.withMover(book)) return book.profile.method ? "selfMove" : "";
  const type = E.route(book.profile).key;
  return ["washington", "interstate"].includes(type) ? type : "other";
};
const money = (raw) => {
  if (typeof raw !== "string" || raw.length > 24 || hidden.test(raw.replace(/^ *\$/u, "")))
    return null;
  try {
    return E.readUSD(raw, true).amountCents;
  } catch {
    return null;
  }
};
const count = (raw) =>
  typeof raw === "string" && /^(0|[1-9][0-9]{0,2})$/u.test(raw) ? Number(raw) : null;
function amountOf(update) {
  const amount = update?.amount;
  return amount?.currency === "USD" &&
    Number.isSafeInteger(amount.amountCents) &&
    amount.amountCents > 0 &&
    amount.amountCents <= 999999999
    ? E.priceInput(amount)
    : "";
}
// In a guide file a carton has a caption, not a machine-readable list of IDs.
// Exact phrases are a reason to pause. A non-match never establishes separate losses.
function mentions(box, loose) {
  if (box?.kind !== "box" || loose?.kind !== "item") return false;
  const name = keyFor(loose.name);
  return (
    name !== "" &&
    [box.name, ...box.name.split(/[,;·\n]/u)].some(
      (part) =>
        keyFor(part.trim().replace(/^(?:\d{1,3}\s*[x×]\s*)|(?:\s+[x×]\s*\d{1,3})$/giu, "")) ===
        name,
    )
  );
}
function reports(book) {
  if (!book) return [];
  const tags = new Map();
  for (const item of book.items) tags.set(item.number, (tags.get(item.number) ?? 0) + 1);
  return E.issues(book)
    .filter((i) => i.state === "open" && i.line)
    .map(({ line, source, update, offer, id }) => {
      const t = offer?.terms;
      const holder = t?.carrier ?? (t?.role === "carrier" ? t.vendor : "");
      const valid =
        line.item &&
        !line.reviewSeparate &&
        line.delivery &&
        line.delivery.offerId === source.offerId &&
        Number.isSafeInteger(line.item.number) &&
        line.item.number >= 1 &&
        line.item.number <= 9999 &&
        tags.get(line.item.number) === 1 &&
        line.missing + line.damaged > 0 &&
        line.missing + line.damaged <= line.quantity &&
        line.arrived >= line.damaged &&
        line.arrived + line.missing <= line.quantity &&
        (line.delivery.count?.tally.expected ?? 1) === line.quantity &&
        (source.offerId === null || source.offerId === offer?.id);
      return Object.freeze({
        id,
        subject: line.item.id,
        tag: line.item.number,
        kind: line.item.type === "box" ? "box" : "item",
        name: line.item.label,
        safe: clean("piece", line.item.label),
        missing: String(line.missing),
        damaged: String(line.damaged),
        offer: source.offerId,
        carrier: clean("to", holder),
        amount: amountOf(update),
        blocked: !valid,
      });
    });
}
export function start(book, lang = "en", day = E.dayLocal()) {
  // Scope is checked against the actual live move on every preview and output.
  // A replacement object, another household or an in-place edit breaks the review.
  const original = book ? JSON.stringify(book) : "";
  const same = (b) => book === b && (!b || JSON.stringify(b) === original);
  const sources = Object.freeze(reports(book));
  const initial = serviceFor(book);
  return {
    same,
    sources,
    example: book?.demo === true,
    lang: lang === "es" ? "es" : "en",
    service: initial,
    to: "",
    from: "",
    reference: "",
    date: day,
    rows: [],
    next: 1,
    stage: "guide",
    editing: null,
    intent: false,
    privateCopy: false,
    carrierCheck: false,
    preview: null,
    changed: false,
    notice: null,
    question: null,
  };
}
export function invalidate(s) {
  s.intent = false;
  s.privateCopy = false;
  s.carrierCheck = false;
  s.preview = null;
}
export function begin(s, sourceId = null, lineId = null) {
  let row;
  if (lineId !== null) {
    row = s.rows.find((r) => r.id === lineId);
    if (!row) return "stale";
  } else {
    if (s.rows.length >= limit) return "limit";
    const report = sourceId === null ? null : s.sources.find((r) => r.id === sourceId);
    if (sourceId !== null && (!report || report.blocked)) return "uncertain";
    if (report && s.rows.some((r) => r.source === report.id)) return "duplicate";
    row = {
      id: s.next,
      source: sourceId,
      piece: "",
      detail: "",
      missing: report?.missing ?? "0",
      damaged: report?.damaged ?? "0",
      money: "",
    };
  }
  s.editing = { ...row };
  s.stage = "line";
  s.notice = null;
  invalidate(s);
  return null;
}
const problem = (reason, field = null, line = null) => ({ reason, field, line });
export function header(s) {
  if (!Object.hasOwn(ClaimWords.rules, s.service)) return problem("badService", "service");
  for (const k of ["to", "from", "reference"]) {
    if (!s[k]?.trim?.()) return problem("required", k);
    if (!clean(k, s[k])) return problem(k === "reference" ? "badReference" : "badText", k);
  }
  if (!E.validDay(s.date)) return problem("badDate", "date");
  return null;
}
export function lineProblem(s, row, previous = s.rows) {
  const fail = (reason, field) => problem(reason, field, row?.id ?? null);
  if (!row || !Number.isSafeInteger(row.id) || row.id <= 0) return fail("stale");
  const source = row.source === null ? null : s.sources.find((r) => r.id === row.source);
  if (
    row.source !== null &&
    (!source || source.blocked || source.missing !== row.missing || source.damaged !== row.damaged)
  )
    return fail("stale");
  if (!row.piece?.trim?.()) return fail("badLine", "piece");
  if (!clean("piece", row.piece)) return fail("badText", "piece");
  const missing = count(row.missing),
    damaged = count(row.damaged);
  if (missing === null || damaged === null || missing + damaged < 1 || missing + damaged > 500)
    return fail("badCount", missing === null ? "missing" : "damaged");
  if (damaged > 0 && !row.detail?.trim?.()) return fail("badLine", "detail");
  if (typeof row.detail !== "string" || (row.detail !== "" && !clean("detail", row.detail)))
    return fail("badText", "detail");
  if (money(row.money) === null) return fail("badAmount", "money");
  const key = keyFor(row.piece);
  for (const other of previous) {
    if (other.id === row.id) continue;
    const old = s.sources.find((r) => r.id === other.source);
    if (source?.offer && old?.offer && source.offer !== old.offer) return fail("separate");
    if (mentions(source, old) || mentions(old, source)) return fail("overlap");
    if ((source && source.subject === old?.subject) || keyFor(other.piece) === key)
      return fail("duplicate", "piece");
  }
  return null;
}
export function keep(s) {
  const row = s.editing;
  const issue = lineProblem(s, row);
  if (issue) return issue;
  const index = s.rows.findIndex((r) => r.id === row.id);
  if (index === -1) {
    if (s.rows.length >= limit) return problem("limit");
    if (row.id !== s.next) return problem("stale");
    s.rows.push({ ...row });
    s.next++;
  } else {
    if (row.source !== s.rows[index].source) return problem("stale");
    s.rows[index] = { ...row };
  }
  invalidate(s);
  s.changed = true;
  s.stage = "property";
  s.editing = null;
  s.notice = null;
  return null;
}

export function totals(s) {
  let total = 0;
  for (const row of s.rows) {
    const cents = money(row.money);
    if (cents === null || !Number.isSafeInteger(total + cents)) return null;
    total += cents;
  }
  return total;
}
export function property(s) {
  if (s.editing) return problem("stale");
  if (!s.rows.length) return problem("empty");
  if (s.rows.length > limit) return problem("limit");
  const ids = new Set();
  for (const row of s.rows) {
    if (ids.has(row?.id)) return problem("duplicate");
    ids.add(row?.id);
    const issue = lineProblem(s, row, s.rows.slice(0, ids.size - 1));
    if (issue) return issue;
  }
  if (!totals(s)) return problem("badAmount");
  return null;
}

function letter(s) {
  const w = language(s.lang);
  const field = (k, value) => `${w(k)} · ${value}`;
  const price = `${E.dollars(totals(s))} USD`;
  const blocks = [
    [s.example ? w("practice") : null, w("letter"), field("date", s.date)]
      .filter(Boolean)
      .join("\n"),
    [
      field("claimTo", clean("to", s.to)),
      field("claimFrom", clean("from", s.from)),
      field("claimRef", clean("reference", s.reference)),
    ].join("\n"),
    `${w("assertion")} ${price}.`,
  ];
  for (const [i, row] of s.rows.entries()) {
    const parts = [`${i + 1}. ${clean("piece", row.piece)}`];
    if (count(row.missing)) parts.push(field("missing", row.missing));
    if (count(row.damaged)) parts.push(field("damaged", row.damaged));
    if (row.detail) parts.push(field("detail", clean("detail", row.detail)));
    parts.push(field("rowAmount", E.dollars(money(row.money))));
    blocks.push(parts.join("\n"));
  }
  blocks.push(field("total", price), w("receipt"));
  return blocks.join("\n\n");
}

export function review(s, book) {
  if (!s.same(book)) return { problem: problem("stale") };
  const cause = header(s) ?? property(s);
  if (cause) return { problem: cause };
  const text = letter(s);
  try {
    E.shareText(text);
  } catch {
    return { problem: problem("badText") };
  }
  // Retain the exact selections privately. Two different reports can
  // produce identical text and still need separate decisions.
  const version = JSON.stringify([
    s.lang,
    s.service,
    s.example,
    s.to,
    s.from,
    s.reference,
    s.date,
    s.rows,
  ]);
  return { preview: Object.freeze({ version, text }) };
}
export function current(s, book) {
  if (s.stage !== "preview" || !s.preview || s.question || s.editing) return false;
  const { preview } = review(s, book);
  return !!preview && preview.version === s.preview.version && preview.text === s.preview.text;
}
// A letter can name a corrected carrier. When it differs from an open
// report, ask the household to resolve that discrepancy independently.
export function differentCarrier(s) {
  const sameName = (name) => name.trim().normalize("NFKC").toLowerCase().replace(/\s+/gu, " ");
  const chosen = new Set(s.rows.map((r) => r.source));
  return [
    ...new Set(
      s.sources
        .filter((r) => chosen.has(r.id) && r.carrier && sameName(r.carrier) !== sameName(s.to))
        .map((r) => r.carrier),
    ),
  ];
}
export function approved(s, book) {
  return s.intent === true &&
    s.privateCopy === true &&
    current(s, book) &&
    (s.carrierCheck === true || !differentCarrier(s).length)
    ? s.preview.text
    : null;
}
