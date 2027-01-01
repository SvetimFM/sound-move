// Optional second-engine check on macOS. Reuse the same button and form
// helpers as the Node tests. Never execute a page supplied by the caller.
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { build } from "../kit/build.mjs";
import { fileControls } from "../kit/test/file-controls.mjs";
import { guide, surface } from "../kit/test/guide-runtime.mjs";
import { paperControls } from "../kit/test/paper-controls.mjs";

// JSContext has no browser. Use only local control events, JSON data and
// deterministic IDs in these exercises. Unexpected file operations must fail.
// The guide script itself goes to the engine verbatim, separately from the
// test bootstrap. These functions run there and share no Node globals.
function prepare() {
  const error = (message) => {
    throw new Error(message);
  };
  globalThis.assert = {
    ok(value, message = "Expected condition") {
      if (!value) error(message);
    },
    equal(a, b, message) {
      if (a !== b) error(message || `Expected ${String(b)} got ${String(a)}`);
    },
    match(value, re) {
      if (!re.test(value)) error(`Missing ${re} in ${String(value).slice(0, 64)}`);
    },
  };
  globalThis.createContext = (settings) => settings;
  globalThis.script = {
    runInContext(settings) {
      Object.assign(globalThis, settings);
      activateLocalGuide();
    },
  };
  globalThis.Event = class {
    constructor(type) {
      this.type = type;
    }
  };
  globalThis.Blob = class {
    constructor() {
      error("Unexpected download");
    }
  };
  globalThis.TextEncoder = class {
    encode(text) {
      return Uint8Array.from(
        encodeURIComponent(text).replace(/%([0-9a-f]{2})/gi, (_, value) =>
          String.fromCharCode(Number.parseInt(value, 16)),
        ),
        (value) => value.charCodeAt(0),
      );
    }
  };
  globalThis.TextDecoder = class {
    constructor() {
      error("Unexpected file read");
    }
  };
  globalThis.atob = globalThis.btoa = () => error("Unexpected base64");
  globalThis.structuredClone = (value) =>
    value === undefined ? undefined : JSON.parse(JSON.stringify(value));
  let count = 0;
  globalThis.crypto = {
    getRandomValues(array) {
      if (array.length !== 16) error("Unexpected random data");
      array[14] = Math.floor(++count / 256);
      array[15] = count % 256;
      return array;
    },
  };
}
// No browser image APIs exist in this host. Test crop coordinates, the
// manual review and the quantities that survive a private-copy round trip.
function inventoryCases() {
  const source = { width: 750, height: 1334 };
  for (let turns = 0; turns < 4; turns++) {
    const page = PaperWindow.frame(source, turns, 17, true);
    let end = 0;
    for (let p = 0; p <= 100; p += 5) {
      const row = PaperWindow.frame(source, turns, p, false);
      assert.ok(row.top <= end);
      assert.equal(row.transform[5] + row.top, page.transform[5]);
      end = row.top + row.height;
    }
    assert.equal(end, page.height);
  }
  for (const [lang, lines] of [
    ["en", "Kitchen:\n2 × Chair\nHall:\n4 × Lamp"],
    ["es", "Cocina:\n2 × Silla\nPasillo:\n4 × Lámpara"],
  ]) {
    const book = E.blank();
    book.profile.toCity = "Tacoma";
    book.profile.toState = "WA";
    const d = PickRoom.start(book);
    PickRoom.suggestions(d, "dining", lang);
    PickRoom.count(d, "chair", "2");
    const tally = new PhotoTally.Tally(d, false);
    for (const x of [0.15, 0.82]) tally.add("chair", { x, y: 0.32, width: 512, height: 320 });
    const review = tally.review(book, d);
    assert.equal(review[0].before, 2);
    assert.equal(review[0].after, 4);
    assert.equal(tally.confirm(book, d, review), 2);
    assert.equal(tally.marks.length, 0);
    assert.equal(Roster.summarize(book, PickRoom.submit(book, d)).pieces, 4);
    // Counted and transcribed lists are separate until explicitly approved.
    const draft = Roster.start(book, new Map([["lines", lines]]));
    assert.equal(Roster.summarize(book, draft).pieces, 6);
    const page = Roster.page(book, draft);
    const consent = new Map([["checkedList", true]]);
    assert.equal(book.items.length, 0);
    assert.equal(Roster.approval(page, consent), true);
    const saved = E.update(book, (changed) => page.apply(changed, consent));
    const reopened = E.parseBook(E.serialize(saved));
    assert.equal(reopened.items.length, 2);
    assert.equal(reopened.items[1].label, lang === "en" ? "Lamp" : "Lámpara");

    const title = lang === "en" ? "Xbox controllers" : "xilófonos";
    const name = `2 ${title}`;
    const notes = new Map([["lines", `Hall:\n${name}\n8 × 10 rug\n3x\u202fLamps`]]);
    const initial = Roster.start(book, notes);
    assert.equal(initial.rows[0].label, name);
    assert.equal(Roster.summarize(book, initial).pieces, 5);
    const change = new Map([
      ["label", title],
      ["qty", "2"],
      ["room", "Hall"],
      ["type", "item"],
      ["disposition", "move"],
    ]);
    const corrected = Roster.revise(initial, 2, change);
    assert.equal(Roster.summarize(book, corrected).pieces, 6);
    const chosen = Roster.page(book, corrected);
    assert.equal(Roster.approval(chosen, consent), true);
    const updated = E.update(book, (n) => chosen.apply(n, consent));
    const again = E.parseBook(E.serialize(updated));
    assert.equal(again.items[0].label, title);
    assert.equal(again.items[1].label, "8 × 10 rug");
    assert.equal(E.cargo(again).total, 6);

    const label = lang === "en" ? "Dining chairs" : "Sillas";
    const image = Roster.fromCopied(book, new Map([["lines", `77 ${label}\nMirror`]]), lang);
    const fields = new Map([
      ["room", "Hall"],
      ["name1", label],
      ["skip2", "on"],
    ]);
    let missing = false;
    try {
      Roster.readCopied(book, image, fields);
    } catch (error) {
      missing = error.field === "pieces1";
    }
    assert.equal(missing, true);
    fields.set("pieces1", "4");
    const checked = Roster.readCopied(book, image, fields);
    const final = Roster.page(book, checked);
    assert.equal(Roster.approval(final, consent), true);
    const after = E.parseBook(E.serialize(E.update(book, (n) => final.apply(n, consent))));
    assert.equal(E.cargo(after).total, 4);
    assert.equal(after.items.length, 1);
    assert.equal(after.items[0].label, label);
    let blocked = false;
    try {
      Roster.start(book, new Map([["lines", "Hall:\n2xGate code 7163"]]));
    } catch (e) {
      blocked = e.code === "privateText" && e.line === 2;
    }
    assert.equal(blocked, true);
    assert.equal(book.items.length, 0);
  }
}

async function cases() {
  const { click, submit, dialog, root, files, printer, document, window, crewForm, error } =
    guide();
  const start = root.innerHTML;
  assert.match(start, /Your Seattle move/);
  const observations = [];
  for (const [key, expected] of [
    ["bids", /In your plan · #1 · Estimate/],
    ["counts", /Offer A · Fictional mover/],
    ["family", /4 of 7 received/],
    ["delivery", /Net paid after refunds/],
    ["quotes", /Reserve the freight elevator/],
  ]) {
    await click("example");
    assert.equal((dialog.innerHTML.match(/data-act="tryMove"/g) ?? []).length, 5);
    await click("tryMove", key);
    assert.match(root.innerHTML, /Fictional example/);
    assert.match(root.innerHTML, expected);
    if (key === "bids") {
      assert.match(dialog.innerHTML, /disputed the offer or payee/);
      assert.match(dialog.innerHTML, /\$570\.00 lower/);
      assert.match(dialog.innerHTML, /\$80\.00–\$530\.00 higher/);
      const offer = dialog.innerHTML.match(
        /data-act="bidSource" data-id="([^"]+)"[^>]*>(?:(?!<\/button>)[\s\S])*?Review offer #2/,
      );
      assert.ok(offer);
      await click("bidSource", offer[1]);
      await click("bidPair");
      await click("bidQuestions", offer[1]);
      assert.match(dialog.innerHTML, /Questions · B · #2/);
      assert.match(dialog.innerHTML, /\$4,280\.00/);
      assert.ok(!dialog.innerHTML.includes("4,850.00"));
      await click("close");
      await click("close");
    }
    if (key === "counts") {
      assert.match(dialog.innerHTML, /What does \$850 cover/);
      crewForm.values = { tryChairs: "77", tryBoxes: "18", tryLamp: "ask" };
      await document.send("submit", crewForm);
      assert.equal(dialog.open, true);
      assert.match(error.textContent, /Quantity column/);
      crewForm.values.tryChairs = "4";
      await document.send("submit", crewForm);
      assert.equal(dialog.open, false);
      assert.match(root.innerHTML, /2 fewer on bid/);
      assert.match(root.innerHTML, /16 fewer on bid/);
      assert.match(root.innerHTML, /Still unchecked · 1 loose line/);
      const action = root.innerHTML.match(/data-act="correction" data-id="([^"]+)"/);
      assert.ok(action);
      await click("correction", action[1]);
      assert.match(dialog.innerHTML, /18 boxes[.] I expect 34/);
      assert.ok(!dialog.innerHTML.includes("Dining chairs"));
      await click("close");
      crewForm.values = {};
    }
    if (key === "family") assert.match(root.innerHTML, /1 unchecked, 2 missing, 1 damaged/);
    if (key === "delivery") {
      for (const value of ["$200.00", "$2,400.00", "$34.50"])
        assert.ok(root.innerHTML.includes(value), value);
      assert.match(root.innerHTML, /1 of 1 · Charge 1/);
      assert.match(root.innerHTML, /Charge 1 · Open/);
      await click("bill");
      assert.match(dialog.innerHTML, /Check a bill/);
      await click("close");
    }
    if (key === "quotes") assert.match(root.innerHTML, /Review dates/);
    await click("reset");
    assert.match(dialog.innerHTML, /Exit example\?/);
    await click("close");
    assert.match(root.innerHTML, expected);
    await click("reset");
    await submit();
    assert.equal(dialog.open, false);
    assert.equal(dialog.innerHTML, "");
    assert.equal(printer.innerHTML, "");
    assert.ok(!root.innerHTML.includes("Fictional example"));
    observations.push(key);
  }
  assert.equal(files.length, 0);
  assert.equal(await window.send("beforeunload"), false);
  await click("contacts", "es");
  const spanish = document.querySelector("#truck-help");
  assert.equal(spanish.open, true);
  assert.match(spanish.innerHTML, /pagar|dinero/);
  observations.push("es");
  const basic = E.example("2032-02-17");
  assert.equal(basic.profile.pickupOn, "2032-02-29");
  const exported = E.calendar(basic, new Date("2032-02-17T17:30:00Z"));
  const ids = Array.from(exported.matchAll(/^UID:([^\r\n@]+)@homer\.invalid\r?$/gm), (m) => m[1]);
  assert.equal(ids.length, 18);
  assert.ok(ids.every((id) => E.ID.test(id)));
  assert.equal(new Set(ids).size, ids.length);
  assert.match(
    exported,
    /DTSTART;VALUE=DATE:20320228\r\nDTEND;VALUE=DATE:20320229\r\nSUMMARY:Elevator at pickup\r\n/,
  );
  assert.match(
    exported,
    /DTSTART;VALUE=DATE:20320229\r\nDTEND;VALUE=DATE:20320301\r\nSUMMARY:Check load at pickup\r\n/,
  );
  assert.ok(!exported.includes("Bellevue"));
  observations.push(`calendar ${ids.length}`);
  inventoryCases();
  observations.push("photo 4 | paper 6 | edited list 6 | copied 4");
  assert.equal(E.shiftDay("2026-03-08", 1), "2026-03-09");
  assert.equal(E.shiftDay("2026-11-01", 1), "2026-11-02");
  assert.equal(E.shiftDay("2032-02-29", 1), "2032-03-01");
  const local = new Date("2024-01-15T12:00:00Z");
  const offset = local.getTimezoneOffset();
  const nextDate = E.dayLocal(local);
  assert.equal(nextDate, offset === -840 ? "2024-01-16" : "2024-01-15");

  // Two imported moves can have the same total and pending count.
  // The first difference here is beyond the short list of numbers.
  const ledger = E.blank();
  const instant = new Date("2027-02-05T17:30:00Z");
  for (let n = 0; n < 18; n++)
    ledger.entries.push(
      E.make(
        {
          kind: "extra_requested",
          amount: { amountCents: 240000, currency: "USD" },
          reason: "Practice fee",
          offerId: null,
        },
        instant,
      ),
    );
  const stopped = (index) =>
    E.update(ledger, (next) => {
      next.updates.push(
        E.make(
          {
            entryId: next.entries[index].id,
            state: "resolved",
            remedy: "Private call",
            amount: null,
          },
          instant,
        ),
      );
    });
  const earlier = stopped(13);
  const later = stopped(15);
  const spanishCopy = U.content(FileView.comparison(earlier, later, "es"));
  assert.match(spanishCopy, /Cargo 14 · Resuelto · \$2,400\.00/);
  assert.match(spanishCopy, /Cargo 14 · Pendiente · \$2,400\.00/);
  assert.ok(!spanishCopy.includes("Private call"));
  const withStatus = U.content(P.paper(earlier, "money", { requestStatus: true }));
  const without = U.content(P.paper(earlier, "money", {}));
  assert.match(withStatus, /Charge 14 · Resolved/);
  assert.match(without, /Request status omitted/);
  assert.ok(!without.includes("· Resolved"));
  assert.ok(!(withStatus + without).includes("Private call"));
  observations.push("charge 14");
  const questions = JSON.parse(globalThis.exampleQuestions);
  // Query the same embedded search with the native and Node examples.
  // Their input and expected destinations stay outside the delivered page.
  let lookups = 0;
  for (const groups of Object.values(questions)) {
    for (const [expected, rows] of Object.entries(groups)) {
      for (const text of rows) {
        lookups++;
        const choices = HelpMatch.find(text).choices;
        if (expected === "routine") {
          assert.ok(!choices.some((row) => row.safety));
          continue;
        }
        const first = choices[0];
        assert.ok(first, text);
        assert.equal(first.safety ? "safety" : (first.concern ?? first.key), expected, text);
      }
    }
  }
  assert.equal(lookups, 439);
  for (const [i, lang] of ["en", "es"].entries()) {
    const office = U.content(Verify.sheet(undefined, lang, 0).body);
    assert.ok(office.includes(Identity.words.signs[i]));
    assert.ok(office.includes(Identity.words.priceAsk[i]));
    assert.ok(office.includes(Identity.sites.federalFlags));
  }
  observations.push(`help ${lookups}`);
  observations.push(`offset ${offset}`);
  observations.push("dates");
  return observations.join(" | ");
}

function check(args) {
  if (args.length && !(args.length === 2 && args[0] === "--compare" && args[1]))
    throw new Error("Usage: node scripts/check-guide-engine.mjs [--compare GUIDE_HTML]");
  const page = build();
  if (args.length && !readFileSync(args[1]).equals(Buffer.from(page))) {
    throw new Error("The selected page differs from the local build");
  }
  const scripts = [...page.matchAll(/<script>([\s\S]+?)<\/script>/g)];
  if (scripts.length !== 1) throw new Error("Expected one inline guide script");
  const source = scripts[0][1];
  // Only trusted functions defined here or in the guide tests. The child
  // process receives plain strings and has no link to the Node VM.
  const functions = [
    surface,
    fileControls,
    paperControls,
    guide,
    prepare,
    inventoryCases,
    cases,
  ].map((f) => f.toString());
  const harness = [
    '"use strict";',
    ...functions,
    "prepare();",
    'globalThis.outcome = "pending";',
    'cases().then((data) => { globalThis.outcome = "OK " + data; },',
    '  (e) => { globalThis.outcome = "FAIL " + String(e) + "\\n" + e.stack; });',
  ].join("\n");
  const questions = readFileSync(
    new URL("../schemas/vectors/before-hiring.json", import.meta.url),
    "utf8",
  );
  const input = JSON.stringify({ source, harness, questions });
  const directory = mkdtempSync(join(tmpdir(), "homer-engine-"));
  try {
    const command = join(directory, "CheckGuide");
    const swift = fileURLToPath(new URL("./GuideEngineCheck.swift", import.meta.url));
    execFileSync("swiftc", ["-j", "1", "-swift-version", "6", swift, "-o", command], {
      stdio: "inherit",
    });
    console.log("Checking", Buffer.byteLength(source), "inline script bytes in JavaScriptCore.");
    for (const zone of [
      "America/Los_Angeles",
      "America/New_York",
      "Pacific/Honolulu",
      "Pacific/Kiritimati",
    ]) {
      execFileSync(command, [], {
        input,
        env: { ...process.env, TZ: zone },
        stdio: ["pipe", "inherit", "inherit"],
      });
    }
  } finally {
    rmSync(directory, { recursive: true, force: true });
  }
  console.log("Four time zones passed. Still check layout, downloads and input in real browsers.");
}

try {
  check(process.argv.slice(2));
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
}
