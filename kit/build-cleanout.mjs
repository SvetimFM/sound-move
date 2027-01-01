import { createHash } from "node:crypto";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { modules, wrap } from "./build.mjs";
import { text } from "./src/cleanout.mjs";
import { fallback } from "./src/cleanview.mjs";
import { content } from "./src/markup.mjs";

const read = (name) =>
  readFileSync(new URL(`./src/${name}`, import.meta.url), "utf8").replaceAll("\r\n", "\n");
const digest = (value) => `sha256-${createHash("sha256").update(value).digest("base64")}`;

export function buildCleanout(lang = "en") {
  if (!["en", "es"].includes(lang)) throw new Error("Expected en or es");
  const keys = ["Markup", "Disposal", "Clean", "CleanView", "CleanPage"];
  const script =
    '"use strict";\n' +
    keys.map((k) => wrap(k, k === "CleanPage" ? "cleanpage" : modules[k])).join("\n");
  const css = [read("cleanbase.css"), read("cleanout.css")].join("\n");
  const policy = `default-src 'none'; script-src '${digest(script)}'; style-src '${digest(css)}'; connect-src 'none'; base-uri 'none'; object-src 'none'; form-action 'none'`;
  const backup = [lang, lang === "es" ? "en" : "es"]
    .map((code) => content(fallback(code)))
    .join("\n");
  return `<!doctype html>
<html lang="${lang}">
<head>
<meta charset="utf-8">
<meta http-equiv="Content-Security-Policy" content="${policy}">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<meta name="referrer" content="no-referrer">
<meta name="format-detection" content="telephone=no">
<meta name="color-scheme" content="light dark">
<title>${text("title", lang)} · King County</title>
<style>${css}</style>
</head>
<body>
<div id="cleanout">${backup}</div>
<div id="clean-paper"></div>
<script>${script}</script>
</body></html>
`;
}
if (fileURLToPath(import.meta.url) === resolve(process.argv[1] ?? "")) {
  function write(lang, path) {
    const data = buildCleanout(lang);
    const name = lang === "es" ? "Residuos en King County.html" : "King County cleanout.html";
    const target = path || fileURLToPath(new URL(`../output/${name}`, import.meta.url));
    mkdirSync(dirname(target), { recursive: true });
    writeFileSync(target, data);
    console.log(`${target} · ${Buffer.byteLength(data)} bytes`);
  }
  if (process.argv[2] === "--both") {
    write("en");
    write("es");
  } else write(process.argv[3] ?? "en", process.argv[2]);
}
