import assert from "node:assert/strict";
import * as E from "../src/engine.mjs";
import { guide, surface } from "./guide-runtime.mjs";

// Rendered event adapter for the distributed script. Rendered controls
// receive fresh identities when either the whole page or just its list
// changes. It models focus targets, never browser positioning or speech.
const attr = (tag, key) =>
  new RegExp(` ${key}="([^"]*)"`)
    .exec(tag)?.[1]
    ?.replaceAll("&quot;", '"')
    .replaceAll("&#39;", "'")
    .replaceAll("&lt;", "<")
    .replaceAll("&gt;", ">")
    .replaceAll("&amp;", "&") ?? "";
function contents(html, id) {
  const match = new RegExp(`<(\\w+) [^>]*id="${id}"[^>]*>`).exec(html);
  if (!match) return "";
  const start = match.index + match[0].length;
  const rest = html.slice(start);
  let depth = 1;
  for (const matchTag of rest.matchAll(new RegExp(`</?${match[1]}\\b[^>]*>`, "g"))) {
    depth += matchTag[0].startsWith("</") ? -1 : 1;
    if (!depth) return rest.slice(0, matchTag.index);
  }
  throw new Error(`No closing tag for ${id}`);
}

export async function largeGuide(b, tab = "items") {
  const a = guide(),
    { root, dialog, document, window } = a;
  const focus = [];
  let ui = new Map(),
    controls = [],
    lines = [],
    pages,
    list,
    body,
    html = root.innerHTML;
  const byID = document.getElementById,
    inside = root.contains,
    query = root.querySelector;
  const sheetQuery = dialog.querySelector,
    sheetContains = dialog.contains;
  const active = (id, parent = root) => {
    const obj = {
      ...surface(),
      id,
      parentElement: parent,
      isConnected: true,
      dataset: {},
      hidden: false,
      hasAttribute: () => false,
      checked: false,
      value: "",
      getBoundingClientRect: () => ({ top: 120 }),
      focus: () => {
        document.activeElement = obj;
        focus.push(id);
      },
    };
    if (id) ui.set(id, obj);
    return obj;
  };
  window.scrollBy = () => {};
  document.activeElement = document.body;
  function populate(value) {
    for (const old of [...controls, ...lines]) {
      old.isConnected = false;
      if (ui.get(old.id) === old) ui.delete(old.id);
    }
    body = value;
    lines = [];
    controls = [];
    if (value.includes('id="piece-range"')) active("piece-range", pages);
    else ui.delete("piece-range");
    list = active("matching-pieces", pages ?? root);
    let line = null,
      closed = false;
    const parts =
      /<li [^>]*data-find-id="[^"]+"[^>]*>|<\/li>|<button [^>]*data-act="[^"]+"[^>]*>|<input [^>]*data-pack="[^"]+"[^>]*>|<select [^>]*data-piece-page[^>]*>[\s\S]*?<\/select>|<details>|<\/details>/g;
    for (const [tag] of value.matchAll(parts)) {
      if (tag.startsWith("<li ")) {
        line = active(attr(tag, "id"), list);
        line.dataset = { findId: attr(tag, "data-find-id") };
        line.hasAttribute = (name) => name === "data-find-id";
        lines.push(line);
      } else if (tag === "</li>") line = null;
      else if (tag === "<details>" || tag === "</details>") closed = tag === "<details>";
      else {
        const dataset = {};
        for (const k of ["act", "id", "extra", "pack"])
          if (tag.includes(` data-${k}=`)) dataset[k] = attr(tag, `data-${k}`);
        const element = active("", line ?? pages ?? list);
        if (tag.startsWith("<select")) {
          dataset.piecePage = "";
          element.value = tag.match(/<option value="([^"]*)" selected>/)?.[1] ?? "";
          element.options = Array.from(tag.matchAll(/<option value="(\d+)"/g), (m) => m[1]);
        }
        const subject = line,
          owner = pages,
          concealed = closed;
        element.dataset = dataset;
        element.checked = tag.includes(" checked");
        element.closest = (s) =>
          s === "[data-find-id]"
            ? subject
            : s === "#piece-pages"
              ? owner
              : s === "details:not([open])" && concealed
                ? {}
                : null;
        element.focus = () => {
          focus.push(dataset.pack ? `pack-${dataset.pack}` : dataset.act);
          document.activeElement = element;
        };
        controls.push(element);
      }
    }
    const all = (s) =>
      s === "[data-find-id]"
        ? lines
        : s === "button[data-act],input[data-pack],select[data-piece-page]"
          ? controls
          : [];
    list.querySelectorAll = all;
    list.querySelector = (s) =>
      s === "[data-find-id]:not([hidden])" ? (lines.find((r) => !r.hidden) ?? null) : null;
    list.contains = (el) => lines.includes(el) || controls.includes(el);
    if (pages) {
      pages.contains = list.contains;
      pages.querySelectorAll = all;
      pages.querySelector = (s) =>
        s === "select[data-piece-page]"
          ? controls.find((c) => Object.hasOwn(c.dataset, "piecePage"))
          : (ui.get(s.slice(1)) ?? null);
    }
  }
  function mount(markup) {
    for (const old of [...ui.values(), ...controls, ...lines]) old.isConnected = false;
    ui = new Map();
    html = markup;
    document.activeElement = document.body;
    const first = active("heading");
    first.focus = () => focus.push("heading");
    for (const id of [
      "piece-search",
      "pending-pieces",
      "offload-pieces",
      "piece-results",
      "find-piece",
      "find-sticker",
      "truck-problems",
      "truck-records",
      "home-results",
      "home-pending",
      "home-confirmed",
      "home-sticker",
      "home-prompt",
      "home-search",
      "home-offload",
      "space-link",
    ]) {
      if (markup.includes(`id="${id}"`)) active(id);
    }
    for (const key of ["piece-search", "pending-pieces", "offload-pieces"])
      if (ui.has(key)) ui.get(key).form = ui.get("find-piece");
    if (ui.has("find-piece")) {
      const reset = active("resetFind", ui.get("find-piece"));
      reset.dataset = { act: "resetFind", id: "", extra: "" };
    }
    if (ui.has("find-sticker")) {
      const form = ui.get("find-sticker");
      form.elements = { code: { value: "" } };
      form.reset = () => {
        form.elements.code.value = "";
      };
      const issue = surface();
      issue.hidden = true;
      issue.closest = (s) => (s === "form" ? form : null);
      form.querySelector = () => issue;
    }
    if (ui.has("home-results")) {
      const home = ui.get("home-results");
      let currentHome = "";
      Object.defineProperty(home, "innerHTML", {
        get: () => currentHome,
        set: (next) => {
          currentHome = next;
          for (const [id, el] of ui) {
            if (el.parentElement === home) {
              el.isConnected = false;
              ui.delete(id);
            }
          }
          for (const [, id] of next.matchAll(
            /id="((?:unpack|home)-[0-9a-f-]{36}|home-pending|home-confirmed)"/g,
          ))
            active(id, home);
        },
      });
      home.innerHTML = contents(markup, "home-results");
      home.querySelector = (s) => ui.get(s.slice(1)) ?? null;
    }
    pages = null;
    if (markup.includes('id="piece-pages"')) {
      pages = active("piece-pages");
      Object.defineProperty(pages, "innerHTML", { get: () => body, set: populate });
    }
    populate(contents(markup, pages ? "piece-pages" : "matching-pieces"));
  }
  Object.defineProperty(root, "innerHTML", { get: () => html, set: mount });
  root.contains = (el) =>
    controls.includes(el) ||
    lines.includes(el) ||
    Array.from(ui.values()).includes(el) ||
    inside(el);
  root.querySelector = (s) => {
    if (s === ".error" && ui.has("find-sticker")) return ui.get("find-sticker").querySelector(s);
    const pack = s.match(/^\[data-pack="([^"]+)"\]$/)?.[1];
    if (pack) return controls.find((c) => c.dataset.pack === pack);
    if (s === "h1" || s === '[data-act="mode"][aria-pressed="true"]') return ui.get("heading");
    return (s.startsWith("#") && ui.get(s.slice(1))) || query(s);
  };
  document.getElementById = (id) => ui.get(id) ?? byID(id);
  const forms = new WeakSet();
  dialog.contains = (el) => forms.has(el) || sheetContains(el);
  const field = (id) => {
    const node = ui.get(id);
    assert.ok(node, `No element ${id}`);
    return node;
  };
  const button = (key, id, extra) => {
    const result = controls.find(
      (c) =>
        c.dataset.act === key &&
        (id === undefined || c.dataset.id === id) &&
        (extra === undefined || c.dataset.extra === extra),
    );
    assert.ok(result, `No ${key} ${id ?? ""} ${extra ?? ""} on this page`);
    return result;
  };
  const hit = async (el) => assert.ok(await document.send("click", { closest: () => el }));
  const tap = (...args) => hit(button(...args));
  const pick = () => controls.find((c) => Object.hasOwn(c.dataset, "piecePage"));
  const turn = async (n) => {
    const select = pick();
    assert.ok(select?.options.includes(String(n)), `No page ${n}`);
    select.value = String(n);
    await root.send("change", select);
  };
  const search = async (s) => {
    const entry = field("piece-search");
    entry.value = s;
    await root.send("input", entry);
  };
  const check = async (key, value) => {
    const node = field(key);
    node.checked = value;
    await root.send("input", node);
  };
  const sticker = async (s) => {
    const form = field("find-sticker");
    form.elements.code.value = s;
    await document.send("submit", form);
    return form.querySelector(".error");
  };
  const pack = async (id, checked) => {
    const input = root.querySelector(`[data-pack="${id}"]`);
    assert.ok(input);
    input.checked = checked;
    await root.send("change", input);
    return input;
  };
  const save = async (values = {}) => {
    const form = { ...surface(), id: "modal", values };
    a.scratch.add(form);
    forms.add(form);
    dialog.querySelector = (s) => (s === "#modal" ? form : sheetQuery(s));
    await document.send("submit", form);
    dialog.querySelector = sheetQuery;
  };
  const copy = async () => {
    assert.ok(!dialog.open);
    await a.click("save");
    await a.click("plainCopy");
    await a.submit();
    const file = a.files.at(-1);
    await a.verify(file);
    assert.match(dialog.innerHTML, /Download matches/);
    await a.click("close");
    assert.ok(!dialog.open);
    return E.parseBook(await file.text());
  };
  const load = async (book, page = tab) => {
    await a.select(new File([E.serialize(book)], "Practice.json"));
    await a.submit();
    assert.ok(!dialog.open, a.error.textContent);
    await a.click("nav", page);
  };
  await load(b);
  return {
    ...a,
    field,
    button,
    tap,
    hit,
    turn,
    pick,
    search,
    check,
    sticker,
    pack,
    save,
    copy,
    focus,
    load,
    markup: () => body,
    rows: () => lines.filter((l) => !l.hidden).map((r) => r.dataset.findId),
    status: () => field("piece-results").textContent,
  };
}
