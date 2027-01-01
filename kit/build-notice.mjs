// Build an independent language-review pair only. Never called by the public packager.
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { phones, sources } from "./src/cleanoutdata.mjs";
import { checked, entries, prompt } from "./src/collectionnotice.mjs";
import { content, html } from "./src/markup.mjs";

export const names = {
  page: "Auburn Wastemobile - language review.html",
  text: "Auburn Wastemobile - language review.txt",
};

const digest = (s, format) => createHash("sha256").update(s).digest(format);
// Captures the specific draft, not a certification of any translation.
const draft = "f9aed560d92efae3a4ac4cd2aaac28500aecdf846d558a692eb3fee045068e37";
const official =
  "https://kingcounty.gov/en/dept/dnrp/waste-services/hazardous-waste-program/household/disposal-facilities";

function entry(row, phone, address) {
  return html`<article id="${row.lang}" lang="${row.lang}" tabindex="-1" aria-labelledby="closure-${row.lang}">
    <div class="mark">
      <b>${row.name}</b>
      <span>${row.review}</span>
    </div>
    <h2 id="closure-${row.lang}">${row.closed}</h2>
    <p class="ask">${row.ask}</p>
    <div class="contact">
      <p id="line-${row.lang}">${row.line}</p>
      <a class="call" href="tel:+1${phone.replaceAll("-", "")}" aria-describedby="line-${row.lang} hours-${row.lang}">${phone}</a>
      <p id="hours-${row.lang}" class="hours">${row.schedule}</p>
    </div>
    <p>${row.language}</p>
    <blockquote lang="en">
      ${row.request
        .split("\n")
        .filter(Boolean)
        .map((ask) => html`<p><strong>${ask}</strong></p>`)}
      <p>${prompt}</p>
    </blockquote>
    <div class="links">
      <a href="#languages"><span aria-hidden="true">↑</span> ${row.menu}</a>
      <a href="${address}" target="_blank" rel="noopener noreferrer">${row.source}<small lang="en">kingcounty.gov</small></a>
    </div>
    <p class="credit" lang="en">Homer Seattle · Independent draft · <time datetime="${checked}">${checked}</time></p>
  </article>`;
}

function plain(row, phone, address) {
  return [
    `${row.name}${row.lang === "en" ? "" : ` (${row.english})`} · ${row.review}`,
    `Homer Seattle · Independent draft · ${checked}`,
    "",
    row.closed,
    row.ask,
    "",
    row.line,
    phone,
    row.schedule,
    "",
    row.language,
    ...(row.request ? [row.request] : []),
    prompt,
    "",
    row.source,
    address,
  ].join("\n");
}

export function build(rows = entries, phone = phones.county, address = sources.locations) {
  if (checked !== "2026-12-30" || phone !== "206-296-4692" || address !== official) {
    throw Error("Recheck the county directory, phone line and date.");
  }
  if (digest(JSON.stringify(rows), "hex") !== draft)
    throw Error("Review every change to the language drafts.");
  const text = `${rows.map((row) => plain(row, phone, address)).join("\n\n— — —\n\n")}\n`;
  const css = readFileSync(
    new URL("./src/collectionnotice.css", import.meta.url),
    "utf8",
  ).replaceAll("\r\n", "\n");
  const policy = `default-src 'none'; style-src 'sha256-${digest(css, "base64")}'; script-src 'none'; connect-src 'none'; form-action 'none'; base-uri 'none'; object-src 'none'; frame-src 'none'`;
  const [english, ...other] = rows;
  // A link jumps to the selected article. English comes last so that the
  // sibling selector can hide just the fallback. Plain HTML contains every article.
  const body = html`<header>
    <p class="mast"><b>Homer Seattle</b><span>Language review · ${checked}</span></p>
    <h1>Auburn Wastemobile</h1>
    <p class="summary">Permanently closed · King County, Washington</p>
  </header>
  <div class="layout">
    <nav id="languages" tabindex="-1" aria-label="Languages">
      ${rows.map((r) => html`<a lang="${r.lang}" href="#${r.lang}">${r.name}${r.lang === "en" ? "" : html` <small lang="en">${r.english}</small>`}</a>`)}
    </nav>
    <main>
      ${[...other, english].map((row) => entry(row, phone, address))}
    </main>
  </div>`;
  const page = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="${policy}">
<meta name="referrer" content="no-referrer">
<meta name="format-detection" content="telephone=no">
<title>Auburn Wastemobile closed · Independent language review · Homer Seattle</title>
<style>${css}</style>
</head>
<body>${content(body)}</body>
</html>
`;
  return { page, text };
}

function main(args) {
  const check = args[0] === "--check";
  if (args.length !== (check ? 2 : 1) || args.at(-1).startsWith("-")) {
    throw Error("Use node kit/build-notice.mjs [--check] DIRECTORY");
  }
  const dir = resolve(args.at(-1));
  const result = build();
  const paths = Object.entries(names).map(([key, name]) => [join(dir, name), result[key]]);
  if (!check) {
    mkdirSync(dir, { recursive: true });
    if (paths.some(([p]) => existsSync(p)))
      throw Error("Choose a new review directory or use --check.");
  }
  for (const [p, expected] of paths) {
    if (!check) writeFileSync(p, expected, { flag: "wx" });
    if (!readFileSync(p).equals(Buffer.from(expected))) throw Error("Review draft does not match.");
  }
  console.log("Matched the HTML and plain text drafts for language review.");
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    main(process.argv.slice(2));
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
