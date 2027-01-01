import assert from "node:assert/strict";
import * as E from "../src/engine.mjs";
import { guide, surface } from "./guide-runtime.mjs";
import { visibleCaution } from "./long-offers.mjs";

// Give the distributed app native-style disclosure events. The markup,
// actions, selection changes and replacement of the contents belong to
// the real guide. No layout, keyboard travel or timing is simulated.
export async function deskApp(data) {
  const app = guide();
  const { root, dialog, document, ink } = app;
  const originalAll = root.querySelectorAll,
    contains = root.contains,
    find = document.getElementById;
  const focus = [];
  let nodes = new Map(),
    sections = [],
    buttons = [],
    html = root.innerHTML;
  function attrs(tag, name) {
    return new RegExp(` ${name}="([^"]*)"`).exec(tag)?.[1] ?? "";
  }
  const bind = (markup, host) =>
    Array.from(markup.matchAll(/<button [^>]*data-act="[^"]+"[^>]*>/g), ([tag]) => {
      const [act, id, extra] = ["act", "id", "extra"].map((k) => attrs(tag, `data-${k}`));
      return (
        (act === "print" && ink.current(act, id, extra)) || {
          ...surface(),
          dataset: { act, id, extra },
          parentElement: host,
          isConnected: true,
          closest: (selector) =>
            selector === ".offer-desk" &&
            (host === root || host.parentElement?.parentElement === root)
              ? root
              : null,
          focus() {
            focus.push([act, id]);
          },
        }
      );
    });
  function section(tag) {
    const name = attrs(tag, "id");
    const version = attrs(tag, "data-version");
    const panel = {
      ...surface(),
      id: name,
      dataset: { version },
      parentElement: root,
      previousElementSibling: { textContent: visibleCaution(html, name.slice(5)) },
    };
    const body = { ...surface(), parentElement: panel };
    panel.body = body;
    panel.querySelector = (selector) => (selector === "[data-offer-body]" ? body : null);
    body.querySelectorAll = (selector) => (selector === "button[data-act]" ? body.buttons : []);
    body.contains = (button) => body.buttons.includes(button);
    let markup = "";
    body.buttons = [];
    Object.defineProperty(body, "innerHTML", {
      get: () => markup,
      set(value) {
        markup = value;
        for (const b of body.buttons) b.isConnected = false;
        body.buttons = bind(markup, body);
        if (panel.history) nodes.delete(panel.history.id);
        const attrs = /<details class="work-tools" id="(history-[^"]+)"/.exec(markup);
        panel.history = attrs ? { ...surface(), id: attrs[1] } : null;
        if (panel.history) nodes.set(panel.history.id, panel.history);
      },
    });
    nodes.set(name, panel);
    return panel;
  }
  function mount(value) {
    html = value;
    for (const button of buttons) button.isConnected = false;
    nodes = new Map();
    sections = [];
    buttons = [];
    if (!html.includes('class="offer-desk"')) return;
    for (const [tag] of html.matchAll(/<details [^>]*data-version="[^"]+"[^>]*>/g))
      sections.push(section(tag));
    for (const [, name] of html.matchAll(
      /<(?:article|section)[^>]* id="(offer-[a-f0-9-]+|compare)"/g,
    )) {
      nodes.set(name, {
        ...surface(),
        id: name,
        hasAttribute: () => false,
        focus() {
          const panel = nodes.get(
            name === "compare" ? "all-terms" : name.replace("offer-", "open-"),
          );
          focus.push([name, panel?.open ?? false, !!panel?.body.innerHTML]);
        },
      });
    }
  }
  Object.defineProperty(root, "innerHTML", { get: () => html, set: mount });
  root.querySelectorAll = (selector) => {
    if (selector === "details[data-version]") return sections;
    if (selector === ".offer-desk button[data-act]") {
      buttons = bind(html.split('class="offer-desk"')[1], root);
      return buttons;
    }
    if (selector === 'button[data-act="threeStart"]') {
      if (!buttons.length && html.includes('class="offer-desk"'))
        buttons = bind(html.split('class="offer-desk"')[1], root);
      return buttons.filter((b) => b.dataset.act === "threeStart");
    }
    if (selector === ".work-tools[open]")
      return sections.flatMap((panel) => [panel, panel.history]).filter((p) => p?.open);
    return originalAll(selector);
  };
  root.contains = (el) =>
    buttons.includes(el) ||
    sections.includes(el) ||
    sections.some((p) => p.body.contains(el)) ||
    contains(el);
  document.getElementById = (id) => nodes.get(id) ?? find(id);
  const results = surface(),
    query = surface(),
    tally = surface();
  query.value = "";
  const dialogQuery = dialog.querySelector,
    dialogContains = dialog.contains;
  dialog.querySelector = (k) =>
    ({ "#offer-query": query, "#offer-results": results, "#offer-tally": tally })[k] ??
    dialogQuery(k);
  dialog.contains = (el) => el?.parentElement === results || dialogContains(el);
  function control(act, id = "", extra = "", area = buttons) {
    const item = area.find(
      (b) => b.dataset.act === act && b.dataset.id === id && b.dataset.extra === extra,
    );
    assert.ok(item, `${act} ${id} ${extra}`);
    return item;
  }
  function panel(n) {
    const entry = sections.find((p) => p.dataset.version === String(n));
    assert.ok(entry, `section ${n}`);
    return entry;
  }
  async function toggle(n, open = true) {
    const item = panel(n);
    item.open = open;
    await root.send("toggle", item);
    return item;
  }
  const hit = async (button) => assert.ok(await document.send("click", { closest: () => button }));
  async function search(text, id, n) {
    await hit(control("findOffer"));
    assert.ok(dialog.open);
    query.value = text;
    await dialog.send("input", query);
    await hit(control("openOffer", id, String(n), bind(results.innerHTML, results)));
    assert.ok(!dialog.open, app.error.textContent);
  }
  async function load(book) {
    await app.select(new File([E.serialize(book)], "Practice.json"));
    await app.submit();
    assert.equal(dialog.open, false, app.error.textContent);
    await app.click("nav", "movers");
    assert.ok(html.includes('class="offer-desk"'));
  }
  await load(data);
  return {
    ...app,
    load,
    control,
    panel,
    toggle,
    hit,
    search,
    focus,
    part: (n, act, id, extra) => control(act, id, extra, panel(n).body.buttons),
  };
}
