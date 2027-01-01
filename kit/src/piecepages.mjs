// Each page holds whole inventory lines. Matches and totals always come
// from the current full index. Page positions never become record fields.
import * as U from "./ui.mjs";

const { button, html } = U;
export const limit = 16;
const plural = (n, noun) => `${n.toLocaleString("en-US")} ${noun}${n === 1 ? "" : "s"}`;

export function locate(rows, offset = 0, target = null) {
  const index = target ? rows.findIndex((r) => r.id === target) : -1;
  const length = rows.length;
  const pages = Math.ceil(length / limit);
  const pos = Math.max(0, Math.min(length - 1, index < 0 ? offset : index));
  const start = Math.floor(pos / limit) * limit;
  const page = rows.slice(start, start + limit);
  const end = start + page.length;
  const count = rows.reduce((n, r) => n + r.count, 0);
  const units = page.reduce((n, r) => n + r.count, 0);
  const number = length === 0 ? 0 : 1 + Math.floor(start / limit);
  return { page, start, end, count, units, length, pages, number };
}
export function at(raw, chunk) {
  if (typeof raw !== "string" || !/^[1-9]\d{0,2}$/u.test(raw)) return null;
  const value = Number(raw);
  return value <= chunk.pages ? (value - 1) * limit : null;
}
export function summary(chunk, all) {
  const { length, count, number, pages } = chunk;
  const scope =
    length === all
      ? plural(all, "line")
      : `${length.toLocaleString("en-US")} of ${plural(all, "line")} match`;
  return `${scope} · ${plural(count, "piece")}.${pages > 1 ? ` Page ${number} of ${pages}.` : ""}`;
}
function controls(chunk, bottom = false) {
  const { number, pages } = chunk;
  if (pages < 2) return null;
  const ends = [
    number > 1 ? button("pieceTurn", "Previous", "outline small", null, "-1") : null,
    number < pages ? button("pieceTurn", "Next", "outline small", null, "1") : null,
  ];
  const choose = bottom
    ? button("pieceStart", "Search list", "link", "search")
    : html`<label><span class="sr">List page</span><select data-piece-page aria-controls="matching-pieces">${Array.from({ length: pages }, (_, i) => html`<option value="${i + 1}" ${i + 1 === number ? "selected" : ""}>${i + 1} of ${pages}</option>`)}</select></label>`;
  return html`<div class="piece-steps" role="group" aria-label="${bottom ? "After these lines" : "Choose lines to show"}">
   ${choose}<div class="directions">${ends}</div>
  </div>`;
}
export function body(chunk, render) {
  const { length, start, end, units, page } = chunk;
  return html`${length ? html`<p class="piece-range" id="piece-range" tabindex="-1">Lines ${start + 1}–${end} of ${length} · ${plural(units, "piece")} here</p>` : null}
   ${controls(chunk)}
   ${render(page)}
   ${controls(chunk, true)}`;
}
export function contents(list) {
  if (list.rows.length <= limit) return list.render(list.rows);
  return html`<div id="piece-pages">${body(locate(list.rows), list.render)}</div>`;
}

// Old UI nodes can remain reachable to a delayed event even after a
// different mode, search, copy or editor has replaced the list.
export class Controls {
  #issued = new WeakMap();
  #stamp = null;
  #owner = null;
  #host = null;
  release() {
    this.#stamp = this.#owner = this.#host = null;
  }
  attach(host, book, screen, mode) {
    this.release();
    const stamp = {};
    this.#stamp = stamp;
    this.#owner = { book, screen, mode };
    this.#host = host;
    for (const element of host.querySelectorAll(
      "button[data-act],input[data-pack],select[data-piece-page]",
    )) {
      const { act, id, extra, pack, piecePage } = element.dataset;
      const line = element.closest?.("[data-find-id]");
      this.#issued.set(element, {
        stamp,
        act,
        id,
        extra,
        pack,
        piecePage,
        line,
        findId: line?.dataset.findId,
        form: element.form,
        was: pack ? element.checked : undefined,
      });
    }
  }
  restore(el, page) {
    const old = this.#issued.get(el);
    if (!old || old.stamp !== this.#stamp) return;
    if (old.pack !== undefined) el.checked = old.was;
    if (old.piecePage !== undefined && page) el.value = String(page);
  }
  guards(el) {
    const { act, id, extra, pack, piecePage } = el.dataset ?? {};
    if (
      this.#issued.has(el) ||
      pack !== undefined ||
      piecePage !== undefined ||
      ["pieceTurn", "pieceStart", "mark", "observe", "stickers", "size"].includes(act) ||
      (act === "item" && !!id) ||
      (act === "remove" && extra === "items")
    )
      return true;
    return (
      el.closest?.("#piece-pages")?.id === "piece-pages" ||
      el.closest?.("#matching-pieces")?.id === "matching-pieces"
    );
  }
  current(el, book, screen, mode) {
    const old = this.#issued.get(el);
    const owner = this.#owner;
    if (
      !old ||
      !owner ||
      old.stamp !== this.#stamp ||
      owner.book !== book ||
      owner.screen !== screen ||
      owner.mode !== mode ||
      !this.#host.contains(el)
    )
      return false;
    const { act, id, extra, pack, piecePage } = el.dataset;
    if (
      old.act !== act ||
      old.id !== id ||
      old.extra !== extra ||
      old.pack !== pack ||
      old.piecePage !== piecePage ||
      old.form !== el.form ||
      el.dataset.task !== undefined ||
      old.findId !== old.line?.dataset.findId ||
      old.line !== el.closest?.("[data-find-id]") ||
      el.closest?.("details:not([open])")
    )
      return false;
    if (pack !== undefined) {
      const item = book.items.find((r) => r.id === pack);
      return (
        screen === "items" &&
        old.line?.dataset.findId === pack &&
        item?.disposition === "move" &&
        old.was === item.packed &&
        el.checked === !item.packed
      );
    }
    return true;
  }
}
