import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { privateThings, publish } from "./publish.mjs";

// All made up, and put together here so that this file doesn't trip the check itself.
const madeUp = {
  "a folder on somebody's computer": ["", "Users", "maria", "work"].join("/"),
  "an external disk": ["", "Volumes", "Backup"].join("/"),
  "a personal mail address": ["maria", "gmail.com"].join("@"),
  "a provider's key": ["swy", "key", "0a1b2c3d".repeat(3)].join("_"),
  "a device's identifier": ["00001111", "A".repeat(16)].join("-"),
};

const project = (t, files) => {
  const dir = mkdtempSync(join(tmpdir(), "publish-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const from = join(dir, "mine");
  for (const [name, text] of Object.entries(files)) {
    mkdirSync(join(from, name, ".."), { recursive: true });
    writeFileSync(join(from, name), text);
  }
  const who = ["-c", "user.name=Maria", "-c", "user.email=maria@example.com"];
  const git = (...args) => execFileSync("git", ["-C", from, ...who, ...args]).toString();
  git("init", "-q");
  git("add", "-A");
  git("commit", "-qm", "Private words");
  return { from, to: join(dir, "open") };
};

test("it knows each kind of private thing and doesn't repeat it", () => {
  for (const [what, secret] of Object.entries(madeUp))
    assert.deepEqual(privateThings("a.txt", `fine\nx ${secret} y`), [`a.txt:2 has ${what}`]);
  assert.deepEqual(privateThings("a.txt", "maria@example.com /Users/you/homer 206-555-0142"), []);
  // What a provider's own API description says isn't about anybody.
  const docs =
    'See https://example.org/v1/reference/users/messages. "example" matches "example@gmail.com".';
  assert.deepEqual(privateThings("a.txt", docs), []);
  for (const near of ["my.example", "example2"])
    assert.deepEqual(privateThings("a.txt", `${near}@${"gmail.com"}`), [
      "a.txt:1 has a personal mail address",
    ]);
  for (const near of ["file://", '"', "in "])
    assert.deepEqual(privateThings("a.txt", `${near}/${"Users"}/maria/x`), [
      "a.txt:1 has a folder on somebody's computer",
    ]);
});

test("one commit, no history, no names, and the notes stay home", (t) => {
  const { from, to } = project(t, { "README.md": "Hi", "docs/plans.md": "price", "a/b.txt": "b" });
  const made = publish(to, { from, leftOut: ["docs/plans.md"], day: "2026-12-31" });
  assert.deepEqual([made.files, made.wrong, made.links], [2, [], []]);
  assert.ok(!existsSync(join(to, "docs/plans.md")));
  const log = execFileSync("git", ["-C", to, "log", "--all", "--format=%an|%cn|%ai|%s"]);
  assert.equal(
    log.toString().trim(),
    "SvetimFM|SvetimFM|2026-12-31 12:00:00 +0000|Sound Move, 2026-12-31",
  );
});

test("something private stops the commit", (t) => {
  const { from, to } = project(t, { "a.txt": madeUp["a provider's key"] });
  assert.equal(publish(to, { from, leftOut: [] }).wrong.length, 1);
  assert.throws(() => execFileSync("git", ["-C", to, "rev-parse", "HEAD"], { stdio: "pipe" }));
});

test("a link to a note that stays home becomes its words, and a broken one is reported", (t) => {
  const { from, to } = project(t, {
    "docs/a.md": "See [the plans](plans/p.md#prices) and [b](b.md) and [gone](gone.md)",
    "docs/b.md": "b",
    "docs/plans/p.md": "x",
  });
  const { links } = publish(to, { from, leftOut: ["docs/plans"] });
  assert.deepEqual(links, ["docs/a.md links to gone.md, which isn't in the open repository"]);
  const text = readFileSync(join(to, "docs/a.md"), "utf8");
  assert.equal(text, "See the plans and [b](b.md) and [gone](gone.md)");
});

test("it refuses a full folder, a folder in the project and uncommitted work", (t) => {
  const { from, to } = project(t, { "a.txt": "x" });
  publish(to, { from, leftOut: [] });
  assert.throws(() => publish(to, { from, leftOut: [] }), /isn't empty/);
  assert.throws(() => publish(join(from, "open"), { from }), /outside/);
  writeFileSync(join(from, "new.txt"), "x");
  assert.throws(() => publish(`${to}-2`, { from }), /Commit/);
});
