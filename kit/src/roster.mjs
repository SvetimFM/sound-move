import * as Copied from "./copied.mjs";
import * as E from "./engine.mjs";
import * as Lists from "./lists.mjs";
import * as PaperWindow from "./paperwindow.mjs";
import * as PickWords from "./pickwords.mjs";
import * as X from "./planning.mjs";
import * as U from "./ui.mjs";

const { html, button, select, input, check, warning } = U;
const kinds = { item: "Loose piece", box: "One box" };
const formats = {
  auto: "Detect from first line",
  note: "Plain list",
  csv: "CSV",
  tsv: "Tab-separated cells",
};
const pageSize = 20;
const fail = (code, line) => {
  throw new Lists.ListError(code, line);
};
const text = (fd, k) => String(fd.get(k) ?? "");
export const pageFor = (index) => Math.floor(index / pageSize);
export const basis = (b) => JSON.stringify([b.stage, b.profile, b.items, b.planning?.groups]);
const identity = (room, label) => {
  const key = Lists.key(label);
  const pick = PickWords.alias(key);
  return JSON.stringify([Lists.key(room), pick ? "pick" : "plain", pick ?? key]);
};
// Printed tags are hints for a second look, never physical identity.
// Compare the label itself as well as a name carried through a guide import.
function identities(room, label) {
  const keys = new Set([identity(room, label)]);
  let name = Lists.key(label);
  for (let i = 0; i < 4; i++) {
    const prefix = /^(?:(?:item|box) [0-9]{2,4}|phone carton [1-9][0-9]{0,3}) · /.exec(name);
    if (!prefix) break;
    if (name.startsWith("phone carton ")) keys.add(identity(room, prefix[0].slice(0, -3)));
    name = name.slice(prefix[0].length);
    keys.add(identity(room, name));
  }
  return keys;
}
const labels = (n, noun, plural = `${noun}s`) => `${n} ${n === 1 ? noun : plural}`;

// The source and the working copy die with this form. Only explicitly
// reviewed rows can enter an inventory. Do not retain a file name.
export const sample = Lists.sample;
export class FileSelection {
  #active;
  get busy() {
    return !!this.#active;
  }
  cancel() {
    this.#active = null;
  }
  async read(file) {
    const attempt = {};
    this.#active = attempt;
    try {
      if (!file || !Number.isSafeInteger(file.size) || file.size < 1) fail("empty");
      if (file.size > Lists.limit) fail("size");
      const suffix = file.name.split(".").at(-1).toLowerCase();
      if (!["csv", "tsv", "txt"].includes(suffix)) fail("encoding");
      const bytes = await file.slice(0, Lists.limit + 1).arrayBuffer();
      if (attempt !== this.#active) return null;
      if (bytes.byteLength !== file.size) fail("encoding");
      const lines = Lists.decode(bytes);
      if (lines.includes("\u0000")) fail("encoding");
      return { lines, format: suffix === "txt" ? "auto" : suffix };
    } catch (e) {
      if (attempt !== this.#active) return null;
      if (e instanceof Lists.ListError) throw e;
      fail("encoding");
    } finally {
      if (attempt === this.#active) this.cancel();
    }
  }
}

// A protected list enters the same checks as a pasted list. No clear
// source, filename, password, case history or receipt comes with it.
export function phone(b, transfer) {
  if (b.demo || b.stage === "closed" || b.items.length >= 1000) fail("stale");
  const { rows, ensureCurrent } = transfer;
  return page(b, {
    phone: true,
    ensureCurrent,
    basis: basis(b),
    rows,
    skipped: [],
    touched: false,
    page: 0,
    only: false,
  });
}
function inputs(fd) {
  return {
    lines: text(fd, "lines"),
    room: text(fd, "room"),
    format: text(fd, "format") || "auto",
    type: text(fd, "type") || "item",
  };
}

export function fromCopied(b, fd, lang) {
  if (b.stage === "closed") fail("stale");
  const before = basis(b);
  return Copied.review(inputs(fd), lang, (next) => next === b && basis(next) === before);
}

export function readCopied(b, view, fd) {
  if (view?.roster !== "copied" || !view.copied || b.stage === "closed") fail("stale");
  const source = Copied.checked(view.copied, fd, b);
  return {
    ...start(b, new Map(Object.entries(source))),
    copiedCount: view.copied.rows.length,
    copiedMove: view.copied.matchesMove,
  };
}

// Check the live book before E.update supplies its editable clone.
export function checkDestination(b, draft) {
  if (draft?.copiedCount && !draft.copiedMove?.(b)) fail("stale");
}

export function start(b, fd) {
  const source = inputs(fd);
  const rows = Lists.parse(source.lines, source);
  return { basis: basis(b), source, rows, skipped: [], touched: false, page: 0, only: false };
}
function find(d, line) {
  const row = d.rows.find((r) => r.line === line);
  if (!row) fail("stale");
  return row;
}
export function revise(d, line, fd) {
  const current = find(d, line);
  if (!/^[0-9]{1,3}$/.test(text(fd, "qty"))) fail("quantity", line);
  const row = Lists.validate({
    ...current,
    room: text(fd, "room"),
    label: text(fd, "label"),
    quantity: Number(text(fd, "qty")),
    type: text(fd, "type"),
    disposition: text(fd, "disposition"),
    fragile: fd.has("fragile"),
  });
  return { ...d, rows: d.rows.map((r) => (r === current ? row : r)), touched: true };
}
export function toggle(d, line) {
  find(d, line);
  const skipped = d.skipped.includes(line)
    ? d.skipped.filter((v) => v !== line)
    : [...d.skipped, line];
  return { ...d, skipped, touched: true };
}

export function summarize(b, d) {
  if (!d || basis(b) !== d.basis || b.stage === "closed" || (d.phone && b.demo)) fail("stale");
  if (
    !d.rows.length ||
    d.rows.length > Lists.maxRows ||
    new Set(d.rows.map((r) => r.line)).size !== d.rows.length
  )
    fail("stale");
  const seen = new Set();
  for (const item of b.items) {
    for (const name of identities(item.room, item.label)) seen.add(name);
  }
  const present = new Map();
  for (const item of b.items) {
    const k = Lists.key(item.room);
    if (present.has(k) && present.get(k) !== item.room) present.set(k, null);
    else present.set(k, item.room);
  }
  const chosen = [],
    used = new Set(b.items.map((i) => i.number)),
    rooms = new Map(),
    first = new Map(),
    already = new Set(),
    dupes = new Set();
  const skipped = new Set(d.skipped);
  let pieces = 0,
    boxes = 0,
    excluded = 0,
    newRooms = 0,
    number = 1;
  for (const row of d.rows) {
    if (skipped.has(row.line)) continue;
    const r = Lists.validate(row);
    const key = Lists.key(r.room);
    if (present.get(key) === null) fail("ambiguous", r.line);
    if (!rooms.has(key) && !present.has(key)) newRooms++;
    r.room = present.get(key) ?? rooms.get(key) ?? r.room;
    rooms.set(key, r.room);
    for (const k of identities(r.room, r.label)) {
      if (seen.has(k)) {
        already.add(r.line);
        dupes.add(r.line);
      }
      if (first.has(k)) {
        dupes.add(r.line);
        dupes.add(first.get(k));
      } else first.set(k, r.line);
    }
    while (used.has(number)) number++;
    chosen.push({ ...r, number: number++ });
    if (r.type === "box") boxes++;
    else if (r.disposition === "move") pieces += r.quantity;
    else excluded += r.quantity;
  }
  return {
    chosen,
    dupes,
    already,
    pieces,
    boxes,
    excluded,
    newRooms,
    roomCount: rooms.size,
    full: b.items.length + chosen.length > 1000,
  };
}

const approvals = new WeakMap();
const identityOf = (d) => JSON.stringify([d.rows, d.skipped]);
export function approval(view, fd) {
  const yes =
    fd.has("checkedList") && (!view.duplicates || fd.has("keepDuplicates")) && view.possible;
  if (yes && view.identity === identityOf(view.draft)) approvals.set(view, view.identity);
  else approvals.delete(view);
  return approvals.has(view);
}
function apply(n, fd) {
  if (!fd.has("checkedList") || !this.possible || approvals.get(this) !== identityOf(this.draft))
    fail("approval");
  const summary = summarize(n, this.draft);
  if (summary.full) fail("full");
  if (summary.dupes.size && !fd.has("keepDuplicates")) fail("duplicate");
  for (const r of summary.chosen) {
    const { room, label, type, fragile, number, disposition } = r;
    const row = E.make({ number, label, room, type, fragile, packed: false, disposition });
    n.items.push(row);
    if (r.quantity > 1) X.use(n).groups.push({ itemId: row.id, quantity: r.quantity });
  }
  approvals.delete(this);
  return {
    page: "items",
    anchor:
      n.stage === "delivery" && n.items.some((row) => row.disposition === "move")
        ? "home-search"
        : "piece-search",
    message: `Added ${summary.chosen.length} lines. Check the list and save a private copy.`,
  };
}

export function entry(b, source = {}) {
  if (b.stage === "closed")
    throw new Error("Reopen the move before changing the original inventory.");
  return {
    title: "Bring in a list",
    label: "Review list",
    roster: "entry",
    entered: !!source.lines,
    body: html`<p>Paste one item per line or copy a table with headings. Keep contacts, addresses and access codes out.</p>
    <div class="actions">${button("listFile", "Choose a file", "outline", "file")}${button("listSample", "Try sample rows", "link")}</div>
    <input type="file" id="list-file" accept=".csv,.tsv,.txt,text/csv,text/plain,text/tab-separated-values" hidden aria-label="Choose an inventory text file">
    <p role="status" id="list-status" class="caption">CSV, TSV or plain text · UTF-8 · up to 128 KB and 300 rows. Read in this tab only.</p>
    <p class="caption">For a protected list from an iPhone, close this sheet and choose Open a copy.</p>
    ${PaperWindow.entry()}
    <label class="field"><span>List or spreadsheet</span>
       <textarea id="f-lines" name="lines" rows="6" autocomplete="off" autocorrect="off" autocapitalize="off" spellcheck="false" placeholder="Kitchen:&#10;6 x Chair&#10;Table&#10;Hall:&#10;Mirror">
${source.lines ?? ""}</textarea></label>
    ${input("room", "Room for lines without one", source.room ?? "", { max: 120, placeholder: "e.g. Living room" })}
    ${select("type", "Type if omitted", source.type ?? "item", kinds)}
    ${Copied.entry()}
    <details class="list-guide"><summary>Formats and examples</summary>
    ${select("format", "Read as", source.format ?? "auto", formats)}
    <p>Use room headings such as Kitchen: or [Bedroom]. Write 6 × Chair or 6 x Chair for a group. Put a space after a typed x. If the name starts with a number, use the Item and Quantity columns. A checkbox on a line doesn’t mark it packed.</p>
    <p>For a table, include Item. Other columns are Room, Quantity, Fragile (Yes or No), Plan (Move, Donate, Sell, Storage or Discard) and Type (Item or Box).</p>
    <p lang="es">También se admiten Artículo, Habitación, Cantidad, Frágil (Sí o No), Destino (Llevar, Donar, Vender, Guardar o Desechar) y Tipo (Objeto o Caja).</p>
    <p>Choose Plain list for a name containing a comma. Use a new line for every box. Names of contents stay together as a description.</p>
    </details>
    <p class="caption">A blank quantity means 1. An empty plan means Move. Fragile is unmarked unless you say Yes. Check those choices before adding.</p>`,
  };
}
export function editor(d, line) {
  const row = find(d, line);
  return {
    title: `Edit line ${line}`,
    label: "Keep changes",
    roster: "edit",
    draft: d,
    line,
    body: html`${button("listReturn", "Back without editing", "link", "arrow")}
    ${input("room", "Room", row.room, { max: 120 })}
    ${input("label", "Piece or box contents", row.label, { max: 240 })}
    ${select("type", "Type", row.type, kinds)}
    ${input("qty", "Quantity", row.quantity, { max: 12, mode: "numeric" })}
    ${select("disposition", "Plan", row.disposition, E.DISPOSITION)}
    ${check("fragile", "Mark fragile", row.fragile)}
    <p class="caption">Use one line per moving box. For a group, enter the count only in Quantity.</p>`,
  };
}
function card(row, kept, summary) {
  const box = row.type === "box";
  const words = box
    ? `Box${kept ? ` ${kept.number}` : ""} · ${row.label}`
    : `${row.quantity} × ${row.label}`;
  return html`<li id="review-line-${row.line}" tabindex="-1">
   <p class="caption">Line ${row.line} · ${kept?.room ?? row.room}</p>
   <p><strong>${words}</strong></p>
   ${kept && Lists.countHint(row) ? html`<p class="list-duplicate">${Lists.numberHint}</p>` : null}
   <p>${kept ? E.DISPOSITION[row.disposition] : "Skipped"}${row.fragile ? " · Fragile" : ""}</p>
   ${summary.dupes.has(row.line) ? html`<p class="list-duplicate">${summary.already.has(row.line) ? "Already on your list" : "Similar name in this room"}</p>` : null}
   <div class="actions">
     ${kept ? button("listEdit", html`Edit<span class="sr"> line ${row.line}</span>`, "link", "edit", row.line) : null}
     ${button("listSkip", html`${kept ? "Skip" : "Restore"}<span class="sr"> line ${row.line}</span>`, "link", null, row.line)}
   </div></li>`;
}
export function page(b, raw) {
  checkDestination(b, raw);
  const s = summarize(b, raw);
  const only = raw.only && !!s.dupes.size;
  const rows = only ? raw.rows.filter((r) => s.dupes.has(r.line)) : raw.rows;
  const pages = Math.ceil(rows.length / pageSize);
  const current = Math.min(Math.max(raw.page, 0), pages - 1);
  const draft = { ...raw, page: current, only };
  const kept = new Map(s.chosen.map((row) => [row.line, row]));
  const slice = rows.slice(current * pageSize, (current + 1) * pageSize);
  const nav =
    pages > 1
      ? html`<div class="list-pages">
   ${current ? button("listPage", "Previous", "link", null, current - 1) : null}
   <span>Page ${current + 1} of ${pages}</span>
   ${current + 1 < pages ? button("listPage", "Next", "link", null, current + 1) : null}</div>`
      : null;
  return {
    title: "Review your list",
    label: "Add to belongings",
    roster: "review",
    draft,
    duplicates: s.dupes.size,
    possible: !s.full && kept.size > 0,
    identity: identityOf(draft),
    apply,
    body: html`<p class="list-total" id="list-total" tabindex="-1"><strong>${labels(s.roomCount, "room")} · ${s.pieces} loose · ${labels(s.boxes, "box", "boxes")}</strong><br>
      ${labels(s.newRooms, "new room")} · ${s.excluded} staying behind · ${draft.skipped.length} skipped</p>
    <p class="caption">${kept.size} of ${draft.rows.length} lines to add. Check what’s going and mark fragile things. Don’t count a carton’s contents again as loose pieces.</p>
    ${draft.copiedCount ? html`<p class="caption">${draft.copiedCount === 1 ? "One copied line to review." : `You brought ${draft.rows.length} of ${draft.copiedCount} copied lines to review.`} Edit source contains only the names and counts you kept.</p>` : null}
    ${draft.phone ? html`<p>A phone carton number is an old reference. The guide assigns new labels. Check generic names, rooms and possible duplicates before adding anything.</p>` : null}
    ${s.full ? warning(Lists.messages.full) : null}
    ${s.dupes.size ? warning(html`${labels(s.dupes.size, "line")} with similar names. Every line you keep will be added separately. ${button("listOnly", only ? "Show all lines" : "Show similar names", "link")}`) : null}
    ${b.stage !== "planning" ? warning("Adding to the list will change what you still need to check at the truck. It won’t record a pickup or delivery.") : null}
    ${draft.picked ? html`<p class="caption">One label covers a group. You can record a partial count at the truck. For separate labels, reduce the quantity and add another line before saving.</p>` : null}
    <div class="actions">${draft.picked ? (draft.rows.length < Lists.maxRows ? button("pickMore", "Count another room", "link", "plus") : null) : draft.phone ? null : button("listSource", "Edit source", "link", "edit")}${button("listChecks", "Check totals", "link", "arrow")}</div>
    ${nav}
    <ol class="rows review-lines">${slice.map((r) => card(r, kept.get(r.line), s))}</ol>
    ${nav}
    <section class="list-checks" id="list-checks" tabindex="-1">
     <h3>Before adding</h3>
     <p>${labels(s.pieces, "loose piece")} and ${labels(s.boxes, "box", "boxes")} going. ${s.excluded} staying behind.</p>
     ${s.dupes.size ? check("keepDuplicates", "Keep the lines with similar names as separate entries.", false) : null}
     ${check("checkedList", "I checked the rooms, counts and what’s going.", false)}
     <p class="caption">The source stays out of the move. Use Save copy after adding the reviewed lines.</p>
    </section>`,
  };
}
