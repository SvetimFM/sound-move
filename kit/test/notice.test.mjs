import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { build, names } from "../build-notice.mjs";
import { phones, sources } from "../src/cleanoutdata.mjs";
import { entries } from "../src/collectionnotice.mjs";

const directory =
  "https://kingcounty.gov/en/dept/dnrp/waste-services/hazardous-waste-program/household/disposal-facilities";
const line = "206-296-4692";
const receiver = "tel:+12062964692";
const code = "en es am zh-Hant km ko om pa-Guru ru so ti uk vi".split(" ");
const expected = [
  "English",
  "Español",
  "አማርኛ",
  "繁體中文",
  "ភាសាខ្មែរ",
  "한국어",
  "Afaan Oromoo",
  "ਪੰਜਾਬੀ",
  "Русский",
  "Soomaali",
  "ትግርኛ",
  "Українська",
  "Tiếng Việt",
];
const englishNames = [
  "English",
  "Spanish",
  "Amharic",
  "Traditional Chinese",
  "Khmer",
  "Korean",
  "Oromo",
  "Punjabi",
  "Russian",
  "Somali",
  "Tigrinya",
  "Ukrainian",
  "Vietnamese",
];
const { page, text } = build();
const visible = (s) =>
  s
    .replace(/<[^>]+>/gu, " ")
    .replaceAll("&#39;", "'")
    .replaceAll("&amp;", "&")
    .replaceAll("&quot;", '"')
    .replace(/\s+/gu, " ")
    .trim();

test("B2501 · one local destination for each native name, no scripts required", () => {
  assert.deepEqual(
    entries.map((r) => r.lang),
    code,
  );
  assert.deepEqual(
    entries.map((r) => r.name),
    expected,
  );
  const ids = [...page.matchAll(/ id="([^"]+)"/gu)].map((m) => m[1]);
  assert.equal(ids.length, new Set(ids).size);
  for (const [, key] of page.matchAll(/href="#([^"]+)"/gu)) assert.ok(ids.includes(key), key);
  assert.deepEqual(
    entries.map((row) => row.english),
    englishNames,
  );
  for (const { lang, name, english, closed } of entries) {
    const label = lang === "en" ? "" : ` <small lang="en">${english}</small>`;
    assert.ok(page.includes(`<a lang="${lang}" href="#${lang}">${name}${label}</a>`));
    assert.ok(
      page.includes(
        `<article id="${lang}" lang="${lang}" tabindex="-1" aria-labelledby="closure-${lang}">`,
      ),
    );
    assert.ok(page.includes(`<h2 id="closure-${lang}">${closed}</h2>`));
    assert.ok(text.includes(english));
    assert.ok(text.includes(name));
  }
  assert.equal(page.match(/<article /gu).length, 13);
  assert.ok(page.indexOf('<article id="en"') > page.indexOf('<article id="vi"'));
  assert.match(page, /article:target\s*~\s*#en\s*\{\s*display:\s*none/);
  assert.match(page, /article:target[^{]*\{\s*display:\s*block/);
});

test("B2502–2504 · the line has hours, the site has a question, no stale street or map", () => {
  assert.equal(phones.county, line);
  assert.equal(sources.locations, directory);
  for (const raw of [page, text]) {
    assert.doesNotMatch(
      raw,
      /1101|35101|35105|outlet collection|valley (?:highway|hwy)|maps\.|google\./iu,
    );
    assert.equal(raw.split(line).length - 1, 13);
    assert.equal(raw.split("09:00–17:00").length - 1, 13);
  }
  assert.equal(page.split(`href="${receiver}"`).length - 1, 13);
  for (const [, target] of page.matchAll(/href="([^"]+)"/gu)) {
    assert.ok(target.startsWith("#") || target === directory || target === receiver, target);
  }
  assert.deepEqual([...new Set(text.match(/https?:\/\/\S+/gu))], [directory]);
  assert.match(text, /permanently closed/iu);
  assert.match(text, /lunes a sábado.*excepto festivos/iu);
  assert.match(text, /Monday to Saturday.*except holidays/iu);
  assert.match(text, /Which entrance/);
});

test("B2504–2507 · the copied text and each linked view keep the same warning and contact", () => {
  const cards = [...page.matchAll(/<article id="([^"]+)"[^>]*>(.*?)<\/article>/gsu)];
  const plain = text.split("\n\n— — —\n\n");
  assert.equal(plain.length, entries.length);
  for (const [i, row] of entries.entries()) {
    const snippet = cards.find((m) => m[1] === row.lang)[2];
    assert.ok(snippet.includes('href="#languages"'));
    assert.ok(snippet.includes(`href="${directory}"`));
    for (const body of [visible(snippet), visible(plain[i])]) {
      for (const item of [
        row.name,
        row.review,
        row.closed,
        row.ask,
        row.line,
        row.schedule,
        row.language,
        line,
        "2026-12-30",
      ]) {
        assert.ok(body.includes(item), `${row.lang} · ${item}`);
      }
      assert.ok(body.indexOf(row.closed) < body.indexOf(line));
      assert.equal(body.split(line).length, 2);
      assert.ok(body.indexOf(line) < body.indexOf(row.schedule));
      assert.ok(
        body.includes(
          "Is my item accepted in Algona? Which entrance should I use and when can I come?",
        ),
      );
      assert.match(body, /Homer Seattle/);
      assert.match(body, /draft/i);
      if (row.lang !== "en") assert.match(body, /interpreter, please/i);
      if (row.lang === "zh-Hant") {
        assert.match(body, /Cantonese/);
        assert.match(body, /Mandarin/);
      }
    }
  }
  assert.ok(!text.includes("<article"));
  assert.match(page, /@media print/);
});

test("B2506–2507 · no personal data path, all presentation in the local stylesheet", () => {
  const style = page.match(/<style>(.*?)<\/style>/su)[1];
  const key = createHash("sha256").update(style).digest("base64");
  assert.ok(page.includes(`style-src 'sha256-${key}'`));
  for (const rule of [
    "default-src",
    "script-src",
    "connect-src",
    "form-action",
    "object-src",
    "base-uri",
  ]) {
    assert.ok(page.includes(`${rule} 'none'`));
  }
  assert.doesNotMatch(
    page,
    /<(?:script|form|input|button|object|iframe|link|img|video|audio)\b|\son\w+=|\ssrc=|url\s*\(|@import|\/Users\/|file:\/\/|\.zip\b/iu,
  );
  assert.match(page, /name="referrer" content="no-referrer"/);
  assert.match(page, /:focus-visible/);
  assert.match(page, /overflow-wrap: anywhere/);
  assert.ok(Buffer.byteLength(page) < 62000);
  assert.ok(Buffer.byteLength(text) < 24000);
});

test("B2508 · changing the destination, number or one draft phrase stops the build", () => {
  for (const bad of [
    entries.slice(0, -1),
    [entries[1], ...entries.slice(1)],
    entries.map((r) =>
      r.lang === "es" ? { ...r, closed: r.closed.replace("cerró", "abrió") } : r,
    ),
    entries.map((r) => (r.lang === "om" ? { ...r, schedule: "" } : r)),
    entries.map((r) => (r.lang === "vi" ? { ...r, ask: "Call 206-555-0123 for directions." } : r)),
    entries.map((r) => (r.lang === "ru" ? { ...r, review: "" } : r)),
  ]) {
    assert.notDeepEqual(bad, entries);
    assert.throws(() => build(bad));
  }
  assert.throws(() => build(entries, "206-296-4693", directory));
  assert.throws(() => build(entries, line, `${directory}/spanish`));
});

test("B2506–2508 · make a new pair and reject a stale copy without changing it", () => {
  const root = mkdtempSync(join(tmpdir(), "homer-notice-"));
  const target = join(root, "language review");
  const cli = fileURLToPath(new URL("../build-notice.mjs", import.meta.url));
  const run = (...args) =>
    execFileSync(process.execPath, [cli, ...args], { encoding: "utf8", cwd: root });
  try {
    run(target);
    assert.deepEqual(readdirSync(target).sort(), [names.page, names.text].sort());
    assert.equal(readFileSync(join(target, names.page), "utf8"), page);
    assert.equal(readFileSync(join(target, names.text), "utf8"), text);
    run("--check", target);
    for (const key of ["page", "text"]) {
      const file = join(target, names[key]);
      const old = readFileSync(file, "utf8");
      const altered = old.replace(line, "206-296-4690");
      writeFileSync(file, altered);
      for (const args of [["--check", target], [target]]) {
        assert.equal(spawnSync(process.execPath, [cli, ...args], { cwd: root }).status, 1);
        assert.equal(readFileSync(file, "utf8"), altered);
      }
      writeFileSync(file, old);
    }
    run("--check", target);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});
