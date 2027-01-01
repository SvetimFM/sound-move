import * as E from "./engine.mjs";
import * as CostsCopy from "./itemizedcopy.mjs";
import * as LineCheck from "./linecheck.mjs";
import * as Amounts from "./pricerows.mjs";
import * as U from "./ui.mjs";

const { html, icon, select, check, warning } = U;
const size = 8;
const keys = ["total", "deposit"];
const d = E.dollars;
const tip = (s) => html`<p class="caption">${s}</p>`;
function action(id, title, style = "link", index = "", label = "") {
  return html`<button type="button" class="${style}" data-math="${id}" data-index="${index}" ${label ? html`aria-label="${label}"` : null}>${title}</button>`;
}
const submit = (text) => html`<button type="submit" class="solid">${text}${icon("arrow")}</button>`;
const price = (n, t) => (n === null ? t.missing : d(n));
const lineName = (i, row, t) =>
  row.origin?.form
    ? t.formSource
    : row.origin
      ? `${t.line} ${row.origin.number}`
      : `${t.manual} · ${i + 1}`;
function source(row, t) {
  if (!row?.origin) return null;
  if (row.origin.form) {
    if (!row.edited) return null;
    return html`<div class="price-origin"><p><span>${t.from}</span> ${t[row.origin.role]} · ${d(row.origin.value)}</p></div>`;
  }
  const { excerpt, note } = row.origin;
  return html`<div class="price-origin">
   ${excerpt ? html`<p><span>${t.from}</span> ${excerpt}</p>` : null}
   ${note !== "proposed" && !row.edited ? tip(t[note]) : null}
 </div>`;
}
function paste(s, t) {
  return html`<p>${t.intro}</p>
   ${s.issue ? warning(t[s.issue]) : null}
   ${s.current ? html`<div class="paperwork">${tip(t.using)}${action("current", t.current, "outline")}</div>` : null}
   <label class="field"><span>${t.paste}</span>
   <textarea name="prices" rows="5" id="price-source" autocapitalize="off" autocorrect="off" spellcheck="false" aria-describedby="price-format" placeholder="${t.example}">${s.raw}</textarea></label>
   <div id="price-format">${tip(t.instructions)}${tip(t.limits)}</div>
   <div class="actions">${action("manual", t.typed, "outline")}${action("example", t.tryExample)}</div>
   ${tip(t.pasteOnly)}${tip(t.privateNote)}`;
}

function visible(s) {
  const audit = LineCheck.inspect(s.sheet);
  const only = s.only && audit.flagged.length > 0;
  const rows = only ? audit.flagged : s.sheet.rows.map((_, i) => i);
  const last = Math.max(0, Math.ceil(rows.length / size) - 1);
  const page = Math.max(0, Math.min(s.page, last));
  return { audit, only, rows, page, last, shown: rows.slice(page * size, page * size + size) };
}
function lineRow(s, t, i, audit) {
  const row = s.sheet.rows[i],
    name = lineName(i, row, t),
    left = row.role === "omit";
  const note = audit.duplicate.includes(i)
    ? t.repeated
    : audit.unresolved.includes(i) && row.role !== "open"
      ? t.competing
      : null;
  const title = row.label && !left ? row.label : t[row.role];
  const amount = left || row.value === null ? null : d(row.value);
  const spoken = [name, title, amount].filter(Boolean).join(" · ");
  return html`<li class="amount-row" id="amount-row-${i}" tabindex="-1">
    <p class="amount-line caption">${name}${row.edited && row.origin ? ` · ${t.changedRow}` : null}${row.label && !left ? ` · ${t[row.role]}` : null}</p>
    <div class="amount-heading"><strong>${title}</strong>${amount ? html`<strong>${amount}</strong>` : null}</div>
    ${source(row, t)}
    ${note ? html`<p class="amount-caution">${note}</p>` : null}
    <div class="actions">${action("change", t.change, "link", i, `${t.change} · ${spoken}`)}
      ${
        left
          ? row.previous
            ? action("restore", t.restore, "link", i, `${t.restore} · ${spoken}`)
            : null
          : action(
              "omit",
              row.origin ? t.leave : t.remove,
              "link",
              i,
              `${row.origin ? t.leave : t.remove} · ${spoken}`,
            )
      }
    </div>
 </li>`;
}
function lines(s, t) {
  const { rows, page, last, only, shown, audit } = visible(s);
  const count = rows.length;
  return html`<p>${count || s.sheet.rows.length ? t.proposal : t.noneYet}</p>
 ${s.sheet.ignored ? tip(`${t.other} · ${s.sheet.ignored}. ${t.checkOther}`) : null}
 ${audit.totals.length > 1 || audit.deposits.length > 1 ? warning(t.multiple) : null}
 ${audit.duplicate.length ? warning(t.duplicate) : null}
 <div class="actions">
 ${!audit.empty || audit.unresolved.length ? action("add", t.add, "outline") : null}
 ${audit.flagged.length ? action("filter", only ? t.all : `${t.only} (${audit.flagged.length})`) : null}
 </div>
 ${
   count
     ? html`<h3 tabindex="-1" id="amount-list">${only ? t.flagged : t.all} · ${last ? `${page * size + 1}–${Math.min((page + 1) * size, count)} ${t.of} ${count}` : count}</h3>
 <ul class="amounts" role="list">${shown.map((i) => lineRow(s, t, i, audit))}</ul>`
     : null
 }
 ${
   last
     ? html`<div class="actions">
 ${page ? action("prev", t.previous, "outline") : null}
 ${page < last ? action("next", t.next, "outline") : null}
 </div>`
     : null
 }
 ${count > 3 && !audit.empty ? action("add", t.add) : null}
 ${
   audit.unresolved.length
     ? warning(t.openLines)
     : audit.empty
       ? tip(t.noPrices)
       : html`<div class="amount-check">
 ${audit.duplicate.length ? check("repeat", t.repeat, s.repeat) : null}
 ${check("confirmed", t.ready, s.confirmed)}
 </div>`
 }
 ${!s.sheet.example ? action("restart", t.startOver) : null}
 ${tip(t.privateNote)}`;
}
export function preview(fields, t) {
  if (fields.role === "omit" || fields.role === "open" || !fields.amount) return null;
  try {
    const { role, value } = LineCheck.entry(fields);
    return html`<strong>${t[role]} · ${d(value)}</strong>`;
  } catch (error) {
    return tip(message(error, t));
  }
}
function editor(s, t) {
  const old = s.index === null ? null : s.sheet.rows[s.index],
    a = s.fields;
  const roles = ["charge", "credit", ...keys];
  if (old) roles.push("omit");
  if (a.role === "open") roles.unshift("open");
  const showPrice = a.role !== "omit" && a.role !== "open";
  const showLabel = ["charge", "credit"].includes(a.role);
  return html`${old ? html`<strong>${lineName(s.index, old, t)}</strong>${source(old, t)}` : tip(t.knownZero)}
   ${select("line-role", t.type, a.role, Object.fromEntries(roles.map((k) => [k, k === "open" ? t.chooseRole : k === "omit" ? (old?.origin ? t.leave : t.remove) : t[k]])))}
   <div ${showLabel ? "" : "hidden"}><label class="field"><span>${t.description}</span>
     <input name="line-name" id="f-line-name" type="text" spellcheck="false" autocorrect="off" aria-describedby="line-name-help" value="${a.label}">
     <small id="line-name-help">${t.labelHint}</small></label></div>
   <div ${showPrice ? "" : "hidden"}>
     <label class="field"><span>${t.price}</span>
      <input name="line-price" id="f-line-price" type="text" inputmode="decimal" aria-describedby="line-price-help" value="${a.amount}" placeholder="1200.50">
      <small id="line-price-help">${t.priceHelp}</small>
     </label>
     <div id="line-value" aria-live="polite" aria-atomic="true">${preview(a, t)}</div>
   </div>`;
}

function compare(a, t) {
  const { sum, total, difference } = a;
  if (sum === null) return t.noSum;
  if (total === null) return t.noTotal;
  if (!difference) return t.match;
  return `${difference > 0 ? t.higher : t.lower} ${d(Math.abs(difference))}.`;
}
function handback(s, t) {
  if (s.answer.example) return null;
  const fields = keys.filter((k) => s.answer[k] !== null);
  if (!fields.length) return null;
  return html`<fieldset><legend>${t.transfer}</legend>
 ${fields.map((k) => {
   const before = s.existing?.[k];
   const label =
     before === undefined || before === null
       ? ""
       : ` · ${t.before} ${before === "invalid" ? t.checkValue : d(before)}`;
   return check(
     `apply-${k}`,
     `${t.now} · ${t[k]} ${d(s.answer[k])}${label}`,
     s.selected.includes(k),
   );
 })}
 ${tip(t.transferTip)}
 <button type="submit" class="outline">${s.existing ? t.use : t.create}${icon("arrow")}</button>
 </fieldset>`;
}
function result(s, t) {
  const a = s.answer;
  const totals = [
    [t.fees, a.count ? d(a.charges) : t.missing],
    [t.credits, a.count ? d(-a.credits || 0) : t.missing],
    [t.listed, price(a.sum, t)],
    [t.total, price(a.total, t)],
    [t.deposit, price(a.deposit, t)],
  ];
  return html`<div class="amount-result"><h3>${compare(a, t)}</h3>
    ${U.datalist(totals)}
    <p class="caption">${t.separateNote}</p>
 </div>
 ${a.depositAbove ? warning(t.highDeposit) : null}
 ${a.sum !== null && a.sum < 0 ? warning(t.negative) : null}
 ${tip(t.scope)}
 ${handback(s, t)}
 <label class="field"><span>${t.ask}</span><textarea id="math-question" name="question" rows="6" spellcheck="false" autocomplete="off">${s.drafts[s.lang] ?? LineCheck.question(a, s.lang)}</textarea>
 <small>${t.askTip}</small></label>${action("select", t.select)}`;
}

function message(error, t) {
  const key = error.message === "credit" ? "creditLabel" : error.message;
  return Object.hasOwn(t, key) ? t[key] : t.changed;
}
export function sheet(s) {
  const t = CostsCopy.words(s.lang);
  const intro = s.mode === "paste",
    edit = s.mode === "edit",
    ready = s.mode === "result";
  const title = intro
    ? t.title
    : edit
      ? s.index === null
        ? t.add
        : t.edit
      : ready
        ? t.result
        : t.review;
  const main = intro ? paste(s, t) : edit ? editor(s, t) : ready ? result(s, t) : lines(s, t);
  const other = s.lang === "en" ? "es" : "en";
  const audit = LineCheck.inspect(s.sheet);
  return html`<div class="sheet-top"><h2 tabindex="-1" id="math-title">${title}</h2>
  <button type="button" data-math="close" aria-label="${t.close}" class="plain square">${icon("close")}</button></div>
 <form id="math-form" autocomplete="off" novalidate>
 <div class="sheet-body">
 <div class="amount-top">
  <button type="button" data-math="language" lang="${other}" class="link">${other === "es" ? "En español" : "English"}</button>
  ${s.sheet.example ? action("exit", t.exit) : null}
 </div>
 ${s.sheet.example ? warning(t.practice) : null}
 ${main}
 <p id="math-error" tabindex="-1" role="alert" class="error" hidden></p>
 </div>
 <div class="sheet-actions">
  ${
    intro
      ? submit(t.read)
      : edit
        ? html`${action("cancel", t.cancel, "plain")}${submit(s.fields.role === "omit" ? (s.sheet.rows[s.index]?.origin ? t.leave : t.remove) : t.record)}`
        : ready
          ? html`${action("return", t.return, "plain")}${action(s.sheet.example ? "exit" : "close", t.done, "solid")}`
          : audit.unresolved.length
            ? action("resolve", `${t.flagged} · ${audit.unresolved.length}`, "solid")
            : audit.empty
              ? action("add", t.add, "solid")
              : submit(t.calculate)
  }
 </div>
 </form>`;
}

// The original editor remains mounted below a native dialog. This
// controller receives one price selection and two numbers, never the move.
export function begin({ lang = "en", prices = null, existing = null } = {}) {
  const current = existing && keys.some((k) => Number.isInteger(existing[k]));
  const s = {
    lang,
    mode: "paste",
    raw: "",
    current,
    existing,
    issue: prices?.issue ?? null,
    page: 0,
    only: false,
    confirmed: false,
    repeat: false,
    selected: [],
    drafts: {},
    answer: null,
    modified: false,
    sheet: LineCheck.start(),
    index: null,
    fields: null,
  };
  if (prices?.rows?.length && !prices.issue) {
    s.sheet = LineCheck.start(prices);
    s.mode = "review";
  }
  return s;
}
function updating(s, body, focus) {
  s.sheet = body;
  s.mode = "review";
  s.confirmed = false;
  s.repeat = false;
  s.answer = null;
  s.fields = null;
  s.drafts = {};
  s.selected = [];
  s.raw = "";
  s.modified = true;
  const list = visible(s);
  let index = focus;
  if (list.only && !list.rows.includes(index)) index = list.rows[list.page * size];
  if (index !== undefined && list.rows.includes(index)) {
    s.page = Math.floor(list.rows.indexOf(index) / size);
    s.only = list.only;
    return { focus: `#amount-row-${index}` };
  }
  s.only = list.only;
  s.page = list.page;
  return {};
}
function showEdit(s, index, initial = null) {
  if (index !== null && !s.sheet.rows[index]) throw new Error("changed");
  s.index = index;
  s.fields = initial ?? LineCheck.inputFor(s.sheet.rows[index]);
  s.initial = JSON.stringify(s.fields);
  s.mode = "edit";
  return {};
}
function changedQuestion(s) {
  return Object.keys(s.drafts).some(
    (lang) => s.drafts[lang] !== LineCheck.question(s.answer, lang),
  );
}

function pending(s) {
  if (s.sheet.example) return !!s.previousRaw;
  if (s.mode === "result") return changedQuestion(s);
  return (
    s.modified ||
    (s.mode === "edit" && s.initial !== JSON.stringify(s.fields)) ||
    s.raw.trim() !== ""
  );
}
export function capture(s, fd) {
  if (s.mode === "paste") s.raw = String(fd.get("prices") ?? "");
  else if (s.mode === "review") {
    s.confirmed = fd.has("confirmed");
    s.repeat = fd.has("repeat");
  } else if (s.mode === "edit") {
    s.fields = {
      role: fd.get("line-role"),
      label: fd.get("line-name") ?? "",
      amount: fd.get("line-price") ?? "",
    };
  } else if (s.mode === "result") {
    s.drafts[s.lang] = fd.get("question") ?? "";
    s.selected = keys.filter((k) => fd.has(`apply-${k}`));
  }
}
export function advance(s, command, index, ask) {
  const t = CostsCopy.words(s.lang);
  if (command === "language") {
    s.lang = s.lang === "es" ? "en" : "es";
    return { focus: "[data-math=language]" };
  }
  if (command === "escape")
    command = s.mode === "edit" ? "cancel" : s.sheet.example ? "exit" : "close";
  if (command === "exit" && s.sheet.example) {
    Object.assign(s, begin({ lang: s.lang, existing: s.existing }), {
      raw: s.previousRaw ?? "",
      previousRaw: null,
    });
    return {};
  }

  if (command === "close") {
    if (pending(s) && !ask(t.discard)) return { stay: true };
    return { close: true };
  }
  if (s.mode === "paste") {
    if (command === "example") {
      s.previousRaw = s.raw;
      return updating(s, LineCheck.start(Amounts.scan(t.example), true));
    }
    if (command === "submit") return updating(s, LineCheck.start(Amounts.scan(s.raw)));
    if (command === "manual" || command === "current") {
      if (s.raw.trim() && !ask(t.discardPaste)) return { stay: true };
      s.raw = "";
      s.mode = "review";
      if (command === "current" && s.current) {
        const rows = LineCheck.fromOffer(s.existing);
        return updating(s, rows);
      }
      return showEdit(s, null, { role: "total", label: "", amount: "" });
    }
  }
  if (s.mode === "review") {
    const list = visible(s);
    if (command === "filter" || command === "resolve") {
      s.only = command === "resolve" || !list.only;
      s.page = 0;
      if (command === "resolve" && list.audit.unresolved.length) {
        const first = list.audit.unresolved[0];
        s.page = Math.floor(list.audit.flagged.indexOf(first) / size);
        return { focus: `#amount-row-${first}` };
      }
      return { focus: "#amount-list" };
    }
    if (command === "next" || command === "prev") {
      s.page = Math.min(list.last, Math.max(0, list.page + (command === "next" ? 1 : -1)));
      return { focus: "#amount-list" };
    }
    if (command === "add") return showEdit(s, null);
    if (command === "restart") {
      if (!ask(t.reset)) return { stay: true };
      Object.assign(s, begin({ lang: s.lang, existing: s.existing }));
      return {};
    }
    if (command === "submit") {
      s.answer = LineCheck.review(s.sheet, s.confirmed, s.repeat);
      s.mode = "result";
      return {};
    }
    if (list.shown.includes(index)) {
      if (command === "change") return showEdit(s, index);
      if (command === "restore") return updating(s, LineCheck.restore(s.sheet, index), index);
      if (command === "omit")
        return updating(s, LineCheck.edit(s.sheet, index, { role: "omit" }), index);
    }
  }
  if (s.mode === "edit") {
    if (command === "cancel") {
      if (s.initial !== JSON.stringify(s.fields) && !ask(t.discardEdit)) return { stay: true };
      s.mode = s.sheet.rows.length ? "review" : "paste";
      s.fields = null;
      return s.index === null ? {} : { focus: `#amount-row-${s.index}` };
    }
    if (command === "submit") {
      const next = LineCheck.edit(s.sheet, s.index, s.fields);
      if (s.index === null) s.only = false;
      return updating(s, next, s.index ?? next.rows.length - 1);
    }
  }
  if (s.mode === "result") {
    if (command === "return") {
      if (changedQuestion(s) && !ask(t.discardQuestion)) return { stay: true };
      s.drafts = {};
      s.answer = null;
      s.selected = [];
      s.mode = "review";
      return {};
    }
    if (command === "submit") {
      const use = LineCheck.use(s.sheet, s.answer, s.selected);
      if (changedQuestion(s) && !ask(t.leaveQuestion)) return { stay: true };
      return { use };
    }
    if (command === "select") return { select: true };
  }
  throw new Error("changed");
}

export function controller(dialog) {
  let state = null,
    write = null;
  const form = () => dialog.querySelector("#math-form");
  function reset() {
    state = null;
    write = null;
    U.clearDialog(dialog);
  }
  function draw(target = "") {
    dialog.lang = state.lang;
    U.mountDialog(dialog, sheet(state), "math-title");
    if (!dialog.open) dialog.showModal();
    dialog.scrollTop = 0;
    const node = (target && dialog.querySelector(target)) || dialog.querySelector("#math-title");
    node.focus({ preventScroll: true });
    if (target) node.scrollIntoView({ block: "nearest" });
  }
  function run(command, index) {
    if (!state || !dialog.open) return;
    try {
      capture(state, new FormData(form()));
      const outcome = advance(state, command, index, (text) => window.confirm(text));
      if (outcome.stay) return;
      if (outcome.close) return reset();
      if (outcome.select) {
        const question = dialog.querySelector("#math-question");
        question.focus();
        question.select();
        return;
      }
      if (outcome.use) {
        if (!write?.(outcome.use)) throw new Error("changed");
        reset();
        return;
      }
      draw(outcome.focus);
    } catch (error) {
      if (!state) return;
      const el = dialog.querySelector("#math-error");
      el.textContent = message(error, CostsCopy.words(state.lang));
      el.hidden = false;
      el.focus();
      el.scrollIntoView({ block: "nearest" });
    }
  }
  dialog.addEventListener("cancel", (event) => {
    event.preventDefault();
    run("escape");
  });
  dialog.addEventListener("click", (event) => {
    const button = event.target.closest("button[data-math]");
    if (!button || !dialog.contains(button)) return;
    event.preventDefault();
    run(button.dataset.math, button.dataset.index ? Number(button.dataset.index) : null);
  });
  dialog.addEventListener("submit", (event) => {
    event.preventDefault();
    event.stopPropagation();
    run("submit");
  });
  dialog.addEventListener("input", () => {
    if (!state) return;
    dialog.querySelector("#math-error").hidden = true;
    if (state.mode !== "edit") return;
    capture(state, new FormData(form()));
    U.mount(
      dialog.querySelector("#line-value"),
      html`${preview(state.fields, CostsCopy.words(state.lang))}`,
    );
  });
  dialog.addEventListener("change", (event) => {
    if (state?.mode === "edit" && event.target.name === "line-role") {
      capture(state, new FormData(form()));
      draw("#f-line-role");
    }
  });
  return {
    open(options, onUse) {
      if (dialog.open) return;
      write = onUse;
      state = begin(options);
      draw();
    },
    reset,
    pending() {
      if (!state || !dialog.open) return false;
      capture(state, new FormData(form()));
      return pending(state);
    },
  };
}
