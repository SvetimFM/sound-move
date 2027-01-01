import assert from "node:assert/strict";
import { guide } from "./guide-runtime.mjs";
import { tree } from "./photo-adapter.mjs";

// The same real PNG swatch as the photo reader tests. Only the platform
// decoder, canvases, focus and DOM events use substitutes.
export const bytes = Buffer.from(
  "iVBORw0KGgoAAAANSUhEUgAAAEAAAAAwAQMAAACbhe5cAAAAA1BMVEU2ZEj+CsP5AAAADklEQVQYlWNgGAVDCQAAAbAAAZoYlOgAAAAASUVORK5CYII=",
  "base64",
);
const png = () => new File([bytes], "Private reference.png", { type: "image/png" });
export const delay = () => Promise.withResolvers();
export async function paper(custom, offer = false) {
  const a = guide();
  const { document, window, dialog } = a;
  const { element } = tree(a);
  a.chosen = a.closed = a.decoded = 0;
  a.sources = [];
  a.draws = [];
  a.turns = [];
  a.context = (el) => ({
    fillRect(...args) {
      assert.equal(this.fillStyle, "white");
      a.fill = args;
    },
    setTransform(...args) {
      if (a.failTurn) throw new Error("Private transform");
      a.turns.push(args);
    },
    drawImage(picture, ...args) {
      if (a.failSource && a.sources.includes(el)) throw new Error("Private source");
      a.draws.push({ el, picture, args });
    },
  });
  a.bitmap = () => ({
    width: 64,
    height: 48,
    close() {
      a.closed++;
    },
  });
  document.defaultView = window;
  if (custom !== null)
    window.createImageBitmap = async (blob) => {
      a.decoded++;
      assert.equal(blob.type, "image/png");
      assert.equal(blob.size, bytes.length);
      return custom ? custom(a) : a.bitmap();
    };
  const create = document.createElement;
  document.createElement = (kind) => {
    if (kind !== "canvas") return create(kind);
    const el = element(kind);
    a.sources.push(el);
    return el;
  };
  const get = dialog.querySelector;
  const main = element("main");
  dialog.querySelector = (selector) => {
    if (selector === "#paper-reference" && main.innerHTML !== dialog.innerHTML)
      main.innerHTML = dialog.innerHTML;
    return main.querySelector(selector) ?? get(selector);
  };
  dialog.contains = main.contains;
  if (offer) {
    await a.click("example");
    await a.click("tryMove", "bids");
    await a.click("close");
    a.offers = [...a.root.innerHTML.matchAll(/data-act="scope" data-id="([^"]+)"/g)].map(
      (m) => m[1],
    );
    assert.ok(a.offers.length >= 2);
    await a.click("scope", a.offers[0]);
    a.outer = main.querySelector("#check-paste");
    a.outer.open = true;
  } else await a.click("quickList");
  const panel = main.querySelector("#paper-reference");
  assert.equal(panel.tagName, "DETAILS");
  assert.equal(dialog.open, true);
  const control = (key) => panel.querySelector(`[data-reference="${key}"]`);
  const find = (key) => panel.querySelector(`#paper-${key}`);
  const press = (action) =>
    panel.send("click", typeof action === "string" ? control(action) : action);
  const pick = async () => {
    const el = find("source");
    el.click = () => {
      a.chosen++;
    };
    await press("choose");
    return el;
  };
  const change = async (el, file = png()) => {
    el.files = file ? [file] : [];
    el.value = "Private path";
    await panel.send("change", el);
  };
  const load = async (file) => change(await pick(), file);
  const slide = (value) => {
    find("position").value = String(value);
    return panel.send("input", find("position"));
  };
  const status = () => find("status").textContent;
  const field = main.querySelector(offer ? "#f-pasted" : "#f-lines");
  field.value = offer ? "4 × Dining chairs\n18 boxes" : "Kitchen:\n2 × Chair";
  field.selectionStart = 9;
  field.selectionEnd = 12;
  const form = main.querySelector("#modal");
  form.elements = { namedItem: (key) => main.querySelector(`[name="${key}"]`) };
  if (offer) {
    const lookup = form.querySelector;
    form.querySelector = (selector) =>
      selector === ".sheet-actions [data-act=close]"
        ? lookup(".sheet-actions").querySelector('[data-act="close"]')
        : lookup(selector);
    form.elements.pasted = field;
    a.rows = (step, key = "") => a.click("bidRows", step, key, form);
  }
  field.form = form;
  field.dispatchEvent = (e) => dialog.send(e.type, field);
  panel.open = true;
  return Object.assign(a, {
    main,
    form,
    panel,
    control,
    find,
    press,
    pick,
    change,
    load,
    slide,
    status,
    field,
  });
}

export function erased(el) {
  assert.equal(el.width, 0);
  assert.equal(el.height, 0);
}
