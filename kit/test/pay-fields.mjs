// Minimal controls for the generated HTML. Rebuild from each page so an
// unrendered field or a detached button cannot pass as a current choice.
export function payFields(html) {
  const fields = new Map();
  for (const [, id] of html.matchAll(/<textarea\b[^>]*id="(aid-phrase|phrase)"/g)) {
    fields.set(`#${id}`, { value: "" });
    fields.set(".phrase-check", { open: false });
  }
  for (const [tag, name] of html.matchAll(/<input\b[^>]*name="(topic-\w+)"[^>]*>/g))
    fields.set(`[name="${name}"]`, { checked: /\bchecked\b/.test(tag) });
  for (const [tag, step] of html.matchAll(/<details\b[^>]*data-pay-step="(\w+)"[^>]*>/g))
    fields.set(`details[data-pay-step="${step}"]`, { open: /\bopen\b/.test(tag) });
  return fields;
}

export function paymentAdapter(app, surface) {
  const { dialog, document, root } = app;
  const all = dialog.querySelectorAll,
    original = dialog.querySelector,
    byId = document.getElementById;
  let buttons = [],
    fields = new Map(),
    focus = null;
  const press = (el) => document.send("click", el);
  const button = (name) => buttons.find((el) => el.dataset.act === name);
  const marker = (key) => ({
    ...surface(),
    hasAttribute: () => false,
    focus() {
      focus = key;
    },
  });
  document.getElementById = (id) =>
    id === "word-review" && dialog.innerHTML.includes('id="word-review"') ? marker(id) : byId(id);
  dialog.querySelectorAll = (query) => {
    if (query !== "button[data-act]" || !dialog.innerHTML.includes("data-payment"))
      return all(query);
    fields = payFields(dialog.innerHTML);
    buttons = [...dialog.innerHTML.matchAll(/<button\b[^>]*data-act="[^"]+"[^>]*>/g)].map(
      ([tag]) => {
        const val = (key) => new RegExp(`data-${key}="([^"]*)"`).exec(tag)?.[1] ?? "";
        return {
          ...marker(val("act")),
          dataset: { act: val("act"), id: val("id"), extra: val("extra") },
          closest(selector) {
            if (selector === "button[data-act]") return this;
            if (selector === "details" && this.dataset.act === "readWords")
              return fields.get(".phrase-check");
            return null;
          },
        };
      },
    );
    return buttons;
  };
  dialog.querySelector = (key) =>
    fields.get(key) ?? (key === "#sheet-title" ? marker(key) : original(key));
  dialog.contains = (el) => buttons.includes(el);
  const onRoot = { ...marker("paymentHelp"), dataset: { act: "paymentHelp" } };
  onRoot.closest = () => onRoot;
  root.contains = (el) => el === onRoot;
  return {
    press,
    button,
    open(id = "") {
      onRoot.dataset.id = id;
      return press(onRoot);
    },
    click(name) {
      const target = button(name);
      if (!target) throw Error(`Missing payment control ${name}`);
      return press(target);
    },
    get focus() {
      return focus;
    },
    get fields() {
      return fields;
    },
  };
}
