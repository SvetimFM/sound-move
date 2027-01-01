// Use the buttons and input identities rendered by the bundled file
// flow, including a fresh picker after switching languages. Keep them
// separate from the main planner forms, just as in the document.
export function fileControls(dialog, surface, fields) {
  const query = dialog.querySelector;
  const all = dialog.querySelectorAll;
  let nodes = [],
    verify = null,
    names = [],
    focused;
  const find = (act, id = "", extra = "") =>
    nodes.find(
      (el) => el.dataset.act === act && el.dataset.id === id && el.dataset.extra === extra,
    );
  function control(extra) {
    const el = {
      ...surface(),
      ...extra,
      focus() {
        focused = el;
      },
    };
    return el;
  }
  dialog.querySelectorAll = (selector) => {
    if (selector === "button[data-act]" && dialog.innerHTML.includes("data-file-choices")) {
      for (const el of nodes) el.isConnected = false;
      nodes = [];
      const html = dialog.innerHTML;
      for (const [attr] of html.matchAll(/<button\s[^>]*data-act="[^"]+"[^>]*>/g)) {
        const value = (name) => new RegExp(`data-${name}="([^"]*)"`).exec(attr)?.[1] ?? "";
        nodes.push(
          control({ dataset: { act: value("act"), id: value("id"), extra: value("extra") } }),
        );
      }
      names = Array.from(html.matchAll(/type="password" id="(copyPass|copyAgain)"/g), (m) => m[1]);
      for (const id of names)
        fields[id] = control({
          value: "",
          id,
          type: "password",
          replaceWith(older) {
            fields[id] = older;
          },
        });
      verify = html.includes('id="verify-copy"') ? control({ id: "verify-copy", files: [] }) : null;
      return nodes;
    }
    if (selector.startsWith('input[type="password"]')) {
      const controls = names.map((k) => fields[k]);
      return controls.concat(
        nodes.filter((e) => selector.includes(`[data-act="${e.dataset.act}"]`)),
      );
    }
    return all(selector);
  };
  dialog.querySelector = (key) => {
    if (key === "#verify-copy") return verify;
    if (key === '[data-act="fileLanguage"]') return find("fileLanguage");
    return query(key);
  };
  return {
    find,
    get verifier() {
      return verify;
    },
    get focused() {
      return focused;
    },
    current: (...args) =>
      dialog.open && dialog.innerHTML.includes("data-file-choices") ? find(...args) : null,
  };
}
