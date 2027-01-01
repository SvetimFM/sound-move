// Exercise the actual inline script with controlled file selections.
// No browser, live file picker or recipient is simulated by the result.
import assert from "node:assert/strict";
import { createHash, webcrypto } from "node:crypto";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { runInNewContext } from "node:vm";
import { audiences, build } from "./pilot/handoff.mjs";

function sha(bytes, encoding = "hex") {
  return createHash("sha256").update(bytes).digest(encoding);
}
// With one argument, run this suite against the freshly built packet
// and all three of its portable files in place of the synthetic bytes.
const root = process.argv[2];
const samples = Object.entries(audiences).map(([key, spec]) => {
  const path = key === "guide" ? ["Seattle - offers", spec.name] : [spec.name];
  const bytes = root
    ? readFileSync(join(root, "pilot", ...path))
    : Buffer.from(`test data for ${key}`);
  const blob = new Blob([bytes]);
  return {
    key,
    name: spec.name,
    bytes,
    info: { name: spec.name, size: blob.size, sha256: sha(bytes) },
    file: { name: spec.name, size: blob.size, arrayBuffer: () => blob.arrayBuffer() },
  };
});
const entries = samples.map((r) => r.info);
const html = root
  ? readFileSync(join(root, "pilot/Owner/Check a ZIP.html"), "utf8")
  : build(entries);
const inline = html.match(/<script>([\s\S]*?)<\/script>/)[1];

function session(crypto = webcrypto) {
  function element() {
    return {
      value: "",
      textContent: "",
      dataset: {},
      events: new Map(),
      clicks: 0,
      addEventListener(event, callback) {
        this.events.set(event, callback);
      },
      click() {
        this.clicks += 1;
        return this.events.get("click")?.();
      },
      focus() {
        this.focused = true;
      },
      send(event) {
        return this.events.get(event)();
      },
    };
  }
  const ui = Object.fromEntries(
    [...html.matchAll(/\sid="([^"]+)"/g)].map(([, id]) => [id, element()]),
  );
  const window = Object.assign(element(), { crypto });
  const document = {
    getElementById(id) {
      assert.ok(ui[id], id);
      return ui[id];
    },
  };
  runInNewContext(inline, { document, window }, { timeout: 1500 });
  const choose = (key) => {
    ui.audience.value = key;
    ui.audience.send("input");
    ui.audience.send("change");
  };
  const select = (...files) => {
    ui.file.files = files;
    ui.file.value = "masked";
    return ui.file.send("change");
  };
  const check = (...files) => {
    ui.pick.click();
    return select(...files);
  };
  const state = () => ui.result.dataset.state;
  return { ui, window, choose, check, state, select };
}

test("the owner page has exactly three checked references and no upload, storage or link", () => {
  assert.equal(html, build(entries));
  assert.equal(html, build([...entries].reverse()));
  for (const content of [inline, html.match(/<style>([\s\S]*?)<\/style>/)[1]])
    assert.ok(html.includes(`'sha256-${sha(content, "base64")}'`));
  assert.match(html, /default-src 'none'/);
  assert.match(html, /connect-src 'none'/);
  assert.doesNotMatch(
    html,
    /<form|<a |\b(?:src|href|action|ping)=|mailto:|\.bundle|mobileprovision|[\w.]+@\w+[.]/i,
  );
  assert.doesNotMatch(
    inline,
    /innerHTML|eval\(|fetch\(|XMLHttpRequest|localStorage|sessionStorage|cookie|navigator|location\.|writeText|clipboard|indexedDB|console\./i,
  );
  assert.equal([...html.matchAll(/<option value="[a-z]+"/g)].length, 3);
  assert.equal([...html.matchAll(/type="file"/g)].length, 1);
  assert.ok(html.includes('role="status" aria-live="polite" aria-atomic="true"'));
  assert.match(html, /<noscript>/);
});

test("the builder rejects omissions, extra metadata, duplicate hashes and unknown inputs", () => {
  const [a, b, c] = entries;
  for (const data of [
    [],
    [a, b],
    [a, b, b],
    [a, b, c, a],
    null,
    {},
    [b, c, { ...a, name: "Owner.zip" }],
    ...[
      { note: "private" },
      { sha256: b.sha256 },
      { size: 0 },
      { size: 2.5 },
      { size: 900000000 },
      { sha256: "x".repeat(64) },
      { sha256: "<script>" },
    ].map((fields) => [{ ...a, ...fields }, b, c]),
  ])
    assert.throws(() => build(data), /three checked/);
});

for (const { key, name, file, bytes } of samples) {
  test(`${key} · only an unchanged ZIP for the chosen audience can match`, async () => {
    const { ui, choose, state, check } = session();
    assert.equal(ui.pick.disabled, true);
    for (const bad of ["", "constructor", "__proto__", "owner"]) {
      choose(bad);
      ui.pick.click();
      assert.equal(ui.pick.disabled, true);
      assert.equal(ui.file.clicks, 0);
    }
    choose(key);
    assert.equal(ui.name.textContent, name);
    assert.equal(ui.expected.hidden, false);
    assert.equal(ui.pick.disabled, false);
    await check(file);
    assert.equal(state(), "match");
    assert.ok(ui.why.textContent.includes(name));
    assert.match(ui.why.textContent, /need permission/);
    assert.equal(ui.file.value, "");
    for (const other of samples.filter((x) => x.key !== key)) {
      await check(other.file);
      assert.equal(state(), "hold");
    }
    const changed = Buffer.from(bytes);
    changed[changed.length - 1] ^= 1;
    await check({ ...file, arrayBuffer: () => new Blob([changed]).arrayBuffer() });
    assert.equal(state(), "hold");
    assert.match(ui.status.textContent, /contents differ/);
    await check(file);
    ui.clear.click();
    assert.equal(state(), "idle");
    assert.equal(ui.audience.value, "");
    assert.equal(ui.audience.focused, true);
    assert.equal(ui.expected.hidden, true);
  });
}

test("private files and wrong sizes are rejected before any read, without showing their names", async () => {
  const { ui, choose, check, state, select } = session();
  const sample = samples[0];
  choose(sample.key);
  let calls = 0;
  for (const fields of [
    { name: "Private resident file.zip" },
    { name: "Homer - private review.zip" },
    { name: `${sample.name}.zip` },
    { size: 0 },
    { size: 1e10 },
    { size: sample.file.size + 1 },
  ]) {
    await check({
      ...sample.file,
      ...fields,
      arrayBuffer() {
        calls++;
      },
    });
    assert.equal(state(), "hold");
    assert.doesNotMatch(ui.why.textContent, /resident|private review|masked/);
  }
  assert.equal(calls, 0);
  await select(sample.file);
  assert.equal(state(), "idle");
  await check(sample.file, sample.file);
  assert.equal(state(), "idle");
  await check();
  assert.equal(state(), "idle");
  await check(sample.file);
  ui.pick.click();
  assert.notEqual(state(), "match");
  ui.file.send("cancel");
  assert.equal(state(), "idle");
});

test("safe fallback if selection, read or Web Crypto is unavailable", async () => {
  const { file, key } = samples[1];
  let reads = 0;
  const object = {
    ...file,
    arrayBuffer() {
      reads++;
      return file.arrayBuffer();
    },
  };
  for (const crypto of [
    null,
    {},
    {
      subtle: {
        digest() {
          throw new Error("private details");
        },
      },
    },
  ]) {
    const s = session(crypto);
    s.choose(key);
    await s.check(object);
    assert.equal(s.state(), "hold");
    assert.match(s.ui.why.textContent, /checksum/);
    assert.doesNotMatch(s.ui.why.textContent, /private details/);
  }
  assert.equal(reads, 1);
  for (const failed of [
    async () => {
      throw new Error("private details");
    },
    async () => new ArrayBuffer(1),
  ]) {
    const s = session();
    s.choose(key);
    await s.check({ ...file, arrayBuffer: failed });
    assert.equal(s.state(), "hold");
    assert.doesNotMatch(s.ui.why.textContent, /private details/);
  }
  const picker = session();
  picker.choose(key);
  picker.ui.file.click = () => {
    throw new Error("denied");
  };
  picker.ui.pick.click();
  assert.equal(picker.state(), "hold");
});

test("slow reads, failed reads, new recipients and newer selections cannot inherit a match", async () => {
  const [{ key, file }, other] = samples;
  for (const failing of [true, false]) {
    const s = session();
    s.choose(key);
    const slow = Promise.withResolvers();
    const first = s.check({ ...file, arrayBuffer: () => slow.promise });
    s.choose(other.key);
    await s.check(other.file);
    assert.equal(s.state(), "match");
    if (failing) slow.reject(new Error("private"));
    else slow.resolve(await file.arrayBuffer());
    await first;
    assert.ok(s.ui.why.textContent.includes(other.name));
    assert.equal(s.state(), "match");
  }
  for (const reset of ["pagehide", "pageshow", "beforeprint", "choice", "newer", "clear"]) {
    const digest = Promise.withResolvers();
    const started = Promise.withResolvers();
    const s = session({
      subtle: {
        digest() {
          started.resolve();
          return digest.promise;
        },
      },
    });
    s.choose(key);
    const first = s.check(file);
    await started.promise;
    if (reset === "choice") {
      s.choose(other.key);
      s.choose(key);
    } else if (reset === "newer") await s.check(other.file);
    else if (reset === "clear") s.ui.clear.click();
    else s.window.send(reset);
    digest.resolve(Buffer.from(samples[0].info.sha256, "hex"));
    await first;
    assert.equal(s.state(), reset === "newer" ? "hold" : "idle", reset);
    assert.doesNotMatch(s.ui.status.textContent, /Matches/);
  }
});
