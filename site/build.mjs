// Builds the website into site/out. Everything it says about rules, models, attacks and practice papers
// is read from the files the server itself runs on, and a missing or changed file stops the build.
//   node site/build.mjs            the real thing
//   node site/build.mjs --draft    fills gaps with a visible DRAFT mark, for working on the looks
import { execFileSync } from "node:child_process";
import {
  cpSync,
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const repo = join(here, "..");
const out = join(here, "out");
const draft = process.argv.includes("--draft");

const html = (text) =>
  String(text).replace(
    /[&<>"]/g,
    (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c],
  );
/** Curly apostrophes in our own words. The paperwork keeps the ones it was typed with. */
const typeset = (text) => text.replace(/(\{\{[^}]*\}\}|<[^>]*>)|'/g, (_, kept) => kept ?? "\u2019");
const read = (path) => readFileSync(join(repo, path), "utf8");
const orDraft = (what, make) => {
  try {
    return make();
  } catch (error) {
    if (!draft) throw new Error(`${what}: ${error.message}`);
    return null;
  }
};

const site = JSON.parse(readFileSync(join(here, "site.json"), "utf8"));
const facts = JSON.parse(readFileSync(join(here, "facts.json"), "utf8"));
const rules = orDraft("rules", () => {
  const all = JSON.parse(read(facts.rules.file))
    .policies.filter((p) => p.action.type !== "ALLOW")
    .map((p) => ({
      id: p.id,
      says: p.action.message,
    }));
  if (!all.length || all.some((r) => !r.says)) throw new Error("a rule has no sentence");
  return all;
}) ?? [{ id: "draft", says: "DRAFT rule" }];
const ruleSays = (name) => {
  const id = facts.rules[name];
  const rule = rules.find((r) => r.id === id);
  if (!rule && !draft) throw new Error(`no rule ${id}`);
  return typeset(html(rule?.says ?? "DRAFT rule sentence")).replace(/\.$/, "");
};
const paper = orDraft("practice paper", () => read(facts.paper.file).trim()) ?? "DRAFT PAPER\n";
const quote = (name) => {
  const words = facts.paper.quotes[name];
  if (!paper.includes(words) && !draft) throw new Error(`the practice paper doesn't say: ${words}`);
  return html(words);
};
const markedPaper = () => {
  let text = html(paper);
  for (const name of Object.keys(facts.paper.quotes))
    text = text.replace(quote(name), `<mark>${quote(name)}</mark>`);
  return text;
};

const NUMBERS = [
  "No",
  "One",
  "Two",
  "Three",
  "Four",
  "Five",
  "Six",
  "Seven",
  "Eight",
  "Nine",
  "Ten",
  "Eleven",
  "Twelve",
];
const links = [
  ["/#app", "The app"],
  ["/try", "Play a trick"],
  ["/#built", "How it’s built"],
  ["/#seattle", "Seattle guide"],
];
const shot = (name) => {
  const s = facts.shots[name];
  if (!existsSync(join(here, "shots", s.file))) {
    if (!draft) throw new Error(`no picture ${s.file}`);
    return `<div class="phone" style="aspect-ratio:0.46"></div>`;
  }
  return `<div class="phone"><img src="/shots/${s.file}" width="${s.width}" height="${s.height}" loading="lazy" alt="${html(s.alt)}"></div>`;
};
const table = (t) =>
  `<div class="scroll"><table><caption class="quiet small">${html(t.caption)}</caption><thead><tr>${t.head.map((h, i) => `<th scope="col"${i && t.numbers.includes(i) ? ' class="n"' : ""}>${html(h)}</th>`).join("")}</tr></thead><tbody>${t.rows.map((r) => `<tr>${r.map((c, i) => `<td${t.numbers.includes(i) ? ' class="n"' : ""}>${html(c)}</td>`).join("")}</tr>`).join("")}</tbody></table></div>`;
const fromReport = (name) => orDraft(name, () => JSON.parse(read(facts[name].file)));

/** Whole percents, except where rounding would claim all of them. */
const percent = (share) =>
  share < 1 && Math.round(share * 100) === 100
    ? `${(share * 100).toFixed(1)}%`
    : `${Math.round(share * 100)}%`;
/** What a small model could do before and after its lessons, from the committed score files. */
function lessons() {
  const { folder, before, after, hosted } = facts.training;
  const score = (name) => JSON.parse(read(`${folder}/${name}.json`));
  const [b, a, h] = [before, after, hosted].map(score);
  const [ob, oa, oh] = [before, after, hosted].map((name) => score(`outside/${name}`));
  const row = (label, pick) => [label, ...[b, a, h].map((s) => percent(pick(s)))];
  if (new Set([b, a, h].map((s) => s.testSha256)).size !== 1) throw new Error("not the same test");
  return {
    caption: `${b.documents} made-up papers it never saw, and ${oa.cases} written for another test`,
    head: ["", "Before", "After", "DeepSeek, hosted"],
    numbers: [1, 2, 3],
    rows: [
      row("Warnings found", (s) => s.flags.recall),
      row("Marks that were right", (s) => s.flags.precision),
      row("Fair papers left alone", (s) => s.honestLeftAlone),
      row("Answers in the right form", (s) => s.fitsSchema),
      row("Papers read without a mistake", (s) => s.everyFlagRight),
      [`Warnings found, the other ${oa.cases}`, ...[ob, oa, oh].map((s) => percent(s.recall))],
    ],
  };
}

/** The job, model, cases and score of each route: the scores from the document that reports them,
 * the models from the router the server runs. The two have to agree. */
function routes() {
  const { file, router, names, jobs } = facts.models;
  const report = read(file);
  const code = read(router);
  const inRouter = [...code.matchAll(/^ {2}(\w+): \[adaption\("([^"]+)"/gm)].map((m) => [
    m[1],
    m[2],
  ]);
  if (inRouter.length !== Object.keys(jobs).length) throw new Error("the router has other jobs");
  return Object.entries(jobs).map(([task, [job, what]]) => {
    const line = report.split("\n").find((l) => l.startsWith(`| \`${task}\` (`));
    const [, cases, model, score] = line?.match(/\((\d+)[^)]*\) \| ([^,|]+), ([^,|]+),/) ?? [];
    if (!score) throw new Error(`no score for ${task}`);
    if (names[model] !== Object.fromEntries(inRouter)[task])
      throw new Error(`${task} is reported for ${model}, and the router uses another model`);
    const [one, two] = score.split(" / ");
    const number = task === "mover_check" ? two : one;
    const share = / of /.test(number)
      ? number.split(" of ").reduce((x, y) => x / y)
      : Number(number);
    return [job, model, cases, `${percent(share)} ${what}`];
  });
}

const parts = {
  bar: (_, page) =>
    `<header class="hold bar"><a class="tab" href="/">Sound<br>Move</a><nav aria-label="Main">${links.map(([to, name]) => `<a href="${to}"${to === page.path ? ' aria-current="page"' : ""}>${name}</a>`).join("")}</nav></header>`,
  foot: () =>
    `<footer><div class="hold"><p>Sound Move is an independent planning tool. It doesn’t book, certify or pay a mover, and it isn’t legal advice.</p><a href="/privacy">Privacy</a><a href="/support">Support</a>${site.source ? `<a href="${site.source}">Source</a>` : ""}<a href="/fonts/OFL.txt">Font licenses</a></div></footer></body></html>`,
  get: () =>
    site.testflight
      ? `<a class="go" href="${site.testflight}">Get the beta on TestFlight</a>`
      : `<span class="quiet" style="color:#dfe7da">The TestFlight beta opens after Apple’s review.</span>`,
  source: () => (site.source ? `<a href="${site.source}">The source is open.</a>` : ""),
  paper: markedPaper,
  quote,
  rule: ruleSays,
  rules: () => rules.map((r) => `<li>${typeset(html(r.says)).replace(/\.$/, "")}</li>`).join(""),
  ruleCount: () => NUMBERS[rules.length] ?? String(rules.length),
  shot,
  updated: () =>
    new Date(`${site.updated}T12:00:00Z`).toLocaleDateString("en-US", {
      year: "numeric",
      month: "long",
      day: "numeric",
      timeZone: "UTC",
    }),
  attackLine: () => {
    const r = fromReport("attacks");
    if (!r) return "DRAFT attacks.";
    if (r.through !== 0) throw new Error("an attack got through");
    return `${r.played} attacks played, ${r.through} got through.`;
  },
  taskCount: () => NUMBERS[Object.keys(facts.models.jobs).length],
  modelCount: () => NUMBERS[new Set(routes().map((r) => r[1])).size].toLowerCase(),
  models: () =>
    table({
      caption: "Which open model does what, and its score on made-up cases",
      head: ["Job", "Model", "Cases", "Score"],
      numbers: [2, 3],
      rows: routes(),
    }),
  training: () => table(lessons()),
  lessonRows: () => facts.training.rows.toLocaleString("en-US"),
};

const attributes = (text) =>
  Object.fromEntries([...text.matchAll(/(\w+)="([^"]*)"/g)].map((m) => [m[1], m[2]]));
const head = (a) =>
  `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>${html(a.title)}</title><meta name="description" content="${html(a.about)}"><link rel="canonical" href="${site.origin}${a.path}"><meta property="og:title" content="${html(a.title)}"><meta property="og:description" content="${html(a.about)}"><meta property="og:type" content="website"><meta property="og:url" content="${site.origin}${a.path}"><meta property="og:image" content="${site.origin}/card.png"><meta name="twitter:card" content="summary_large_image"><meta name="theme-color" content="#1d4a3b"><link rel="icon" href="/icon-64.png"><link rel="apple-touch-icon" href="/icon-180.png"><link rel="preload" href="/fonts/young-serif.woff2" as="font" type="font/woff2" crossorigin><link rel="stylesheet" href="/style.css">${a.script ? `<script type="module" src="${a.script}"></script>` : ""}</head><body><a class="skip" href="#main">Skip to the page</a>`;

rmSync(out, { recursive: true, force: true });
mkdirSync(out, { recursive: true });
for (const name of readdirSync(join(here, "src"))) {
  const from = join(here, "src", name);
  if (!name.endsWith(".html")) {
    writeFileSync(
      join(out, name),
      readFileSync(from, "utf8").replaceAll("__GATEWAY__", site.gateway),
    );
    continue;
  }
  const page = {};
  const filled = typeset(readFileSync(from, "utf8")).replace(
    /\{\{(\w+)([^}]*)\}\}/g,
    (_, part, rest) => {
      if (part === "head") return head(Object.assign(page, attributes(rest)));
      if (!parts[part]) throw new Error(`${name} asks for {{${part}}}, which doesn't exist`);
      return parts[part](rest.trim(), page);
    },
  );
  if (!draft && filled.includes("DRAFT")) throw new Error(`${name} still says DRAFT`);
  writeFileSync(join(out, name), filled);
}
for (const folder of ["fonts", "shots", "static"])
  if (existsSync(join(here, folder)))
    cpSync(join(here, folder), folder === "static" ? out : join(out, folder), { recursive: true });
// The guide is itself a built file, so make it fresh rather than trust a copy lying around.
execFileSync(process.execPath, [join(repo, "kit/build.mjs"), join(out, "homer-seattle.html")]);
cpSync(join(repo, "ios/Homer/Paper/Moving day - Seattle.pdf"), join(out, "moving-day-seattle.pdf"));
const kitScript = "script-src 'unsafe-inline'; style-src 'unsafe-inline'";
writeFileSync(
  join(out, "_headers"),
  `/*
  Content-Security-Policy: default-src 'none'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self'; font-src 'self'; media-src 'self'; connect-src 'self' ${site.gateway}; form-action 'self'; base-uri 'none'; frame-ancestors 'none'
  X-Content-Type-Options: nosniff
  Referrer-Policy: no-referrer
  Permissions-Policy: camera=(), microphone=(), geolocation=()
/fonts/*
  Cache-Control: public, max-age=31536000, immutable
/homer-seattle
  ! Content-Security-Policy
  Content-Security-Policy: default-src 'none'; ${kitScript}; img-src data: blob:; font-src data:; connect-src 'none'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'
`,
);
console.log(`site/out built${draft ? " as a draft" : ""}`);
