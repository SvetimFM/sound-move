/** No key in the repository. Every file git knows about, by the shape of the keys Homer's services
 * hand out. A test's own made-up key is short enough not to look like one. */
import { spawnSync } from "node:child_process";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { expect, it } from "vitest";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..", "..");
const SHAPES = [
  "swy_key_[A-Za-z0-9_-]{24,}",
  "sk-ant-[A-Za-z0-9_-]{24,}",
  "BEGIN [A-Z ]*PRIVATE KEY-----",
  "fo1_[A-Za-z0-9_-]{20,}",
  "ya29\\.[A-Za-z0-9_-]{20,}",
  "AKIA[0-9A-Z]{16}",
  "gh[ps]_[A-Za-z0-9]{30,}",
  "hf_[A-Za-z0-9]{30,}",
  "tgp_v1_[A-Za-z0-9_-]{20,}",
];

/** Which files hold something of these shapes. Only names, so a key found here isn't printed. */
function filesWithKeys(): string[] {
  const args = ["grep", "-lIE", "--untracked", SHAPES.join("|"), "--", "."];
  const found = spawnSync("git", args, { cwd: root, encoding: "utf8" });
  // 0 is a match, 1 is none. Anything else means nobody looked.
  expect([0, 1]).toContain(found.status);
  return found.stdout.split("\n").filter(Boolean);
}

it("holds no key", () => {
  expect(filesWithKeys()).toEqual([]);
});

it("keeps the files that keys live in out of git", () => {
  const ignored = spawnSync("git", ["check-ignore", ".env", "services/gateway/.env"], {
    cwd: root,
    encoding: "utf8",
  });
  expect(ignored.stdout.trim().split("\n")).toEqual([".env", "services/gateway/.env"]);
});
