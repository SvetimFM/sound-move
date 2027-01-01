import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { destination, source } from "../make-mail.mjs";
import * as E from "../src/engine.mjs";
import * as Mail from "../src/mail.mjs";
import * as V from "../src/mailview.mjs";
import * as W from "../src/mailwords.mjs";
import * as P from "../src/pages.mjs";
import * as U from "../src/ui.mjs";
import { guide, reopen, show } from "./helpers.mjs";

const vectors = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/address-change.json", import.meta.url), "utf8"),
);
const screen = (s) => U.content(V.sheet(s).body);
const done = (b) => E.tasks(b).find((t) => t.key === "address")?.done;
const save = (b, s) => E.update(b, (n) => Mail.finish(n, b, s));
function mark(s, k, on = true) {
  assert.equal(Mail.visit(s, k), true);
  assert.ok(Mail.mark(s, k, on));
}
function privateVisit(s) {
  Mail.visit(s, "post");
  Mail.answer(s, "household", "stay");
  Mail.answer(s, "duration", "short");
  Mail.visit(s, "records");
  Mail.answer(s, "licensing", "arriving");
  Mail.visit(s, "senders");
  Mail.tick(s, "coverage", true);
  Mail.tick(s, "publicMail", true);
  Mail.visit(s, "safety");
  Mail.visit(s, "language");
  Mail.visit(s, "back");
  Mail.visit(s, "concern");
  Mail.visit(s, "back");
}
test("B1441–1449 • official choices work before setup and the only entered values are predefined", () => {
  for (const lang of ["en", "es"]) {
    const t = W.text(lang);
    const s = Mail.start(null, lang);
    assert.deepEqual(s.answers, { household: "", duration: "", licensing: "" });
    assert.ok(screen(s).includes(t.notice));
    assert.ok(screen(s).indexOf(t.safety) < screen(s).indexOf("https://"));
    assert.ok(screen(s).indexOf(t.online) < screen(s).indexOf(W.links.forwardSite));
    assert.doesNotMatch(
      screen(s),
      /<form|textarea|contenteditable|type="submit"|id="mail-save"| checked|\$1\.[0-9]/,
    );
    assert.match(screen(s), /usps\.com/);
    assert.ok(screen(s).includes(t.cost));
    assert.match(t.timing, /7.+10/);
    assert.ok(screen(s).includes(t.changed));
    assert.ok(screen(s).includes(t.already));
    assert.ok(screen(s).includes(t.temporaryOnly));
    privateVisit(s);
    assert.equal(s.lang, lang === "es" ? "en" : "es");
    assert.ok(s.ticked.has("coverage"));
    assert.ok(s.ticked.has("publicMail"));
    assert.equal(s.marks.size, 0);
    assert.equal(Mail.changed(s), false);
    assert.equal(Mail.canSave(s), false);
    assert.equal(Mail.mark(s, "records", true), false);
    mark(s, "senders");
    assert.equal(Mail.canSave(s), false);
    assert.throws(() => Mail.finish(null, null, s));
    assert.equal(Mail.start(null, lang).ticked.size, 0);
  }
});
test("B1447–1454 • everyone, duration and state guidance use the shared questions without consulting the route", () => {
  assert.deepEqual(Mail.choices.household, vectors.households);
  assert.deepEqual(Mail.choices.duration, vectors.stays);
  assert.deepEqual(Mail.choices.licensing, vectors.licenses);
  for (const lang of ["en", "es"]) {
    const t = W.text(lang);
    const b = guide();
    for (const key of Object.keys(Mail.choices)) {
      const s = Mail.start(b, lang);
      assert.equal(Mail.guidance(s, key), null);
      const group = key === "licensing" ? "records" : "post";
      Mail.visit(s, group);
      for (const [item, answer] of Object.entries(Mail.choices[key])) {
        assert.equal(Mail.answer(s, key, item), true);
        assert.equal(Mail.guidance(s, key), answer);
        assert.ok(t[answer].length > 25);
        const markup = screen(s);
        assert.ok(markup.includes(`id="mail-answer-${key}-${item}" >`), item);
        if (key === "licensing") {
          const days = vectors.timing[item];
          if (days === null) assert.doesNotMatch(t[answer], /10|30/);
          else assert.ok(t[answer].includes(String(days)));
          assert.equal(markup.includes(W.links.carSite), !!days);
          assert.equal(markup.includes(W.links.arrivingSite), days === 30);
          assert.equal(markup.includes(W.links.licenseSite), days === 10);
          for (const local of ["countyTax", "countyVote"])
            assert.ok(markup.includes(W.links[local]));
        }
      }
      assert.ok(Mail.answer(s, key, ""));
      assert.equal(Mail.guidance(s, key), null);
      for (const x of ["other/address", "constructor", "__proto__", "registrant"])
        assert.equal(Mail.answer(s, key, x), false);
      assert.equal(Mail.changed(s), false);
    }
    const s = Mail.start(b, lang);
    assert.equal(Mail.answer(s, "licensing", "current"), false);
    assert.equal(Mail.tick(s, "coverage", true), false);
    assert.equal(Mail.answer(s, "constructor", "test"), false);
    assert.equal(Mail.visit(s, "unknown"), false);
    Mail.visit(s, "senders");
    assert.equal(Mail.tick(s, "<script>", true), false);
    for (const k of W.lists.senders) assert.equal(Mail.tick(s, k, true), true);
    assert.equal(s.ticked.size, 8);
    assert.equal(Mail.canSave(s), false);
    Mail.tick(s, "coverage", false);
    assert.equal(s.ticked.size, 7);
    assert.equal(screen(s).includes(W.links.forwardSite), false);
  }
});
test("B1444–1446, B1455–1458 • immediate independent help works offline and a return still has the original answers", () => {
  for (const lang of ["en", "es"]) {
    const s = Mail.start(guide(), lang);
    const t = W.text(lang);
    mark(s, "post");
    Mail.answer(s, "household", "stay");
    const before = screen(s);
    for (const kind of ["concern", "safety"]) {
      assert.ok(before.includes(`data-id="${kind}"`));
      assert.ok(Mail.visit(s, kind));
      const markup = screen(s);
      assert.doesNotMatch(
        markup,
        /mail-save|data-review|<form|<input|textarea|<a [^>]*tel:|id="mail-mark| checked|2027|Seattle|Bellevue/,
      );
      assert.ok(markup.includes(t.leaving));
      assert.equal(Mail.canSave(s), false);
      assert.equal(Mail.mark(s, "post", false), false);
      assert.equal(Mail.answer(s, "household", "single"), false);
      if (kind === "concern") {
        assert.match(markup, /1-800-275-8777/);
        assert.match(markup, /1-877-876-2455/);
        for (const ref of [
          "manageSite",
          "chargeHelp",
          "inspectors",
          "postContact",
          "postalWarning",
        ])
          assert.ok(markup.includes(W.links[ref]));
        assert.ok(markup.includes(t.issuer));
      } else {
        assert.match(markup, /1-800-822-1065/);
        assert.match(markup, /360-753-2972/);
        assert.match(markup, /PMB/);
        for (const ref of ["acpSite", "acpMove", "acpGuide"])
          assert.ok(markup.includes(W.links[ref]));
        assert.ok(!markup.includes(W.links.forwardSite));
      }
      assert.ok(Mail.visit(s, "back"));
      assert.equal(screen(s), before);
    }
    let prompts = 0;
    assert.equal(
      V.permitClose(s, (msg) => {
        prompts++;
        assert.equal(msg, t.confirmExit);
        return false;
      }),
      false,
    );
    assert.equal(prompts, 1);
    mark(s, "post", false);
    assert.equal(
      V.permitClose(s, () => {
        throw Error("unexpected confirmation");
      }),
      true,
    );
  }
});
test("B1459–1463 • save any combination and remove a single review with no other move edits", () => {
  for (const start of vectors.progress)
    for (const end of vectors.progress) {
      const b = guide();
      if (start.length) b.mail = start;
      if (start.length === 3) b.done.push("address");
      const copy = reopen(b),
        s = Mail.start(copy, "en");
      assert.equal(s.step, vectors.groups.find((k) => !start.includes(k)) ?? "post");
      assert.deepEqual([...s.marks], start);
      assert.equal(s.ticked.size, 0);
      assert.equal(Mail.canSave(s), false);
      privateVisit(s);
      for (const k of [...vectors.groups].reverse()) mark(s, k, end.includes(k));
      assert.equal(Mail.changed(s), start !== end);
      if (start === end) {
        assert.throws(() => save(copy, s));
        continue;
      }
      const saved = reopen(save(copy, s));
      assert.equal(done(saved), end.length === 3);
      assert.equal(E.calendar(saved).includes("Update mailing address"), end.length !== 3);
      const expected = structuredClone(b);
      expected.done = expected.done.filter((k) => k !== "address");
      if (end.length) expected.mail = end;
      else delete expected.mail;
      if (end.length === 3) expected.done.push("address");
      assert.deepEqual(saved, expected);
      assert.equal(s.ticked.size, 2);
      const fresh = Mail.start(saved);
      assert.deepEqual([...fresh.marks], end);
      assert.equal(fresh.ticked.size, 0);
      assert.equal(fresh.lang, "en");
      assert.equal(fresh.help, "");
      assert.deepEqual(fresh.answers, { household: "", duration: "", licensing: "" });
      if (end.length) {
        const label = `${end.length} of 3 reviewed`;
        assert.ok(show(saved, "plan").includes(label));
        assert.ok(U.content(P.openPreview(saved, false, false)).includes(label));
      }
      assert.throws(() => save(saved, s));
    }
});
test("B1462–1469 • an earlier check, a different household and a stale edit cannot masquerade as progress", () => {
  const b = guide();
  const s = Mail.start(b);
  mark(s, "post");
  const cycle = (input, step, on = true) => {
    const r = Mail.start(input);
    mark(r, step, on);
    return save(input, r);
  };
  const earlier = E.update(b, (n) => E.setAddressTask(n, true));
  const legacy = Mail.start(earlier);
  assert.equal(legacy.mode, "manual");
  assert.equal(legacy.marks.size, 0);
  assert.equal(Mail.mark(legacy, "post", true), false);
  assert.equal(Mail.canSave(legacy), false);
  assert.doesNotMatch(screen(legacy), /data-review|id="mail-save"|<input[^>]+ checked/);
  const cleared = E.update(earlier, (n) => E.setAddressTask(n, false));
  const closed = E.update(b, (n) => {
    n.stage = "closed";
  });
  assert.equal(Mail.start(closed).mode, "closed");
  const retired = Mail.start(closed);
  assert.equal(Mail.mark(retired, "post", true), false);
  assert.doesNotMatch(screen(retired), /data-review|id="mail-save"/);
  const closedLegacy = E.update(earlier, (n) => {
    n.stage = "closed";
  });
  assert.doesNotMatch(
    screen(Mail.start(closedLegacy)),
    /data-review|id="mail-status-|id="mail-save"/,
  );
  const stored = cycle(b, "senders"),
    undone = cycle(stored, "senders", false);
  const old = E.update(b, (n) => {
    n.profile.fromCity = "Everett";
  });
  const later = E.update(b, (n) => {
    n.profile.deliveryOn = "2027-01-21";
  });
  const restored = E.update(later, (n) => {
    n.profile.deliveryOn = b.profile.deliveryOn;
  });
  const restoredStage = E.update(closed, (n) => {
    n.stage = b.stage;
  });
  for (const input of [
    earlier,
    cleared,
    stored,
    undone,
    closed,
    restoredStage,
    old,
    later,
    restored,
    reopen(b),
    guide(),
  ]) {
    const before = E.serialize(input);
    assert.throws(() => save(input, s));
    assert.equal(E.serialize(input), before);
  }
  assert.throws(() => Mail.finish(null, b, s));
  const same = E.update(b, (n) => {
    n.items[0].label = "Another item";
  });
  assert.deepEqual(save(same, s).mail, ["post"]);
  s.marks.add("medical");
  assert.throws(() => save(b, s));
  assert.ok(!b.mail);
});
test("B1470, B1475 • a language produces blank pages with no household or interactive data", () => {
  for (const lang of ["en", "es"]) {
    const plain = U.content(V.paper(lang));
    const t = W.text(lang);
    assert.equal((plain.match(/<li>/g) ?? []).length, 16);
    assert.equal(plain.split(t.paperNotes).length - 1, 2);
    assert.equal(plain.split('class="night-lines"').length - 1, 3);
    for (const k of Object.values(W.lists).flat()) assert.ok(plain.includes(t[k]));
    assert.match(plain, /1-800-275-8777/);
    assert.match(plain, /managemymove\.usps\.com/);
    assert.doesNotMatch(
      plain,
      /https:|<input|<form|<a |data-act|value=|[0-9a-f]{8}-|Seattle|2027|PMB|ACP/,
    );
  }
});
test("B1458, B1480–81 • identical native text and fixed online destinations reached without private parameters", () => {
  assert.equal(readFileSync(destination, "utf8"), source());
  const hosts = new Set([
    "www.usps.com",
    "faq.usps.com",
    "managemymove.usps.com",
    "www.uspis.gov",
    "www.usa.gov",
    "consumer.ftc.gov",
    "www.sos.wa.gov",
    "dol.wa.gov",
    "kingcounty.gov",
  ]);
  const used = new Set();
  for (const lang of ["en", "es"]) {
    const s = Mail.start(guide(), lang);
    for (const k of [
      "concern",
      "back",
      "safety",
      "back",
      "post",
      "senders",
      "current",
      "arriving",
      "other",
    ]) {
      if (Object.hasOwn(Mail.choices.licensing, k)) {
        Mail.visit(s, "records");
        Mail.answer(s, "licensing", k);
      } else Mail.visit(s, k);
      const html = screen(s);
      for (const [anchor, link] of html.matchAll(/<a [^>]*href="([^"]+)"[^>]*>/g)) {
        const u = new URL(link);
        assert.equal(u.protocol, "https:");
        assert.ok(hosts.has(u.hostname));
        assert.equal(u.port + u.username + u.password + u.search + u.hash, "");
        assert.ok(Object.values(W.links).includes(link));
        assert.match(
          anchor,
          /target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer"/,
        );
        used.add(link);
      }
      const ids = Array.from(html.matchAll(/\sid="([^"]+)"/g), (match) => match[1]);
      assert.equal(new Set(ids).size, ids.length);
      assert.doesNotMatch(html, /undefined|<textarea|<form|<iframe|<script|<img| type="text"/);
    }
  }
  assert.deepEqual(used, new Set(Object.values(W.links)));
});
