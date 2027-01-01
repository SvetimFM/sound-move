// Exercise a scratch sheet through the exact bundled handlers. The
// replacement controls come only from rendered form markup. This surface
// models fields, focus and submit events, without simulating layout.
export function worksheetAdapter(app, surface) {
  const { dialog, document, error, scratch } = app;
  const query = dialog.querySelector;
  const get = document.getElementById;
  const decode = (raw) =>
    raw
      .replaceAll("&quot;", '"')
      .replaceAll("&#39;", "'")
      .replaceAll("&lt;", "<")
      .replaceAll("&gt;", ">")
      .replaceAll("&amp;", "&");
  let markup = "",
    ui = {},
    active,
    form = null;
  function fieldValues(fragment) {
    for (const m of fragment.matchAll(/<input [^>]*name="([^"]+)"[^>]*>/g)) {
      const [tag, name] = m;
      if (tag.includes('type="checkbox"')) {
        if (tag.includes("checked")) form.values[name] = "on";
        else delete form.values[name];
      } else form.values[name] = decode(tag.match(/value="([^"]*)"/)?.[1] ?? "");
    }
    for (const [, name, inner] of fragment.matchAll(
      /<select name="([^"]+)"[^>]*>([\s\S]*?)<\/select>/g,
    )) {
      form.values[name] = decode(
        inner.match(/value="([^"]*)"\s+selected/)?.[1] ?? inner.match(/value="([^"]*)"/)?.[1] ?? "",
      );
    }
  }
  function control(extra = {}) {
    const node = { ...surface(), ...extra, form, hasAttribute: () => false };
    node.focus = () => {
      active = node;
    };
    return node;
  }
  function subform(key, names) {
    const node = control();
    let html = "";
    Object.defineProperty(node, "innerHTML", {
      get: () => html,
      set: (value) => {
        html = value;
        for (const name of names) delete form.values[name];
        fieldValues(value);
      },
    });
    ui[key] = node;
  }
  Object.defineProperty(dialog, "innerHTML", {
    get: () => markup,
    set: (value) => {
      markup = value;
      ui = {};
      form = null;
      error.hidden = true;
      error.textContent = "";
      if (!value.includes('data-act="sheetLanguage"')) return;
      form = { id: "modal", values: {}, elements: {} };
      const entries = {};
      form.elements = new Proxy(
        {},
        {
          get: (_, k) =>
            k === "namedItem"
              ? (name) => {
                  if (!Object.hasOwn(form.values, name)) return null;
                  entries[name] ??= control({ name });
                  return entries[name];
                }
              : { value: form.values[k] },
        },
      );
      scratch.add(form);
      ui["#modal"] = form;
      for (const tag of [
        "sheet-title",
        "rate-questions",
        "rate-result",
        "rate-distance",
        "rate-guide",
        "drive-back",
        "drive-separate",
        "drive-result",
      ]) {
        if (value.includes(`id="${tag}"`)) ui[`#${tag}`] = control();
      }
      for (const act of ["sheetLanguage", "clearSheet", "correctSheet"]) {
        if (value.includes(`data-act="${act}"`))
          ui[`[data-act="${act}"]`] = control({ dataset: { act }, hidden: act === "correctSheet" });
      }
      fieldValues(value);
      subform("#rate-fields", [
        "rateLow",
        "rateHigh",
        "low",
        "high",
        "travelLow",
        "travelHigh",
        "increment",
        "minimum",
        "recording",
        "count",
        "allowance",
        "mpgLow",
        "mpgHigh",
      ]);
      subform("#time-rule", ["increment"]);
    },
  });
  error.focus = () => {
    active = error;
  };
  dialog.querySelector = (selector) => ui[selector] ?? query(selector);
  document.getElementById = (id) => ui[`#${id}`] ?? get(id);
  const remove = dialog.removeAttribute.bind(dialog);
  dialog.removeAttribute = (k) => {
    remove(k);
    if (k === "lang") delete dialog.lang;
  };
  const chosen = (key) => ui[`[data-act="${key}"]`];
  const tap = async (target) =>
    document.send("click", {
      closest: () => (typeof target === "string" ? chosen(target) : target),
    });
  async function enter(data) {
    for (const [name, value] of Object.entries(data)) {
      if (value === false) delete form.values[name];
      else form.values[name] = value === true ? "on" : String(value);
      await dialog.send("input", { form, name, value: form.values[name], dataset: {} });
    }
  }
  return {
    ...app,
    get form() {
      return form;
    },
    get focus() {
      return active;
    },
    node: (key) => ui[key],
    chosen,
    tap,
    enter,
    send: () => document.send("submit", form),
  };
}
