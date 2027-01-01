import assert from "node:assert/strict";
import { createContext, Script } from "node:vm";
import { build } from "../build.mjs";
import { fileControls } from "./file-controls.mjs";
import { paperControls } from "./paper-controls.mjs";

// Run the exact inline script placed on disk. The small UI adapter supplies
// events, real bytes and Web Crypto. It cannot simulate layout or a native
// browser permission prompt. Those still get a separate Safari rehearsal.
const shipped = build().match(/<script>([\s\S]+?)<\/script>/)[1];
const script = new Script(shipped, { filename: "Homer Seattle.html" });

export function surface() {
  const handlers = new Map();
  const attributes = new Map();
  return {
    open: false,
    innerHTML: "",
    classList: { toggle() {} },
    addEventListener(name, handle) {
      const callbacks = handlers.get(name) ?? [];
      callbacks.push(handle);
      handlers.set(name, callbacks);
    },
    async send(name, target = this, values = {}) {
      assert.ok(handlers.has(name), name);
      let prevented = false;
      for (const listener of handlers.get(name))
        await listener({
          ...values,
          target,
          stopPropagation() {},
          preventDefault() {
            prevented = true;
          },
        });
      return prevented;
    },
    getAttribute(name) {
      return attributes.get(name) ?? null;
    },
    setAttribute(name, value) {
      attributes.set(name, String(value));
    },
    removeAttribute(name) {
      attributes.delete(name);
    },
    replaceChildren() {
      this.innerHTML = "";
    },
    hasChildNodes() {
      return !!this.innerHTML;
    },
    showModal() {
      this.open = true;
    },
    close() {
      this.open = false;
    },
    querySelectorAll() {
      return [];
    },
    querySelector() {
      return null;
    },
    append() {},
    scrollIntoView() {},
    focus() {},
    click() {},
    remove() {},
  };
}

export function guide({ crypto = globalThis.crypto } = {}) {
  const root = surface(),
    dialog = surface(),
    window = surface(),
    picker = surface(),
    printer = surface(),
    document = surface();
  const elements = {
    "#app": root,
    "#sheet": dialog,
    "#truck-help": surface(),
    "#loss-help": surface(),
    "#quote-math": surface(),
    "#find-help": surface(),
    "#open-copy": picker,
    "#notice": surface(),
    "#print": printer,
  };
  const files = [];
  const fields = { copyPass: { value: "" }, copyAgain: { value: "" } };
  const error = surface(),
    reminder = surface();
  const scratch = new WeakSet();
  const crewForm = { id: "modal", values: {} },
    priceForm = { id: "math-form", values: {} };
  const setup = {
    elements: {
      namedItem() {
        return { validity: { badInput: false } };
      },
    },
  };
  document.querySelector = (name) => elements[name] ?? null;
  document.getElementById = (name) => elements[`#${name}`] ?? null;
  document.body = surface();
  document.createElement = (tag) => {
    const element = surface();
    if (tag === "a") element.click = () => files.push(new File([element.href], element.download));
    return element;
  };
  window.scrollTo = () => {};
  window.requestAnimationFrame = (fn) => fn();
  root.querySelector = (name) =>
    ({ "#setup": setup, "#download-review": reminder, h1: surface() })[name] ?? null;
  dialog.querySelector = (name) =>
    ({ "#copyPass": fields.copyPass, "#copyAgain": fields.copyAgain, ".error": error })[name] ??
    surface();
  const fileUI = fileControls(dialog, surface, fields);
  const ink = paperControls({ root, dialog, fileUI, scratch, crewForm, surface });
  class Form {
    constructor(element) {
      if (
        scratch.has(element) ||
        element === crewForm ||
        element === priceForm ||
        (element === setup && element.values)
      ) {
        this.values = element.values;
        return;
      }
      assert.equal(element, setup, "Password values must not enter FormData");
    }
    get(key) {
      if (this.values) return this.values[key] ?? null;
      return key === "method" ? "professional" : "";
    }
    getAll(key) {
      return this.has(key) ? [this.get(key)] : [];
    }
    [Symbol.iterator]() {
      return Object.entries(this.values ?? {})[Symbol.iterator]();
    }
    has(key) {
      return !!this.values && Object.hasOwn(this.values, key);
    }
  }
  const ctx = createContext(
    {
      window,
      document,
      Event,
      TextEncoder,
      TextDecoder,
      Blob,
      crypto,
      URL: {
        createObjectURL(blob) {
          return blob;
        },
        revokeObjectURL() {},
      },
      setTimeout() {},
      clearTimeout() {},
      FormData: Form,
      structuredClone,
      atob,
      btoa,
      Uint8Array,
    },
    { codeGeneration: { strings: false, wasm: false } },
  );
  script.runInContext(ctx);
  assert.match(root.innerHTML, /Your Seattle move/);
  const click = async (act, id = "", extra = "", form = null) => {
    const trigger = fileUI.current(act, id, extra) ??
      ink.current(act, id, extra) ?? {
        dataset: { act, id, extra },
        form,
        focus() {},
      };
    assert.ok(
      await document.send("click", {
        closest() {
          return trigger;
        },
      }),
    );
  };
  const submit = async (phrase = "", again = "") => {
    fields.copyPass.value = phrase;
    fields.copyAgain.value = again;
    assert.match(dialog.innerHTML, /data-act="copyNext"/);
    await click("copyNext");
    assert.equal(fields.copyPass.value, "");
    assert.equal(fields.copyAgain.value, "");
  };
  const select = async (file) => {
    picker.files = [file];
    await picker.send("change");
  };
  const verify = (file) => dialog.send("change", Object.assign(fileUI.verifier, { files: [file] }));
  return {
    ctx,
    root,
    scratch,
    crewForm,
    setup,
    priceForm,
    math: elements["#quote-math"],
    dialog,
    error,
    fields,
    files,
    window,
    document,
    printer,
    reminder,
    fileUI,
    ink,
    select,
    click,
    submit,
    verify,
  };
}

// Exercise record creation with real platform randomness but no randomUUID.
// Check the calls before protecting the document, which also requests bytes.
export function useRandomBytesForIDs(app) {
  let requests = 0;
  app.ctx.crypto = {
    subtle: globalThis.crypto.subtle,
    getRandomValues(bytes) {
      if (bytes.byteLength === 16) requests++;
      return globalThis.crypto.getRandomValues(bytes);
    },
  };
  return () => assert.ok(requests > 0, "Expected a record ID from the random byte source");
}
