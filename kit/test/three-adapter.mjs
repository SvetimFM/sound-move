import assert from "node:assert/strict";
import { surface } from "./guide-runtime.mjs";
import { deskApp } from "./history-adapter.mjs";

// Mount the buttons and native selectors from each actual comparison
// sheet. A replacement header with the same text is a different button.
export async function compareApp(book) {
  const app = await deskApp(book);
  const { dialog, hit, focus } = app;
  const original = dialog.querySelector,
    all = dialog.querySelectorAll,
    contains = dialog.contains;
  let buttons = [],
    fields = [],
    markup = dialog.innerHTML,
    ids = new Map();
  const attrs = (tag, key) => new RegExp(` ${key}="([^"]*)"`).exec(tag)?.[1] ?? "";
  const mount = (html) => {
    for (const item of [...buttons, ...fields]) item.isConnected = false;
    markup = html;
    ids = new Map();
    for (const id of ["three-options", "three-status", "sheet-title", "bid-status"]) {
      if (html.includes(`id="${id}"`))
        ids.set(`#${id}`, { ...surface(), id, textContent: "", focus: () => focus.push([id]) });
    }
    buttons = Array.from(html.matchAll(/<button [^>]*data-act="[^"]+"[^>]*>/g), ([tag]) => {
      const [act, id, extra] = ["act", "id", "extra"].map((key) => attrs(tag, `data-${key}`));
      return {
        ...surface(),
        isConnected: true,
        parentElement: dialog,
        dataset: { act, id, extra },
        focus: () => focus.push([act, id]),
      };
    });
    fields = Array.from(html.matchAll(/<select [^>]+>[\s\S]*?<\/select>/g), ([tag]) => {
      const name = attrs(tag, "name"),
        id = attrs(tag, "id");
      const field = {
        ...surface(),
        dataset: {},
        id,
        name,
        isConnected: true,
        parentElement: dialog,
        value: tag.match(/<option value="([^"]*)" selected>/)?.[1] ?? "",
        options: Array.from(tag.matchAll(/<option value="([^"]*)"/g), (x) => x[1]),
        closest: (selector) =>
          selector === "details:not([open])" &&
          name.startsWith("three") &&
          !ids.get("#three-options").open
            ? ids.get("#three-options")
            : null,
        focus: () => focus.push([name]),
      };
      ids.set(`#${id}`, field);
      return field;
    });
  };
  Object.defineProperty(dialog, "innerHTML", { get: () => markup, set: mount });
  dialog.querySelectorAll = (selector) => {
    if (selector === "button[data-act],select") return [...buttons, ...fields];
    if (selector === 'button[data-act="threeAdd"]')
      return buttons.filter((b) => b.dataset.act === "threeAdd");
    return all(selector);
  };
  dialog.querySelector = (k) => ids.get(k) ?? original(k);
  dialog.contains = (el) => buttons.includes(el) || fields.includes(el) || contains(el);
  const button = (act, id) => {
    const row = buttons.find(
      (b) => b.dataset.act === act && (id === undefined || id === b.dataset.id),
    );
    assert.ok(row, `No ${act} ${id} in this comparison`);
    return row;
  };
  const choose = async (letter, id) => {
    const field = ids.get(`#f-three${letter}`);
    assert.ok(field.options.includes(id));
    ids.get("#three-options").open = true;
    field.value = id;
    await dialog.send("change", field);
  };
  return {
    ...app,
    button,
    press: (act, id) => hit(button(act, id)),
    choose,
    start: () => hit(app.control("threeStart")),
    field: (letter) => ids.get(`#f-three${letter}`),
    order: () => ["A", "B", "C"].map((k) => ids.get(`#f-three${k}`)?.value),
    text: () => markup,
  };
}
