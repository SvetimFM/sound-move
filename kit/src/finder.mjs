import * as E from "./engine.mjs";
import * as PiecePages from "./piecepages.mjs";
import * as X from "./planning.mjs";
import * as TagSearch from "./tagsearch.mjs";
import * as U from "./ui.mjs";

export const query = TagSearch.query;

// A tap can only fill a blank for a single piece on this list. Existing
// decisions and partial groups always go through the reviewed editor.
export function quickStatus(line, mode) {
  if (line?.quantity !== 1 || line.reviewSeparate) return null;
  if (mode === "delivery" && !line.delivery && line.status === "unchecked") return "received";
  if (mode === "pickup" && !line.pickup) return "loaded";
  return null;
}

function stillOpen(line, mode) {
  return (
    line.separateConflict ||
    (!line.withheld &&
      (mode === "delivery" ? line.arrived + line.missing < line.quantity : !line.loaded))
  );
}

// These are line counts for the filter. The resident's load summary counts
// individual pieces, including the ones already checked in a partial group.
export function pending(load, mode) {
  return load.lines.filter((line) => stillOpen(line, mode)).length;
}

export function totals(load, mode) {
  if (!load.lines.length) return ["No belongings on the list yet."];
  const kept = `${load.held} off the load${load.personal ? ` (${load.personal} confirmed at home)` : ""}`;
  const review = load.separateConflicts
    ? [
        `${load.separateConflicts} pickup ${load.separateConflicts === 1 ? "conflict" : "conflicts"} to review`,
      ]
    : [];
  if (mode === "delivery")
    return [
      `${load.received} of ${load.total} received`,
      `${load.unchecked} unchecked`,
      `${load.missing} missing`,
      `${load.damaged} damaged`,
      ...(load.held ? [kept] : []),
      ...review,
    ];
  return [`${load.loaded} of ${load.total} loaded`, kept, ...review];
}

export function summary(load, mode) {
  return totals(load, mode).join(" · ");
}

// One row per inventory identity. Quantities include the whole group.
// Unchecked means the same thing as it does in the handoff totals.
export function index(book, page, mode, ordered = null) {
  const rows =
    page === "items"
      ? (ordered ?? book.items).map((item) => ({
          item,
          remaining: item.disposition === "move" && !item.packed,
        }))
      : (ordered ?? E.cargo(book).lines).map((line) => ({
          item: line.item,
          remaining: stillOpen(line, mode),
          offLoad: line.reviewSeparate,
        }));
  const amounts = X.quantities(book);
  return rows.map(({ item, remaining, offLoad = false }) => ({
    id: item.id,
    number: item.number,
    type: item.type,
    room: TagSearch.fold(item.room),
    label: TagSearch.fold(item.label),
    count: amounts.get(item.id) ?? 1,
    remaining,
    offLoad,
  }));
}

export function select(rows, text, pending, offLoad = false) {
  const request = query(text);
  const visible = rows.filter(
    (r) => (offLoad ? r.offLoad : !pending || r.remaining) && TagSearch.matches(r, request),
  );
  const count = visible.length;
  const pieces = visible.reduce((n, r) => n + r.count, 0);
  const summary = request.invalid
    ? "Check the tag number or shorten your search."
    : count === 0
      ? offLoad
        ? "No matching off-load lines. Clear filters to see everything."
        : pending
          ? "No matching lines left to check. Clear filters to see everything."
          : "No matches. Check the name, room or tag."
      : `Showing ${count} of ${rows.length} ${rows.length === 1 ? "line" : "lines"} · ${pieces} ${pieces === 1 ? "piece" : "pieces"} in view`;
  return { ids: new Set(visible.map((row) => row.id)), summary, count, pieces };
}

const stickerHint = " For the mover’s number, use “Find a mover sticker” below.";

export function field(page, delivery = false, stickers = false, offLoad = false) {
  const filter =
    page === "items" ? "Still to pack" : delivery ? "Delivery unchecked" : "Loading incomplete";
  return U.html`<form role="search" id="find-piece" aria-label="Search the moving list" autocomplete="off">
    <label class="field"><span>Find a box or piece</span>
      <input id="piece-search" type="search" autocomplete="off" autocorrect="off" spellcheck="false" maxlength="120" placeholder="Box 07, lamp, kitchen" aria-controls="matching-pieces" aria-describedby="piece-hint">
    </label>
    <small id="piece-hint">Enter a household tag number or words from a name and room.${stickers ? stickerHint : ""}</small>
    <div class="line">
      <label class="check find-pending"><input type="checkbox" id="pending-pieces" aria-controls="matching-pieces"><span>${filter}</span></label>
      ${offLoad ? U.html`<label class="check find-pending"><input type="checkbox" id="offload-pieces" aria-controls="matching-pieces"><span>Off the load or pickup conflict</span></label>` : null}
      ${U.button("resetFind", "Clear filters", "link")}
    </div>
    <div role="status" aria-atomic="true" tabindex="-1" id="piece-results"></div>
  </form>`;
}

// Keep the private query and the visible slice only for this tab.
// A new book or a switch between Belongings and Truck starts over.
export class Session {
  #screen;
  #mode;
  #book;
  #rows = [];
  #matches = [];
  #chunk;
  #pages;
  #source;
  #field;
  #pending;
  #offLoad;
  #hasStickerSearch = false;
  #list;
  #result;
  #follow;
  #applied;
  #controls = new PiecePages.Controls();

  forget() {
    this.#screen = this.#mode = this.#book = this.#follow = this.#applied = undefined;
    this.#rows = [];
    this.#matches = [];
    this.#chunk = this.#source = this.#pages = undefined;
    this.#field = this.#pending = this.#offLoad = this.#list = this.#result = undefined;
    this.#hasStickerSearch = false;
    this.#controls.release();
  }

  mount(root, book, page, mode, source = null, anchor = null, near = null) {
    const same = this.#screen === page;
    const text = same ? this.#field?.value : "";
    const checked = same && this.#pending?.checked;
    const kept = same && this.#offLoad?.checked;
    const offset = same ? (this.#chunk?.start ?? 0) : 0;
    const explicit =
      anchor?.startsWith("piece-") && anchor !== "piece-search" ? anchor.slice(6) : null;
    const target = explicit ?? near;
    const prior = same && target ? this.#matches.findIndex((r) => r.id === target) : -1;
    this.forget();
    if (!book || !["items", "truck"].includes(page)) return;
    const field = root.querySelector("#piece-search");
    if (!field) return;
    this.#screen = page;
    this.#mode = mode;
    this.#book = book;
    this.#rows = source?.rows ?? index(book, page, mode);
    this.#source = source;
    this.#pages =
      source && this.#rows.length > PiecePages.limit ? root.querySelector("#piece-pages") : null;
    this.#list = root.querySelector("#matching-pieces");
    this.#result = root.querySelector("#piece-results");
    this.#field = field;
    this.#hasStickerSearch = page === "truck" && !!root.querySelector("#find-sticker");
    this.#pending = root.querySelector("#pending-pieces");
    this.#offLoad = root.querySelector("#offload-pieces");
    if (this.#offLoad) this.#offLoad.checked = !!kept;
    this.#field.value = text ?? "";
    this.#pending.checked = !!checked;
    // A renamed piece can fall outside its old query. An explicit
    // add or correction should return to the piece that was saved.
    if (page === "items" && explicit) {
      const row = this.#rows.find((r) => r.id === explicit);
      if (row && !TagSearch.matches(row, query(this.#field.value))) this.#field.value = "";
      if (row && !row.remaining) this.#pending.checked = false;
    }
    this.filter(null, { offset, target, prior, initial: true });
  }

  input(el, allowed) {
    if (!this.#field || ![this.#field, this.#pending, this.#offLoad].includes(el)) return;
    if (allowed) return this.filter(el);
    // A delayed input may fire below a sheet or in an inactive form.
    if (el === this.#field) el.value = this.#applied.text;
    else el.checked = el === this.#pending ? this.#applied.pending : this.#applied.offLoad;
  }
  filter(changed, where = {}) {
    if (!this.#field) return;
    if (this.#offLoad?.checked && this.#pending.checked) {
      if (changed === this.#pending) this.#offLoad.checked = false;
      else this.#pending.checked = false;
    }
    const text = this.#field.value,
      pending = !!this.#pending.checked,
      offLoad = !!this.#offLoad?.checked;
    this.#applied = { text, pending, offLoad };
    const result = select(this.#rows, text, pending, offLoad);
    this.#matches = this.#rows.filter((r) => result.ids.has(r.id));
    const { offset = 0, target, prior = -1, initial = false } = where;
    this.#follow = undefined;
    if (prior >= 0 && !result.ids.has(target)) {
      // If a mark removes the current line, follow the next match
      // at that position, or the last remaining match.
      this.#follow = this.#matches[Math.min(prior, this.#matches.length - 1)]?.id;
    }
    if (this.#pages) {
      this.#chunk = PiecePages.locate(this.#matches, offset, this.#follow ?? target);
      if (!initial || this.#chunk.start || this.#matches.length !== this.#rows.length)
        this.#replace();
      else this.#bind();
    } else {
      for (const row of this.#list.querySelectorAll("[data-find-id]")) {
        const hidden = !result.ids.has(row.dataset.findId);
        if (row.hidden !== hidden) row.hidden = hidden;
      }
      for (const section of this.#list.querySelectorAll(".room")) {
        section.hidden = !section.querySelector("[data-find-id]:not([hidden])");
      }
      this.#bind();
    }
    // Do not reinterpret a household tag as a mover’s sticker. The same
    // digits can refer to a different piece. Point to the separate field.
    const offerSticker = this.#hasStickerSearch && result.count === 0 && text.trim().length > 0;
    this.#announce(offerSticker ? result.summary + stickerHint : result.summary);
  }
  #bind() {
    if (this.#source)
      this.#controls.attach(this.#pages ?? this.#list, this.#book, this.#screen, this.#mode);
  }
  #replace() {
    U.mount(this.#pages, PiecePages.body(this.#chunk, this.#source.render));
    this.#list = this.#pages.querySelector("#matching-pieces");
    this.#bind();
  }
  #announce(summary) {
    const text = this.#chunk?.length ? PiecePages.summary(this.#chunk, this.#rows.length) : summary;
    if (this.#result.textContent !== text) this.#result.textContent = text;
  }
  guards(el) {
    return this.#controls.guards(el);
  }
  restore(el) {
    this.#controls.restore(el, this.#chunk?.number);
  }
  current(el, book, tab, mode) {
    return this.#controls.current(el, book, tab, mode);
  }
  turn(raw, relative = false) {
    if (!this.#pages || this.#chunk.pages <= 1) return;
    const { number } = this.#chunk;
    const key =
      relative && ["1", "-1"].includes(raw) ? String(number + Number(raw)) : relative ? "" : raw;
    const start = PiecePages.at(key, this.#chunk);
    if (start === null || start === this.#chunk.start) {
      const pick = this.#pages.querySelector("select[data-piece-page]");
      if (pick) pick.value = String(number);
      return;
    }
    this.#follow = undefined;
    this.#chunk = PiecePages.locate(this.#matches, start);
    this.#replace();
    this.#announce();
    const heading = this.#pages.querySelector("#piece-range");
    heading?.focus({ preventScroll: true });
    heading?.scrollIntoView({ block: "start" });
  }

  showUnchecked() {
    if (this.#screen !== "truck" || !this.#field) return;
    this.#field.value = "";
    this.#pending.checked = true;
    this.filter(this.#pending);
    this.#pending.focus({ preventScroll: true });
    this.#pending.scrollIntoView({ block: "center" });
  }
  clear(focus = false) {
    if (!this.#field) return;
    this.#field.value = "";
    this.#pending.checked = false;
    if (this.#offLoad) this.#offLoad.checked = false;
    this.filter();
    if (focus) this.#field.focus();
  }
  jump(preferred = null) {
    const wanted = preferred
      ? Array.from(this.#list?.querySelectorAll("[data-find-id]") ?? []).find(
          (r) => !r.hidden && r.dataset.findId === preferred,
        )
      : null;
    const target =
      wanted ?? this.#list?.querySelector("[data-find-id]:not([hidden])") ?? this.#result;
    target?.focus({ preventScroll: true });
    target?.scrollIntoView({ block: "center" });
  }
  afterMark(row) {
    if (row ? !row.hidden : !this.#field) return false;
    this.jump(this.#follow);
    return true;
  }
  reveal(row, id = null) {
    if (!this.#field) return;
    if (id && this.#pages) {
      if (!this.#matches.some((r) => r.id === id)) {
        this.#field.value = "";
        this.#pending.checked = false;
        if (this.#offLoad) this.#offLoad.checked = false;
      }
      this.filter(null, { target: id });
    } else if (row?.hidden) this.clear();
  }
}
