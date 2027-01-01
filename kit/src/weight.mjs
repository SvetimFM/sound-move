import * as Wt from "./weightwords.mjs";

const { patterns, tickets } = Wt;
const number = new RegExp(`^${patterns.amountPattern}$`, "u");
const row = new RegExp(`^${patterns.rowPattern}$`, "u");
const uncertain = new RegExp(patterns.uncertainPattern, "u");
const otherUnit = new RegExp(patterns.otherUnitsPattern, "u");
const ticket = new RegExp(patterns.ticketPattern, "u");
const hidden = new RegExp(patterns.hiddenPattern, "u");
const clean = (s) => s.replace(/^ +| +$/g, "");

// Input and output use US notation in both languages. Keep arithmetic in
// integer hundredths. Empty, invalid and valid are distinct in compare().
export function pounds(text) {
  if (typeof text !== "string" || text.length > 32) return null;
  const value = clean(text);
  if (!number.test(value)) return null;
  const [whole, part = ""] = value.replaceAll(",", "").split(".");
  const n = Number(whole) * 100 + Number(part.padEnd(2, "0"));
  return n > 0 && n <= 200000000 ? n : null;
}
export function digits(n, signed = false) {
  const sign = n < 0 ? "−" : signed && n > 0 ? "+" : "";
  const whole = String(Math.floor(Math.abs(n) / 100)).replace(/\B(?=(\d{3})+(?!\d))/g, ",");
  const part = Math.abs(n) % 100;
  return sign + whole + (part ? `.${String(part).padStart(2, "0")}` : "");
}
// All-or-nothing recognition. No source text or unrelated information
// crosses this function boundary, even on failure.
export function readLines(text) {
  if (typeof text !== "string" || !text || text.length > 4096) return null;
  const lines = text.replaceAll("\r\n", "\n").replaceAll("\r", "\n").split("\n");
  if (lines.length > 60) return null;
  const result = {};
  let header = false;
  for (const raw of lines) {
    const line = raw.replaceAll("\t", " ").toLowerCase();
    if (hidden.test(raw.replaceAll("\t", " ")) || otherUnit.test(line)) return null;
    const hit = row.exec(clean(line));
    if (!hit) {
      if (uncertain.test(line)) return null;
      if (ticket.test(line)) {
        if (header || Object.keys(result).length) return null;
        header = true;
      }
      continue;
    }
    const key = ["gross", "bruto"].includes(hit[1])
      ? "gross"
      : ["tara", "tare"].includes(hit[1])
        ? "tare"
        : "printed";
    const value = pounds(hit[2]);
    if (value === null || Object.hasOwn(result, key)) return null;
    result[key] = value;
  }
  return Object.keys(result).length ? result : null;
}

export function prompt(trip, method, moment, reweighed = false) {
  if (reweighed) return "papers";
  if (trip === "us") {
    if (moment === "started") return "papers";
    if (moment === "pending") return "waiting";
    if (moment === "disclosed" && method === "origin") return "demand";
  }
  if (trip === "wa") {
    if (moment === "before") return "prices";
    if (moment === "started") return "papers";
  }
  return "ask";
}
export function procedure(trip, method, moment, reweighed = false) {
  if (reweighed) return "savedReweigh";
  if ((trip === "us" || trip === "wa") && moment === "started") return "after";
  if (trip === "us" && method === "destination") return "backWeigh";
  if (trip === "us" && method === "alternative") return "platform";
  return null;
}

const issue = (reason, field) => ({ issue: { reason, field } });
function one(values, fields) {
  const [a, b, c] = fields,
    gross = values[a],
    tare = values[b],
    printed = values[c];
  if (gross === null && tare === null && printed === null) return issue("required", a);
  if ((gross === null) !== (tare === null)) return issue("both", gross === null ? a : b);
  if (gross !== null && gross <= tare) return issue("reversed", a);
  const net = gross === null ? printed : gross - tare;
  const netGap = printed === null || gross === null ? null : printed - net;
  return { gross, tare, printed, net, netGap };
}
export function compare(values, second, confirmed) {
  const data = {};
  for (const k of [...tickets.first, ...(second ? tickets.second : []), "offer", "bill"]) {
    const raw = values[k] ?? "";
    if (typeof raw !== "string" || raw.length > 32) return issue("invalid", k);
    data[k] = pounds(raw);
    if (data[k] === null && clean(raw) !== "") return issue("invalid", k);
  }
  const first = one(data, tickets.first);
  if (first.issue) return first;
  const next = second ? one(data, tickets.second) : null;
  if (next?.issue) return next;
  if (confirmed !== true) return issue("confirmPairs", "samePair");
  const { bill, offer } = data;
  const gaps = {
    offerGap: offer === null ? null : first.net - offer,
    billGap: bill === null ? null : bill - first.net,
    changeGap: next ? next.net - first.net : null,
    afterGap: next && bill !== null ? bill - next.net : null,
  };
  let outcome;
  if (first.netGap || next?.netGap) outcome = "checkNet";
  else if (gaps.billGap || gaps.afterGap) outcome = "checkBill";
  else if (gaps.changeGap) outcome = "checkSecond";
  else if (gaps.offerGap) outcome = "checkOffer";
  else if (first.netGap !== null || Object.values(gaps).some((n) => n !== null))
    outcome = "matches";
  else outcome = first.gross !== null ? "arithmetic" : "single";
  return { result: { first, next, offer, bill, gaps, outcome } };
}
export function note(r, lang) {
  const w = Wt.language(lang),
    lines = [w("noteTitle")];
  if (r.first.gross !== null || r.next?.gross != null) lines.push(w("formula"));
  const at = (k, n, signed = false) => `${w(k)} ${digits(n, signed)}`;
  function show(key, t) {
    if (t.gross === null) {
      lines.push(`${w(key)} · ${at("netTag", t.printed)}`);
      return;
    }
    lines.push(`${w(key)} · ${digits(t.gross)} − ${digits(t.tare)} = ${digits(t.net)}`);
    if (t.printed !== null)
      lines.push(`${at("netTag", t.printed)} · ${at("shownTag", t.netGap, true)}`);
  }
  show("firstTag", r.first);
  if (r.next) show("nextTag", r.next);
  if (r.offer !== null) lines.push(at("offerTag", r.offer));
  if (r.bill !== null) lines.push(at("billTag", r.bill));
  for (const [k, n] of Object.entries(r.gaps)) if (n !== null) lines.push(at(`${k}Tag`, n, true));
  return lines.join("\n");
}
export function question(s, r, include) {
  const w = Wt.language(s.lang),
    parts = [w(prompt(s.trip, s.method, s.moment, !!r?.next || s.second))];
  if (r) parts.push(w(Wt.questions[r.outcome]));
  if (s.noPounds) parts.push(w("conversions"));
  if (r && include) parts.push(w("header"), note(r, s.lang));
  return parts.join("\n\n");
}
