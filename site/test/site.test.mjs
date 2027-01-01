// What a visitor, a browser and Apple's reviewer rely on. Runs on site/out:  node --test site/test/*.test.mjs
import assert from "node:assert/strict";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { onRequestPost } from "../functions/api/support.js";
import { onRequest as film } from "../functions/film.mp4.js";

const repo = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const out = join(repo, "site/out");
const pages = readdirSync(out).filter((f) => f.endsWith(".html") && f !== "homer-seattle.html");
const read = (f) => readFileSync(join(out, f), "utf8");
const served = (path) =>
  path === "/" || existsSync(join(out, path)) || existsSync(join(out, `${path}.html`));

test("every link and file inside the site exists, and every anchor has its target", () => {
  for (const page of pages) {
    for (const [, url] of read(page).matchAll(/(?:href|src|action|poster)="([^"]+)"/g)) {
      if (/^(https:|tel:|\/api\/)/.test(url)) continue;
      const [path, anchor] = url.split("#");
      assert.ok(served(path || `/${page}`), `${page} points to ${url}`);
      if (anchor)
        assert.match(
          read(path && path !== "/" ? `${path.slice(1)}.html` : path ? "index.html" : page),
          new RegExp(`id="${anchor}"`),
          `${page} points to ${url}`,
        );
    }
  }
});

test("pages load nothing from anybody else and run no inline script", () => {
  for (const page of pages) {
    const html = read(page);
    assert.doesNotMatch(html, /<(?:script|img|iframe|video|source)[^>]+src="https?:/, page);
    assert.doesNotMatch(html, /<script(?![^>]*src=)/, page);
    assert.doesNotMatch(html, / on\w+="/, page);
  }
  assert.match(read("_headers"), /default-src 'none'/);
});

test("each page has a title, a description, one main heading, a language and a way past the menu", () => {
  for (const page of pages) {
    const html = read(page);
    for (const need of [
      /<html lang="en">/,
      /<title>[^<]{8,}/,
      /name="description" content="[^"]{10,}/,
      /class="skip"/,
      /id="main"/,
    ])
      assert.match(html, need, page);
    assert.equal(html.match(/<h1[ >]/g)?.length, 1, page);
    for (const [img] of html.matchAll(/<img [^>]+>/g)) assert.match(img, /alt="[^"]{8,}"/, page);
  }
});

test("no page shows leftovers of a template or of escaped text", () => {
  for (const page of pages) {
    const words = read(page).replace(/<[^>]+>/g, " ");
    assert.doesNotMatch(
      words,
      /%[0-9A-F]{2}|&amp;(?:amp|quot|lt|gt);|\{\{|\bundefined\b|\bnull\b/,
      page,
    );
  }
});

test("it promises no safety and calls nobody a scam", () => {
  for (const page of pages)
    assert.doesNotMatch(
      read(page).replace(/<[^>]+>/g, " "),
      /\b(scam(mer)?s?|guarantee[ds]?|100% safe|certified mover|fraudster)\b/i,
      page,
    );
});

const luminance = (hex) =>
  [1, 3, 5]
    .map((i) => Number.parseInt(hex.slice(i, i + 2), 16) / 255)
    .map((v) => (v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4))
    .reduce((sum, v, i) => sum + v * [0.2126, 0.7152, 0.0722][i], 0);
const contrast = (a, b) => {
  const [x, y] = [luminance(a), luminance(b)].sort((m, n) => n - m);
  return (x + 0.05) / (y + 0.05);
};
test("text can be read on every ground it stands on", () => {
  const css = read("style.css");
  const color = (name) => new RegExp(`--${name}: (#[0-9a-f]{6})`).exec(css)[1];
  for (const [ink, ground] of [
    ["ink", "paper"],
    ["ink-soft", "paper"],
    ["ink", "kraft"],
    ["stamp", "sheet"],
    ["stamp", "paper"],
    ["kraft-light", "forest"],
    ["kraft-light", "forest-deep"],
    ["ink", "marker"],
  ])
    assert.ok(
      contrast(color(ink), color(ground)) >= 4.5,
      `${ink} on ${ground}: ${contrast(color(ink), color(ground)).toFixed(2)}`,
    );
  assert.ok(contrast("#fffaf0", "#b84a22") >= 4.5);
  assert.ok(contrast("#8a4a1f", color("kraft")) >= 3);
  assert.ok(contrast("#e7ead9", "#2f6553") >= 4.5);
});

const store = () => {
  const kept = new Map();
  return {
    kept,
    get: async (k) => kept.get(k) ?? null,
    put: async (k, v, o) => {
      assert.ok(o.expirationTtl > 0, "nothing is kept forever");
      kept.set(k, v);
    },
  };
};
const send = (SUPPORT, fields, headers = {}) => {
  const body = new FormData();
  for (const [k, v] of Object.entries(fields)) body.set(k, v);
  return onRequestPost({
    request: new Request("https://soundmove.pages.dev/api/support", {
      method: "POST",
      body,
      headers: {
        origin: "https://soundmove.pages.dev",
        "cf-connecting-ip": "192.0.2.1",
        ...headers,
      },
    }),
    env: { SUPPORT },
  });
};
const messages = (s) => [...s.kept.keys()].filter((k) => k.startsWith("message:"));

test("support keeps a message for 90 days and never the address of the computer", async () => {
  const s = store();
  assert.equal(
    (await send(s, { message: "The list is empty", reply: "a@example.com" })).status,
    200,
  );
  assert.equal(messages(s).length, 1);
  assert.doesNotMatch(JSON.stringify([...s.kept]), /192\.0\.2\.1/);
});
test("support refuses other sites, empty messages, bad addresses and the sixth message in an hour", async () => {
  const s = store();
  assert.equal(
    (await send(s, { message: "hello" }, { origin: "https://elsewhere.example" })).status,
    403,
  );
  assert.equal((await send(s, { message: " " })).status, 400);
  assert.equal((await send(s, { message: "hello", reply: "not an address" })).status, 400);
  assert.equal((await send(s, { message: "hello", website: "x" })).status, 200);
  assert.equal(messages(s).length, 0);
  for (let i = 0; i < 5; i++) assert.equal((await send(s, { message: "hello" })).status, 200);
  assert.equal((await send(s, { message: "hello" })).status, 429);
  assert.equal(messages(s).length, 5);
});

test("the small model's lessons are told as they were", () => {
  const card = readFileSync(join(repo, "training/mover-paperwork/README.md"), "utf8");
  const facts = JSON.parse(readFileSync(join(repo, "site/facts.json"), "utf8")).training;
  const score = (name) =>
    JSON.parse(readFileSync(join(repo, facts.folder, `${name}.json`), "utf8"));
  // The dataset card says which rows this adapter saw.
  const run = card.split("\n").find((l) => l.includes(facts.after) && l.includes(" rows |"));
  assert.ok(run?.includes(` ${facts.rows.toLocaleString("en-US")} rows |`), run);
  const said = read("index.html");
  for (const name of [facts.before, facts.after, facts.hosted])
    assert.ok(said.includes(`>${Math.round(score(name).flags.recall * 100)}%<`), name);
  // "Keeps up" on ours and "trails" on the other papers has to stay true.
  assert.ok(score(facts.after).flags.recall > score(facts.hosted).flags.recall - 0.05);
  assert.ok(score(`outside/${facts.after}`).recall < score(`outside/${facts.hosted}`).recall);
});

test("the README shows the scores on file", () => {
  const readme = readFileSync(join(repo, "README.md"), "utf8");
  const { folder, before, after, hosted, rows } = JSON.parse(
    readFileSync(join(repo, "site/facts.json"), "utf8"),
  ).training;
  const scores = [before, after, hosted].map((name) =>
    JSON.parse(readFileSync(join(repo, folder, `${name}.json`), "utf8")),
  );
  const line = (label, pick) =>
    `| ${label} | ${scores.map((s) => `${Math.round(pick(s) * 100)}%`).join(" | ")} |`;
  for (const wanted of [
    `on ${rows.toLocaleString("en-US")} made-up moving papers`,
    line("Warnings found", (s) => s.flags.recall),
    line("Marks that were right", (s) => s.flags.precision),
    line("Papers read without a mistake", (s) => s.everyFlagRight),
  ])
    assert.ok(readme.includes(wanted), wanted);
});

test("the film answers in ranges, which Safari needs to play it", async () => {
  const bytes = Uint8Array.from({ length: 1000 }, (_, i) => i % 251);
  const env = { ASSETS: { fetch: async () => new Response(bytes) } };
  const ask = async (range) => {
    const answer = await film({
      request: new Request("https://soundmove.pages.dev/film.mp4", range && { headers: { range } }),
      env,
    });
    return [
      answer.status,
      answer.headers.get("content-range"),
      (await answer.arrayBuffer()).byteLength,
    ];
  };
  assert.deepEqual(await ask("bytes=0-1"), [206, "bytes 0-1/1000", 2]);
  assert.deepEqual(await ask("bytes=900-"), [206, "bytes 900-999/1000", 100]);
  assert.deepEqual(await ask("bytes=-10"), [206, "bytes 990-999/1000", 10]);
  assert.deepEqual(await ask("bytes=990-5000"), [206, "bytes 990-999/1000", 10]);
  assert.deepEqual(await ask("bytes=1000-"), [416, "bytes */1000", 0]);
  assert.deepEqual(await ask(), [200, null, 1000]);
});
