import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as I from "../src/identity.mjs";

const { raw, cases } = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/mover-listing.json", import.meta.url)),
);
function block({ route, edits }) {
  return edits.reduce((s, [a, b]) => s.replaceAll(a, b), raw[route]);
}
function start(route = "wa", role = "carrier", values = {}) {
  let d = I.change(I.change(I.blank(), "route", route), "role", role);
  for (const [key, value] of Object.entries(values)) d = I.change(d, key, value);
  return d;
}
function approved(d) {
  for (const [k, v] of Object.entries({
    source: true,
    authority: "carrierActive",
    complaints: "checked",
    response: "confirmed",
  }))
    d = I.change(d, k, v);
  return d;
}
test("one bounded selection from the appropriate issuer or no listing", () => {
  assert.ok(cases.length >= 80);
  for (const c of cases) {
    const selection = block(c);
    assert.deepEqual(I.readListing(c.route, selection), c.expected, c.title);
    for (const other of ["unknown", "other", c.route === "wa" ? "us" : "wa"])
      assert.equal(I.readListing(other, selection), null, c.title);
    for (const suffix of [
      `\n${selection}`,
      `\n${raw.us}`,
      `\r${raw.wa}`,
      "\u2028",
      "\u2029",
      "\u200b",
      "\n".repeat(96),
      " ".repeat(1025),
      "x".repeat(16385),
    ])
      assert.equal(I.readListing(c.route, selection + suffix), null, c.title);
  }
});

const onOffer = {
  offerName: "Río Example Moving LLC",
  offerPhone: "206.555.0138",
  offerNumber: "HG 000719",
};
test("one person's decision remains independent of a copied record", () => {
  for (const c of cases) {
    const context = start(c.route, "carrier");
    const d = I.paste(approved(context), block(c));
    assert.equal(d.source, false);
    assert.equal(d.authority, "unknown");
    assert.equal(d.response, "waiting");
    assert.equal(d.complaints, "open");
    assert.equal(d.usingListing, false);
    assert.ok(d.changed);
    assert.doesNotMatch(
      JSON.stringify(d),
      /Marker|425-555-0188|555-0119|@example|EXAMPLE WAY|Box 777|Main Contact|Same as|1010101|9807643|900123456|Brisa Example|41234/i,
    );
    const selected = I.useListing(d, true);
    assert.equal(selected.usingListing, !!c.expected);
    assert.equal(I.report(selected).alerts.includes("noListing"), !c.expected);
    for (const k of ["needSource", "needAuthority", "needHistory", "needCall"])
      assert.ok(I.report(selected).tasks.includes(k), k);
    assert.equal(I.fromListing(selected, "registryPhone"), c.expected?.phone ?? "");
    assert.equal(I.fromListing(selected, "registryNumber"), c.expected?.number ?? "");
    assert.equal(I.fromListing(selected, "registryName"), c.expected?.name ?? "");
    const confirmed = approved(selected);
    for (const next of [
      I.paste(confirmed, block(c)),
      I.removeListing(confirmed),
      I.paste(confirmed, "trash"),
      I.change(confirmed, "role", "broker"),
      I.change(confirmed, "route", "other"),
    ]) {
      assert.ok(!next.source && !next.usingListing && next.changed);
      assert.equal(next.response, "waiting");
      assert.equal(I.fromListing(next, "registryName"), "");
    }
    const report = I.report(confirmed);
    if (c.expected?.accountInactive) assert.ok(report.alerts.includes("inactiveAccount"));
    if (c.expected?.permit?.temporary) assert.ok(report.tasks.includes("needTerm"));
    if (c.expected?.kind === "negativeText" || c.expected?.permit?.active === false) {
      assert.ok(report.alerts.includes("listingBlock"));
      const removed = I.removeListing(confirmed);
      assert.ok(I.report(removed).alerts.includes("prior"));
    }
    if (c.expected?.kind === "brokerText") {
      assert.ok(report.alerts.includes("listingRole"));
      assert.ok(report.tasks.includes("needCarrier"));
    }
    if (c.expected?.kind === "mixedText") assert.ok(report.tasks.includes("checkScope"));
  }
});
test("suggestions fill blanks only, losing none of the person's comparisons", () => {
  let d = I.paste(start("wa", "carrier", onOffer), raw.wa);
  const open = I.report(d);
  assert.deepEqual(open.pairs, { name: "missing", phone: "missing", permit: "missing" });
  assert.ok(open.tasks.includes("unused"));
  d = I.useListing(d, true);
  assert.deepEqual(I.report(d).pairs, { name: "same", phone: "same", permit: "same" });
  assert.equal(d.registryNumber, "");
  assert.equal(d.registryName, "");
  assert.equal(d.registryPhone, "");
  const done = approved(d);
  assert.deepEqual(I.report(done).alerts, []);
  assert.deepEqual(I.report(done).tasks, []);
  const swapped = I.paste(done, raw.wa.replace("206-555-0138", "206-555-0139"));
  assert.ok(
    !swapped.source && !swapped.usingListing && I.report(swapped).alerts.includes("listingDispute"),
  );
  assert.ok(I.report(I.useListing(swapped, true)).alerts.includes("phoneDiff"));
  const after = I.useListing(done, false);
  assert.ok(!after.source && !after.usingListing && !after.prior);
  assert.deepEqual(I.report(after).pairs, open.pairs);
  assert.equal(I.fromListing(after, "registryName"), "");
  const denied = I.change(done, "response", "denied");
  assert.equal(I.report(denied).alerts[0], "denial");
  for (const change of [
    I.removeListing(denied),
    I.paste(denied, raw.wa),
    I.useListing(denied, false),
  ])
    assert.ok(I.report(change).alerts.includes("prior"));
  for (const [field, value, key] of [
    ["registryName", "Other name", "name"],
    ["registryPhone", "2065550199", "phone"],
    ["registryNumber", "HG00719", "permit"],
    ["registryNumber", "HG\u200b000719", "permit"],
    ["registryPhone", "\u00a0", "phone"],
    ["row", "207 Household Goods Carriers Inactive HG000720 Permanent", "permit"],
  ]) {
    const changed = I.change(done, field, value);
    assert.ok(I.report(changed).alerts.includes("listingDispute"));
    assert.equal(changed[field], value);
    assert.notEqual(I.report(changed).pairs[key], "same");
    assert.ok(!changed.source && changed.changed);
    assert.equal(I.removeListing(changed)[field], value);
  }
  const bothWrong = I.change(
    I.change(done, "registryPhone", "2065550139"),
    "offerPhone",
    "2065550139",
  );
  assert.equal(I.report(bothWrong).pairs.phone, "copyDiff");
  assert.ok(I.report(bothWrong).alerts.includes("listingDispute"));
  assert.equal(I.report(bothWrong).pairs.name, "same");
  const matching = I.change(done, "registryName", onOffer.offerName);
  assert.equal(I.fromListing(matching, "registryName"), "");
  assert.equal(I.report(matching).pairs.name, "same");
  assert.equal(I.report(I.removeListing(matching)).pairs.name, "same");
  assert.equal(I.report(I.removeListing(matching)).pairs.phone, "missing");
  assert.equal(I.report(I.paste(done, "bad")).pairs.phone, "missing");
  for (const route of ["other", "unknown"]) {
    const draft = start(route);
    assert.equal(I.paste(draft, raw.wa), draft);
  }
});
test("the business activity on the copy is never a status answer", () => {
  for (const route of ["us", "wa"])
    for (const role of I.choices.role)
      for (const authority of I.choices.authority) {
        let d = I.paste(start(route, role), raw[route]);
        d = I.useListing(d, true);
        d = I.change(d, "authority", authority);
        assert.equal(
          I.report(d).alerts.includes("listingRole"),
          role === "broker" || authority === "brokerActive",
        );
        assert.equal(d.source, false);
        assert.equal(I.report(d).tasks.includes("needAuthority"), true);
      }
});

import * as E from "../src/engine.mjs";
import * as P from "../src/pages.mjs";
import * as U from "../src/ui.mjs";
import * as Verify from "../src/verify.mjs";

function mock(state) {
  const target = () => {
    const node = {
      value: "",
      textContent: "",
      innerHTML: "",
      scrollIntoView() {},
      focus() {
        this.focused = true;
      },
      setAttribute(k, v) {
        this[k] = v;
      },
      querySelector: (selector) => lookup(selector),
    };
    return node;
  };
  const nodes = new Map();
  function lookup(s) {
    if (!nodes.has(s)) nodes.set(s, target());
    return nodes.get(s);
  }
  const form = { querySelector: lookup };
  function paste(value, name = "", maxLength = 512) {
    let stopped = false;
    const field = {
      ...target(),
      form,
      name,
      type: "text",
      id: name ? "" : "listing-paste",
      selectionStart: 0,
      selectionEnd: 0,
      maxLength,
    };
    Verify.handlePaste(state, {
      target: field,
      preventDefault() {
        stopped = true;
      },
      clipboardData: {
        getData(mime) {
          assert.equal(mime, "text/plain");
          return value;
        },
      },
    });
    return { stopped, field };
  }
  return { paste, form, lookup };
}

test("a stopped multiline paste is never silently concatenated, reused or displayed as gibberish", () => {
  const state = Verify.sheet(
    approved(I.useListing(I.paste(start("wa", "carrier", onOffer), raw.wa), true)),
    "es",
    1,
  ).verify;
  const { paste, lookup } = mock(state);
  for (const text of [
    "HG00\n0719",
    "HG0\u202800719",
    "HG\u200b000719",
    "HG0\t00719",
    `${" ".repeat(513)}HG000719`,
  ]) {
    const { stopped, field } = paste(text, "registryNumber");
    assert.ok(stopped);
    assert.equal(field.value, "");
    assert.equal(field["aria-invalid"], "true");
    assert.equal(lookup("#problem-registryNumber").textContent, I.words.oneLine[1]);
    assert.equal(I.report(state.d).pairs.permit, "invalid");
    assert.ok(!state.d.source);
    const markup = U.content(Verify.advance(state, "verifyLanguage").body);
    assert.match(markup, /aria-invalid="true"/);
    assert.doesNotMatch(markup, /�/);
    field.value = "HG000719";
    Verify.input(state, field);
    assert.equal(field["aria-invalid"], "false");
    assert.equal(lookup("#problem-registryNumber").textContent, "");
    assert.equal(I.report(state.d).pairs.permit, "same");
  }
  assert.equal(paste("HG000719", "offerNumber").stopped, false);
  assert.equal(
    paste("207\tHousehold Goods Carriers\tActive\t\tHG000719\tPermanent", "row", 1024).stopped,
    false,
  );
  assert.equal(paste("207\nHousehold Goods Carriers", "row", 1024).stopped, true);
  assert.doesNotMatch(U.content(Verify.advance(state, "verifyLanguage").body), /�/);
});

test("the preview identifies a phone difference and an earlier denial through language and role changes", () => {
  const broker = block(cases.find((c) => c.title === "broker statement"));
  const state = Verify.sheet(
    start("us", "carrier", { ...onOffer, offerNumber: "0007341", offerPhone: "2065550139" }),
    "es",
    1,
  ).verify;
  const { paste, lookup, form } = mock(state);
  assert.ok(paste(broker).stopped);
  const preview = lookup("#listing-preview");
  assert.ok(preview.focused);
  assert.match(preview.innerHTML, /0007341/);
  assert.ok(preview.innerHTML.includes(I.words.phoneDiff[1]));
  assert.equal(lookup("#listing-paste").value, "");
  assert.equal(lookup("#copy-registryName").textContent, "");
  Verify.input(state, { form, name: "useListing", type: "checkbox", checked: true });
  assert.match(lookup("#copy-registryPhone").textContent, /555-0138/);
  assert.ok(lookup("#listing-issues").innerHTML.includes(I.words.phoneDiff[1]));
  const changed = Verify.advance(state, "verifyLanguage");
  const details = U.content(changed.body);
  assert.ok(details.includes(I.words.phoneDiff[0]));
  assert.doesNotMatch(details, /EXAMPLE WAY|MC #|555-0119|1010101|Same as above|@example/);
  const call = Verify.advance(changed.verify, "next");
  assert.doesNotMatch(U.content(call.body), /555|0007341|Río|RÍO/);
  assert.deepEqual(I.report(call.verify.d).alerts, ["listingRole", "phoneDiff"]);
  let d = I.change(call.verify.d, "source", true);
  d = I.change(d, "authority", "brokerActive");
  d = I.change(d, "response", "denied");
  const current = I.report(d);
  assert.equal(current.alerts[0], "denial");
  assert.ok(current.alerts.includes("listingRole"));
  assert.equal(current.alerts.includes("mismatch"), false);
  assert.equal(current.alerts.includes("prior"), false);
  const resolved = I.change(d, "response", "confirmed");
  assert.ok(I.report(resolved).alerts.includes("prior"));
  assert.ok(I.report(resolved).alerts.includes("listingRole"));
  assert.equal(I.report(resolved).alerts.includes("denial"), false);
  assert.ok(paste(raw.wa).stopped);
  assert.equal(state.d.listing, null);
  assert.equal(lookup("#copy-registryPhone").textContent, "");
  assert.doesNotMatch(preview.innerHTML, /007341|555|Río|RÍO/);
  assert.ok(preview.innerHTML.includes(I.words.noListing[1]));
  assert.ok(paste(broker).stopped);
  Verify.remove(state, form);
  assert.equal(lookup("#listing-preview").innerHTML, "");
  assert.equal(state.d.pasted, false);
  assert.ok(lookup("summary").focused);
  for (const route of ["unknown", "other"]) {
    const untouched = U.content(Verify.sheet(start(route), "en", 1).body);
    assert.doesNotMatch(untouched, /listing-control|listing-paste|listing-preview/);
  }
});

test("never preserve the public source in printable, saved or later views", () => {
  const book = E.example();
  const serialized = E.serialize(book);
  for (const route of ["wa", "us"]) {
    const d = I.useListing(I.paste(start(route), raw[route]), true);
    for (const lang of ["en", "es"])
      for (let step = 0; step < 4; step++) {
        const v = Verify.sheet(d, lang, step);
        assert.ok(v.temporary && !v.confirm && !v.base && !v.apply);
        const view = U.content(v.body);
        assert.doesNotMatch(
          view,
          /WAY|Box 777|Main Contact|Same as above|Marker|1010101|9807643|900123456|@example|Brisa Example|41234|555-0119|href="tel:|href="mailto:|type="file"|<script|data-act="(?:save|copy|print|call)"/i,
        );
        if (step !== 1) assert.doesNotMatch(view, /555-0138|0007341|HG000719|Example/i);
        for (const [, url] of view.matchAll(/href="([^"]+)"/g))
          assert.ok(Object.values(I.sites).includes(url.replaceAll("&amp;", "&")));
      }
  }
  for (const key of ["plan", "movers", "truck", "money"])
    assert.doesNotMatch(
      U.content(P.paper(book, key)),
      /RÍO EXAMPLE MOVING|555-0138|Marker Two|example\.invalid/,
    );
  assert.equal(E.serialize(book), serialized);
});
