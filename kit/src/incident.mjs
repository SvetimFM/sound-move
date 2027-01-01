import * as E from "./engine.mjs";
import * as TagSearch from "./tagsearch.mjs";
import * as U from "./ui.mjs";

const { button, html } = U;
export const limit = 12;
export const inline = 4;
export const batch = 8;
const types = { all: "All issues", release: "Delivery", extra: "Extra charges", item: "Items" };
const states = { all: "All statuses", open: "Open", submitted: "Submitted", resolved: "Resolved" };
export const start = () => ({ query: "", type: "all", state: "all", page: 0 });

function requests(book) {
  return book.entries.filter((row) => row.kind === "extra_requested");
}
export function chargeNumbers(book) {
  return new Map(requests(book).map((r, i) => [r.id, i + 1]));
}

// These are local positions in this copy, just like the Issues directory.
// A resolution changes the follow-up count, never the recorded amounts.
export function requestHistory(book, lang = "en") {
  const latest = new Map(book.updates.map((row) => [row.entryId, row.state]));
  const rows = new Map();
  let count = 0;
  const first = [];
  for (const { id, amount } of requests(book)) {
    const n = rows.size + 1;
    const state = latest.get(id) ?? "open";
    const label = (lang === "es" ? "Cargo " : "Charge ") + n;
    rows.set(id, { number: n, label, state, cents: amount.amountCents });
    if (state !== "resolved") {
      count++;
      if (first.length < 3) first.push(label);
    }
  }
  if (count > first.length) first.push("…");
  const detail = first.length ? ` · ${first.join(", ")}` : "";
  const followUp = rows.size
    ? `${count} ${lang === "es" ? "de" : "of"} ${rows.size}${detail}`
    : null;
  return { rows, followUp };
}

export function requestLabel(row) {
  return `${row.label} · ${states[row.state] ?? "Check status"}`;
}

// Keep only what the compact list displays. A private contact, remedy or
// original allegation after a correction must never become a search key.
export function index(book, issues) {
  const numbers = new Map((book.deliveryReports?.reports ?? []).map((r, i) => [r.id, i + 1]));
  const charges = chargeNumbers(book);
  return issues.map((i) => {
    const item = i.line?.item;
    const type = item ? "item" : i.kind;
    const number = item ? item.number : type === "release" ? numbers.get(i.id) : charges.get(i.id);
    const label = item ? E.tag(item) : `${type === "release" ? "Report" : "Charge"} ${number}`;
    const title = item
      ? `${item.label} · ${E.observation(i.line.delivery)}`
      : type === "extra"
        ? "Extra charge requested"
        : i.title;
    return {
      id: i.id,
      type,
      state: i.state,
      at: i.source.occurredAt,
      label,
      number,
      title,
      room: item?.room ?? "",
      box: item?.type === "box",
    };
  });
}

function matcher(query) {
  if (typeof query !== "string" || query.length > 120) return () => false;
  const text = TagSearch.fold(query);
  if (!text) return () => true;
  const exact = /^(report|charge)\s*#?([0-9]+)$/u.exec(text);
  if (exact) {
    const group = exact[1] === "report" ? "release" : "extra";
    return (row) => row.type === group && row.number === Number(exact[2]);
  }
  const term = TagSearch.query(text);
  if (term.invalid) return () => false;
  if (term.number)
    return (row) =>
      row.number === term.number &&
      (!term.type || (row.type === "item" && term.type === (row.box ? "box" : "item")));
  return (row) => {
    const visible = TagSearch.fold(`${row.label} ${row.title} ${row.room}`);
    return term.words.every((word) => visible.includes(word));
  };
}

export function locate(rows, filter = start(), target = null) {
  const includes = matcher(filter.query);
  let subset = rows.filter(
    (row) =>
      (filter.type === "all" || filter.type === row.type) &&
      (filter.state === "all" || filter.state === row.state) &&
      includes(row),
  );
  const position = target ? rows.findIndex((row) => row.id === target) : -1;
  let index = position < 0 ? -1 : subset.findIndex((row) => row.id === target);
  const reset = position >= 0 && index < 0;
  if (reset) {
    subset = rows;
    index = position;
  }
  const pages = Math.ceil(subset.length / limit);
  const page =
    index >= 0
      ? Math.floor(index / limit)
      : Math.max(0, Math.min(pages - 1, Number.isSafeInteger(filter.page) ? filter.page : 0));
  const offset = page * limit;
  return {
    filter: { ...(reset ? start() : filter), page },
    page,
    pages,
    reset,
    count: subset.length,
    total: rows.length,
    first: subset.length ? offset + 1 : 0,
    last: Math.min(subset.length, offset + limit),
    rows: subset.slice(offset, offset + limit),
  };
}

function item(row) {
  const summary = html`<span class="incident-summary">
    <small>${row.label} · ${E.ISSUE[row.state]}</small>
    <strong>${row.title}</strong>
    ${row.room ? html`<span>${row.room}</span>` : null}
    <small>Recorded ${E.instant(row.at)}</small>
  </span>${U.icon("arrow")}`;
  return html`<li><button type="button" class="incident-link" id="issue-${row.id}" data-act="incidentOpen" data-id="${row.id}">${summary}</button></li>`;
}

export function chargeLabel(book, id) {
  const number = chargeNumbers(book).get(id);
  return number ? `Charge ${number}` : "";
}

export function directory(book, issues, state = {}) {
  const result = locate(index(book, issues), state.filter);
  const { filter, page, pages, count, total, first, last, rows } = result;
  const description = count
    ? `${first}–${last} of ${count}${count === total ? "" : count === 1 ? " match" : " matches"}`
    : "No matching reports";
  return html`<form id="incident-search" role="search" aria-label="Find an issue" autocomplete="off">
    <label class="incident-heading" for="incident-query">Find an issue</label>
    <p class="caption" id="incident-examples">Try Report 7, Box 12, an item or a room. Private notes aren’t searched.</p>
    <input class="incident-input" id="incident-query" type="search" maxlength="120" value="${filter.query}" spellcheck="false" autocorrect="off" aria-describedby="incident-examples">
    <div class="incident-limits">${U.select("incidentType", "Type", filter.type, types)}${U.select("incidentState", "Status", filter.state, states)}</div>
    <div class="actions"><button type="submit" class="outline">Find reports</button>
    ${filter.type !== "all" || filter.state !== "all" || filter.query ? button("incidentClear", "Clear search") : null}</div>
  </form>
  <div>
   ${state.reset ? html`<p role="status">Showing all issues so you can find the updated report.</p>` : null}
   <p id="incident-results" tabindex="-1">${description}${pages > 1 ? ` · Page ${page + 1} of ${pages}` : null}</p>
   ${count ? html`<ul class="rows issue-directory">${rows.map(item)}</ul>` : html`<p>Try a different number, type or status.</p>`}
   ${
     pages > 1
       ? html`<div class="actions">
     ${page > 0 ? button("incidentTurn", "Previous reports", "outline small", null, String(page - 1)) : null}
     ${page + 1 < pages ? button("incidentTurn", "Next reports", "outline small", null, String(page + 1)) : null}
     ${button("incidentTop", "Back to search")}</div>`
       : null
   }
  </div>`;
}

// Page from the newest record, retaining the original ordinal at every depth.
export function segment(rows, number = 0, preview = false) {
  const width = preview ? Math.max(1, rows.length) : batch;
  const pages = Math.ceil(rows.length / width);
  const page = Math.max(0, Math.min(pages - 1, Number.isSafeInteger(number) ? number : 0));
  const end = rows.length - page * width;
  const start = Math.max(0, end - width);
  const entries = rows
    .slice(start, end)
    .reverse()
    .map((row, i) => ({ row, position: end - i }));
  return { entries, start, end, page, pages };
}
export function steps(part, id, key, correction = -1) {
  if (part.pages < 2) return null;
  const { page, pages, start, end } = part;
  const label = key === "contacts" ? "follow-ups" : "outcomes";
  return html`<div class="actions incident-steps">
    <span>${start + 1}–${end} · Page ${page + 1} of ${pages}</span>
    ${page > 0 ? button("incidentHistory", `Newer ${label}`, "outline small", null, id, `${key}-${page - 1}`) : null}
    ${page + 1 < pages ? button("incidentHistory", `Older ${label}`, "outline small", null, id, `${key}-${page + 1}`) : null}
    ${page > 1 ? button("incidentHistory", `Latest ${label}`, "link", null, id, `${key}-0`) : null}
    ${page + 2 < pages && correction !== pages - 1 ? button("incidentHistory", `Oldest ${label}`, "link", null, id, `${key}-${pages - 1}`) : null}
    ${correction >= 0 && correction !== page ? button("incidentHistory", "Go to latest correction", "link", null, id, `contacts-${correction}`) : null}
  </div>`;
}

// Links shown beside a reminder and the return button belong to one
// render of one private copy. The selected ID lives only in this tab.
export function link(step, style = "link") {
  const label = step.reportLabel ? `Open ${step.reportLabel.toLowerCase()}` : "Open issue";
  return U.button("incidentOpen", label, style, "arrow", step.incident);
}

export class Route {
  #selected = null;
  #filter = start();
  #form = null;
  #history = {};
  #reset = false;
  #past = false;

  get state() {
    return { filter: this.#filter, reset: this.#reset, history: this.#history, past: this.#past };
  }
  #issued = new WeakMap();
  #stamp;
  #owner;

  get selected() {
    return this.#selected;
  }

  clear() {
    this.#selected = null;
    this.#filter = start();
    this.#form = null;
    this.#history = {};
    this.#past = false;
    this.#reset = false;
    this.#owner = null;
    this.#stamp = null;
  }

  attach(root, book, tab) {
    if (tab !== "issues") this.clear();
    this.#stamp = {};
    this.#owner = book;
    this.#form = book && tab === "issues" ? root.querySelector("#incident-search") : null;
    if (!book || !["plan", "money", "issues"].includes(tab)) return;
    for (const el of root.querySelectorAll('button[data-act^="incident"]')) {
      const { act, id, extra } = el.dataset;
      this.#issued.set(el, { stamp: this.#stamp, act, id, extra });
    }
  }

  guards(el) {
    return this.#issued.has(el) || el.dataset?.act?.startsWith("incident");
  }

  current(root, book, el) {
    const row = this.#issued.get(el);
    return (
      !!book &&
      !!row &&
      this.#stamp === row.stamp &&
      this.#owner === book &&
      root.contains(el) &&
      el.type === "button" &&
      row.act === el.dataset.act &&
      row.id === el.dataset.id &&
      row.extra === el.dataset.extra
    );
  }

  open(id) {
    this.#selected = id;
    this.#history = {};
    this.#reset = false;
    return { top: true, focus: true };
  }
  past() {
    this.#past = true;
    this.#history = {};
    return { top: true, focus: true };
  }
  all(book) {
    const id = this.#selected;
    this.#selected = null;
    this.#history = {};
    this.#past = false;
    this.#reset = false;
    const live = E.issues(book);
    if (live.length > inline) {
      const info = locate(index(book, live), this.#filter, id);
      this.#filter = info.filter;
      this.#reset = info.reset;
    } else this.#filter = start();
    if (id && live.some((i) => i.id === id)) return { anchor: `issue-${id}` };
    return { top: true, focus: true };
  }

  search(root, book, form) {
    if (
      !book ||
      this.#owner !== book ||
      form !== this.#form ||
      form !== root.querySelector("#incident-search") ||
      !root.contains(form)
    )
      return null;
    const query = form.querySelector("#incident-query")?.value;
    const type = form.querySelector("#f-incidentType")?.value;
    const state = form.querySelector("#f-incidentState")?.value;
    if (
      typeof query !== "string" ||
      query.length > 120 ||
      !Object.hasOwn(types, type) ||
      !Object.hasOwn(states, state)
    )
      return null;
    this.#filter = { query: query.trim(), type, state, page: 0 };
    this.#reset = false;
    return { anchor: "incident-results" };
  }
  reset() {
    this.#filter = start();
    this.#reset = false;
    return { anchor: "incident-query" };
  }
  turn(text) {
    const page = Number(text);
    if (!Number.isSafeInteger(page) || page < 0 || Math.abs(page - this.#filter.page) !== 1)
      return null;
    this.#filter = { ...this.#filter, page };
    this.#reset = false;
    return { anchor: "incident-results" };
  }
  history(id, extra) {
    const m = /^(contacts|outcomes|ledger)-(\d{1,4})$/u.exec(extra);
    if (!m) return null;
    const key = m[1];
    if (this.#history.id !== id) this.#history = { id };
    this.#history = { ...this.#history, [key]: Number(m[2]) };
    return { anchor: `records-${key}-${id}` };
  }
  afterEdit(book, anchor, removedContact = null) {
    if (removedContact && this.#history.id === removedContact) {
      const updates =
        book.deliveryReports?.contacts.filter((u) => u.reportId === removedContact) ?? [];
      if (updates.length) {
        this.#history.contacts = segment(updates, this.#history.contacts).page;
        return `records-contacts-${removedContact}`;
      }
    }
    this.#history = {};
    this.#reset = false;
    const target = /^issue-([a-f0-9-]{36})$/i.exec(anchor ?? "");
    if (target && (this.#selected || E.issues(book).length > inline)) {
      this.#selected = target[1];
      this.#past = false;
    }
    return anchor ?? (this.#selected ? "incident-work" : null);
  }
}
