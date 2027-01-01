// Attach only the controls emitted by the built script. A new render
// retires prior nodes, even when the same report ID is present.
import assert from "node:assert/strict";
import * as E from "../src/engine.mjs";
import { guide, surface } from "./guide-runtime.mjs";

export async function calls(book) {
  const app = guide();
  const { root, dialog, document } = app;
  const focus = [];
  function bind(host) {
    const oldAll = host.querySelectorAll,
      oldContains = host.contains,
      oldFind = host.querySelector;
    let scratch = host.innerHTML,
      nodes = [];
    const attr = (tag, key) => new RegExp(` ${key}="([^"]*)"`).exec(tag)?.[1];
    function mount(html) {
      for (const element of nodes) element.isConnected = false;
      scratch = html;
      nodes = [];
      if (
        !html.includes('data-act="agencyOpen"') &&
        !html.includes('class="agency-call"') &&
        !html.includes('data-act="incident') &&
        !html.includes('id="incident-search"')
      )
        return;
      for (const [tag] of html.matchAll(
        /<(?:button|input|select|form|details|section|h2|li|div|p) [^>]+>/g,
      )) {
        const act = attr(tag, "data-act"),
          id = attr(tag, "id") ?? "",
          paper = attr(tag, "data-paper");
        if (
          !paper &&
          !act &&
          id !== "sheet-title" &&
          !id.startsWith("issue-") &&
          !id.startsWith("incident-") &&
          !id.startsWith("records-") &&
          !id.startsWith("f-incident")
        )
          continue;
        const el = {
          ...surface(),
          id,
          dataset: { act, id: attr(tag, "data-id"), extra: attr(tag, "data-extra"), paper },
          type: attr(tag, "type"),
          value: attr(tag, "value") ?? "",
          querySelector: (s) => nodes.find((n) => s === `#${n.id}`) ?? null,
          hasAttribute: (name) => attr(tag, name) !== undefined,
          checked: tag.includes(" checked"),
          disabled: tag.includes(" disabled"),
          parentElement: host,
          isConnected: true,
          focus: () => focus.push([id || act, el.dataset.id]),
          closest: () => null,
        };
        nodes.push(el);
      }
    }
    Object.defineProperty(host, "innerHTML", { get: () => scratch, set: mount });
    host.querySelectorAll = (s) => {
      if (s === 'button[data-act^="incident"]')
        return nodes.filter((n) => n.dataset.act?.startsWith("incident"));
      if (s === 'button[data-act="agencyOpen"]')
        return nodes.filter((n) => n.dataset.act === "agencyOpen");
      if (s === "button[data-act],input[data-paper]")
        return nodes.filter((n) => n.dataset.act || n.dataset.paper);
      return oldAll(s);
    };
    host.querySelector = (s) => nodes.find((n) => n.id && s === `#${n.id}`) ?? oldFind(s);
    host.contains = (el) => nodes.includes(el) || !!oldContains?.(el);
    return () => nodes;
  }
  const main = bind(root),
    sheet = bind(dialog);
  const find = document.getElementById;
  document.getElementById = (id) => main().find((el) => el.id === id) ?? find(id);
  const button = (act, id) => {
    const row = (act === "agencyOpen" || act.startsWith("incident") ? main() : sheet()).find(
      (n) => n.dataset.act === act && (id === undefined || id === n.dataset.id),
    );
    assert.ok(row, `No ${act} control for ${id}`);
    return row;
  };
  const paper = (key) => {
    const row = sheet().find((n) => n.dataset.paper === key);
    assert.ok(row, `No paper ${key} on this report`);
    return row;
  };
  const hit = (el) => document.send("click", { closest: () => el });
  const tap = (act, id) => hit(button(act, id));
  const mark = async (el, on) => {
    el.checked = on;
    await dialog.send("input", el);
    await dialog.send("change", el);
  };
  const search = async (query = "", type = "all", state = "all") => {
    const form = root.querySelector("#incident-search");
    assert.ok(form, "Find an issue");
    form.querySelector("#incident-query").value = query;
    form.querySelector("#f-incidentType").value = type;
    form.querySelector("#f-incidentState").value = state;
    await document.send("submit", form);
  };
  const edit = async (act, values, id = "", extra = "") => {
    assert.ok(
      main().some((n) => n.dataset.act === act && (!id || n.dataset.id === id)) ||
        root.innerHTML.includes(`data-act="${act}"`),
      act,
    );
    await app.click(act, id, extra);
    assert.ok(dialog.open);
    for (const key of Object.keys(values))
      assert.ok(dialog.innerHTML.includes(`name="${key}"`), key);
    app.crewForm.values = values;
    await document.send("submit", app.crewForm);
    assert.equal(dialog.open, false, app.error.textContent);
  };
  if (book) {
    await app.select(new File([E.serialize(book)], "Example.json"));
    await app.submit();
    assert.equal(dialog.open, false, app.error.textContent);
    await app.click("nav", "issues");
  }
  return {
    ...app,
    main,
    button,
    focus,
    paper,
    hit,
    tap,
    mark,
    edit,
    search,
    read: () => dialog.innerHTML,
  };
}
