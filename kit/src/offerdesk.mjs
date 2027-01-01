// Keep work on the selected terms in reach even when a long history
// follows. A number is for display and lookup, never a relationship key.
import * as E from "./engine.mjs";
import * as U from "./ui.mjs";

const { button, html, mount } = U;
export function order(book) {
  const pick = E.chosen(book);
  const rest = book.offers.filter((o) => o.id !== pick?.id).reverse();
  return pick ? [pick, ...rest] : rest;
}

// A loose match can help find a row. It says nothing about a registration
// or a caller. Search a small list of visible business fields only.
const fold = (s) =>
  s
    .normalize("NFD")
    .toLowerCase()
    .replace(/(\p{Script=Latin})\p{M}+/gu, "$1")
    .normalize("NFC")
    .trim()
    .replace(/\s+/gu, " ");
const compact = (s) => s.replace(/[ -]/g, "");
export function matches(book, raw) {
  if (typeof raw !== "string" || raw.length > 120 || /[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]/u.test(raw))
    return [];
  const text = fold(raw);
  if (!text) return order(book);
  if (text.includes("#")) {
    const part = /^(?:offer )?# ?([0-9]{1,5})$/.exec(text);
    const row = part && book.offers[Number(part[1]) - 1];
    return row ? [row] : [];
  }
  const words = text.split(" ");
  return order(book).filter(({ terms }) => {
    const names = [terms.vendor, terms.carrier].filter(Boolean).map(fold);
    const number = compact(fold(terms.identifier ?? ""));
    return words.every(
      (word) =>
        names.some((x) => x.includes(word)) || (compact(word) && number.includes(compact(word))),
    );
  });
}
export function launch(b) {
  return button("findOffer", `Find an offer (${b.offers.length})`, "link", "search");
}
const results = (b, rows) =>
  rows.length
    ? html`<ul class="offer-results">
  ${rows.map((o) => {
    const t = o.terms,
      n = b.offers.findIndex((x) => x.id === o.id) + 1;
    return html`<li>${button(
      "openOffer",
      html`<strong>${E.offerReference(b, o)}</strong>
      <span>${o.id === b.selected ? "In plan · " : null}${E.ROLE[t.role]}${t.identifier ? ` · ${t.identifier}` : null}${t.carrier ? ` · Carrier ${t.carrier}` : null}</span>`,
      "link",
      null,
      o.id,
      String(n),
    )}</li>`;
  })}
 </ul>`
    : html`<p>Try a shorter name or use the offer number with #.</p>`;
const status = (rows) =>
  rows.length ? (rows.length === 1 ? "1 offer" : `${rows.length} offers`) : "No offers found";
export function sheet(book) {
  const rows = order(book);
  return {
    title: "Find an offer",
    temporary: true,
    offerSearch: { book, versions: book.offers.map((o) => o.id) },
    body: html`<label class="field"><span>Company, carrier, registration or #</span>
     <input id="offer-query" type="text" role="searchbox" enterkeyhint="search" maxlength="120" autocomplete="off" spellcheck="false" autocapitalize="off" autocorrect="off" placeholder="Name or #2" aria-describedby="offer-help"></label>
     <p class="caption" id="offer-help">Open a version to review it. Your plan stays the same.</p>
     <div class="line"><p role="status" id="offer-tally">${status(rows)}</p>${button("clearOfferSearch", "Clear search", "link")}</div>
     <div id="offer-results">${results(book, rows)}</div>`,
  };
}

function current(book, search) {
  return (
    !!book &&
    search?.book === book &&
    book.offers.length === search.versions.length &&
    book.offers.every((o, i) => o.id === search.versions[i])
  );
}
export function refresh(dialog, book, search, reset = false) {
  if (!current(book, search)) return;
  const field = dialog.querySelector("#offer-query");
  if (reset) {
    field.value = "";
    field.focus();
  }
  const rows = matches(book, field.value);
  dialog.querySelector("#offer-tally").textContent = status(rows);
  mount(dialog.querySelector("#offer-results"), results(book, rows));
}
export function destination(book, search, id, number, query) {
  if (!current(book, search) || !id || !number || !matches(book, query).some((o) => o.id === id))
    return null;
  const ordinal = book.offers.findIndex((o) => o.id === id) + 1;
  return String(ordinal) === number ? `offer-${id}` : null;
}

// Keep the small list immediately available. On a long list let a
// native disclosure own one work area for exactly as long as it is open.
export const longHistory = (book) => book.offers.length > 4;

export class Sections {
  #screen;
  #panels = new WeakMap();
  #buttons = new WeakMap();

  constructor(version, table) {
    this.version = version;
    this.table = table;
  }

  attach(root, book, tab) {
    this.#screen = null;
    if (!book || tab !== "movers" || !longHistory(book)) return;
    const stamp = {};
    const ids = book.offers.map((o) => o.id);
    this.#screen = { root, book, ids, stamp };
    const first = order(book)[0].id;
    for (const panel of root.querySelectorAll("details[data-version]")) {
      const key = panel.dataset.version;
      const body = panel.querySelector("[data-offer-body]");
      if (!body || body.parentElement !== panel) continue;
      const table = key === "table";
      const id = table ? null : ids[Number(key) - 1];
      if (
        table
          ? panel.id !== "all-terms"
          : !id || first === id || String(ids.indexOf(id) + 1) !== key || panel.id !== `open-${id}`
      )
        continue;
      this.#panels.set(panel, { stamp, body, key, id, generation: null });
    }
    this.#bind(root.querySelectorAll(".offer-desk button[data-act]"));
  }

  #bind(buttons, panel = null, generation = null) {
    for (const button of buttons) {
      const { act, id, extra } = button.dataset;
      this.#buttons.set(button, { stamp: this.#screen.stamp, panel, generation, act, id, extra });
    }
  }

  #active(book, stamp) {
    const screen = this.#screen;
    return (
      !!screen &&
      screen.stamp === stamp &&
      screen.book === book &&
      screen.ids.length === book.offers.length &&
      screen.ids.every((id, i) => book.offers[i].id === id)
    );
  }

  #section(book, panel) {
    const row = this.#panels.get(panel);
    if (
      !row ||
      !this.#active(book, row.stamp) ||
      !this.#screen.root.contains(panel) ||
      row.key !== panel.dataset.version ||
      row.body.parentElement !== panel ||
      panel.id !== (row.id ? `open-${row.id}` : "all-terms")
    )
      return null;
    return row;
  }

  // The native toggle event is queued. Direct links and restored panels
  // call this synchronously, before moving focus or restoring children.
  update(book, panel) {
    const row = this.#section(book, panel);
    if (!row) return;
    if (!panel.open) {
      row.generation = null;
      row.body.replaceChildren();
    } else if (!row.generation) {
      const markup = row.id
        ? this.version(
            book,
            book.offers[Number(row.key) - 1],
            panel.previousElementSibling?.textContent ?? null,
          )
        : this.table(book);
      mount(row.body, markup);
      row.generation = {};
      this.#bind(row.body.querySelectorAll("button[data-act]"), panel, row.generation);
    }
  }

  guards(button) {
    return this.#buttons.has(button) || !!(this.#screen && button.closest?.(".offer-desk"));
  }

  current(book, button) {
    const saved = this.#buttons.get(button);
    if (
      !saved ||
      !this.#active(book, saved.stamp) ||
      !this.#screen.root.contains(button) ||
      button.closest?.("details:not([open])") ||
      saved.act !== button.dataset.act ||
      saved.id !== button.dataset.id ||
      saved.extra !== button.dataset.extra
    )
      return false;
    if (!saved.panel) return true;
    const row = this.#section(book, saved.panel);
    return (
      !!row && saved.panel.open && row.generation === saved.generation && row.body.contains(button)
    );
  }
}
