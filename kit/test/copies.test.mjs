import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as Copies from "../src/copies.mjs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as Locked from "../src/locked.mjs";
import * as U from "../src/ui.mjs";
import { guide, show } from "./helpers.mjs";

const sample = "Practice only 🌲 · Mudanza del café";
const page = (view) => U.content(F.sheet(view));
const requested = (session, book, step) => {
  let saved;
  const choice = session.request(book, step, (name, data, type) => {
    assert.equal(saved, undefined);
    assert.equal(type, "application/json");
    assert.match(name, /^Homer-(example-)?(protected|plain)\.json$/);
    assert.ok(!name.includes(book.profile.fromCity));
    assert.ok(!new TextDecoder().decode(data).includes(sample));
    saved = new File([data], name, { type });
    // The writer doesn't retain a reference to the verification bytes.
    data.fill(0);
  });
  assert.equal(choice.copy, "check");
  assert.match(page(choice), /Choose downloaded file/);
  assert.match(page(choice), /keep this tab open/);
  assert.equal(session.pending(book), true);
  return saved;
};
const cent = (book, change) =>
  E.update(book, (n) => {
    n.offers[0].terms.total.amountCents += change;
  });

test("a plain download is an explicit second choice, even when protection is unavailable", () => {
  const book = guide();
  for (const available of [true, false]) {
    const save = Copies.save(book, false, available);
    const markup = page(save);
    assert.match(markup, /Save without a password/);
    assert.match(markup, /inventory.*payments/);
    assert.doesNotMatch(markup, /Download plain JSON/);
    assert.equal(save.copy, available ? "protect" : "unavailable");
    assert.equal(markup.match(/type="password"/g)?.length ?? 0, available ? 2 : 0);
    assert.ok(!markup.includes("maxlength"));
    if (available) {
      assert.match(markup, /no password recovery/);
      assert.match(markup, /autocomplete="new-password"/);
    } else {
      assert.doesNotMatch(markup, /type="submit"/);
      assert.match(markup, /Web Crypto/);
      assert.throws(() => Copies.unlock({}, false), /Web Crypto/);
    }
    const session = new Copies.Session();
    assert.throws(() => session.request(book, save, () => assert.fail()), /Choose how/);
    assert.equal(session.pending(book), false);
  }
  const plain = Copies.plain(book);
  assert.match(page(plain), /Anyone with this file can read/);
  assert.match(page(plain), /Download plain JSON/);
  assert.throws(
    () =>
      new Copies.Session().request(book, plain, () => {
        throw new Error("blocked");
      }),
    /blocked/,
  );
});

test("a plain file must match every byte of this download and the same move revision", async () => {
  const session = new Copies.Session();
  const book = guide();
  const step = Copies.plain(book);
  const old = requested(session, book, step);
  assert.equal(session.protectedCopy(book), false);
  assert.equal(await old.text(), E.serialize(book));
  assert.throws(() => session.request(book, step, () => assert.fail()), /Choose how/);
  const updated = cent(book, 1);
  const reversed = cent(updated, -1);
  assert.equal(E.serialize(book), E.serialize(reversed));
  assert.throws(() => {
    book.offers[0].terms.total.amountCents++;
  }, TypeError);
  assert.equal(session.pending(updated), false);
  assert.equal(session.pending(reversed), false);
  assert.throws(() => session.protectedCopy(reversed), /Save this version/);
  await assert.rejects(session.verify(reversed, old), /doesn’t match/);
  const latest = requested(session, updated, Copies.plain(updated));
  assert.equal(old.size, latest.size);
  assert.equal(old.name, latest.name);
  await assert.rejects(session.verify(updated, old), /doesn’t match/);
  await assert.rejects(session.verify(updated, null), /doesn’t match/);
  await assert.rejects(
    session.verify(updated, {
      size: old.size,
      async arrayBuffer() {
        throw new Error(sample);
      },
    }),
    /Couldn’t read/,
  );
  await assert.rejects(
    session.verify(updated, new File([await latest.text(), "\n"], latest.name)),
    /doesn’t match/,
  );
  assert.ok(session.pending(updated));
  assert.match(page(Copies.save(updated, true)), /Check last download/);
  const result = await session.verify(updated, latest);
  assert.equal(result.copy, "verified");
  assert.match(page(result), /readable without a password/);
  assert.equal(
    (await session.verify(updated, new File([latest], "different-name.json"))).copy,
    "verified",
  );
  session.clear();
  assert.equal(session.pending(updated), false);
  assert.ok(show(cent(updated, 2), "plan").includes("Seattle"));
});

test("a protected download binds the prepared bytes to the chosen revision and avoids exposing them on screen", async () => {
  const session = new Copies.Session();
  const book = guide();
  const step = await session.run(() => Copies.prepare(book, sample, sample));
  assert.match(page(step), /Download protected copy/);
  assert.match(page(step), /Only this download is protected/);
  assert.ok(!Object.hasOwn(step, "bytes"));
  assert.equal(session.pending(book), false);
  assert.throws(() => session.request(cent(book, 1), step, () => assert.fail()), /Choose how/);
  assert.throws(() => session.request(book, { ...step }, () => assert.fail()), /Choose how/);
  const old = requested(session, book, step);
  const latest = requested(session, book, await Copies.prepare(book, sample, sample));
  assert.equal(old.name, "Homer-protected.json");
  assert.equal(old.size, latest.size);
  assert.equal(session.protectedCopy(book), true);
  const data = await latest.text();
  assert.doesNotMatch(data, /Bellevue|Sample broker|2027-01-08/);
  const input = Locked.inspect(await latest.arrayBuffer());
  const unlock = page(Copies.unlock(input));
  assert.match(unlock, /autocomplete="current-password"/);
  assert.ok(!unlock.includes(JSON.parse(data).sealed));
  assert.ok(!page(step).includes(sample));
  assert.equal(E.serialize(await Locked.unlock(input, sample)), E.serialize(book));
  await assert.rejects(session.verify(book, old), /doesn’t match/);
  const result = await session.verify(book, latest);
  assert.equal(result.copy, "verified");
  assert.match(page(result), /can’t recover or confirm/);
  session.clear();
  await assert.rejects(session.verify(book, latest), /doesn’t match/);
});

test("canceling, clearing or replacing an operation discards every late result and error", async () => {
  const book = guide();
  const session = new Copies.Session();
  for (const failure of [true, false]) {
    const late = Promise.withResolvers();
    const stale = session.run(() => late.promise);
    assert.equal(session.busy, true);
    assert.equal(await session.run(() => assert.fail()), null);
    session.cancel();
    const current = Promise.withResolvers();
    const busy = session.run(() => current.promise);
    if (failure) late.reject(new Error("late failure"));
    else late.resolve("old");
    assert.equal(await stale, null);
    assert.ok(session.busy);
    current.resolve("new");
    assert.equal(await busy, "new");
    assert.ok(!session.busy);
  }
  const protection = session.run(() => Copies.prepare(book, sample, sample));
  session.cancel();
  assert.equal(await protection, null);
  assert.equal(session.pending(book), false);
  const file = requested(session, book, Copies.plain(book));
  const late = Promise.withResolvers();
  const verify = session.verify(book, { size: file.size, arrayBuffer: () => late.promise });
  assert.ok(session.busy);
  assert.equal(await session.verify(book, file), null);
  session.clear();
  late.resolve(await file.arrayBuffer());
  assert.equal(await verify, null);
  assert.ok(!session.pending(book));
  await assert.rejects(
    session.run(() => Copies.prepare(book, sample, `${sample}!`)),
    /don’t match/,
  );
  assert.ok(!session.pending(book));
});

test("secrets are cleared for each attempt, with static output for emergency help and the browser print command", () => {
  for (const creating of [true, false]) {
    const fields = { copyPass: { value: sample }, city: { value: "Seattle" } };
    if (creating) fields.copyAgain = { value: sample };
    const form = { querySelector: (sel) => fields[sel.slice(1)] };
    assert.deepEqual(Copies.takePassword(form), [sample, creating ? sample : ""]);
    assert.equal(fields.city.value, "Seattle");
    assert.deepEqual(Copies.takePassword(form), ["", ""]);
  }
  const print = U.content(Copies.publicPrint());
  assert.match(print, /close the dialog/);
  assert.doesNotMatch(print, /Seattle|password|<input|<form/);
  assert.match(U.content(Copies.reminder()), /Check last download/);
  for (const step of [
    Copies.save(guide()),
    Copies.plain(guide()),
    Copies.check(true),
    Copies.unlock({}),
    Copies.verified(true),
  ]) {
    assert.match(page(step), /data-act="contacts"/);
    assert.doesNotMatch(page(step), /<form|type="submit"|name="copy(?:Pass|Again)"/);
    assert.doesNotMatch(page(step), /Practice only|Sample broker|2027-01-08|Bellevue/);
  }
  const app = readFileSync(new URL("../src/app.mjs", import.meta.url), "utf8");
  assert.match(app, /if \(view\?\.copy\) U\.mount\(printer, Copies\.publicPrint\(\)\)/);
  assert.match(
    app,
    /if \(document\.hidden\) \{\s*forgetPassword\(\);\s*urgent\.clearText\(\);\s*\}/,
  );
  assert.match(app, /case "contacts":\s*forgetPassword\(\)/);
  assert.match(app, /if \(view\.copy\) return;\s*const fd = new FormData/);
  assert.match(
    app,
    /if \(!result \|\| view !== previous \|\| book !== current\) return;\s*copies\.clear\(\);\s*dirty = false/,
  );
});
