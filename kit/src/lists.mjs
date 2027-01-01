import * as I from "./codes.mjs";

// Each physical line identifies one source row. Do not infer inventory
// from an arbitrary invoice, address, footer, or unfamiliar column.
export const limit = 128 * 1024;
export const maxRows = 300;
export const columns = {
  room: ["room", "habitación", "habitacion", "cuarto", "estancia"],
  label: [
    "item",
    "name",
    "description",
    "artículo",
    "articulo",
    "objeto",
    "nombre",
    "descripción",
    "descripcion",
  ],
  quantity: ["qty", "quantity", "count", "cantidad", "unidades"],
  fragile: ["fragile", "frágil", "fragil"],
  disposition: ["plan", "disposition", "action", "destino", "acción", "accion"],
  type: ["type", "kind", "tipo"],
};
export const kinds = {
  item: ["item", "piece", "loose", "objeto", "pieza", "artículo", "articulo"],
  box: ["box", "carton", "caja"],
};
export const plans = {
  move: ["move", "take", "llevar", "mudanza", "mudar"],
  sell: ["sell", "vender"],
  donate: ["donate", "donar"],
  storage: ["storage", "store", "guardar", "almacenar"],
  discard: ["discard", "desechar", "tirar"],
};
export const flags = {
  yes: ["yes", "y", "1", "true", "sí", "si", "s", "verdadero"],
  no: ["no", "n", "0", "false", "falso"],
};
export const messages = {
  size: "Choose UTF-8 text up to 128 KB. Split a larger list into parts.",
  encoding:
    "Use plain UTF-8 text. Export spreadsheets as CSV or paste the cells with their headings.",
  rows: "Review up to 300 lines of belongings at a time. Split this list into parts.",
  empty: "Add at least one piece to review.",
  long: "Shorten this line. Keep just the room, item, count, fragile mark, plan and type.",
  header:
    "Use an Item column and optional Room, Quantity, Fragile, Plan and Type. Remove other columns and duplicate headings. Choose Plain list if a name contains a comma.",
  columns:
    "Check the number of cells against the headings. Put names containing the separator in double quotes.",
  quotes: "Check the quotes. Use one line per item and double any quote inside a quoted cell.",
  privateText:
    "Keep only plain names. Remove contacts, addresses, access codes, formulas, links and hidden characters.",
  emptyRoom: "Add a piece under this room heading or remove the heading.",
  room: "Add a room name up to 60 characters, or set the room for unassigned lines.",
  label: "Use an item or carton description up to 120 characters.",
  quantity: "Use a whole count from 1 to 500. For a note, write 6 x Chair.",
  twoCounts: "Put the count in Quantity or before the name. Remove the other count.",
  kind: "Use Item or Box in the Type column.",
  fragile: "Use Yes or No for Fragile, or leave it blank if unmarked.",
  plan: "Use Move, Donate, Sell, Storage or Discard in the Plan column.",
  box: "Use one line per moving box. For anything staying behind, choose Item.",
  stale: "Your inventory changed. Review this list again before adding it.",
  full: "There isn’t room for all these lines or tags. Keep the source and try a shorter list.",
  duplicate: "Check the similar names before keeping duplicates.",
  approval: "Review the current list and confirm the counts first.",
  ambiguous: "Two existing rooms share this name. Give this room a distinct name.",
};
export const sample =
  "Room,Item,Quantity,Fragile,Plan,Type\nDining,Chair,6,No,Move,Item\nBedroom,Bed,1,No,Donate,Item\nKitchen,Plates,1,Yes,Move,Box";
// A typed x needs a space on the name side. It can begin a word
// (Xbox), size (XL) or model. The multiplication sign can stand alone.
export const noteCount = String.raw`^([0-9]+)\p{Zs}*(?:×\p{Zs}*|[xX](?:\p{Zs}+|$))(.*)$`;
export const attachedX = String.raw`^[0-9]+\p{Zs}*[xX]([^\p{Zs}].*)$`;
export const numberInName = String.raw`^[0-9]+(?:\p{Zs}|[xX×])`;
export const numberHint =
  "The name starts with a number. If it’s a count, edit the name and quantity.";
export const brokenCount =
  "^(?:[+-][0-9]+(?:[.,/][0-9]+)?|[0-9]+[.,/][0-9]+|[0-9]+ {1,4}[0-9]+) *[xX×]";
export const secretName = String.raw`(?:^|[^\p{L}])(?:(?:door|entry|gate|alarm|intercom|keypad|access|security|lockbox)[ -]*(?:code|pin|pass[ -]?code|combo)|password|pass[ -]?code|p[.]?i[.]?n[.]?|contrase[nñ]a|(?:clave|c[oó]digo) (?:de|del|para)(?: la)? (?:puerta|acceso|alarma|entrada|portal|seguridad))\s*[:#-]?\s*$`;
export const bullet = String.raw`^(?:[-*•] +|\[[ xX]\] +)`;
export const forbidden = String.raw`[\p{Cc}\p{Cf}\p{Cs}\p{Zl}\p{Zp}\uFE00-\uFE0F]`;
export class ListError extends Error {
  constructor(code, line = 0) {
    super(`${line ? `Line ${line}. ` : ""}${messages[code]}`);
    this.line = line;
    this.code = code;
  }
}
const invalid = (code, line) => {
  throw new ListError(code, line);
};
export const key = (text) => text.trim().normalize("NFC").replace(/\s+/gu, " ").toLowerCase();
function token(table, raw) {
  const text = key(raw);
  return Object.keys(table).find((name) => table[name].includes(text));
}
const privateControl = new RegExp(forbidden, "u");
const secret = new RegExp(secretName, "iu");
const numeric = new RegExp(noteCount, "u");
const attached = new RegExp(attachedX, "u");
const numbered = new RegExp(numberInName, "u");
export function countHint(row) {
  return row.type === "item" && row.quantity === 1 && numbered.test(row.label) ? numberHint : "";
}
const malformed = new RegExp(brokenCount, "u");
const bulletPrefix = new RegExp(bullet, "u");
function checkPlain(value, line) {
  if (privateControl.test(value)) invalid("privateText", line);
}
function plain(raw, kind, line) {
  checkPlain(raw, line);
  const value = raw.trim().normalize("NFC");
  if (!value || Array.from(value).length > (kind === "room" ? 60 : 120)) invalid(kind, line);
  const normalized = value.normalize("NFKC");
  if (/^[=@+-]/u.test(normalized) || !I.publicField(value) || I.redact(value) !== value)
    invalid("privateText", line);
  return value;
}
function count(value, line) {
  if (!/^[0-9]{1,3}$/.test(value) || Number(value) < 1 || Number(value) > 500)
    invalid("quantity", line);
  return Number(value);
}
function splitLabel(name, qty, line) {
  const text = name.trim();
  if (malformed.test(text)) invalid("quantity", line);
  // Also apply the privacy checks to the former ambiguous suffix.
  // A literal x must not hide a credential by swallowing a word boundary.
  const tail = attached.exec(text)?.[1];
  if (
    tail &&
    (!I.publicField(tail) || I.redact(tail) !== tail || secret.test(tail.normalize("NFKC")))
  )
    invalid("privateText", line);
  const prefix = numeric.exec(text);
  if (!prefix || /^\p{Nd}/u.test(prefix[2]))
    return { label: text, quantity: qty ? count(qty, line) : 1 };
  if (!prefix[2].trim()) invalid("quantity", line);
  if (qty) invalid("twoCounts", line);
  return { label: prefix[2].trim(), quantity: count(prefix[1], line) };
}
export function validate(row) {
  const { line, quantity, type, fragile, disposition } = row;
  const room = plain(row.room, "room", line);
  const label = plain(row.label, "label", line);
  splitLabel(label, "1", line);
  if (!Number.isSafeInteger(quantity) || quantity < 1 || quantity > 500) invalid("quantity", line);
  if (!Object.hasOwn(kinds, type)) invalid("kind", line);
  if (!Object.hasOwn(plans, disposition)) invalid("plan", line);
  if (typeof fragile !== "boolean") invalid("fragile", line);
  if (type === "box" && (quantity !== 1 || disposition !== "move")) invalid("box", line);
  // A heading can be the label of a credential, with digits on the next line.
  const pair = `${room} ${label}`;
  if (
    secret.test(label.normalize("NFKC")) ||
    secret.test(room.normalize("NFKC")) ||
    (/^[#*\p{Nd} -]+$/u.test(label) && I.redact(pair) !== pair)
  )
    invalid("privateText", line);
  return { line, room, label, quantity, fragile, disposition, type };
}
function record(fields, line, room, kind) {
  const label = splitLabel(fields.label ?? "", fields.quantity ?? "", line);
  const type = fields.type ? token(kinds, fields.type) : kind;
  const disposition = fields.disposition ? token(plans, fields.disposition) : "move";
  const fragile = fields.fragile ? token(flags, fields.fragile) : "no";
  if (!fragile) invalid("fragile", line);
  return validate({
    line,
    room: fields.room || room,
    ...label,
    type,
    disposition,
    fragile: fragile === "yes",
  });
}

// Strict single-line CSV, including doubled quotes and trailing empty cells.
// No evaluation and no implicit carry-down of a room from a preceding table row.
export function cells(text, sep, line) {
  const fields = [];
  let value = "",
    quoted = false,
    ended = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (quoted) {
      if (c !== '"') value += c;
      else if (text[i + 1] === '"') {
        value += '"';
        i++;
      } else {
        quoted = false;
        ended = true;
      }
    } else if (c === sep) {
      fields.push(value.trim());
      value = "";
      ended = false;
    } else if (c === '"') {
      if (ended || value.trim()) invalid("quotes", line);
      value = "";
      quoted = true;
    } else if (ended) {
      if (c !== " ") invalid("quotes", line);
    } else value += c;
  }
  if (quoted) invalid("quotes", line);
  fields.push(value.trim());
  return fields;
}
export function parse(source, { format = "auto", room = "", type = "item" } = {}) {
  if (
    typeof source !== "string" ||
    source.length > limit ||
    new TextEncoder().encode(source).byteLength > limit
  )
    invalid("size");
  const lines = source.replace(/^\uFEFF/, "").split(/\r\n?|\n/);
  const i = lines.findIndex((s) => s.trim().length || privateControl.test(s.replaceAll("\t", "")));
  if (i < 0) invalid("empty");
  const first = lines[i];
  if (!["auto", "tsv", "csv", "note"].includes(format)) invalid("encoding");
  const sep =
    format === "note"
      ? ""
      : format === "tsv"
        ? "\t"
        : format === "auto" && first.includes("\t")
          ? "\t"
          : first.includes(";") && !first.includes(",")
            ? ";"
            : first.includes(",") || format === "csv"
              ? ","
              : "";
  let headings = null,
    place = room,
    emptyHeading = 0;
  const rows = [];
  for (let j = i; j < lines.length; j++) {
    const raw = lines[j],
      line = j + 1;
    if (raw.length > 2048) invalid("long", line);
    checkPlain(sep === "\t" ? raw.replaceAll("\t", "") : raw, line);
    if (!raw.trim()) continue;
    if (sep) {
      const items = cells(raw, sep, line);
      if (!headings) {
        headings = items.map((x) => token(columns, x));
        if (
          !headings.includes("label") ||
          headings.includes(undefined) ||
          new Set(headings).size !== headings.length
        )
          invalid("header", line);
        continue;
      }
      if (items.length !== headings.length) invalid("columns", line);
      const values = Object.fromEntries(headings.map((k, n) => [k, items[n]]));
      rows.push(record(values, line, room, type));
    } else {
      const text = raw.trim();
      if ((text.startsWith("[") && text.endsWith("]")) || text.endsWith(":")) {
        if (emptyHeading) invalid("emptyRoom", emptyHeading);
        place = plain(text.endsWith(":") ? text.slice(0, -1) : text.slice(1, -1), "room", line);
        emptyHeading = line;
        continue;
      }
      emptyHeading = 0;
      rows.push(record({ label: text.replace(bulletPrefix, "") }, line, place, type));
    }
    if (rows.length > maxRows) invalid("rows", line);
  }
  if (emptyHeading) invalid("emptyRoom", emptyHeading);
  if (!rows.length) invalid("empty");
  return rows;
}
// A protected list is exactly the table the resident reviewed. The
// permissive defaults for pasted notes do not apply to a saved file.
export function phoneRows(bytes) {
  const text = decode(bytes);
  const rows = parse(text, { format: "csv" });
  const quote = (field) => `"${field.replaceAll('"', '""')}"`;
  const encoded = rows.map((r) =>
    [
      quote(r.room),
      quote(r.label),
      r.quantity,
      r.type,
      r.disposition,
      r.fragile ? "yes" : "no",
    ].join(","),
  );
  if (text !== `Room,Item,Quantity,Type,Plan,Fragile\n${encoded.join("\n")}\n`) invalid("encoding");
  return rows;
}

export function decode(bytes) {
  if (!bytes || bytes.byteLength > limit) invalid("size");
  try {
    return new TextDecoder("utf-8", { fatal: true, ignoreBOM: true }).decode(bytes);
  } catch {
    invalid("encoding");
  }
}
