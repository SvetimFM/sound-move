import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as P from "../src/pages.mjs";
import * as V from "../src/proof.mjs";
import * as R from "../src/records.mjs";
import * as Release from "../src/releases.mjs";
import { content } from "../src/ui.mjs";
import { decided } from "./decisions.mjs";
import { familyMove } from "./family.mjs";
import { apply, dataFor, guide, reopen, sheet, show } from "./helpers.mjs";
import { delivery } from "./releases.mjs";

const read = (path) => readFileSync(new URL(`../../schemas/${path}.json`, import.meta.url), "utf8");
const sample = read("fixtures/SeattleReleaseFile/seattle");
const start = () => E.parseBook(sample);
const first = (b) => b.deliveryReports.reports[0].id;
const active = (b) => E.byId(E.issues(b), first(b));
const add = (b, kind, detail = "Private update", id = first(b)) =>
  apply(b, "releaseContact", { kind, detail }, id);
const hidden = (s, words) => {
  for (const t of words) assert.ok(!s.includes(t), t);
};
const visible = (s, words) => {
  for (const t of words) assert.ok(s.includes(t), t);
};

test("B251–252 • choose one observation and keep 81 shared money and privacy cases exact", () => {
  const initial = E.blank();
  assert.throws(() => apply(initial, "release", {}), /Choose what/);
  const rows = JSON.parse(read("vectors/release-reports")).cases;
  assert.equal(rows.length, 81);
  for (const { cents, ...form } of rows) {
    const save = () => apply(initial, "release", form);
    if (!cents) {
      assert.throws(save, undefined, JSON.stringify(form));
      continue;
    }
    const b = reopen(save());
    const r = active(b);
    assert.equal(r.kind, "release");
    assert.deepEqual(
      ["demanded", "offered", "paid"].map((k) => r.source.report[k]?.amountCents ?? null),
      cents,
    );
    assert.equal(r.title, Release.KIND[form.kind]);
    assert.deepEqual(E.balance(b), E.balance(initial));
    assert.deepEqual(E.cargo(b), E.cargo(initial));
  }
  for (const kind of Object.keys(Release.KIND)) {
    const b = apply(initial, "release", { kind });
    assert.equal(active(b).source.report.basis, "unknown");
    assert.ok(!b.worksheets && !b.choices && !b.planning);
    assert.equal(E.draft(b, active(b)).text.includes("confirm"), true);
  }
  assert.equal(initial.deliveryReports, undefined);
});

test("B253 • follow the exact agreed version, never a new selection or a proposal", () => {
  const b = start(),
    before = E.balance(b);
  const old = first(b);
  assert.equal(E.issues(b)[0].id, old);
  const offer = b.selected;
  const n = E.update(b, (copy) => {
    copy.selected = copy.offers[0].id;
  });
  assert.equal(active(n).offer.id, offer);
  assert.equal(E.linkedPayments(n, active(n).offer).length, 1);
  const unlinked = apply(n, "release", { kind: "late" });
  assert.equal(E.issues(unlinked)[0].offer, null);
  const proposal = E.make({
    ...structuredClone(b.offers[1]),
    id: crypto.randomUUID(),
    kind: "proposed",
  });
  const p = E.update(b, (copy) => {
    copy.offers.push(proposal);
  });
  assert.throws(() => apply(p, "release", { kind: "late", offerId: proposal.id }));
  const sheet = F.record("release", n);
  const detached = reopen(E.update(n, (copy) => E.forget(copy, "offers", offer)));
  assert.equal(active(detached).offer, null);
  assert.equal(active(detached).source.offerId, null);
  assert.equal(detached.entries.length, b.entries.length);
  assert.throws(
    () => sheet.apply(detached, dataFor({ kind: "late", offerId: offer })),
    /current offer/,
  );
  assert.deepEqual(E.balance(b), before);
  const request = E.draft(detached, active(detached), { includePayments: true }).text;
  hidden(request, ["Sample broker", "Sample carrier", "$300.00"]);
});

test("B254–255 • keep the problem in reach across phases and never infer receipt", () => {
  let b = start();
  const before = E.cargo(b),
    money = E.balance(b);
  b = add(b, "agency");
  for (const stage of Object.keys(E.STAGES)) {
    const test = reopen(
      E.update(b, (n) => {
        n.stage = stage;
      }),
    );
    const next = E.priority(test);
    assert.ok(next.flags.length <= 3);
    assert.equal((stage === "closed" ? next.flags[0] : next).title, active(test).title);
    if (["pickup", "delivery"].includes(stage)) assert.equal(next.flags[0].section, "truck");
    assert.ok(show(test, "plan").includes(active(test).title));
  }
  for (const kind of Object.keys(Release.CONTACT)) {
    b = add(b, kind, `Record ${kind}`);
    assert.equal(active(b).state, "open");
    if (["partial", "released"].includes(kind)) assert.match(E.priority(b).detail, /each piece/);
  }
  b = apply(b, "issue", { state: "submitted", remedy: "Trace my load", amount: "0" }, first(b));
  const second = apply(b, "release", { kind: "no_reply" });
  const id = Release.pending(second).id;
  assert.notEqual(id, first(b));
  assert.equal(E.issues(second)[0].id, id);
  const resolved = apply(second, "issue", { state: "resolved" }, id);
  assert.equal(Release.pending(resolved).id, first(b));
  const closed = apply(resolved, "issue", { state: "resolved" }, first(b));
  const last = reopen(add(closed, "office"));
  assert.equal(Release.pending(last), undefined);
  assert.throws(() => E.draft(last, active(last)));
  const opened = apply(last, "issue", { state: "open" }, first(last));
  assert.equal(Release.pending(opened).id, first(b));
  assert.deepEqual(E.balance(opened), money);
  assert.deepEqual(E.cargo(opened), before);
  assert.deepEqual(opened.updates, start().updates);
  const list = show(opened, "issues");
  assert.match(list, /id="incident-search"/);
  assert.doesNotMatch(list, /Trace my load/);
  const report = content(
    P.view(opened, "issues", "delivery", false, null, false, null, first(opened)),
  );
  assert.match(report, /Trace my load/);
  assert.doesNotMatch(
    content(P.view(opened, "issues", "delivery", false, null, false, null, id)),
    /Trace my load/,
  );
});

test("B256 • every selection is local, fresh, optional, visible before sharing and private in unrelated printouts", () => {
  const b = add(start(), "agency", "Private agency log");
  const i = active(b),
    [office, agency] = b.deliveryReports.contacts;
  const text = E.draft(b, i).text;
  visible(text, [
    "Sample broker",
    "Broker",
    "Sample carrier",
    "Example Transit",
    "$7,250.00",
    "holds my shipment",
    "supervisor",
    "request for information",
  ]);
  const privateWords = [
    "Private agency",
    "supervisor promised",
    "written reason",
    "$5,335.00",
    "$200.00",
    "$300.00",
    "$2,400.00",
    "Oak table",
    "110%",
  ];
  hidden(text, privateWords);
  hidden(content(P.paper(b, "draft", text)), privateWords);
  for (const area of ["plan", "truck", "money", "movers", "labels"]) {
    hidden(content(P.paper(b, area)), [
      "Private agency",
      "supervisor promised",
      "written reason",
      "$5,335.00",
      "Example Transit",
    ]);
  }
  const fd = dataFor({
    includeReleaseAmounts: true,
    includePayments: true,
    [`follow-${agency.id}`]: true,
  });
  const detail = V.rebuild(b, i.id, fd);
  visible(detail, ["Private agency", "$5,335.00", "$200.00", "$300.00", "may overlap"]);
  hidden(detail, ["supervisor promised", "written reason", "$2,400.00"]);
  const more = E.draft(b, i, { includeNotes: true, followups: [office.id] }).text;
  visible(more, ["written reason", "supervisor promised"]);
  hidden(more, ["Private agency", "$300.00", "$5,335.00"]);
  assert.throws(() => E.draft(b, i, { followups: [i.id] }));
  const draft = F.record("draft", b, i.id),
    contact = F.record("releaseContact", b, i.id),
    outcome = F.record("issue", b, i.id);
  draft.verifyDraft(b);
  const other = apply(b, "issue", { state: "submitted" }, i.id);
  const corrected = reopen(add(b, "correction", "Earlier statement mistaken"));
  for (const n of [other, corrected, E.update(b, (t) => E.forget(t, "offers", i.offer.id))]) {
    assert.throws(() => E.draft(n, i));
    assert.throws(() => draft.verifyDraft(n));
    assert.throws(() => outcome.apply(n, dataFor({ state: "resolved" })));
    assert.throws(() => contact.apply(n, dataFor({ kind: "agency", detail: "Call" })));
  }
  const paid = E.update(b, (t) =>
    E.forget(t, "entries", t.entries.find((r) => r.kind === "payment").id),
  );
  assert.throws(() => draft.verifyDraft(paid));
  assert.throws(() => V.rebuild(corrected, i.id, fd), /correction/);
  const revised = E.draft(corrected, active(corrected)).text;
  hidden(revised, [...privateWords, "Earlier statement", "$7,250.00", "Example Transit", i.title]);
  visible(revised, ["current delivery status"]);
  assert.doesNotMatch(sheet("draft", corrected, i.id), /includeReleaseAmounts/);
});

test("B257 • ask about evidence, distinguish a delay, a refusal and a non-mover", () => {
  const delay = apply(E.blank(), "release", { kind: "late" });
  const interstate = E.update(delay, (n) => {
    n.profile.fromState = "WA";
    n.profile.toState = "OR";
  });
  assert.doesNotMatch(show(interstate, "issues"), /FMCSA document list/);
  const refusal = add(interstate, "refusal", "Declined to give a location");
  visible(show(refusal, "issues"), [
    "FMCSA document list",
    "after payment",
    "another category",
    "Call options",
    "Bill of lading",
  ]);
  const local = E.update(refusal, (n) => {
    n.profile.toState = "WA";
  });
  assert.match(show(local, "issues"), /Washington UTC complaint help/);
  for (const b of [
    delay,
    local,
    E.update(refusal, (n) => {
      n.profile.method = "rental";
    }),
  ]) {
    hidden(show(b, "issues"), ["FMCSA document list", "after payment"]);
  }
});

test("B258 • deletion only removes dependent history, stale follow-up removal cannot erase a new record", () => {
  const original = start(),
    id = first(original);
  const next = apply(original, "release", { kind: "late" });
  const second = Release.pending(next);
  const log = add(next, "promise", "Tomorrow", second.id);
  const late = add(log, "partial", "Partial");
  const drop = F.record("removeRelease", log, id);
  assert.throws(() => drop.apply(late, new FormData()));
  assert.throws(() => F.record("removeRelease", late, id, late.deliveryReports.contacts[1].id));
  const removed = apply(late, "removeRelease", {}, id, late.deliveryReports.contacts[0].id);
  assert.equal(removed.deliveryReports.contacts.length, 2);
  assert.ok(sheet("removeRelease", removed, id).includes("can’t be undone"));
  const saved = reopen(apply(removed, "removeRelease", {}, id));
  assert.equal(saved.deliveryReports.reports.length, 1);
  assert.equal(saved.deliveryReports.contacts.length, 1);
  assert.equal(saved.deliveryReports.contacts[0].reportId, second.id);
  assert.equal(saved.deliveryReports.outcomes.length, 0);
  hidden(E.serialize(saved), [
    "Partial",
    "Example Transit",
    "supervisor promised",
    "written reason",
  ]);
  assert.deepEqual(E.balance(saved), E.balance(original));
  assert.deepEqual(saved.offers, original.offers);
  const cleared = apply(saved, "removeRelease", {}, second.id);
  assert.deepEqual(cleared, JSON.parse(sample).move);
});

test("B259 • v1–4 keep their envelopes, v5 requires complete, correctly linked, bounded data", () => {
  const bases = [E.blank(), guide(), E.parseBook(familyMove()), decided()];
  for (const [index, b] of bases.entries()) {
    const base = JSON.parse(E.serialize(b));
    assert.equal(base.format, `homer.seattle/${index + 1}`);
    const staged = reopen(apply(b, "release", { kind: "late" }));
    const wire = JSON.parse(E.serialize(staged));
    assert.equal(wire.format, R.RELEASE);
    assert.deepEqual(wire.move, base.move ?? base);
    for (const key of ["worksheets", "planning", "choices"])
      assert.deepEqual(wire[key], base[key] ?? null);
    const cleared = apply(staged, "removeRelease", {}, first(staged));
    assert.deepEqual(JSON.parse(E.serialize(cleared)), base);
  }
  assert.deepEqual(JSON.parse(delivery()), JSON.parse(read("vectors/seattle-release")));
  assert.deepEqual(JSON.parse(E.serialize(E.parseBook(delivery()))), JSON.parse(delivery()));
  const fixture = JSON.parse(sample);
  assert.deepEqual(JSON.parse(E.serialize(start())), fixture);
  const full = JSON.parse(delivery());
  for (const change of [
    (n) => delete n.choices,
    (n) => delete n.worksheets,
    (n) => (n.choices = full.choices),
    (n) => (n.planning = full.planning),
    (n) => (n.move.planning = null),
    (n) => (n.format = "homer.seattle/6"),
    (n) => (n.reports = []),
    (n) => (n.contacts[0].reportId = n.move.entries[0].id),
    (n) => (n.contacts[0].contact.kind = "charged"),
    (n) => (n.contacts[0].occurredAt = "2027-02-29T11:00:00.000Z"),
    (n) => (n.contacts[0].id = n.reports[0].id),
    (n) => (n.contacts[0].contact.detail = "Garage access code 1234"),
    (n) => (n.contacts[0].contact.detail = " ".repeat(500)),
    (n) => (n.reports[0].offerId = n.contacts[0].id),
    (n) => (n.reports[0].report.paid.currency = "CAD"),
    (n) => (n.reports[0].report.paid.amountCents = 0.2),
    (n) => (n.reports[0].report.paid.extra = false),
    (n) => (n.reports[0].report.demanded = null),
    (n) => (n.reports[0].report.company = "Use me\nnow"),
    (n) => (n.outcomes[0].entryId = n.move.entries[1].id),
    (n) => (n.outcomes[0].amount = E.amount(-1)),
    (n) => (n.move.updates[0].entryId = n.reports[0].id),
  ]) {
    const n = structuredClone(fixture);
    change(n);
    assert.throws(() => E.parseBook(JSON.stringify(n)), undefined, change.toString());
  }
  for (const [key, max] of [
    ["reports", 100],
    ["contacts", 500],
    ["outcomes", 500],
  ]) {
    const n = structuredClone(fixture);
    while (n[key].length < max) n[key].push({ ...n[key][0], id: crypto.randomUUID() });
    E.parseBook(JSON.stringify(n));
    n[key].push({ ...n[key][0], id: crypto.randomUUID() });
    assert.throws(() => E.parseBook(JSON.stringify(n)));
  }
});

test("B260 • urgent help, confirmation, preview, individual opt-in, demo and markup safety", () => {
  assert.ok(content(F.contacts(E.blank()).body).includes('data-act="quickRelease"'));
  const b = apply(E.example(), "release", {
    kind: "both_refused",
    company: "Example & Crew",
    note: "<b>Note</b>",
  });
  const next = add(b, "office", "<img src=x>");
  const preview = content(P.openPreview(next, false, false));
  visible(preview, ["Delivery reports", "&lt;b&gt;", "&lt;img", "Fictional example"]);
  hidden(preview, ["removeRelease", "<img src=x>"]);
  const card = show(next, "issues");
  visible(card, ["Add a follow-up", "Outcome &amp; status", "Review delivery request", "&lt;img"]);
  const draft = sheet("draft", next, first(next));
  visible(draft, ["EXAMPLE ONLY", "follow-", "includeNotes"]);
  assert.match(sheet("releaseContact", next, first(next)), /data-act="contacts"/);
  assert.throws(() => add(next, "agency", "Keypad 2345"));
  assert.ok(reopen(next).demo);
});

const withReport = (kind) =>
  apply(
    E.update(E.blank(), (book) => {
      book.profile.fromState = "WA";
      book.profile.toState = "OR";
    }),
    "release",
    { kind, company: "Private Office", demand: "7281.42", note: "A private first explanation" },
  );

test("B2389–2399 · the prompt and document choices reflect the whole history of one report", () => {
  const rows = JSON.parse(read("vectors/delivery-updates"));
  assert.equal(rows.length, 37);
  for (const row of rows) {
    let b = withReport(row.kind);
    const id = first(b);
    for (const k of row.updates) b = add(b, k, `Private update ${k}`);
    if (row.state !== "open") b = apply(b, "issue", { state: row.state }, id);
    b = reopen(b);
    const issue = active(b);
    const expected = {
      original: Release.KIND[row.kind],
      update: "Review delivery updates",
      correction: "Review the delivery correction",
      arrival: "Review a reported delivery",
      closed: "Resolved delivery report",
      submitted: "Follow up on delivery",
    }[row.focus];
    const context = JSON.stringify(row);
    assert.equal(Release.current(b, issue.source).focus, row.focus, context);
    assert.equal(issue.title, expected, context);
    const page = show(b, "issues");
    visible(page, [
      `<h3>${expected}</h3>`,
      "Report 1",
      "Recorded ",
      "A private first explanation",
      "Private Office",
      "7,281.42",
    ]);
    assert.equal(page.includes("FMCSA document list"), row.refusal, context);
    assert.equal(page.includes("Check what arrived"), row.arrived, context);
    if (row.focus !== "original") visible(page, ["Original report", Release.KIND[row.kind]]);
    for (const action of ["releaseContact", "issue", "removeRelease"]) {
      const body = sheet(action, b, id);
      visible(body, [expected, "Report 1", "Recorded "]);
      if (row.focus !== "original") hidden(body, [Release.KIND[row.kind]]);
    }
    const next = E.priority(b);
    if (row.state === "resolved") {
      assert.equal(Release.pending(b), undefined);
      continue;
    }
    assert.equal(next.title, expected, context);
    if (row.arrived) assert.match(next.detail, /each piece/);
    if (row.focus === "correction") {
      assert.match(next.detail, /correction/);
      hidden(show(b, "plan"), [Release.KIND[row.kind], "Private update", "7,281.42"]);
      hidden(E.draft(b, issue).text, [
        Release.KIND[row.kind],
        "Private Office",
        "A private first explanation",
        "7,281.42",
      ]);
      assert.doesNotMatch(page, /after payment|FMCSA document list/);
    }
  }
});

test("B2390, B2395–2396 · a second report never revives a corrected headline", () => {
  const early = add(add(withReport("both_refused"), "correction"), "office");
  const original = Release.KIND.both_refused;
  const second = apply(early, "release", { kind: "late" });
  const id = Release.pending(second).id;
  second.deliveryReports.reports[0].occurredAt = "2029-03-01T13:25:00.000Z";
  second.deliveryReports.reports[1].occurredAt = "2028-02-01T13:25:00.000Z";
  for (const stage of Object.keys(E.STAGES)) {
    const b = reopen(
      E.update(second, (n) => {
        n.stage = stage;
      }),
    );
    const next = E.priority(b);
    assert.ok(next.flags.length <= 3);
    assert.equal(Release.pending(b).id, id);
    assert.equal((stage === "closed" ? next.flags[0] : next).title, Release.KIND.late);
    hidden(show(b, "plan"), [original]);
    assert.ok(
      next.flags.some(
        (f) => f.title === "Review the delivery correction" && f.detail.includes("correction"),
      ),
    );
    if (["pickup", "delivery"].includes(stage)) assert.equal(next.flags[0].section, "truck");
    const resolved = apply(b, "issue", { state: "resolved" }, id);
    const now = E.priority(resolved);
    assert.equal((stage === "closed" ? now.flags[0] : now).title, "Review the delivery correction");
    const again = apply(resolved, "issue", { state: "open" }, id);
    assert.equal(Release.pending(again).id, id);
    hidden(show(again, "plan"), [original]);
  }
});

test("B2400–2403 · only removing the last correction can restore the original to a new draft", () => {
  const initial = withReport("both_refused"),
    id = first(initial);
  const firstEdit = add(initial, "correction", "Wrong office.");
  const change = add(firstEdit, "office", "Called today.");
  const a = change.deliveryReports.contacts[0].id;
  const removal = F.record("removeRelease", change, id, a);
  const both = add(change, "correction", "New information.");
  assert.throws(() => removal.apply(both, new FormData()));
  const [, office, c] = both.deliveryReports.contacts;
  assert.match(sheet("removeRelease", both, id, a), /Another correction remains/);
  assert.match(sheet("removeRelease", both, id, c.id), /Report 1[\s\S]*Follow-up 3 · Correction/);
  visible(show(both, "issues"), ["Report 1 · Follow-up 1", "Report 1 · Follow-up 3"]);
  assert.doesNotMatch(sheet("removeRelease", both, id, office.id), /last correction|restore/);
  const one = apply(both, "removeRelease", {}, id, a);
  const last = reopen(apply(one, "removeRelease", {}, id, office.id));
  for (const book of [firstEdit, change, both, one, last]) {
    assert.equal(E.priority(book).title, "Review the delivery correction");
    assert.equal(active(book).state, "open");
    assert.equal(E.serialize(reopen(book)), E.serialize(book));
    assert.deepEqual(E.balance(book), E.balance(initial));
    hidden(E.draft(book, active(book)).text, [
      "Private Office",
      "7,281.42",
      "Wrong office.",
      "New information.",
    ]);
  }
  assert.match(sheet("removeRelease", last, id, c.id), /last correction.*original/i);
  const restored = apply(last, "removeRelease", {}, id, c.id);
  assert.deepEqual(restored, initial);
  visible(E.draft(restored, active(restored)).text, [
    Release.KIND.both_refused,
    "Private Office",
    "7,281.42",
  ]);
});
