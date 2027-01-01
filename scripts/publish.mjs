// Makes the open repository: the files of the current commit in a new folder, as one commit without our history,
// and stops if anything private is in them. It never pushes.
//   node scripts/publish.mjs FOLDER
import { execFileSync } from "node:child_process";
import {
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  realpathSync,
  writeFileSync,
} from "node:fs";
import { join, posix, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("..", import.meta.url));

/** Working notes that aren't part of the product: plans, prices, briefs and release worksheets. */
export const LEFT_OUT = [
  ".claude",
  "CLAUDE.md",
  "docs/briefs",
  "docs/community",
  "docs/product/thesis.md",
  "docs/product/seattle-release-bars.md",
  "docs/release",
  "docs/roadmap.md",
  "docs/testing/pilot-results.md",
  "docs/testing/seattle-results.md",
];

const PRIVATE = [
  [
    "a folder on somebody's computer",
    /(?<!\w)\/Users\/(?!(?:you|name|example|me|runner|test)\b)[a-z][\w.-]+/i,
  ],
  ["an external disk", /\/Volumes\/(?!External|Example|Disk)[A-Z]/],
  [
    "a personal mail address",
    /(?<![\w.+-])(?!example@)[\w.+-]+@(?:gmail|icloud|me|outlook|hotmail|yahoo|engineer|proton(?:mail)?)\.(?:com|me)\b/i,
  ],
  [
    "a provider's key",
    /\b(?:sk-ant-[\w-]{20,}|swy_key_[\w-]{16,}|ghp_\w{30,}|github_pat_\w{30,}|AKIA[0-9A-Z]{16}|AIza[\w-]{35}|FlyV1 \w{20,})/,
  ],
  ["a device's identifier", /\b0000[0-9A-F]{4}-[0-9A-F]{16}\b/],
];
const BINARY = /\.(?:png|webp|jpe?g|heic|pdf|woff2|zip|mp4|m4a|wav|usdz)$/i;

/** What's private in one file, in words, without repeating it. */
export const privateThings = (name, text) =>
  text
    .split("\n")
    .flatMap((line, i) =>
      PRIVATE.filter(([, pattern]) => pattern.test(line)).map(
        ([what]) => `${name}:${i + 1} has ${what}`,
      ),
    );

const WHO = { name: "SvetimFM", email: "37911393+SvetimFM@users.noreply.github.com" };
const env = {
  PATH: process.env.PATH,
  HOME: "/nowhere",
  TZ: "UTC",
  GIT_CONFIG_GLOBAL: "/dev/null",
  GIT_CONFIG_NOSYSTEM: "1",
  GIT_AUTHOR_NAME: WHO.name,
  GIT_AUTHOR_EMAIL: WHO.email,
  GIT_COMMITTER_NAME: WHO.name,
  GIT_COMMITTER_EMAIL: WHO.email,
};
const git = (at, args, more = {}) =>
  execFileSync("git", ["-C", at, "-c", "core.hooksPath=/dev/null", ...args], {
    env: { ...env, ...more },
    maxBuffer: 1e9,
  });

const LINK = /\[([^\]]*)\]\((?!https?:|mailto:|tel:|#)([^)#\s]+)(#[^)\s]*)?\)/g;
/** A link to a note that stays home becomes its words. */
export const unlinked = (name, text, leftOut) =>
  text.replace(LINK, (link, words, to) => {
    const target = posix.join(posix.dirname(name), decodeURIComponent(to));
    return leftOut.some((path) => target === path || target.startsWith(`${path}/`)) ? words : link;
  });

export function publish(
  folder,
  { from = root, leftOut = LEFT_OUT, day = new Date().toISOString().slice(0, 10) } = {},
) {
  const at = resolve(folder);
  if (`${at}${sep}`.startsWith(resolve(from) + sep))
    throw new Error("Choose a folder outside of this project.");
  if (existsSync(at) && readdirSync(at).length) throw new Error("That folder isn't empty.");
  if (git(from, ["status", "--porcelain"]).toString().trim())
    throw new Error("Commit or put away your changes first. Only committed files are published.");

  mkdirSync(at, { recursive: true });
  const without = leftOut.map((path) => `:(exclude)${path}`);
  execFileSync("tar", ["-x", "-C", at], {
    input: git(from, ["archive", "--format=tar", "HEAD", "--", ".", ...without]),
  });
  git(at, ["init", "-q", "--template=", "-b", "main"]);
  git(at, ["add", "-A", "-f"]);

  const files = git(at, ["ls-files", "-z"]).toString().split("\0").filter(Boolean);
  const read = (name) => readFileSync(join(at, name), "utf8");
  for (const name of files.filter((file) => file.endsWith(".md")))
    writeFileSync(join(at, name), unlinked(name, read(name), leftOut));
  git(at, ["add", "-A", "-f"]);
  const wrong = files
    .filter((name) => !BINARY.test(name))
    .flatMap((name) => privateThings(name, read(name)));
  const links = files
    .filter((name) => name.endsWith(".md"))
    .flatMap((name) =>
      [...read(name).matchAll(LINK)]
        .filter(([, , to]) => !existsSync(join(at, name, "..", decodeURIComponent(to))))
        .map(([, , to]) => `${name} links to ${to}, which isn't in the open repository`),
    );
  if (!wrong.length) {
    const when = `${day}T12:00:00 +0000`;
    const words = `Sound Move, ${day}\n\nCo-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>`;
    git(at, ["commit", "-q", "--no-gpg-sign", "-m", words], {
      GIT_AUTHOR_DATE: when,
      GIT_COMMITTER_DATE: when,
    });
  }
  return { at, files: files.length, wrong, links };
}

if (process.argv[1] && realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  if (process.argv.length !== 3) {
    console.error("node scripts/publish.mjs FOLDER");
    process.exit(2);
  }
  const { at, files, wrong, links } = publish(process.argv[2]);
  for (const line of [...wrong, ...links]) console.log(`✖ ${line}`);
  console.log(
    wrong.length
      ? "Not committed: something private is in there."
      : `${files} files in one commit in ${at}. Nothing was sent anywhere.`,
  );
  process.exitCode = wrong.length || links.length ? 1 : 0;
}
