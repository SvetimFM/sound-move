// The same element must pass both the worksheet's origin check and the
// printer's independent check. Replace every element on each new screen.
export function depositAdapter(app, surface) {
  const { dialog, document } = app;
  const get = dialog.querySelector,
    all = dialog.querySelectorAll,
    contains = dialog.contains;
  const decode = (raw) =>
    raw
      .replaceAll("&quot;", '"')
      .replaceAll("&#39;", "'")
      .replaceAll("&lt;", "<")
      .replaceAll("&gt;", ">")
      .replaceAll("&amp;", "&");
  let ids = new Map(),
    buttons = [],
    fields = [],
    markup = "",
    focus = null;
  function node(data) {
    const el = { ...surface(), ...data, isConnected: true };
    el.focus = () => {
      focus = el;
    };
    el.closest = () => el;
    el.setAttribute = (key, v) => {
      el[key] = v;
    };
    if (el.id) ids.set(`#${el.id}`, el);
    return el;
  }
  Object.defineProperty(dialog, "innerHTML", {
    get: () => markup,
    set(html) {
      for (const el of [...ids.values(), ...fields, ...buttons]) el.isConnected = false;
      ids = new Map();
      fields = [];
      buttons = [];
      markup = html;
      if (!html.includes('class="deposit"') && !html.includes('id="deposit-open"')) return;
      for (const [tag] of html.matchAll(
        /<(?:input|select|textarea|button|div|h2|small|span)\b[^>]*>/g,
      )) {
        const attr = (k) => new RegExp(`(?:^|\\s)${k}="([^"]*)"`).exec(tag)?.[1];
        const id = attr("id") ?? "";
        if (tag.startsWith("<button")) {
          buttons.push(
            node({
              id,
              type: "button",
              dataset: { act: attr("data-act"), id: attr("data-id"), extra: attr("data-extra") },
            }),
          );
          continue;
        }
        const field = attr("data-deposit-field");
        if (!field) {
          if (id)
            node({
              id,
              dataset: {},
              textContent:
                id === "deposit-letter" || id.startsWith("deposit-selection-text-")
                  ? decode(html.split(tag)[1].split("<")[0])
                  : "",
            });
          continue;
        }
        const type = attr("type") ?? (tag.startsWith("<select") ? "select-one" : "textarea");
        const after = html.split(tag)[1];
        const value =
          type === "textarea"
            ? decode(after.split("</textarea>")[0].replace(/^\n/, ""))
            : type === "select-one"
              ? /value="([^"]+)" selected/.exec(after.split("</select>")[0])?.[1]
              : attr("value");
        fields.push(
          node({
            id,
            type,
            value,
            checked: /\schecked\b/.test(tag),
            dataset: { depositField: field },
          }),
        );
      }
    },
  });
  dialog.querySelector = (k) => ids.get(k) ?? (k.startsWith("#deposit-") ? null : get(k));
  dialog.querySelectorAll = (k) => {
    if (buttons.length && k === "button[data-act]") return buttons;
    if (buttons.length && k.includes('button[data-id="print"]'))
      return buttons.filter((b) => b.dataset.id === "print");
    if (k === "[data-deposit-field]") return fields;
    if (k === "textarea[data-deposit-field]") return fields.filter((e) => e.type === "textarea");
    return all(k);
  };
  dialog.contains = (el) => buttons.includes(el) || fields.includes(el) || contains(el);
  const submit = (el) => document.send("click", el);
  function pick(id, extra = "", act = "depositPage") {
    const el = buttons.find(
      (b) =>
        b.dataset.act === act && (b.dataset.id ?? "") === id && (b.dataset.extra ?? "") === extra,
    );
    if (!el) throw Error(`Missing ${act} ${id} ${extra}`);
    return el;
  }
  const field = (name) => ids.get(`#deposit-${name}`);
  async function answer(key, value) {
    const el = field(key);
    if (!el) throw Error(`No field ${key}`);
    if (el.type === "radio") el.checked = true;
    else if (el.type === "checkbox") el.checked = value;
    else el.value = value;
    await dialog.send("input", el);
    if (el.isConnected) await dialog.send("change", el);
  }
  return {
    ...app,
    pick,
    field,
    answer,
    submit,
    active: () => focus?.id,
    press: (...args) => submit(pick(...args)),
    launch: () => submit(pick("deposit", "", "visit")),
    letter: () => field("letter")?.textContent,
  };
}
