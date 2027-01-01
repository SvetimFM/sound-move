import * as Row from "./offerrows.mjs";
import * as PaperWindow from "./paperwindow.mjs";
import * as S from "./scope.mjs";
import * as U from "./ui.mjs";

const { html, button, input, check } = U;
const action = (label, step, id = "", style = "link") =>
  button("bidRows", label, style, null, step, String(id));
const withContext = (label, context) => html`${label}<span class="sr"> · ${context}</span>`;
const titles = {
  gaps: "Count gaps",
  open: "Unchecked pieces",
  unused: "Unused lines",
  same: "Matching counts",
};
const pageSize = 12;
const title = (t) =>
  [t.label, t.number ? `#${t.number}` : null, t.room].filter(Boolean).join(" · ");
const expected = (t) => (t.expected === null ? "Plan unchecked" : `${t.expected} planned`);
const targets = (book, form) =>
  S.listTargets(book, (name) => form.elements.namedItem(name)?.value ?? "");
const field = (form, name) => form.elements.namedItem(name);

export function entry(count) {
  return html`<div id="filled-counts" tabindex="-1" hidden></div>
 <details class="reading" id="check-paste">
  <summary>Read the mover’s list</summary>
  <p class="caption">Use lines like “4 × Chair”, or paste spreadsheet cells with Item, Quantity and optionally Room. English and Spanish headings work.</p>
  ${PaperWindow.entry(true)}
  ${input("pasted", "Items on this offer", "", { type: "area", privateText: true, max: 120000, placeholder: "4 × Dining chairs\n1 × Loveseat\n18 boxes", hint: "Leave out contact and access details. Up to 500 lines, 300 characters each and 100,000 bytes in total. The source stays in this form." })}
  <input id="bid-file" type="file" accept=".txt,.csv,.tsv" aria-label="Offer inventory text file" hidden>
  <div class="actions">${action("Review lines", "start", "", "outline small")}${action("Open TXT, CSV or TSV", "file")}</div>
  <div id="list-message" role="status" tabindex="-1"></div>
  ${count ? null : html`<p class="caption">Add loose pieces under Belongings to pair them. You can still check a carton total.</p>`}
 </details>`;
}
export function finder(n) {
  if (n < 5) return null;
  return html`<div class="pair">${input("pieceFilter", "Find a room or item", "", { max: 140 })}
 ${U.select("pieceGroup", "Show", "all", { all: "All loose pieces", open: "Unchecked only", gaps: "Different counts" })}</div>
 <p id="piece-filter-status" role="status" class="caption"></p>`;
}
export function filter(form) {
  const search = field(form, "pieceFilter");
  if (!search) return;
  const key = search.value.trim().toLowerCase();
  const mode = field(form, "pieceGroup").value;
  const rows = form.querySelectorAll(".count-line");
  let shown = 0;
  for (const row of rows) {
    const input = row.querySelector("input");
    const value = input.value.trim();
    // A multi-digit entry must keep its field until focus moves elsewhere.
    const active =
      input === form.ownerDocument?.activeElement ||
      ((!key || row.textContent.toLowerCase().includes(key)) &&
        (mode === "all" ||
          (mode === "open" ? !value : value && Number(value) !== Number(row.dataset.expected))));
    row.hidden = !active;
    if (active) shown++;
  }
  form.querySelector("#piece-filter-status").textContent =
    `${shown} of ${rows.length} loose lines shown.`;
  const fill = form.querySelector('button[data-act="markListed"]');
  if (fill) fill.hidden = mode !== "all" || !!key;
}
function printed(r, selected) {
  return html`<p class="bid-original"><span>Line ${r.line}</span> ${r.text}</p>
 ${
   r.issue
     ? null
     : html`<div class="actions tight">${action(withContext(selected ? "Change pairing" : "Choose a match", `line ${r.line} · ${r.label}`), "choose", r.id)}
 ${selected ? action(withContext("Leave out", `line ${r.line} · ${r.label}`), "unpair", r.id) : null}</div>`
 }`;
}
function change({ target: t, quantity, lines, absent }) {
  return html`<li><h4>${title(t)}</h4>
 <p class="bid-result"><strong>${quantity} on offer</strong> · ${expected(t)}</p>
 ${absent ? html`<p class="caption">You marked this item absent.</p>${action(withContext("Undo omission", title(t)), "omit", t.id)}` : lines.map((r) => printed(r, true))}</li>`;
}
function unresolved({ row, why }) {
  return html`<li><p>${Row.reasons[why]}</p>${printed(row, false)}
 ${row.issue ? action(`Correct line ${row.line}`, "correct", row.line) : null}</li>`;
}
function open(t) {
  return html`<li><h4>${title(t)}</h4><p>${expected(t)}</p>${!(t.id === Row.BOXES) ? action(withContext("I checked the full list · record 0", title(t)), "omit", t.id) : html`<p class="caption">Enter a total by hand on the worksheet or pair carton lines.</p>`}</li>`;
}
const pickable = (d, row) => {
  const taken = new Set([...d.links].filter(([id]) => id !== row.id).map(([, k]) => k));
  return d.targets
    .filter(
      (t) =>
        !t.filled &&
        !d.omitted.has(t.id) &&
        (t.id === Row.BOXES ? !!row.carton : row.count <= 10000 && !taken.has(t.id)),
    )
    .sort((a, b) => Number(b.id === Row.BOXES) - Number(a.id === Row.BOXES));
};
export function results(d, row, search = "") {
  const options = pickable(d, row).filter((t) =>
    title(t).toLowerCase().includes(search.trim().toLowerCase()),
  );
  return html`<p class="caption">${options.length ? `${options.length} available. Only empty, unassigned fields are shown.` : "No available matches. Check the spelling and any counts already filled."}</p>
 <ul class="bid-lines">${options.map((t) => html`<li>${action(title(t), "assign", t.id)}<p class="caption">${expected(t)}</p></li>`)}</ul>`;
}
function choose(state) {
  const row = state.row;
  return html`<div class="list-guide"><h3 id="bid-heading" tabindex="-1">Where should this count go?</h3>
 ${action("Back to review", "back")}
 <p class="bid-original"><span>Line ${row.line}</span> ${row.text}</p>
 <p class="caption">Choose the same item only. If a line combines different things, check the wording directly with the mover.</p>
 ${input("pairFilter", "Find a room or item", "", { max: 140 })}
 <div id="bid-options">${results(state.d, row)}</div>
 </div>`;
}

export function panel(state) {
  if (state.row) return choose(state);
  const d = state.d,
    summary = Row.review(d);
  const counts = Object.keys(titles).map((k) => [k, summary[k].length]);
  const key = summary[state.bucket]?.length
    ? state.bucket
    : (counts.find(([, n]) => n)?.[0] ?? "unused");
  const group = summary[key];
  const start = Math.max(
    0,
    Math.min(state.start ?? 0, Math.floor((group.length - 1) / pageSize) * pageSize),
  );
  const show = { gaps: change, open, unused: unresolved, same: change };
  const size = summary.updates.length;
  return html`<div class="list-guide">
 <h3 id="bid-heading" tabindex="-1">${size} ${size === 1 ? "count" : "counts"} ready to review</h3>
 <p>Only blanks can be filled. Unpaired items stay unchecked. Confirm a zero only after checking the full list.</p>
 <div class="bid-tabs" role="group" aria-label="Which lines to inspect">${counts.map(([k, n]) => html`<button type="button" data-act="bidRows" data-id="group" data-extra="${k}" aria-pressed="${k === key ? "true" : "false"}" ${n ? "" : "disabled"}>${titles[k]} · ${n}</button>`)}</div>
 <p class="caption">${key === "unused" ? "A line here won’t fill anything. Pair an entry by hand only if it describes one of your pieces." : key === "open" ? "These pieces have no paired line. A missing entry can also mean the names differ." : "Check names, rooms and quantities. Matching names can differ by a common plural."}</p>
 <ul class="bid-lines">${group.slice(start, start + pageSize).map(show[key])}</ul>
 ${
   group.length > pageSize
     ? html`<div class="list-pages">
 ${start ? action("Previous", "page", start - pageSize) : null}
 <span>${start + 1}–${Math.min(group.length, start + pageSize)} of ${group.length}</span>
 ${start + pageSize < group.length ? action("Next", "page", start + pageSize) : null}</div>`
     : null
 }
 ${
   size
     ? html`<div class="list-checks">
 ${summary.cartons > 1 ? check("separateBoxes", `I checked all ${summary.cartons} carton groups. They are separate and include no totals or repeated rows.`, d.combined) : null}
 ${check("approveCounts", `I checked the ${size} selected ${size === 1 ? "count" : "counts"} against this version of the offer.`, d.approved)}
 <p class="caption">Apply to the worksheet, then save the comparison separately. Your household list stays as it is.</p>
 </div>`
     : null
 }
 </div>`;
}
function present(view, form, fresh = true) {
  const state = view.bidReview;
  form.querySelector("#scope-fields").hidden = true;
  const output = form.querySelector("#scope-review");
  const main = form.querySelector('button[type="submit"]');
  output.hidden = false;
  form.querySelector(".error").hidden = true;
  if (fresh) U.mount(output, panel(state));
  const count = state.d.links.size + state.d.omitted.size;
  main.textContent = "Apply counts";
  main.hidden = !!state.row || !count;
  main.disabled = main.hidden;
  form.querySelector(".sheet-actions [data-act=close]").textContent = "Back";
  if (fresh) {
    form.querySelector(".sheet-body").scrollTop = 0;
    output.querySelector("#bid-heading").focus({ preventScroll: true });
  }
}
function reset(view, form) {
  view.bidReview = null;
  form.querySelector("#scope-fields").hidden = false;
  const area = form.querySelector("#scope-review");
  area.hidden = true;
  area.replaceChildren();
  const main = form.querySelector('button[type="submit"]');
  main.textContent = view.label;
  main.disabled = false;
  main.hidden = false;
  form.querySelector(".sheet-actions [data-act=close]").textContent = "Cancel";
  form.querySelector(".error").hidden = true;
}
function backToSource(view, form, line) {
  reset(view, form);
  const area = field(form, "pasted");
  form.querySelector("#check-paste").open = true;
  area.focus();
  if (line) {
    const rows = area.value.split("\n");
    const at = rows.slice(0, line - 1).reduce((n, s) => n + s.length + 1, 0);
    area.setSelectionRange(at, at + (rows[line - 1]?.length ?? 0));
  }
  area.scrollIntoView({ block: "center" });
}
export function dismiss(view, form) {
  if (view.bidReview?.row) {
    view.bidReview.row = null;
    present(view, form);
    return;
  }
  backToSource(view, form);
}
export function inputChanged(view, form, el) {
  if (view.bidReview) {
    const { d, row } = view.bidReview;
    if (el.name === "approveCounts") d.approved = el.checked;
    else if (el.name === "separateBoxes") d.combined = el.checked;
    else if (el.name === "pairFilter" && row)
      U.mount(form.querySelector("#bid-options"), results(d, row, el.value));
    else {
      backToSource(view, form);
    }
    return;
  }
  if (el.name === "pasted") form.querySelector("#list-message").replaceChildren();
  if (el.name === "pieceFilter" || el.name === "pieceGroup" || el.name.startsWith("count-"))
    filter(form);
}
export function explain(form, e) {
  const out = form.querySelector("#list-message");
  U.mount(
    out,
    html`${U.warning(e.message)}${e.line ? action(`Go to line ${e.line}`, "correct", e.line) : null}`,
  );
  out.focus();
}
export function dispatch(view, form, book, step, key) {
  if (step === "file") {
    form.querySelector("#bid-file").click();
    return;
  }
  if (step === "correct") {
    backToSource(view, form, Number(key));
    return;
  }
  if (step === "start") {
    if (view.stamp !== S.scopeVersion(book, view.offer)) Row.problem("stale");
    const source = field(form, "pasted").value;
    try {
      view.bidReview = { d: Row.begin(source, targets(book, form)) };
      form.querySelector("#list-message").replaceChildren();
    } catch (e) {
      explain(form, e);
      return;
    }
    present(view, form);
    return;
  }
  const state = view.bidReview;
  if (!state) Row.problem("stale");
  switch (step) {
    case "choose":
      state.row = state.d.rows.find((r) => r.id === Number(key) && !r.issue);
      if (!state.row) Row.problem("stale");
      break;
    case "back":
      state.row = null;
      break;
    case "group":
      state.bucket = key;
      state.start = 0;
      break;
    case "page":
      state.start = Number(key);
      break;
    case "omit":
      state.d = Row.omit(state.d, key);
      break;
    case "unpair":
      state.d = Row.connect(state.d, Number(key), null);
      break;
    case "assign":
      state.d = Row.connect(state.d, state.row.id, key);
      state.row = null;
      break;
    default:
      Row.problem("stale");
  }
  present(view, form);
}
export function apply(view, book, form) {
  if (!view.bidReview || view.bidReview.row || view.stamp !== S.scopeVersion(book, view.offer))
    Row.problem("stale");
  const updates = Row.apply(view.bidReview.d, field(form, "pasted").value, targets(book, form));
  const fields = updates.map((u) => [field(form, u.field), u.quantity]);
  if (fields.some(([input]) => !input || input.value)) Row.problem("occupied");
  for (const [input, quantity] of fields) input.value = String(quantity);
  reset(view, form);
  field(form, "pasted").value = "";
  form.querySelector("#check-paste").open = false;
  if (field(form, "pieceFilter")) {
    field(form, "pieceFilter").value = "";
    field(form, "pieceGroup").value = "all";
  }
  filter(form);
  const status = form.querySelector("#filled-counts");
  status.hidden = false;
  U.mount(
    status,
    html`<p class="list-total"><strong>${updates.length} filled</strong> · Review before saving the comparison. No household counts changed.</p>`,
  );
  status.focus();
  status.scrollIntoView({ block: "center" });
  return updates.length;
}
