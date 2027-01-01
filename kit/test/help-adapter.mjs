// Actual button markup from the inlined help renderer, with new element
// identities on each replacement. Native layout and speech remain device checks.
export function helpAdapter(app, surface) {
  const { document, root, math } = app;
  const layer = document.querySelector("#find-help");
  const urgent = document.querySelector("#truck-help");
  const loss = document.querySelector("#loss-help");
  const list = surface(),
    status = surface(),
    body = surface();
  let field = null,
    head = [],
    hits = [],
    html = "",
    output = "",
    active = null;
  const focus = (node) => {
    active = node;
    document.activeElement = node;
  };
  const control = (attributes) => {
    const el = { ...surface(), ...attributes };
    el.focus = () => focus(el);
    el.closest = () => el;
    return el;
  };
  const buttons = (markup) =>
    Array.from(markup.matchAll(/<button\b[^>]*data-find="([^"]+)"[^>]*>/g), ([tag, find]) =>
      control({
        dataset: { find, guide: /data-guide="([^"]+)"/.exec(tag)?.[1] },
        hidden: /\bhidden\b/.test(tag),
      }),
    );
  const controls = () => [...head, ...hits];
  const button = (kind, id) =>
    controls().find((el) => el.dataset.find === kind && (!id || el.dataset.guide === id));
  Object.defineProperty(list, "innerHTML", {
    get: () => output,
    set: (markup) => {
      output = markup;
      hits = buttons(markup);
    },
  });
  Object.defineProperty(layer, "innerHTML", {
    get: () => html,
    set: (markup) => {
      field = markup.includes('id="find-words"') ? control({ value: "" }) : null;
      html = markup;
      status.textContent = "";
      head = buttons(markup);
      list.innerHTML = "";
    },
  });
  layer.contains = (node) => node === field || controls().includes(node);
  layer.querySelectorAll = (selector) => (selector === "button[data-find]" ? controls() : []);
  layer.querySelector = (selector) =>
    ({
      "#find-words": field,
      ".find-body": body,
      "#find-list": list,
      "#find-status": status,
    })[selector] ??
    button(/\[data-find="([^"]+)"\]/.exec(selector)?.[1]) ??
    null;
  urgent.querySelector = () => surface();
  loss.querySelector = () => ({ ...surface(), elements: { namedItem: () => null } });
  math.querySelector = () => surface();
  root.contains = (el) => el.isConnected !== false;
  const opener = (code) => control({ dataset: { act: "findHelp", id: code }, isConnected: true });
  const open = async (lang) => {
    const launch = opener(lang);
    await document.send("click", launch);
    return launch;
  };
  const type = async (raw) => {
    field.value = raw;
    await layer.send("input", field);
  };
  const key = (values) => layer.send("keydown", field, { key: "Enter", ...values });
  const tap = async (kind, id) => {
    const el = button(kind, id);
    if (!el) throw Error(`Missing help control ${kind} ${id ?? ""}`);
    await layer.send("click", el);
  };
  const controlsByKey = () =>
    hits.filter((x) => x.dataset.find === "topic").map((x) => x.dataset.guide);
  return {
    ...app,
    open,
    opener,
    layer,
    urgent,
    loss,
    status,
    list,
    focus: () => active,
    field: () => field,
    button,
    type,
    key,
    tap,
    controlsByKey,
  };
}
