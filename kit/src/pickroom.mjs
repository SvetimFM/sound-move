import * as Lists from "./lists.mjs";
import * as PhotoWords from "./photowords.mjs";
import * as PickWords from "./pickwords.mjs";
import * as Roster from "./roster.mjs";
import * as U from "./ui.mjs";

const { html, button, input, select } = U;
const fail = (code) => {
  throw new Lists.ListError(code);
};
const qty = (raw) => (/^[0-9]{1,3}$/.test(raw) && Number(raw) <= 500 ? Number(raw) : null);
const picked = (d) =>
  Object.keys(d.counts).filter((id) => {
    const value = d.counts[id].count;
    return value !== "" && qty(value) !== 0;
  });
const all = (d) => [...new Set([...PickWords.options(d.kind), ...picked(d)])];
const named = (d, id) => d.counts[id]?.label ?? PickWords.name(id, d.lang);

export function start(b, previous, room = "") {
  if (b.stage === "closed") fail("stale");
  if (previous) {
    Roster.summarize(b, previous);
    if (!previous.picked || previous.rows.length >= Lists.maxRows) fail("rows");
  }
  const lang = previous?.lang === "es" ? "es" : "en";
  const k = Lists.key(room);
  const kind =
    Object.keys(PickWords.rooms).find((id) =>
      PickWords.rooms[id].slice(0, 2).some((x) => Lists.key(x) === k),
    ) ?? "living";
  return {
    previous,
    kind,
    lang,
    basis: Roster.basis(b),
    room: room || PickWords.room(kind, lang),
    editedRoom: !!room,
    counts: {},
    boxNote: "",
    rooms: [...new Set([...b.items, ...(previous?.rows ?? [])].map((row) => row.room))],
    custom: [],
    serial: 0,
  };
}
export function suggestions(d, kind, lang) {
  if (!PickWords.isKind(kind) || !["en", "es"].includes(lang)) fail("stale");
  const keep = d.editedRoom || picked(d).length > 0 || d.custom.length > 0;
  d.kind = kind;
  d.lang = lang;
  if (!keep) d.room = PickWords.room(kind, lang);
  d.editedRoom = !!keep;
}
export function count(d, id, value) {
  if (!Object.hasOwn(PickWords.names, id)) fail("stale");
  if (value === "" || qty(value) === 0) delete d.counts[id];
  else d.counts[id] = { label: named(d, id), count: value };
}
export function adjust(d, id, change) {
  if (![-1, 1].includes(change) || !Object.hasOwn(PickWords.names, id)) fail("stale");
  const n = qty(d.counts[id]?.count ?? "0");
  if (n === null || n + change > 500) {
    const error = new Lists.ListError("quantity");
    error.pick = id;
    throw error;
  }
  const next = Math.max(n + change, 0);
  count(d, id, String(next));
  return next;
}
export function custom(d) {
  if (d.custom.length >= Lists.maxRows) fail("rows");
  const id = ++d.serial;
  d.custom.push({ id, label: "", count: "1" });
  return id;
}
export function remove(d, id) {
  if (!d.custom.some((row) => row.id === id)) fail("stale");
  d.custom = d.custom.filter((row) => row.id !== id);
}
function selected(d) {
  return [
    ...picked(d).map((id) => ({
      ...d.counts[id],
      label: id === "carton" && d.boxNote.trim() ? d.boxNote.trim() : d.counts[id].label,
      fragile: !!PickWords.names[id][3],
      type: id === "carton" ? "box" : "item",
    })),
    ...d.custom.map((row) => ({ ...row, fragile: false, type: "item" })),
  ];
}
export function totals(d) {
  let loose = 0,
    boxes = 0,
    groups = 0;
  for (const row of selected(d)) {
    const n = qty(row.count);
    if (!n) return null;
    if (row.type === "box") boxes += n;
    else {
      loose += n;
      groups++;
    }
  }
  return { loose, boxes, groups, lines: groups + boxes };
}
export function submit(b, d) {
  if (b.stage === "closed" || d.basis !== Roster.basis(b)) fail("stale");
  const summary = totals(d);
  if (!summary) fail("quantity");
  if (summary.lines === 0) fail("empty");
  const prior = d.previous;
  if (prior) Roster.summarize(b, prior);
  const rows = prior?.rows.slice() ?? [];
  if (summary.lines + rows.length > Lists.maxRows) fail("rows");
  const first = rows.length;
  for (const row of selected(d)) {
    const n = qty(row.count);
    for (let i = 0; i < (row.type === "box" ? n : 1); i++) {
      rows.push(
        Lists.validate({
          line: rows.length + 1,
          room: d.room,
          label: row.label,
          type: row.type,
          quantity: row.type === "box" ? 1 : n,
          fragile: row.fragile,
          disposition: "move",
        }),
      );
    }
  }
  const draft = {
    ...prior,
    picked: true,
    lang: d.lang,
    rows,
    basis: d.basis,
    skipped: prior?.skipped.slice() ?? [],
    touched: true,
    only: false,
    page: Roster.pageFor(first),
  };
  Roster.summarize(b, draft);
  return draft;
}

function summary(d) {
  const t = totals(d);
  if (!t) return "Check every count. Use 1 to 500, or clear a suggestion.";
  if (t.lines + (d.previous?.rows.length ?? 0) > Lists.maxRows) return Lists.messages.rows;
  return `This room · ${t.loose} loose · ${t.boxes} ${t.boxes === 1 ? "box" : "boxes"}`;
}
function choose(d, id) {
  const label = named(d, id);
  const controls = html`<div class="pick-step">
    <button type="button" class="plain square" data-act="pickStep" data-id="${id}" data-extra="-1" aria-label="One fewer · ${label}">−</button>
    <input id="qty-${id}" name="qty-${id}" type="text" inputmode="numeric" placeholder="0" maxlength="12" value="${d.counts[id]?.count ?? ""}" aria-label="Count · ${label}">
    <button type="button" class="plain square" data-act="pickStep" data-id="${id}" data-extra="1" aria-label="One more · ${label}">+</button></div>`;
  const language = PickWords.name(id, "es") === label ? "es" : "en";
  return html`<li class="pick-row"><label lang="${language}" for="qty-${id}">${label}</label>${controls}</li>`;
}
function template(d) {
  const options = Object.fromEntries(
    Object.keys(PickWords.rooms).map((k) => [k, PickWords.room(k, d.lang)]),
  );
  const suggestions = PickWords.options(d.kind);
  const others = picked(d).filter((id) => !suggestions.includes(id));
  return html`${U.pair(
    select("pickKind", "Suggestions", d.kind, options),
    select("pickLang", "Item names", d.lang, { en: "English", es: "Español" }),
  )}
    ${input("pickRoom", "Add to room", d.room, { max: 120, hint: "Changing suggestions keeps a room you’ve named or started.", list: d.rooms.length ? "pick-existing" : null })}
    ${d.rooms.length ? html`<datalist id="pick-existing">${d.rooms.map((room) => html`<option value="${room}"></option>`)}</datalist>` : null}
    <div lang="${d.lang}" class="tally-link">
      ${button("pickPhoto", PhotoWords.text(d.lang).title, "outline", "picture")}
      <p id="pick-photo-result" tabindex="-1" role="status" hidden></p>
    </div>
    <p class="list-total" id="pick-total" role="status" aria-atomic="true">${summary(d)}</p>
    <ul class="pick-list">${suggestions.map((id) => choose(d, id))}</ul>
    <div id="pick-boxes" ${d.counts.carton ? "" : "hidden"}>${input("cartonNote", "Description for these boxes (optional)", d.boxNote, { max: 240, hint: "Use the same description for all of them. You can change individual labels in the review." })}</div>
    ${others.length ? html`<p class="caption">Included from other suggestions</p><ul class="pick-list">${others.map((id) => choose(d, id))}</ul>` : null}`;
}

function extras(d) {
  return html`${d.custom.map(
    (row, i) => html`<div class="pick-extra">
    ${U.pair(
      input(`name-${row.id}`, `Item ${i + 1}`, row.label, { max: 240 }),
      input(`count-${row.id}`, `Count for item ${i + 1}`, row.count, { mode: "numeric", max: 12 }),
    )}
    ${button("pickRemove", `Remove item ${i + 1}`, "link", "bin", row.id)}</div>`,
  )}`;
}

export function page(b, previous, room = "") {
  const d = start(b, previous, room);
  return {
    title: "Count a room",
    label: "Review list",
    roster: "picks",
    picks: d,
    body: html`${
      previous
        ? html`<p>You’re adding to an unsaved list of ${previous.rows.length} lines.
      ${button("pickReturn", "Return to my list", "link", "arrow")}</p>`
        : null
    }
      <p>Type a count or use + and −. A blank or zero skips a suggestion. Count a carton or its contents once.</p>
      <div id="pick-template" class="pick-template">${template(d)}</div>
      <p class="caption">Each moving box gets a separate number. You can count part of a group at the truck. Use separate lines if pieces need their own labels or plans.</p>
      <div id="pick-more">${extras(d)}</div>
      ${button("pickAnother", "Another item", "link", "plus")}
      <p class="caption">Keep names simple. Leave out contact details and access codes. Check fragile marks, similar names and what will move in the review.</p>`,
  };
}

function value(fd, name) {
  const result = fd.get(name);
  if (typeof result !== "string") fail("stale");
  return result;
}
// Read every visible field again before review. This includes a count
// pasted on a software keyboard immediately before pressing Return.
export function read(d, fd) {
  const room = value(fd, "pickRoom");
  if (d.room !== room) d.editedRoom = true;
  d.room = room;
  const expected = new Set(all(d));
  for (const [key, v] of fd) {
    if (!key.startsWith("qty-")) continue;
    const id = key.slice(4);
    if (!Object.hasOwn(PickWords.names, id) || typeof v !== "string") fail("stale");
    expected.delete(id);
    count(d, id, v);
  }
  if (expected.size > 0) fail("stale");
  if (fd.has("cartonNote")) d.boxNote = value(fd, "cartonNote");
  for (const row of d.custom) {
    row.label = value(fd, `name-${row.id}`);
    row.count = value(fd, `count-${row.id}`);
  }
  return d;
}
function announce(d, form, prefix = "") {
  form.querySelector("#pick-total").textContent = prefix + summary(d);
  form.querySelector("#pick-boxes").hidden = !d.counts.carton;
}
export function photoResult(d, form, added = 0) {
  if (added) {
    clearIssue(form);
    U.mount(form.querySelector("#pick-template"), template(d));
  }
  const t = PhotoWords.text(d.lang);
  const result = form.querySelector("#pick-photo-result");
  result.textContent = added ? `${t.addedToDraft} · ${added}. ${t.pending}` : t.hidden;
  result.hidden = false;
  if (added) result.focus();
}
function clearReceipt(form) {
  const result = form.querySelector("#pick-photo-result");
  if (result) result.hidden = true;
}
export function inputChanged(d, field) {
  const form = field.form;
  clearReceipt(form);
  clearIssue(form);
  const fd = new FormData(form);
  read(d, fd);
  if (field.name === "pickKind" || field.name === "pickLang") {
    suggestions(d, value(fd, "pickKind"), value(fd, "pickLang"));
    U.mount(form.querySelector("#pick-template"), template(d));
    form.elements.namedItem(field.name).focus({ preventScroll: true });
  } else announce(d, form);
}
export function click(d, form, action, id, extra) {
  clearReceipt(form);
  clearIssue(form);
  read(d, new FormData(form));
  if (action === "pickStep") {
    const label = named(d, id);
    const n = adjust(d, id, Number(extra));
    form.elements.namedItem(`qty-${id}`).value = n === 0 ? "" : String(n);
    announce(d, form, `${label} · ${n}. `);
    return;
  }
  let target;
  if (action === "pickAnother") target = `#f-name-${custom(d)}`;
  else if (action === "pickRemove") {
    remove(d, Number(id));
    target = '[data-act="pickAnother"]';
  } else fail("stale");
  U.mount(form.querySelector("#pick-more"), extras(d));
  form.querySelector(target).focus();
  announce(d, form);
}

// Keep error strings independent of submitted names. The selected
// control is known even after boxes have expanded into several rows.
export function issue(d, error) {
  if (!(error instanceof Lists.ListError)) return null;
  const message = Lists.messages[error.code];
  if (error.code === "quantity") {
    const key = error.pick ?? picked(d).find((k) => !qty(d.counts[k].count));
    const custom = d.custom.find((row) => !qty(row.count));
    if (key || custom)
      return {
        field: key ? `qty-${key}` : `count-${custom.id}`,
        message: key
          ? "Use a whole count from 1 to 500. Clear this field to skip it."
          : "Use a whole count from 1 to 500, or remove this line.",
      };
  }
  if (error.code === "rows" && d.counts.carton)
    return {
      field: "qty-carton",
      message:
        "Each carton uses one of the 300 lines. Reduce the count or start another batch after saving.",
    };
  if (!["privateText", "label", "twoCounts", "room", "ambiguous", "long"].includes(error.code))
    return null;
  if (error.code === "ambiguous") return { field: "pickRoom", message };
  try {
    Lists.validate({
      line: 1,
      room: d.room,
      label: "Chair",
      quantity: 1,
      disposition: "move",
      type: "item",
      fragile: false,
    });
  } catch {
    return { field: "pickRoom", message };
  }
  let position = error.line - (d.previous?.rows.length ?? 0);
  for (const key of picked(d)) {
    position -= key === "carton" ? qty(d.counts[key].count) : 1;
    if (position <= 0) return key === "carton" ? { field: "cartonNote", message } : null;
  }
  const custom = d.custom[position - 1];
  return custom ? { field: `name-${custom.id}`, message } : null;
}
function clearIssue(form) {
  const prior = form.querySelector("#pick-issue");
  if (!prior) return;
  const field = form.querySelector('[aria-errormessage="pick-issue"]');
  field?.removeAttribute("aria-invalid");
  field?.removeAttribute("aria-errormessage");
  prior.remove();
}
export function explain(d, form, error) {
  const info = issue(d, error);
  const control = info && form?.elements.namedItem(info.field);
  const wrap = control?.closest(".field,.pick-row");
  if (!wrap) return false;
  clearIssue(form);
  const note = document.createElement("span");
  note.id = "pick-issue";
  note.setAttribute("role", "alert");
  note.textContent = info.message;
  wrap.append(note);
  control.setAttribute("aria-invalid", "true");
  control.setAttribute("aria-errormessage", note.id);
  control.focus({ preventScroll: true });
  wrap.scrollIntoView({ block: "center" });
  return true;
}
