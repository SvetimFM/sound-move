import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { createCipheriv, createDecipheriv, pbkdf2Sync, randomBytes } from "node:crypto";
import { readFileSync } from "node:fs";
import test from "node:test";
import { fileURLToPath } from "node:url";
import * as E from "../src/engine.mjs";
import * as Locked from "../src/locked.mjs";

const sample = "Practice only 🌲 · Mudanza del café";
const read = (path) => readFileSync(new URL(`../../schemas/${path}.json`, import.meta.url));
const known = read("fixtures/SeattleProtectedCopy/known");
const cities = read("vectors/seattle-release");
const format = "homer.seattle/locked/1";
const decode = (s) => Buffer.from(s, "base64");
const encode = (b) => b.toString("base64");
const json = (value) => Buffer.from(JSON.stringify(value), "utf8");
const adjust = (patch) => json({ ...JSON.parse(known), ...patch });

function independentlyOpen(raw, phrase) {
  const { format, salt, nonce, sealed } = JSON.parse(new TextDecoder().decode(raw));
  const bytes = decode(sealed);
  const key = pbkdf2Sync(phrase.normalize("NFC"), decode(salt), 600000, 32, "sha256");
  const decoder = createDecipheriv("aes-256-gcm", key, decode(nonce));
  decoder.setAAD(Buffer.from(format, "utf8"));
  decoder.setAuthTag(bytes.subarray(-16));
  return Buffer.concat([decoder.update(bytes.subarray(0, -16)), decoder.final()]);
}

function wrapInvalid(bytes) {
  const salt = randomBytes(16),
    nonce = randomBytes(12);
  const key = pbkdf2Sync(sample, salt, 600000, 32, "sha256");
  const cipher = createCipheriv("aes-256-gcm", key, nonce);
  cipher.setAAD(Buffer.from(format, "utf8"));
  const sealed = Buffer.concat([cipher.update(bytes), cipher.final(), cipher.getAuthTag()]);
  return json({ format, salt: encode(salt), nonce: encode(nonce), sealed: encode(sealed) });
}

test("the published test data match an independently generated record and archived Web Crypto export", async () => {
  const generated = execFileSync(process.execPath, [
    fileURLToPath(new URL("../../scripts/protected-copy-fixture.mjs", import.meta.url)),
  ]);
  assert.deepEqual(generated, known);
  for (const [outer, body] of [
    [known, cities],
    [read("vectors/seattle-web-protected"), read("vectors/seattle-portable")],
    [read("vectors/seattle-shifts-locked"), read("vectors/seattle-shifts")],
  ]) {
    const input = Locked.inspect(outer);
    assert.ok(input.locked && !input.plain);
    const b = await Locked.unlock(input, sample.normalize("NFD"));
    assert.equal(E.serialize(b), E.serialize(E.parseBytes(body)));
    assert.deepEqual(b, Locked.inspect(body).plain);
    assert.deepEqual(b, E.parseBytes(independentlyOpen(outer, sample)));
  }
});

test("all six inner versions remain ordinary reports. Opening a file never refreshes earlier checks", async () => {
  const sources = [
    "fixtures/SeattleBook/example",
    "vectors/seattle-portable",
    "vectors/seattle-planner",
    "vectors/seattle-choices",
    "vectors/seattle-release",
    "vectors/seattle-shifts",
  ];
  for (const [i, source] of sources.entries()) {
    const b = E.parseBytes(read(source));
    const phrase = ` 本の整理 · Árboles 🌲🌲 ${i} `;
    const bytes = await Locked.protect(b, phrase, phrase.normalize("NFD"));
    const envelope = new TextDecoder().decode(bytes);
    assert.deepEqual(Object.keys(JSON.parse(envelope)).sort(), [
      "format",
      "nonce",
      "salt",
      "sealed",
    ]);
    assert.doesNotMatch(
      envelope,
      /Seattle|Tacoma|2028-02|Árboles|custodyPoint|amountCents|chargedMinutes|enteredAt|homer\.seattle\/[1-6]/,
    );
    const opened = await Locked.unlock(Locked.inspect(bytes), phrase);
    assert.equal(JSON.parse(E.serialize(opened)).format, `homer.seattle/${i + 1}`);
    assert.deepEqual(opened, b);
    assert.deepEqual(independentlyOpen(bytes, phrase), Buffer.from(E.serialize(b), "utf8"));
    for (const row of opened.planning?.costs ?? []) assert.ok(E.importedOption(opened, row));
    for (const row of opened.checks) assert.ok(E.importedOption(opened, row));
  }
  const demo = E.example();
  const one = await Locked.protect(demo, sample, sample);
  const two = await Locked.protect(demo, sample, sample);
  for (const key of ["salt", "nonce", "sealed"])
    assert.notEqual(JSON.parse(Buffer.from(one))[key], JSON.parse(Buffer.from(two))[key]);
  const b = await Locked.unlock(Locked.inspect(two), sample);
  assert.ok(b.demo);
  assert.deepEqual(b, demo);
});

test("normalization preserves spaces, large Unicode input and a strict length with no truncation", () => {
  for (const s of [
    "🌲".repeat(15),
    "e\u0301".repeat(256),
    "このパスワードは試験専用のサンプルです",
    ` ${sample} `,
  ]) {
    assert.equal(Locked.match(s, s.normalize("NFD")), s.normalize("NFC"));
  }
  for (const input of [
    "",
    null,
    " ".repeat(50),
    "\u200b\ufeff\u0301\u00a0".repeat(12),
    "🌲".repeat(14),
    "X".repeat(257),
    "é".repeat(5000),
    `${sample}\n`,
    `${sample}\u0000`,
    `${sample}\ud800`,
    `${sample}\u2028`,
  ]) {
    assert.throws(() => Locked.normalize(input), /15 to 256/);
  }
  for (const changed of [`${sample} `, sample.toUpperCase(), ` ${sample}`])
    assert.throws(() => Locked.match(sample, changed), /don’t match/);
  assert.ok(Locked.available());
  assert.ok(!Locked.available({ subtle: {} }));
  assert.ok(!Locked.available(null));
});

test("incomplete, unknown, ambiguous and overlong wrappers cannot request a password", () => {
  for (const path of ["label", "missing-required", "parameters", "wrong-size"])
    assert.throws(() => Locked.inspect(read(`fixtures/SeattleProtectedCopy/invalid/${path}`)));
  for (const bad of [
    Buffer.alloc(0),
    Buffer.alloc(Locked.LIMIT + 1),
    Buffer.from([0xff]),
    adjust({ nonce: "AAAA" }),
    adjust({ salt: "AAECAwQFBgcICQoLDA0ODx==" }),
    adjust({ salt: " ".repeat(24) }),
    adjust({ sealed: encode(Buffer.alloc(16)) }),
    adjust({ nonce: {} }),
    adjust({ sealed: encode(Buffer.alloc(E.LIMIT + 17)) }),
    adjust({ sealed: "____".repeat(6) }),
    adjust({ sealed: [] }),
    adjust({ hint: sample }),
    adjust({ format: "homer.seattle/locked/2" }),
    Buffer.from(
      known.toString().replace('"salt":', '"\\u0073alt":"AAECAwQFBgcICQoLDA0ODw==","salt":'),
    ),
  ]) {
    assert.throws(
      () => Locked.inspect(bad),
      (error) => !error.message.includes("AAECAwQ") && !error.message.includes(sample),
    );
  }
  assert.equal(
    Locked.inspect(adjust({ sealed: encode(Buffer.alloc(E.LIMIT + 16)) })).locked.sealed.length,
    E.LIMIT + 16,
  );
});

test("no record on the wrong password, changed data or a protected but invalid inner document", async () => {
  const input = Locked.inspect(known);
  const safe = (e) =>
    e.message === "Couldn’t unlock this copy. Check the password or choose another file.";
  await assert.rejects(Locked.unlock(input, `${sample}!`), safe);
  for (const key of ["salt", "nonce", "sealed"]) {
    const bytes = decode(JSON.parse(known)[key]);
    bytes[bytes.length - 1] ^= 1;
    await assert.rejects(
      Locked.unlock(Locked.inspect(adjust({ [key]: encode(bytes) })), sample),
      safe,
    );
  }
  assert.equal(E.serialize(await Locked.unlock(input, sample)), E.serialize(E.parseBytes(cities)));
  const report = JSON.parse(cities);
  report.move.items[0].label = "Intercom #5428";
  for (const invalid of [
    known,
    json(report),
    Buffer.from('{"format":"homer.seattle/1","format":"homer.seattle/1"}'),
    Buffer.from([0xff]),
  ]) {
    const locked = Locked.inspect(wrapInvalid(invalid));
    await assert.rejects(
      Locked.unlock(locked, sample),
      (e) => !e.message.includes("5428") && !e.message.includes(sample),
    );
  }
});
