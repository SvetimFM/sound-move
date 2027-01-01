import assert from "node:assert/strict";
import { guide, surface } from "./guide-runtime.mjs";

// Only the elements used by the two room sheets. Parse their actual inline
// markup so old controls become disconnected on a redraw. Layout, screen
// reader speech and a real browser decoder still need a hands-on check.
export function tree(app) {
  const decode = (s) =>
    s
      .replaceAll("&quot;", '"')
      .replaceAll("&#39;", "'")
      .replaceAll("&lt;", "<")
      .replaceAll("&gt;", ">")
      .replaceAll("&amp;", "&");
  const rect = { left: 15, top: 20, width: 540, height: 320 };
  const matches = (e, selector) =>
    selector.split(/, */).some((sel) => {
      if (sel.startsWith("#")) return e.id === sel.slice(1);
      if (sel.startsWith(".")) return e.cls?.split(" ").includes(sel.slice(1));
      const parts = /^(\w*)?(?:\[([\w-]+)(?:="([^"]*)")?\])?$/.exec(sel);
      if (!parts) return false;
      const [, tag, name, value] = parts;
      if (tag && tag !== e.tag) return false;
      if (!name) return true;
      if (name === "hidden") return e.hidden;
      return e.attrs.has(name) && (value === undefined || e.attrs.get(name) === value);
    });
  function element(tag, attributes = "", parent = null) {
    const el = surface();
    const attrs = new Map(
      [...attributes.matchAll(/\s([\w-]+)(?:="([^"]*)")?/g)].map((m) => [m[1], decode(m[2] ?? "")]),
    );
    Object.assign(el, {
      parentElement: parent,
      attrs,
      tag,
      tagName: tag.toUpperCase(),
      children: [],
      id: attrs.get("id"),
      name: attrs.get("name"),
      cls: attrs.get("class"),
      value: attrs.get("value") ?? "",
      hidden: attrs.has("hidden"),
      disabled: attrs.has("disabled"),
      isConnected: true,
      dataset: {},
    });
    for (const [k, v] of attrs) if (k.startsWith("data-")) el.dataset[k.slice(5)] = v;
    const descendants = () => el.children.flatMap((child) => [child, ...child.descendants()]);
    el.descendants = descendants;
    el.contains = (e) => descendants().includes(e);
    el.querySelector = (sel) => descendants().find((child) => matches(child, sel)) ?? null;
    el.closest = (sel) => (matches(el, sel) ? el : el.parentElement?.closest(sel));
    el.getBoundingClientRect = () => ({ ...rect });
    el.focus = () => {
      app.focus = el;
    };
    el.append = (child) => {
      child.parentElement = el;
      el.children.push(child);
    };
    el.remove = () => {
      if (el.parentElement)
        el.parentElement.children = el.parentElement.children.filter((e) => e !== el);
      el.isConnected = false;
      for (const child of descendants()) child.isConnected = false;
    };
    if (tag === "canvas")
      el.getContext = () =>
        app.context?.(el) ?? {
          drawImage(...args) {
            app.draws.push(args.slice(1));
          },
        };
    let contents = "";
    Object.defineProperty(el, "innerHTML", {
      get: () => contents,
      set(markup) {
        for (const old of descendants()) old.isConnected = false;
        el.children = [];
        contents = markup;
        const stack = [el];
        for (const m of markup.matchAll(/<(\/?)([\w-]+)([^>]*)>/g)) {
          const [, close, key, rest] = m;
          if (close) {
            assert.equal(stack.pop().tag, key, `unpaired ${key}`);
            continue;
          }
          const p = stack.at(-1);
          const next = element(key, rest, p);
          p.children.push(next);
          if (!/\/\s*$/.test(rest) && !["input", "br", "hr", "img", "wbr"].includes(key))
            stack.push(next);
        }
        assert.equal(stack.length, 1);
        for (const sel of descendants().filter((c) => c.tag === "select")) {
          const opts = sel.descendants().filter((c) => c.tag === "option");
          sel.value = (opts.find((c) => c.attrs.has("selected")) ?? opts[0])?.value ?? "";
        }
      },
    });
    return el;
  }
  return { element, rect };
}

export async function photoGuide({
  lang = "en",
  decode = null,
  customRoom = "Dining area",
  earlier = "2",
} = {}) {
  const app = guide();
  const { crewForm: form, document, window, dialog } = app;
  const { element, rect } = tree(app);
  app.draws = [];
  app.answers = [];
  app.decode = decode;
  app.rect = rect;
  document.defaultView = window;
  window.createImageBitmap = decode ?? undefined;
  window.removeEventListener = () => {};
  window.confirm = (message) => {
    app.question = message;
    return app.answers.shift() ?? false;
  };
  const create = document.createElement;
  document.createElement = (tag) => (["dialog", "span"].includes(tag) ? element(tag) : create(tag));
  document.body.append = (next) => {
    app.sheet = next;
  };
  await app.click("quickPicks");
  assert.match(dialog.innerHTML, /data-act="pickPhoto"/);
  const main = element("main");
  main.innerHTML = dialog.innerHTML;
  const view = main.querySelector("#modal");
  const query = dialog.querySelector;
  dialog.querySelector = (sel) =>
    sel === "#modal" ? form : (main.querySelector(sel) ?? query(sel));
  dialog.contains = (e) => e === form || main.contains(e);
  form.querySelector = view.querySelector;
  const parent = (sel) => form.querySelector(sel);
  const namedItem = (name) => parent(`[name="${name}"]`);
  form.elements = { namedItem };
  let replacement = null;
  Object.defineProperty(form, "values", {
    get() {
      return (
        replacement ??
        Object.fromEntries(
          view
            .descendants()
            .filter((c) => c.name && !c.disabled)
            .map((c) => [c.name, c.value]),
        )
      );
    },
    set(values) {
      replacement = values;
    },
  });
  const set = async (name, value) => {
    const field = namedItem(name);
    field.value = value;
    field.form = form;
    await dialog.send("input", field);
  };
  if (lang === "es") await set("pickLang", "es");
  if (customRoom) await set("pickRoom", customRoom);
  if (earlier) await set("qty-chair", earlier);
  const launch = async () => {
    const open = parent('[data-act="pickPhoto"]');
    open.form = form;
    await document.send("click", open);
    assert.ok(app.sheet?.open, app.error.textContent);
  };
  const find = (sel) => app.sheet.querySelector(sel);
  const button = (id) => find(`[data-photo="${id}"]`);
  const click = (id, data = {}) => {
    const target = typeof id === "string" ? button(id) : id;
    assert.ok(target, `Missing control ${id}`);
    return app.sheet.send("click", target, data);
  };
  const choose = (id) => {
    const choice = find("#tally-choice");
    assert.ok(choice.querySelector(`option[value="${id}"]`));
    choice.value = id;
  };
  const file = (bytes, type = "image/png") => {
    const input = find("#tally-file");
    input.files = [new File([bytes], "private-family-photo.png", { type })];
    input.value = "private-family-photo.png";
    return app.sheet.send("change", input);
  };
  const hide = async () => {
    document.hidden = true;
    await document.send("visibilitychange");
    document.hidden = false;
    await document.send("visibilitychange");
  };
  return Object.assign(app, {
    parent,
    set,
    launch,
    find,
    button,
    tap: click,
    choose,
    file,
    hide,
    form,
    namedItem,
  });
}
