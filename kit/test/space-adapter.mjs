import assert from "node:assert/strict";
import * as E from "../src/engine.mjs";
import { guide, surface } from "./guide-runtime.mjs";

// Native-shaped events over the real offline script, including new control
// identities after every mount. No assumptions about layout or assistive speech.
export async function spaceApp(book) {
  const app = guide(),
    { dialog, root, document } = app;
  const focus = [];
  let start,
    controls = [],
    ids = new Map();
  const elements = document.getElementById;
  const attrs = (tag, name) => new RegExp(` ${name}="([^"]*)"`).exec(tag)?.[1] ?? "";
  const mount = (host, tag) => {
    const dataset = {};
    for (const key of ["act", "id", "extra"])
      if (tag.includes(` data-${key}=`)) dataset[key] = attrs(tag, `data-${key}`);
    const id = attrs(tag, "id"),
      name = attrs(tag, "name");
    const field = {
      ...surface(),
      dataset,
      id,
      name,
      isConnected: true,
      parentElement: host,
      hasAttribute: () => false,
      value: tag.startsWith("<select")
        ? (tag.match(/<option value="([^"]*)" selected>/)?.[1] ?? "")
        : attrs(tag, "value"),
      choices: Array.from(tag.matchAll(/<option value="([^"]*)"/g), (m) => m[1]),
      focus: () => focus.push(id || [dataset.act, dataset.id]),
      closest: () => null,
    };
    if (host === dialog && id) ids.set(id, field);
    return field;
  };
  const all = root.querySelectorAll,
    has = root.contains;
  root.querySelectorAll = (s) => {
    if (s !== 'button[data-act="spaceStart"]') return all(s);
    if (start) start.isConnected = false;
    const tag = root.innerHTML.match(/<button [^>]*data-act="spaceStart"[^>]*>/)?.[0];
    start = tag ? mount(root, tag) : null;
    return start ? [start] : [];
  };
  root.contains = (el) => el === start || has(el);
  document.getElementById = (id) => (id === "space-link" ? start : elements(id));
  const find = dialog.querySelector,
    list = dialog.querySelectorAll,
    contains = dialog.contains;
  dialog.querySelectorAll = (s) => {
    if (s !== "button[data-act],select,input") return list(s);
    for (const c of controls) c.isConnected = false;
    ids = new Map();
    const html = dialog.innerHTML;
    for (const [tag] of html.matchAll(
      /<(?:h[23]|span) [^>]*id="(?:sheet-title|space-status|space-results)"[^>]*>/g,
    ))
      mount(dialog, tag);
    controls = Array.from(
      html.matchAll(
        /<button [^>]*data-act="[^"]+"[^>]*>|<select [^>]+>[\s\S]*?<\/select>|<input [^>]*>/g,
      ),
      ([tag]) => mount(dialog, tag),
    );
    return controls;
  };
  dialog.contains = (el) => controls.includes(el) || contains(el);
  dialog.querySelector = (s) => {
    const n = s.match(/^button\[data-act="spaceToggle"\]\[data-id="(\d+)"\]$/)?.[1];
    if (n)
      return controls.find((c) => c.dataset.act === "spaceToggle" && c.dataset.id === n) ?? null;
    return (s.startsWith("#") && ids.get(s.slice(1))) || find(s);
  };
  const button = (key, n) => {
    const c =
      key === "spaceStart"
        ? start
        : controls.find(
            (c) => c.dataset.act === key && (n === undefined || c.dataset.id === String(n)),
          );
    assert.ok(c, `No ${key} ${n ?? ""} · ${app.error.textContent ?? ""}`);
    return c;
  };
  const field = (key) => {
    const c = ids.get(key);
    assert.ok(c, key);
    return c;
  };
  const hit = async (c) => assert.ok(await document.send("click", { closest: () => c }));
  const tap = async (...args) => hit(button(...args));
  const choose = async (name, val) => {
    const c = field(`f-${name}`);
    assert.ok(c.choices.includes(val), `${name}: ${val}`);
    c.value = val;
    await dialog.send("change", c);
  };
  const search = async (text, enter = true) => {
    const input = field("space-find");
    input.value = text;
    await dialog.send("input", input);
    if (enter) assert.ok(await dialog.send("keydown", input, { key: "Enter" }));
    else await tap("spaceSearch");
  };
  const copy = async () => {
    assert.ok(!dialog.open);
    await app.click("save");
    await app.click("plainCopy");
    await app.submit();
    return E.parseBook(await app.files.at(-1).text());
  };
  await app.select(new File([E.serialize(book)], "Practice.json"));
  await app.submit();
  assert.ok(!dialog.open, app.error.textContent);
  await app.click("nav", "items");
  return {
    ...app,
    button,
    tap,
    hit,
    search,
    choose,
    field,
    focus,
    copy,
    status: () => field("space-status").textContent,
  };
}
