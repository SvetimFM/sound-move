// Expose the actual print controls in the generated HTML through the
// small DOM adapter. A different render produces new controls and a new
// review form, even when the contents of both screens are identical.
export function paperControls({ root, dialog, fileUI, scratch, crewForm, surface }) {
  const nodes = new Map();
  let review = null,
    draft = null;
  for (const host of [root, dialog]) {
    const all = host.querySelectorAll;
    nodes.set(host, []);
    host.querySelectorAll = (selector) => {
      if (selector !== 'button[data-act="print"],button[data-act="blank"],button[data-id="print"]')
        return all(selector);
      const rows = [];
      const html = host.innerHTML;
      if (host === dialog) {
        if (review) review.isConnected = false;
        review =
          /<form id="modal"/.test(html) && /<button[^>]+type="submit"[^>]*>Print/.test(html)
            ? { ...surface(), id: "modal", values: {} }
            : null;
        if (review) scratch.add(review);
        const area = /<textarea[^>]+id="f-draft"[^>]*>([\s\S]*?)<\/textarea>/.exec(html);
        draft = area
          ? {
              ...surface(),
              name: "draft",
              id: "f-draft",
              dataset: {},
              closest: () => null,
              value: area[1],
            }
          : null;
      }
      for (const el of nodes.get(host)) el.isConnected = false;
      for (const [attr] of html.matchAll(/<button [^>]*data-act="[^"]+"[^>]*>/g)) {
        const get = (key) => new RegExp(`data-${key}="([^"]*)"`).exec(attr)?.[1] ?? "";
        const act = get("act"),
          id = get("id"),
          extra = get("extra");
        if (act !== "blank" && act !== "print" && id !== "print") continue;
        const fileNode =
          host === dialog && html.includes("data-file-choices") && fileUI.find(act, id, extra);
        rows.push(
          fileNode || {
            ...surface(),
            dataset: { act, id, extra },
            form: act === "crew" ? crewForm : review,
          },
        );
      }
      nodes.set(host, rows);
      return rows;
    };
    host.contains = (el) =>
      nodes.get(host).includes(el) || (host === dialog && !!review && review === el);
  }
  const find = dialog.querySelector;
  dialog.querySelector = (selector) => {
    if (selector === "#modal" && review) return review;
    if (selector === "#f-draft") return draft;
    return find(selector);
  };
  return {
    current(act, id = "", extra = "") {
      return nodes
        .get(dialog.open ? dialog : root)
        .find((el) => el.dataset.act === act && el.dataset.id === id && el.dataset.extra === extra);
    },
    get form() {
      return review;
    },
    get draft() {
      return draft;
    },
    list() {
      return nodes.get(dialog.open ? dialog : root).map((button) => button.dataset);
    },
  };
}
