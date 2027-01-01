import assert from "node:assert/strict";
import test from "node:test";
import { Script } from "node:vm";
import { guide } from "./guide-runtime.mjs";

const engine = (app) => new Script("E").runInContext(app.ctx);
const day = "2032-02-17";

test("the shipped guide gives local records and calendar entries fresh IDs without randomUUID", async () => {
  let request = 0;
  const source = {
    getRandomValues(bytes) {
      assert.equal(this, source);
      assert.equal(bytes.length, 16);
      // Count the calls. The fixed version and variant bits must not depend
      // on whether the original bytes there were zero or all ones.
      bytes.fill(request % 2 === 0 ? 0 : 255);
      bytes[15] = ++request;
      return bytes;
    },
  };
  const app = guide({ crypto: source });
  const E = engine(app);
  assert.equal(E.make({}).id, "00000000-0000-4000-8000-000000000001");
  assert.equal(E.make({}).id, "ffffffff-ffff-4fff-bfff-ffffffffff02");
  const plan = E.example(day);
  const restored = E.parseBook(E.serialize(plan));
  const before = request;
  const calendar = E.calendar(restored, new Date("2032-02-17T17:00:00Z"));
  const ids = Array.from(calendar.matchAll(/^UID:(.*)@homer\.invalid\r?$/gm), (row) => row[1]);
  assert.ok(ids.length > 1);
  assert.ok(ids.every((id) => E.ID.test(id)));
  assert.equal(new Set(ids).size, ids.length);
  assert.equal(request, before + ids.length);
  assert.equal(E.serialize(restored), E.serialize(plan));

  await app.click("example");
  await app.click("tryMove", "quotes");
  assert.match(app.root.innerHTML, /Reserve the freight elevator/);
  await app.click("save");
  assert.match(app.dialog.innerHTML, /Web Crypto/);
  assert.doesNotMatch(app.dialog.innerHTML, /type="password"/);
  assert.equal(app.files.length, 0);
});

test("native record IDs take precedence, including in the distributed file", () => {
  const id = "01020304-0506-4708-890a-0b0c0d0e0f10";
  const source = {
    randomUUID() {
      assert.equal(this, source);
      return id;
    },
    getRandomValues() {
      assert.fail("Only request bytes when the native UUID method is absent");
    },
  };
  assert.equal(engine(guide({ crypto: source })).make({}).id, id);
});

test("without a working ID source the guide stays open, offers help and leaves the setup alone", async () => {
  function refused() {
    throw new Error("private host details");
  }
  for (const crypto of [null, {}, { getRandomValues: refused }, { randomUUID: refused }]) {
    const app = guide({ crypto });
    const initial = app.root.innerHTML;
    await app.click("example");
    await app.click("tryMove", "quotes");
    assert.equal(app.dialog.open, true);
    assert.match(app.error.textContent, /browser.*record.*worksheet/);
    assert.doesNotMatch(app.error.textContent, /crypto|UUID|function|private host details/i);
    assert.equal(app.root.innerHTML, initial);
    assert.equal(app.files.length, 0);
    await app.click("close");
    assert.equal(app.dialog.open, false);
    assert.equal(await app.window.send("beforeunload"), false);
    await app.click("example");
    await app.click("tryMove", "bids");
    assert.match(app.dialog.innerHTML, /disputed the offer or payee/);
  }
});

test("a refused ID leaves a price request editable, then a retry saves it once", async () => {
  let available = false;
  const app = guide({
    crypto: {
      getRandomValues(bytes) {
        if (!available) throw new Error("Private device error");
        return globalThis.crypto.getRandomValues(bytes);
      },
    },
  });
  const { root, dialog, click, files, error, document, crewForm } = app;
  const before = root.innerHTML;
  await click("quickCharge");
  const request = {
    kind: "extra_requested",
    amount: "591.27",
    reason: "Extra flight",
    time: "2028-02-29T10:11",
  };
  crewForm.values = { ...request };
  await document.send("submit", crewForm);
  assert.equal(dialog.open, true);
  assert.match(error.textContent, /browser.*record/);
  assert.doesNotMatch(error.textContent, /Private device error/);
  assert.equal(root.innerHTML, before);
  assert.deepEqual(crewForm.values, request);
  assert.equal(files.length, 0);

  available = true;
  await document.send("submit", crewForm);
  assert.equal(dialog.open, false, error.textContent);
  await click("save");
  await click("plainCopy");
  await app.submit();
  assert.equal(files.length, 1);
  const saved = engine(app).parseBook(await files[0].text());
  assert.equal(saved.entries.length, 1);
  assert.equal(saved.entries[0].kind, "extra_requested");
  assert.equal(saved.entries[0].amount.amountCents, 59127);
  assert.equal(saved.entries[0].reason, request.reason);
});

test("a failure on the second calendar ID cannot download part of a plan", async () => {
  const provider = { randomUUID: () => globalThis.crypto.randomUUID() };
  const { dialog, files, document, click, error, root, crewForm } = guide({ crypto: provider });
  await click("tryMove", "quotes");
  const plan = root.innerHTML;
  let attempts = 0;
  provider.randomUUID = () => {
    if (++attempts === 2) throw new Error("Calendar device detail");
    return globalThis.crypto.randomUUID();
  };
  await click("calendar");
  const listed = Number(dialog.innerHTML.match(/(\d+) reminders in this file/)?.[1]);
  assert.ok(listed > 2);
  await document.send("submit", crewForm);
  assert.equal(attempts, 2);
  assert.equal(dialog.open, true);
  assert.match(error.textContent, /browser.*reminder/);
  assert.equal(files.length, 0);
  assert.equal(root.innerHTML, plan);
  await document.send("submit", crewForm);
  assert.equal(dialog.open, false, error.textContent);
  assert.equal(files.length, 1);
  assert.equal(files[0].name, "Homer-calendar.ics");
  const ids = (await files[0].text()).match(/^UID:.*@homer\.invalid\r?$/gm);
  assert.equal(ids.length, listed);
  assert.equal(new Set(ids).size, listed);
  assert.equal(attempts, 2 + listed);
});
