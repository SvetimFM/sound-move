import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import test from "node:test";
import { Script } from "node:vm";
import { build } from "../build.mjs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as P from "../src/pages.mjs";
import * as U from "../src/ui.mjs";
import { apply as reviewed } from "./helpers.mjs";

const fixture = () =>
  E.parseBook(
    readFileSync(
      new URL("../../schemas/fixtures/SeattleBook/example.json", import.meta.url),
      "utf8",
    ),
  );
const render = (book, page) => U.content(P.view(book, page, "delivery", false));

test("one self-contained offline file, reproducible and restricted to its exact code", () => {
  const doc = build();
  assert.equal(doc, build());
  const script = doc.match(/<script>([\s\S]+?)<\/script>/)[1];
  const css = doc.match(/<style>([\s\S]+?)<\/style>/)[1];
  assert.doesNotThrow(() => new Script(script));
  for (const [key, source] of [
    ["style", css],
    ["script", script],
  ]) {
    const hash = createHash("sha256").update(source).digest("base64");
    assert.ok(doc.includes(`${key}-src 'sha256-${hash}'`));
  }
  for (const directive of [
    "default-src 'none'",
    "connect-src 'none'",
    "form-action 'none'",
    "base-uri 'none'",
    "object-src 'none'",
  ])
    assert.ok(doc.includes(directive));
  assert.ok(
    !/unsafe-eval|unsafe-inline|<(script|img|iframe)[^>]*src=|url\(["']?https?:|@import|<foreignObject/i.test(
      doc,
    ),
  );
  assert.ok(
    !/localStorage|sessionStorage|indexedDB|XMLHttpRequest|fetch\(|sendBeacon|document\.cookie|WebSocket|eval\(/.test(
      script,
    ),
  );
  assert.equal((doc.match(/<script>/g) ?? []).length, 1);
  assert.ok(!/%(POLICY|SCRIPT|STYLE|ART)%/.test(doc));
});
test("offline blank worksheets are the exact native PDFs with no move fields copied in", () => {
  const full = build();
  const encoded = JSON.parse(full.match(/const packets = Object\.freeze\((\{"EN":.+?\})\);/)[1]);
  assert.deepEqual(Object.keys(encoded), ["EN", "ES", "renter", "phone"]);
  assert.deepEqual(
    Buffer.from(encoded.phone, "base64"),
    readFileSync(new URL("../../ios/Homer/Paper/Moving day - Seattle.pdf", import.meta.url)),
  );
  const publicSheet = Buffer.from(encoded.renter, "base64");
  assert.deepEqual(
    publicSheet,
    readFileSync(
      new URL("../../ios/Homer/Paper/Rent help - Seattle and King County.pdf", import.meta.url),
    ),
  );
  assert.doesNotMatch(
    publicSheet.toString("latin1"),
    /\/(?:AcroForm|JavaScript|JS|OpenAction|SubmitForm|Launch|EmbeddedFiles)\b/,
  );
  assert.ok(!full.includes("%PACKETS%"));
  for (const language of ["EN", "ES"]) {
    const source = new URL(
      `../../ios/Homer/Paper/Homer Seattle - ${language}.pdf`,
      import.meta.url,
    );
    const bytes = Buffer.from(encoded[language], "base64");
    assert.deepEqual(bytes, readFileSync(source));
    const raw = bytes.toString("latin1");
    assert.match(raw, /^%PDF-/);
    assert.match(raw, /\/AcroForm/);
    assert.doesNotMatch(raw, /\/(?:JavaScript|JS|OpenAction|SubmitForm|Launch)\b/);
    const markup = U.content(P.view(null, "plan", "pickup", false));
    assert.ok(markup.includes(`data-act="packet" data-id="${language}"`));
    assert.ok(markup.includes('lang="es"'));
  }
});

test("opening a delivery-stage move labels both dates and preserves windows across New Year", () => {
  const book = E.parseBook(
    readFileSync(new URL("../../schemas/vectors/seattle-portable.json", import.meta.url), "utf8"),
  );
  const title = U.content(P.openPreview(book, true, true));
  assert.match(title, /<dt>Stage<\/dt><dd>Delivery<\/dd>/);
  assert.match(title, /<dt>Pickup<\/dt><dd>Feb 28, 2028<\/dd>/);
  assert.match(title, /<dt>Delivery<\/dt><dd>Feb 29, 2028<\/dd>/);
  assert.match(title, /Extra requested.+235\.99/);
  assert.match(title, /including unsaved changes/);
  assert.doesNotMatch(title, /More space|Sillón|Café corner|Delivery · Feb 28/);
  const changed = E.update(book, (b) => {
    b.profile.deliveryOn = null;
    b.worksheets.earlierDates = [];
    b.profile.pickupOn = null;
    b.offers[0].terms.pickup = E.windowOf("2027-12-31", "2028-01-02");
  });
  for (const mark of [
    U.content(P.openPreview(changed, false, false)),
    render(changed, "plan"),
    U.content(P.paper(changed, "plan")),
  ]) {
    assert.match(mark, /Dec 31, 2027 – Jan 2, 2028 · on offer/);
    assert.match(mark, /<dt>Delivery<\/dt><dd>Date open<\/dd>/);
    assert.doesNotMatch(mark, /including unsaved changes/);
  }
});
test("shared contract fixture replays all stages including supersession, task identity and payments", () => {
  const b = fixture();
  assert.equal(E.priority(b).title, "Check what arrived");
  assert.equal(E.reservations(b).length, 1);
  assert.equal(E.conflicts(b).length, 1);
  assert.equal(E.tasks(b).filter((t) => t.done).length, 3);
  assert.equal(E.balance(b).difference, 140015);
  assert.equal(E.cargo(b).total, 2);
  assert.equal(E.issues(b).length, 3);
  assert.equal(E.cargo(b).damaged, 1);
  assert.equal(E.cargo(b).missing, 1);
  assert.equal(E.issues(b).filter((i) => i.state === "submitted").length, 1);
  assert.ok(E.offerReview(b, b.offers[1]).flags.some((f) => f.includes("Sample carrier")));
});
test("all main sections render with empty, active, returning and closed records", () => {
  const b = fixture();
  for (const x of [
    E.blank(),
    b,
    E.example(),
    E.update(b, (n) => {
      n.stage = "closed";
    }),
  ]) {
    for (const page of Object.keys(U.TABS)) {
      const s = render(x, page);
      assert.equal((s.match(/<h1\b/g) || []).length, 1);
      assert.equal((s.match(/aria-current="page"/g) || []).length, 1);
      assert.ok(!s.includes("undefined"));
      assert.ok(!s.includes("[object Object]"));
      const ids = Array.from(s.matchAll(/\sid="([^"]+)"/g), (m) => m[1]);
      assert.equal(ids.length, new Set(ids).size);
      for (const [, url] of s.matchAll(/<a [^>]*href="([^"]+)"/g)) {
        if (url.startsWith("tel:")) continue;
        assert.ok(Object.values(E.LINKS).includes(url.replaceAll("&amp;", "&")));
        assert.match(url, /^https:\/\//);
      }
    }
  }
  const start = render(null, "plan");
  assert.ok(start.includes("Choose date") && start.includes('class="date-row" hidden'));
  assert.ok(
    ["quickQuote", "quickCharge", "contacts", "example", "open", "blank"].every((a) =>
      start.includes(`data-act="${a}"`),
    ),
  );
});
test("imported text cannot create tags, event handlers, controls or destinations", () => {
  const b = fixture();
  const payload = '</textarea><img src=x onerror="x"><script>x</script>&';
  b.offers[0].terms.terms = payload;
  const vendor = b.offers[0].terms.vendor;
  b.offers[0].terms.vendor = payload;
  assert.throws(() => E.parseBook(JSON.stringify(b)), /business names/);
  b.offers[0].terms.vendor = vendor;
  b.journal[0].detail = payload;
  b.items[0].label = payload;
  b.items[0].room = payload;
  b.conditions[2].detail = payload;
  b.entries[1].reason = payload;
  const imported = E.parseBook(JSON.stringify(b));
  const all = Object.keys(U.TABS).map((page) => render(imported, page));
  all.push(U.content(F.sheet(F.record("offer", b, b.offers[0].id))));
  for (const i of E.issues(b)) all.push(U.content(F.sheet(F.record("draft", b, i.id))));
  for (const name of ["truck", "movers", "labels", "money"])
    all.push(U.content(P.paper(b, name, "detail")));
  for (const view of all) {
    assert.ok(!view.includes("<img") && !view.includes("<script") && !view.includes('onerror="'));
    assert.ok(!view.includes(payload));
  }
  assert.ok(all.some((s) => s.includes("&lt;/textarea&gt;")));
  assert.throws(() => U.html(["<script>"]));
  assert.throws(() => U.content({ markup: "<script>" }));
});
test("room-only labels exclude contents and unrelated inventory by default", () => {
  const b = fixture();
  const labels = U.content(P.paper(b, "labels"));
  assert.match(labels, /Box 01/);
  assert.match(labels, /FRAGILE/);
  assert.ok(!/Mugs|Oak table|Stool|Seattle|Sample broker|moving fee/.test(labels));
  const chosen = U.content(P.paper(b, "labels", "detail"));
  assert.ok(/Mugs/.test(chosen) && !/Stool/.test(chosen));
  const draft = U.content(
    P.paper(
      b,
      "draft",
      E.draft(
        b,
        E.issues(b).find((i) => i.kind === "damaged"),
      ).text,
    ),
  );
  assert.ok(/Oak table/.test(draft) && !/Stool|Mugs|Extra service/.test(draft));
  const blank = U.content(P.paper(null, "blank"));
  assert.ok(blank.includes("1-888-333-9882") && blank.includes("1-888-368-7238"));
});

function form(values) {
  const fd = new FormData();
  for (const [k, v] of Object.entries(values)) fd.set(k, String(v));
  return fd;
}
function apply(book, action, values, id = "", extra = "") {
  const descriptor = F.record(action, book, id, extra);
  const page = U.content(F.sheet(descriptor));
  assert.ok(page.includes('id="sheet-title"'));
  for (const key of Object.keys(values)) assert.ok(page.includes(`name="${key}"`), key);
  if (action === "list") return reviewed(book, action, values, id, extra);
  return E.update(book, (b) => descriptor.apply(b, form(values)));
}
test("a typed quote, check, booking and payment interact through the actual forms", () => {
  let b = E.blank();
  b = apply(b, "profile", {
    fromCity: "Seattle",
    fromState: "WA",
    toCity: "Portland",
    toState: "OR",
    pickup: "2027-02-02",
    delivery: "2027-02-03",
    method: "professional",
  });
  assert.equal(b.profile.pickupOn, "2027-02-02");
  b = apply(b, "offer", {
    vendor: "Test House",
    kind: "estimate",
    role: "broker",
    carrier: "Other House",
    identifier: "MC 25",
    quoteType: "binding",
    valuation: "full_value",
    total: "1234.5",
    deposit: "0",
    pickup1: "2027-02-02",
    pickup2: "2027-02-02",
    written: "on",
  });
  const o = b.offers[0];
  b = apply(b, "choose", {}, o.id);
  b = apply(
    b,
    "check",
    { result: "matched", registeredName: "Test House", registration: "MC 25" },
    o.id,
    "company",
  );
  assert.equal(E.authority(b, o, "company").current, true);
  assert.equal(E.authority(b, o, "carrier").current, false);
  b = apply(b, "book", { kind: "parking_origin", label: "Loading bay", startOn: "2027-02-05" });
  assert.equal(E.conflicts(b).length, 1);
  const transaction = {
    kind: "payment",
    amount: "120",
    reason: "Receipt",
    offerId: o.id,
    time: "2027-02-01T11:51",
  };
  b = apply(b, "entry", transaction, "payment");
  b = apply(
    b,
    "entry",
    { ...transaction, kind: "extra_requested", amount: "2400" },
    "extra_requested",
  );
  assert.equal(E.balance(b).difference, 111450);
  assert.equal(E.balance(b).extras, 240000);
  assert.equal(E.issues(b).length, 1);
  assert.throws(() => apply(b, "entry", { ...transaction, amount: "5.123" }, "payment"));
});
test("an item with a corrected condition keeps its original identity through file round trip", () => {
  let b = apply(E.blank(), "list", { lines: "Lamp\nLamp\nRug", room: "Study", type: "item" });
  assert.equal(new Set(b.items.map((i) => i.id)).size, 3);
  const piece = b.items[0].id;
  b = apply(
    b,
    "observe",
    { status: "loaded", detail: "Before", time: "2027-03-15T14:01" },
    piece,
    "pickup",
  );
  b = apply(
    b,
    "observe",
    { status: "missing", detail: "Missing piece", time: "2027-03-15T14:50" },
    piece,
    "delivery",
  );
  const i = E.issues(b)[0];
  b = apply(b, "issue", { remedy: "Find it", amount: "", state: "open" }, i.id);
  b = E.parseBook(JSON.stringify(b));
  assert.equal(E.issues(b)[0].id, i.id);
  b = apply(
    b,
    "observe",
    { status: "received", detail: "Found", time: "2027-03-15T15:00", reviewedLoss: true },
    piece,
    "delivery",
  );
  b = apply(b, "stage", { stage: "closed" });
  assert.equal(E.issues(b).length, 0);
  assert.equal(E.cargo(b).lines[0].notes.length, 3);
  assert.equal(E.cargo(b).received, 1);
  assert.equal(E.cargo(b).unchecked, 2);
  assert.ok(E.priority(b).flags.length > 0);
});

test("a corrected damage report survives reopening with its original remedy", () => {
  const b = fixture();
  const damage = E.issues(b).find((i) => i.kind === "damaged");
  const changed = apply(
    b,
    "observe",
    { status: "damaged", detail: "Chip on left foot", time: "2027-01-15T14:00" },
    damage.line.item.id,
    "delivery",
  );
  const reopened = E.parseBook(JSON.stringify(changed));
  const observed = E.issues(reopened).find((i) => i.kind === "damaged");
  assert.equal(observed.id, damage.id);
  assert.equal(observed.update.amount.amountCents, 32100);
  assert.doesNotMatch(E.draft(reopened, observed).text, /Chip on left foot/);
  const letter = E.draft(reopened, observed, { includeNotes: true }).text;
  assert.ok(letter.includes("Chip on left foot") && letter.includes("Repair"));
});

test("a partial plan cannot prevent recording a charge with only an amount", () => {
  const plan = fixture().profile;
  const complete = E.quickStart(plan);
  assert.deepEqual(complete.base.profile, plan);
  assert.equal(complete.omitted, false);
  const invalid = { ...plan, fromCity: "123 Example Street", deliveryOn: "2026-01-01" };
  const { base, omitted } = E.quickStart(invalid);
  assert.equal(omitted, true);
  assert.equal(base.profile.fromCity, "");
  assert.equal(base.profile.toCity, "");
  assert.equal(base.profile.fromState, "WA");
  assert.equal(base.profile.pickupOn, null);
  assert.equal(base.profile.deliveryOn, null);
  const b = apply(
    base,
    "entry",
    {
      kind: "extra_requested",
      amount: "2400",
      time: "2027-01-09T16:31",
    },
    "extra_requested",
  );
  assert.equal(b.entries.length, 1);
  assert.equal(b.entries[0].reason, "Extra charge requested");
  assert.equal(b.entries[0].offerId, null);
  assert.equal(b.entries[0].amount.amountCents, 240000);
  assert.equal(E.balance(b).paid, 0);
  assert.ok(!JSON.stringify(b).includes("123 Example Street"));
});

test("saving a charge focuses its unique receipt with immediate help and no duplicate placeholder", () => {
  const book = E.blank();
  for (const kind of ["extra_requested", "payment", "extra_requested"]) {
    const result = F.record("entry", book, kind).apply(
      book,
      form({
        kind,
        amount: "2400.55",
        time: "2028-02-29T18:32",
      }),
    );
    assert.equal(result.anchor, `entry-${book.entries.at(-1).id}`);
    const page = render(book, result.page);
    const [start, ...more] = page.split(`id="${result.anchor}" tabindex="-1"`);
    assert.ok(start);
    assert.equal(more.length, 1);
    const entry = more[0].split("</li>")[0];
    assert.ok(entry.includes("2,400.55"));
    assert.ok(!entry.includes('<p class="prose">'));
    assert.equal(entry.includes("Request a breakdown"), kind === "extra_requested");
    assert.equal(entry.includes("Find help now"), kind === "extra_requested");
  }
});
test("loss guidance distinguishes routes, services and a chosen follow-up from a legal deadline", () => {
  const b = fixture();
  const local = render(b, "issues");
  assert.ok(local.includes("or expected delivery"));
  assert.ok(local.includes(E.LINKS.guide));
  assert.ok(!local.includes(E.LINKS.federalLoss));
  const formHTML = U.content(F.sheet(F.record("book", b, "claim")));
  assert.ok(formHTML.includes("Follow up on claim") && !formHTML.includes(b.profile.pickupOn));
  const withTask = apply(
    b,
    "book",
    {
      kind: "reminder",
      label: "Call carrier",
      startOn: "2027-01-11",
    },
    "claim",
  );
  assert.ok(E.tasks(withTask).some((t) => t.title === "Call carrier" && t.day === "2027-01-11"));
  b.profile.toState = "IL";
  const federal = render(b, "issues");
  assert.ok(federal.includes(E.LINKS.federalLoss));
  assert.ok(!federal.includes("or expected delivery"));
  const help = U.content(F.sheet(F.contacts(b)));
  assert.ok(help.includes(E.LINKS.federalRefusal) && help.includes("payment made or offered"));
  assert.ok(!help.includes(E.LINKS.waHelp));
  b.profile.toState = "";
  assert.ok(!render(b, "issues").includes("nine months"));
  assert.equal(
    E.authority(b, b.offers[1], "company", new Date(b.checks[0].occurredAt)).current,
    false,
  );
  b.profile.toState = "WA";
  b.profile.method = "rental";
  b.selected = null;
  const diy = render(b, "issues");
  assert.ok(!diy.includes("nine months"));
  assert.ok(diy.includes("rental, container or insurance"));
});

test("practice moves travel inside the offline guide and stay separate from a household", () => {
  const markup = build();
  const samples = JSON.parse(markup.match(/const samples = Object\.freeze\((\{.+?\})\);/)[1]);
  assert.deepEqual(Object.keys(samples), ["family", "delivery", "bids"]);
  assert.ok(!markup.includes("%EXAMPLES%"));
  const options = U.content(P.examples());
  assert.match(options, /Compare quotes/);
  for (const [id, raw] of Object.entries(samples)) {
    const b = E.parseBook(raw);
    assert.equal(b.demo, true);
    assert.ok(options.includes(`data-id="${id}"`));
    assert.deepEqual(
      JSON.parse(raw),
      JSON.parse(readFileSync(new URL(`../samples/${id}.json`, import.meta.url), "utf8")),
    );
    assert.equal(
      JSON.parse(E.serialize(b)).format,
      ["family", "bids"].includes(id) ? "homer.seattle/3" : "homer.seattle/1",
    );
  }
});
