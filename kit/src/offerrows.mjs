import * as I from "./codes.mjs";
import * as Cnt from "./countlines.mjs";
import * as Lists from "./lists.mjs";

// No raw row, room, page, pairing or reviewer state is part of the copy.
// Applying a review produces only proposed counts for existing blank fields.
export const BOXES = "quotedBoxes";
export const reasons = {
  read: "Check the item name and one explicit count.",
  columns: "Check the headings and cell values in this row.",
  hold: "Check this section for exclusions or revised terms.",
  repeated: "More than one line could give this count.",
  room: "Check the room or choose the right item.",
  unknown: "No matching loose item.",
  filled: "This field already has an answer.",
  part: "Check whether this group is part of a carton total.",
  cartons: "Choose the separate groups or one total.",
  skipped: "Left out of this review.",
};
export const problems = {
  size: "Use up to 100,000 bytes. Split a longer list into sections.",
  rows: "Use up to 500 lines. Split a longer list into sections.",
  long: "Keep each line within 300 characters.",
  empty: "Add at least one line from the written inventory.",
  privacy: "Remove addresses, contacts, access details, formulas or hidden characters first.",
  header:
    "Use Item and Quantity headings with an optional Room column. Remove other columns and duplicate headings.",
  stale: "The offer, list or answers changed. Check the counts again.",
  occupied: "Leave the other assignment out first, or clear this field in the comparison.",
  range: "Review the carton total. Use one count up to 100,000.",
  choose: "Select at least one line or record an omission before applying.",
  combined:
    "Check that the selected carton lines are separate groups. Leave out totals and repeated rows.",
  consent: "Compare the selected counts with this version of the offer first.",
};
export function problem(code, line = 0) {
  const error = new Error((line ? `Line ${line}. ` : "") + problems[code]);
  error.code = code;
  error.line = line;
  throw error;
}
const part = new RegExp(Cnt.patterns.cartonPart, "iu");
const secret = new RegExp(Lists.secretName, "iu");
const unsafe = new RegExp(Lists.forbidden, "u");
const roomKey = (label) => Cnt.compact(label).toLowerCase();
function type(label) {
  return Cnt.cartons.includes(label.toLowerCase()) ? "all" : part.test(label) ? "part" : null;
}
function heading(raw, line) {
  const sep = raw.includes("\t") ? "\t" : raw.includes(";") && !raw.includes(",") ? ";" : ",";
  if (!raw.includes(sep)) return null;
  const hints = raw.split(sep).map((c) => roomKey(c.replaceAll('"', "")));
  if (!hints.some((c) => Object.values(Lists.columns).some((fields) => fields.includes(c))))
    return null;
  let cells;
  try {
    cells = Lists.cells(raw, sep, line);
  } catch {
    problem("header", line);
  }
  const keys = cells.map((c) =>
    Object.keys(Lists.columns).find((k) => Lists.columns[k].includes(roomKey(c))),
  );
  if (
    new Set(keys).size !== keys.length ||
    !keys.includes("quantity") ||
    !keys.includes("label") ||
    keys.some((k) => !["label", "room", "quantity"].includes(k))
  )
    problem("header", line);
  return { keys, sep };
}
function tableRecord(raw, table, line) {
  const { keys, sep } = table;
  let cells;
  try {
    cells = Lists.cells(raw, sep, line);
  } catch {
    return null;
  }
  if (cells.length !== keys.length) return null;
  const source = Object.fromEntries(keys.map((k, i) => [k, Cnt.compact(cells[i])]));
  const label = source.label,
    room = source.room ?? "",
    qty = source.quantity;
  if (cells.some((s) => /^[=+@]/u.test(s.normalize("NFKC").trim()))) problem("privacy", line);
  if (
    !Cnt.labelOK(label) ||
    !/^[0-9]{1,6}$/u.test(qty) ||
    room.length > 60 ||
    (room &&
      (!/^[\p{L}\p{N}][\p{L}\p{M}\p{N} #.,'’()/-]*$/u.test(room) ||
        Cnt.changesSection(room, false)))
  )
    return null;
  const count = Number(qty);
  if (count > (type(label) === "all" ? 100000 : 10000)) return null;
  return { room, label, count };
}

export function parse(source) {
  if (new TextEncoder().encode(source).length > 100000) problem("size");
  const text = source.replace(/^\uFEFF/u, "").replace(/\r\n?/gu, "\n");
  const combined = text.replace(/\s+/gu, " ");
  if (I.redact(combined) !== combined) problem("privacy");
  let started = false,
    table = null,
    held = false;
  const rows = [];
  for (const [offset, raw] of text.split("\n").entries()) {
    const line = offset + 1;
    if (raw.length > 300) problem("long", line);
    const cleaned = Cnt.compact(raw);
    if (
      unsafe.test(raw.replaceAll("\t", "")) ||
      secret.test(cleaned) ||
      !I.publicField(cleaned) ||
      /^[=+@]/u.test(cleaned.normalize("NFKC"))
    )
      problem("privacy", line);
    if (!cleaned) continue;
    if (!started) {
      started = true;
      table = heading(raw, line);
      if (table) continue;
    }
    if (rows.length >= 500) problem("rows", line);
    const base = {
      id: line,
      line,
      text: raw.trim(),
      room: "",
      label: null,
      count: null,
      carton: null,
      issue: null,
    };
    const printed = table ? tableRecord(raw, table, line) : Cnt.row(cleaned);
    const context = table ? Cnt.compact(cleaned.replace(/^[,; "]+|[,; "]+$/gu, "")) : cleaned;
    if (Cnt.qualifiesPrevious(context) && rows.length && !rows.at(-1).issue) {
      const previous = rows.at(-1);
      rows[rows.length - 1] = {
        ...previous,
        label: null,
        count: null,
        carton: null,
        issue: "hold",
      };
    }
    held = Cnt.changesSection(context, held);
    if (held || !printed) {
      rows.push({ ...base, issue: table && !printed ? "columns" : held ? "hold" : "read" });
    } else {
      rows.push({ ...base, ...printed, carton: type(printed.label) });
    }
  }
  if (!rows.length) problem("empty");
  return rows;
}

function groups(values, key) {
  const map = new Map();
  for (const value of values) {
    const k = key(value);
    if (!map.has(k)) map.set(k, []);
    map.get(k).push(value);
  }
  return map;
}
function defaults(rows, targets) {
  const usable = rows.filter((r) => !r.issue);
  const byName = groups(usable, (r) => Cnt.key(r.label));
  const pieces = targets.filter((t) => t.id !== BOXES);
  const home = groups(pieces, (t) => Cnt.key(t.label));
  const byID = new Map(targets.map((t) => [t.id, t]));
  const namedCarton = pieces.some((t) => type(Cnt.compact(t.label)) === "all");
  const boxes = usable.filter((r) => r.carton);
  const links = new Map(),
    why = new Map();
  for (const r of rows) {
    const k = r.label ? Cnt.key(r.label) : "";
    const names = home.get(k) ?? [];
    const candidates = r.room ? names.filter((t) => roomKey(t.room) === roomKey(r.room)) : names;
    const others = byName.get(k) ?? [];
    let reason = r.issue,
      match;
    if (!reason && r.carton) {
      if (r.carton === "part" || r.room) reason = "part";
      else if (boxes.length !== 1) reason = "cartons";
      else if (namedCarton) reason = "repeated";
      else match = byID.get(BOXES);
    } else if (!reason) {
      if (!names.length) reason = "unknown";
      else if (candidates.length !== 1) reason = "room";
      else if (
        others.some(
          (o) => o.id !== r.id && (!o.room || !r.room || roomKey(o.room) === roomKey(r.room)),
        )
      )
        reason = "repeated";
      else match = candidates[0];
    }
    if (match?.filled) reason = "filled";
    if (reason || !match) why.set(r.id, reason ?? "unknown");
    else links.set(r.id, match.id);
  }
  return { links, why };
}

export function begin(text, targets) {
  const rows = parse(text);
  const { links, why } = defaults(rows, targets);
  return { text, rows, targets, links, why, omitted: new Set(), approved: false, combined: false };
}
function changed(d) {
  return { ...d, approved: false, combined: false };
}
export function connect(d, rowId, id) {
  const r = d.rows.find((r) => r.id === rowId);
  const to = d.targets.find((t) => t.id === id);
  if (!r || r.issue) problem("stale");
  const links = new Map(d.links);
  links.delete(rowId);
  if (id !== null) {
    if (
      !to ||
      to.filled ||
      d.omitted.has(id) ||
      (id === BOXES ? !r.carton : [...links.values()].includes(id) || r.count > 10000)
    )
      problem("occupied");
    links.set(rowId, id);
  }
  return { ...changed(d), links };
}
export function omit(d, id) {
  const to = d.targets.find((t) => t.id === id);
  if (!to || to.filled || id === BOXES || [...d.links.values()].includes(id)) problem("occupied");
  const omitted = new Set(d.omitted);
  if (omitted.has(id)) omitted.delete(id);
  else omitted.add(id);
  return { ...changed(d), omitted };
}
export function review(d) {
  const unused = [],
    open = [],
    gaps = [],
    same = [],
    updates = [];
  const used = groups(
    d.rows.filter((r) => d.links.has(r.id)),
    (r) => d.links.get(r.id),
  );
  let cartons = 0;
  for (const row of d.rows)
    if (!d.links.has(row.id)) unused.push({ row, why: d.why.get(row.id) ?? "skipped" });
  for (const t of d.targets) {
    const lines = used.get(t.id) ?? [],
      absent = d.omitted.has(t.id);
    if (!lines.length && !absent) {
      if (!t.filled && (t.id !== BOXES || t.expected !== null)) open.push(t);
      continue;
    }
    if (
      t.filled ||
      (absent && (lines.length || t.id === BOXES)) ||
      (lines.length > 1 && t.id !== BOXES)
    )
      problem("occupied");
    if (t.id === BOXES) cartons = lines.length;
    const quantity = lines.reduce((n, r) => n + r.count, 0);
    const result = { target: t, lines, quantity, absent };
    (quantity === t.expected && !absent ? same : gaps).push(result);
    updates.push({ field: t.id, quantity });
  }
  return { unused, open, gaps, same, updates, cartons };
}
export function apply(d, text, targets) {
  if (text !== d.text || JSON.stringify(targets) !== JSON.stringify(d.targets)) problem("stale");
  // Resolve again from the current source, preserving only deliberate choices.
  let fresh = begin(text, targets);
  fresh.links.clear();
  for (const [row, id] of d.links) fresh = connect(fresh, row, id);
  for (const id of d.omitted) fresh = omit(fresh, id);
  const { updates, cartons } = review(fresh);
  if (!updates.length) problem("choose");
  if (updates.some((u) => u.quantity > (u.field === BOXES ? 100000 : 10000))) problem("range");
  if (cartons > 1 && !d.combined) problem("combined");
  if (!d.approved) problem("consent");
  return updates;
}
