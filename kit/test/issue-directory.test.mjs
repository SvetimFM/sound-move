import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as Incident from "../src/incident.mjs";
import * as Pages from "../src/pages.mjs";
import * as Release from "../src/releases.mjs";
import { content } from "../src/ui.mjs";
import { calls } from "./call-adapter.mjs";
import { apply, dataFor, reopen, show } from "./helpers.mjs";
import { many, varied } from "./issue-cases.mjs";

const matches = (g) => g.main().filter((el) => el.dataset.act === "incidentOpen");
const controls = (s) => s.match(/<(button|input|select|textarea|summary|a)\b/g)?.length ?? 0;
const partial = (b) => Incident.index(b, E.issues(b));
const file = new URL("../../schemas/vectors/issue-finder.json", import.meta.url);
const hidden =
  /Private (?:original|call|outcome|wait|window)|Hidden Freight|987\.54|25\.12|declined delivery/;
const focus = (g) => g.focus.at(-1)?.[0];
const byPosition = (book, n) => book.deliveryReports.reports[n - 1].id;

test("B2421–2424, B2428, B2441 · a directory replaces hundreds of active actions and private notes", () => {
  assert.match(show(E.blank(), "issues"), /No recorded issues/);
  for (const count of [1, 2, 3, 4, 5, 12, 13, 100]) {
    const b = many(count, 5, true);
    const page = show(b, "issues");
    const list = E.issues(b);
    assert.equal(list[0].id, Release.pending(b).id);
    assert.ok(page.includes(`${list.filter((i) => i.state !== "resolved").length} still open`));
    if (count <= 4) {
      assert.doesNotMatch(page, /id="incident-search"/);
      assert.equal(page.match(/data-act="agencyOpen"/g).length, count);
      continue;
    }
    assert.match(page, /id="incident-search"/);
    assert.ok(controls(page) < 80);
    assert.ok(Buffer.byteLength(page) < 50000);
    assert.equal(page.match(/data-act="incidentOpen"/g).length, Math.min(count, 12));
    assert.doesNotMatch(page, /data-act="(?:removeRelease|draft|agencyOpen|releaseContact)"/);
    assert.doesNotMatch(page, hidden);
    assert.doesNotMatch(JSON.stringify(partial(b)), hidden);
    assert.ok(
      list
        .slice(
          list.findIndex((i) => i.state === "resolved") < 0
            ? list.length
            : list.findIndex((i) => i.state === "resolved"),
        )
        .every((i) => i.state === "resolved"),
    );
  }
});

test("B2425–2429, B2451 · exact numbers, accent-insensitive room words, status, category and private exclusions", () => {
  const rows = partial(varied());
  const cases = JSON.parse(readFileSync(file, "utf8"));
  assert.equal(cases.length, 40);
  for (const { query, type, state, labels } of cases) {
    const result = Incident.locate(rows, { query, type, state, page: 0 });
    assert.deepEqual(
      result.rows.map((r) => r.label).sort(),
      labels.sort(),
      `${query} · ${type} · ${state}`,
    );
    assert.equal(result.count, labels.length);
  }
  const all = partial(many());
  for (const query of ["7", "Report 7", "   RePort #07   "])
    assert.deepEqual(
      Incident.locate(all, { ...Incident.start(), query }).rows.map((r) => r.label),
      ["Report 7"],
    );
  assert.equal(Incident.locate(all, { ...Incident.start(), query: "r".repeat(121) }).count, 0);
});

test("B2423, B2428 · a charge keeps its number and opens privately", async () => {
  const b = varied();
  const charge = E.issues(b).find((i) => i.kind === "extra");
  const g = await calls(b);
  const privateDetails = /14\.20|Private wait/;
  assert.doesNotMatch(JSON.stringify(partial(b)), privateDetails);
  await g.search("extra charge");
  assert.equal(matches(g).length, 1);
  assert.match(g.root.innerHTML, /10 reports in all/);
  assert.match(g.root.innerHTML, /Extra charge requested/);
  assert.doesNotMatch(g.root.innerHTML, privateDetails);
  await g.tap("incidentOpen", charge.id);
  assert.match(g.root.innerHTML, /Charge 1 · Open · Recorded/);
  assert.match(g.root.innerHTML, /14\.20 requested/);
  assert.match(g.root.innerHTML, /Private wait/);
  await g.tap("incidentAll");
  assert.equal(matches(g).length, 1);
  assert.doesNotMatch(g.root.innerHTML, privateDetails);
});

test("B2436, B2439 · the ledger reaches the selected charge through two requests with the same amount", async () => {
  const b = apply(
    varied(),
    "entry",
    {
      kind: "extra_requested",
      amount: "14.20",
      reason: "Private second fee",
      time: "2027-03-10T13:30",
    },
    "extra_requested",
  );
  const [first, second] = b.entries.filter((row) => row.kind === "extra_requested");
  const resolved = apply(
    b,
    "issue",
    { state: "resolved", remedy: "Fictional cancellation" },
    first.id,
  );
  const g = await calls(resolved);
  await g.click("nav", "money");
  assert.match(g.root.innerHTML, /Review charge 1/);
  assert.match(g.root.innerHTML, /Review charge 2/);
  const stale = g.button("incidentOpen", second.id);
  await g.tap("incidentOpen", first.id);
  assert.match(g.root.innerHTML, /Charge 1 · Resolved · Recorded/);
  assert.match(g.root.innerHTML, /Private wait/);
  assert.doesNotMatch(g.root.innerHTML, /Private second fee|data-act="draft"/);
  await g.hit(stale);
  assert.doesNotMatch(g.root.innerHTML, /Private second fee/);
  await g.click("nav", "money");
  await g.tap("incidentOpen", second.id);
  assert.match(g.root.innerHTML, /Charge 2 · Open · Recorded/);
  assert.match(g.root.innerHTML, /Private second fee/);
  assert.doesNotMatch(g.root.innerHTML, /Private wait/);
  await g.tap("incidentAll");
  assert.equal(focus(g), `issue-${second.id}`);
  assert.doesNotMatch(g.root.innerHTML, /14\.20/);
});

test("B2430–2432, B2439–2440, B2449 · visit each row, return after the last match, then clear a search", async () => {
  const b = many(100, 1, true);
  const g = await calls(b);
  const ids = E.issues(b).map((i) => i.id);
  const seen = [];
  for (let page = 0; page < 9; page++) {
    const links = matches(g);
    assert.equal(links.length, page === 8 ? 4 : 12);
    assert.doesNotMatch(g.root.innerHTML, hidden);
    seen.push(...links.map((row) => row.dataset.id));
    if (page === 8) break;
    const button = g.button("incidentTurn", String(page + 1));
    await g.hit(button);
    assert.equal(focus(g), "incident-results");
    const now = g.root.innerHTML;
    await g.hit(button);
    await g.hit(links[0]);
    assert.equal(g.root.innerHTML, now);
  }
  assert.deepEqual(seen, ids);
  assert.equal(new Set(seen).size, 100);
  const last = ids.at(-1);
  await g.tap("incidentOpen", last);
  assert.equal(g.button("agencyOpen").dataset.id, last);
  await g.tap("incidentAll");
  assert.equal(focus(g), `issue-${last}`);
  assert.match(g.root.innerHTML, /97–100 of 100 · Page 9 of 9/);
  await g.tap("incidentTurn", "7");
  await g.tap("incidentTop");
  assert.equal(focus(g), "incident-query");
  const stale = g.root.querySelector("#incident-search");
  await g.search("Report 7");
  assert.equal(matches(g).length, 1);
  assert.equal(matches(g)[0].dataset.id, byPosition(b, 7));
  const before = g.root.innerHTML;
  await g.document.send("submit", stale);
  assert.equal(g.root.innerHTML, before);
  await g.tap("incidentOpen", byPosition(b, 7));
  await g.tap("incidentAll");
  assert.equal(focus(g), `issue-${byPosition(b, 7)}`);
  assert.equal(matches(g).length, 1);
  assert.match(g.root.innerHTML, /value="Report 7"/);
  await g.search('"><script>try&', "item", "submitted");
  assert.match(g.root.innerHTML, /No matching reports/);
  assert.doesNotMatch(g.root.innerHTML, /<script>/);
  assert.equal(matches(g).length, 0);
  await g.tap("incidentClear");
  assert.equal(focus(g), "incident-query");
  assert.equal(matches(g).length, 12);
  assert.equal(g.files.length, 0);
});

test("B2433–2436, B2438 · change a filter match, remove the last result and add a new report", async () => {
  const b = many(13, 2);
  const g = await calls(b);
  const first = byPosition(b, 1);
  await g.search("Report 1", "release", "open");
  await g.tap("incidentOpen", first);
  await g.edit("issue", { state: "resolved" }, first);
  assert.match(g.root.innerHTML, /Report 1 · Resolved/);
  await g.tap("incidentAll");
  assert.equal(focus(g), `issue-${first}`);
  assert.match(g.root.innerHTML, /Showing all issues/);
  assert.match(g.root.innerHTML, /13–13 of 13/);
  await g.tap("incidentOpen", first);
  await g.edit("removeRelease", {}, first);
  assert.match(g.root.innerHTML, /no longer available/);
  assert.doesNotMatch(g.root.innerHTML, /Private call/);
  await g.tap("incidentAll");
  assert.equal(matches(g).length, 12);
  assert.doesNotMatch(g.root.innerHTML, /incidentTurn/);
  await g.search("No possible match");
  await g.edit("release", { kind: "late", note: "Newest delivery" });
  assert.match(g.root.innerHTML, /Newest delivery/);
  assert.equal(g.main().filter((el) => el.dataset.act === "agencyOpen").length, 1);
  await g.tap("incidentAll");
  assert.match(g.root.innerHTML, /Showing all issues/);
  assert.doesNotMatch(g.root.innerHTML, /Newest delivery|No possible match/);
  await g.search("Report 2");
  await g.click("nav", "plan");
  await g.click("nav", "issues");
  assert.equal(matches(g).length, 12);
  assert.doesNotMatch(g.root.innerHTML, /value="Report 2"/);
});

function historyButton(g, group, page) {
  const found = g
    .main()
    .find((el) => el.dataset.act === "incidentHistory" && el.dataset.extra === `${group}-${page}`);
  assert.ok(found, `Missing ${group} page ${page}`);
  return found;
}

test("B2437, B2442–2445, B2448 · every entry remains reachable even when only eight are mounted", () => {
  for (const n of [0, 1, 7, 8, 9, 16, 17, 499, 500]) {
    const all = Array.from({ length: n }, (_, i) => ({ id: i + 1 }));
    const first = Incident.segment(all, -4);
    const last = Incident.segment(all, 99999);
    assert.equal(first.page, 0);
    assert.equal(last.page, Math.max(0, Math.ceil(n / 8) - 1));
    const order = [];
    for (let p = 0; p < first.pages; p++) {
      const shown = Incident.segment(all, p);
      assert.ok(shown.entries.length <= 8);
      for (const { row, position } of shown.entries) {
        assert.equal(row.id, position);
        order.push(row.id);
      }
    }
    assert.deepEqual(order, all.map((r) => r.id).reverse());
  }
  const b = many(1, 500);
  const report = Release.pending(b);
  const page = show(b, "issues");
  assert.ok(controls(page) < 55);
  assert.ok(Buffer.byteLength(page) < 35000);
  assert.equal(page.match(/data-act="removeRelease"/g).length, 9);
  assert.equal(page.match(/Private call 1 ·/g).length, 8);
  assert.equal(page.match(/Private outcome 1 ·/g).length, 8);
  assert.match(page, /Follow-up 500 · Company contact/);
  assert.match(page, /Go to latest correction/);
  assert.match(page, /Review the delivery correction/);
  assert.doesNotMatch(page, /Private call 1 · 1\.|FMCSA document list/);
  const draft = E.draft(b, E.issues(b)[0]);
  // The current remedy was explicitly entered for the recipient. Earlier
  // outcomes and private observations are separate, even on the same day.
  const requested = "Requested outcome — Private outcome 1 · 500.";
  assert.ok(draft.text.includes(requested));
  assert.doesNotMatch(draft.text.replace(requested, ""), hidden);
  const old = b.deliveryReports.contacts[0];
  const extra = E.draft(b, E.issues(b)[0], { followups: [old.id] }).text;
  assert.match(extra, /Private call 1 · 1\./);
  assert.doesNotMatch(extra, /Private call 1 · 500\./);
  const preview = content(Pages.openPreview(reopen(b), false, false));
  assert.equal(preview.match(/Private call 1 ·/g).length, 500);
  assert.equal(preview.match(/Private outcome 1 ·/g).length, 500);
  assert.doesNotMatch(preview, /removeRelease|incidentHistory/);
  assert.doesNotMatch(content(Pages.paper(b, "plan")), hidden);
  const full = content(F.sheet(F.record("draft", b, report.id)));
  assert.equal(full.match(/name="follow-/g).length, 500);
});

test("B2442–2449 · jump to the oldest correction, keep outcomes separate and remove only the selected update", async () => {
  const b = many(1, 500);
  const id = byPosition(b, 1);
  const [correction, other] = b.deliveryReports.contacts;
  const g = await calls(b);
  const older = historyButton(g, "contacts", 1);
  await g.hit(historyButton(g, "contacts", 62));
  assert.equal(focus(g), `records-contacts-${id}`);
  assert.match(g.root.innerHTML, /Follow-up 1 · Correction/);
  assert.match(g.root.innerHTML, /Private call 1 · 4\./);
  assert.doesNotMatch(g.root.innerHTML, /Private call 1 · 5\./);
  assert.match(g.root.innerHTML, /Outcome 500 · Recorded/);
  const before = g.root.innerHTML;
  await g.hit(older);
  assert.equal(g.root.innerHTML, before);
  await g.hit(historyButton(g, "outcomes", 62));
  assert.equal(focus(g), `records-outcomes-${id}`);
  assert.match(g.root.innerHTML, /Follow-up 1 · Correction/);
  assert.match(g.root.innerHTML, /Outcome 1 · Recorded/);
  assert.doesNotMatch(g.root.innerHTML, /Outcome 500 · Recorded/);
  await g.tap("agencyOpen", id);
  assert.match(g.read(), /A correction was recorded/);
  assert.doesNotMatch(g.read(), hidden);
  await g.tap("close");
  const unedited = g.root.innerHTML;
  await g.click("removeRelease", id, correction.id);
  assert.match(g.read(), /Follow-up 1 · Correction/);
  assert.match(g.read(), /last correction/);
  await g.click("close");
  assert.equal(g.root.innerHTML, unedited);
  assert.match(g.root.innerHTML, /Follow-up 1 · Correction/);
  await g.edit("removeRelease", {}, id, other.id);
  assert.equal(focus(g), `records-contacts-${id}`);
  assert.match(g.root.innerHTML, /Follow-ups \(499\)/);
  assert.match(g.root.innerHTML, /Private call 1 · 1\./);
  assert.doesNotMatch(g.root.innerHTML, /Private call 1 · 2\./);
  assert.match(g.root.innerHTML, /Private call 1 · 3\./);
  assert.match(g.root.innerHTML, /Outcome 1 · Recorded/);
  await g.edit("releaseContact", { kind: "office", detail: "Current response." }, id);
  assert.match(g.root.innerHTML, /Follow-up 500 · Company contact/);
  assert.match(g.root.innerHTML, /Current response\./);
  assert.match(g.root.innerHTML, /Review the delivery correction/);
  assert.match(g.root.innerHTML, /Go to latest correction/);
});

test("B2445–2447 · removing the last row of the oldest page clamps the group and restores the draft only when appropriate", async () => {
  const b = many(1, 17);
  const [a, before] = b.deliveryReports.contacts;
  const id = byPosition(b, 1);
  const old = F.record("removeRelease", b, id, a.id);
  const changed = apply(b, "removeRelease", {}, id, before.id);
  assert.throws(() => old.apply(changed, dataFor({})), /report changed/);
  const g = await calls(b);
  await g.hit(historyButton(g, "contacts", 2));
  await g.edit("removeRelease", {}, id, a.id);
  assert.match(g.root.innerHTML, /Follow-ups \(16\)/);
  assert.match(g.root.innerHTML, /Page 2 of 2/);
  assert.match(g.root.innerHTML, /Private call 1 · 2\./);
  assert.doesNotMatch(g.root.innerHTML, /Review the delivery correction/);
  await g.click("draft", id);
  assert.match(g.read(), /987\.54/);
  await g.click("close");
});
