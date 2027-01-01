import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as P from "../src/pages.mjs";
import * as Roster from "../src/roster.mjs";
import * as U from "../src/ui.mjs";

export const guide = () =>
  E.parseBook(
    readFileSync(
      new URL("../../schemas/fixtures/SeattleGuide/example.json", import.meta.url),
      "utf8",
    ),
  );
export const reopen = (b) => E.parseBook(E.serialize(b));
export const show = (b, page) => U.content(P.view(b, page, "pickup", true));
export const sheet = (action, b, id = "", extra = "") =>
  U.content(F.sheet(F.record(action, b, id, extra)));
export function dataFor(values) {
  const fd = new FormData();
  for (const [k, v] of Object.entries(values)) {
    if (v !== undefined && v !== false && v !== null) fd.set(k, v === true ? "on" : String(v));
  }
  return fd;
}
export function apply(b, action, values, id = "", extra = "") {
  const form = F.record(action, b, id, extra);
  assert.ok(form, action);
  const contents = U.content(F.sheet(form));
  const fd = dataFor(values);
  for (const key of fd.keys()) assert.ok(contents.includes(`name="${key}"`), key);
  // This helper represents a user who completed both list review steps.
  if (form.roster === "entry") {
    const preview = Roster.page(b, Roster.start(b, fd));
    const review = dataFor({ checkedList: true, keepDuplicates: !!preview.duplicates });
    const markup = U.content(F.sheet(preview));
    for (const k of review.keys()) assert.ok(markup.includes(`name="${k}"`));
    assert.equal(Roster.approval(preview, review), true);
    return E.update(b, (n) => preview.apply(n, review));
  }
  return E.update(b, (n) => form.apply(n, fd));
}

// A privacy assertion may scan all output for the exact digits or letters
// in a fixture. A random event ID can contain them by coincidence. Keep
// production and other tests on the real generator.
export function fixtureIDs(t) {
  let serial = 0;
  t.mock.method(
    globalThis.crypto,
    "randomUUID",
    () => `cc77a300-1000-4abc-8000-${String(++serial).padStart(12, "0")}`,
  );
}
