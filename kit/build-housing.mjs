// A static help sheet for sharing without the planner or any saved data.
import { createHash } from "node:crypto";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { housingPDF } from "./make-housing.mjs";
import { paper, phone } from "./src/housingview.mjs";
import { content } from "./src/markup.mjs";

export const fileName = "Rent help - Seattle and King County.html";
export function housingFile() {
  const pdf = housingPDF();
  const css = ["housing.css", "housingphone.css"]
    .map((name) =>
      readFileSync(new URL(`./src/${name}`, import.meta.url), "utf8").replaceAll("\r\n", "\n"),
    )
    .join("\n");
  const sha = createHash("sha256").update(css).digest("base64");
  const policy = `default-src 'none'; style-src 'sha256-${sha}'; script-src 'none'; connect-src 'none'; form-action 'none'; base-uri 'none'; object-src 'none'; frame-src 'none'`;
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="${policy}">
<meta name="referrer" content="no-referrer">
<meta name="format-detection" content="telephone=no">
<title>Rent help · Ayuda de vivienda | Seattle &amp; King County</title>
<style>${css}</style>
</head>
<body>
<main>${content(phone("es", pdf))}${content(phone("en", pdf))}</main>
${content(paper())}
</body>
</html>
`;
}
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const target =
    process.argv[2] ?? fileURLToPath(new URL(`../output/${fileName}`, import.meta.url));
  const data = housingFile();
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, data);
  console.log("Built", target, Buffer.byteLength(data), "bytes");
}
