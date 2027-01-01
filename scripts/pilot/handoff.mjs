// The owner page receives only prechecked names, lengths and SHA-256 digests.
// No file paths or archive contents pass into the HTML builder.
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";

export const audiences = {
  workshop: {
    name: "Before loading - review copies.zip",
    title: "Workshop reviewer",
    content: "English and Spanish handouts, large print and the host guide.",
    limit:
      "For an invited review only. Confirm the contact and language review. Keep participant details out.",
  },
  tester: {
    name: "Homer - test move.zip",
    title: "Internal tester",
    content: "Six fictional tasks, a phone guide and practice pages.",
    limit:
      "For an authorized tester with a host and a signed build. Keep scanner logs and feedback private.",
  },
  guide: {
    name: "Homer Seattle.zip",
    title: "Seattle guide reader",
    content: "The offline planner, a start sheet and four blank PDFs.",
    limit:
      "Use the original blank guide. Keep saved moves and filled worksheets with their owners.",
  },
};

function reference(entries) {
  const records = {};
  const seen = new Set();
  const bad = () => {
    throw new Error("Use the three checked blank ZIPs from this build.");
  };
  if (!Array.isArray(entries) || entries.length !== Object.keys(audiences).length) bad();
  for (const [key, spec] of Object.entries(audiences)) {
    const match = entries.find((x) => x?.name === spec.name);
    if (
      !match ||
      Object.keys(match).sort().join(",") !== "name,sha256,size" ||
      !Number.isSafeInteger(match.size) ||
      match.size < 1 ||
      match.size > 16 * 1024 * 1024 ||
      typeof match.sha256 !== "string" ||
      !/^[0-9a-f]{64}$/.test(match.sha256) ||
      seen.has(match.sha256)
    )
      bad();
    seen.add(match.sha256);
    records[key] = { ...spec, size: match.size, sha256: match.sha256 };
  }
  return records;
}

// Embedded verbatim in the stand-alone checker. A late result must never
// bless another file, choice or visit. Print and page return lose results.
function install(records, doc, win) {
  const get = (id) => doc.getElementById(id);
  const who = get("audience");
  const chooser = get("file");
  const pick = get("pick");
  let generation = 0;
  let pending = null;
  function show(state, title, detail) {
    get("result").dataset.state = state;
    get("status").textContent = title;
    get("why").textContent = detail;
  }
  function current() {
    return Object.hasOwn(records, who.value) ? records[who.value] : null;
  }
  function reset() {
    generation += 1;
    pending = null;
    chooser.value = "";
    const record = current();
    pick.disabled = !record;
    get("expected").hidden = !record;
    get("name").textContent = record?.name ?? "";
    get("inside").textContent = record?.content ?? "";
    get("scope").textContent = record?.limit ?? "";
    show(
      "idle",
      "No file checked",
      record ? "Choose the ZIP you plan to use." : "Choose the intended reader first.",
    );
  }
  who.addEventListener("input", reset);
  who.addEventListener("change", reset);
  pick.addEventListener("click", () => {
    reset();
    const record = current();
    if (!record) return;
    pending = record;
    show("idle", "Waiting for a ZIP", "Choose one original ZIP or clear the check.");
    try {
      chooser.click();
    } catch {
      pending = null;
      show(
        "hold",
        "File picker unavailable",
        "Use a compatible browser or verify the checksum list separately.",
      );
    }
  });
  chooser.addEventListener("cancel", reset);
  chooser.addEventListener("change", async () => {
    const record = pending;
    pending = null;
    const token = ++generation;
    const files = chooser.files;
    const file = files?.length === 1 ? files[0] : null;
    chooser.value = "";
    if (!record || current() !== record || !file) return reset();
    const active = () => generation === token && record === current();
    // Reject before reading any bytes. Never echo an unexpected filename.
    if (file.name !== record.name || file.size !== record.size) {
      show(
        "hold",
        "Choose a different file",
        "The name or size differs from the original for this reader. Locate the untouched ZIP. Do not rename a file to make it match.",
      );
      return;
    }
    show("idle", "Checking the file…", "Keep this page open.");
    try {
      const subtle = win.crypto?.subtle;
      if (typeof subtle?.digest !== "function") throw new Error();
      const bytes = await file.arrayBuffer();
      if (!active()) return;
      if (bytes.byteLength !== record.size) throw new Error();
      const hash = await subtle.digest("SHA-256", bytes);
      if (!active()) return;
      const hex = Array.from(new Uint8Array(hash), (n) => n.toString(16).padStart(2, "0")).join("");
      if (hex !== record.sha256) {
        show(
          "hold",
          "The contents differ",
          "Do not use this copy. Return to the original folder and check the matching ZIP again.",
        );
        return;
      }
      show(
        "match",
        "Matches the blank ZIP",
        `${record.title} · ${record.name}. Check the recipient and attachment separately. You still need permission to share.`,
      );
    } catch {
      if (active())
        show(
          "hold",
          "Couldn’t verify this file",
          "Reading or checksums are unavailable. Try a compatible browser or verify the checksum list separately.",
        );
    }
  });
  function clear() {
    who.value = "";
    reset();
  }
  get("clear").addEventListener("click", () => {
    clear();
    who.focus();
  });
  for (const event of ["pageshow", "pagehide", "beforeprint"]) win.addEventListener(event, clear);
  clear();
}

const css = `
:root{color-scheme:light dark;--bg:#faf8f1;--ink:#142f2a;--soft:#465c55;--green:#065847;--ok:#e3efe6;--line:#9faea5;--white:#fffefa;--warn:#903315;--wash:#fae9da;--focus:#98530b}
@media(prefers-color-scheme:dark){:root{--bg:#11201e;--ink:#f2f5ed;--green:#9edcc1;--line:#708c85;--ok:#203631;--soft:#c1d4cd;--white:#182c29;--warn:#ffc391;--wash:#452919;--focus:#ffcb8f}}
*{box-sizing:border-box}body{margin:0 auto;padding:1.1rem 5% 2rem;max-width:52rem;background:var(--bg);color:var(--ink);font:1.08rem/1.55 -apple-system,BlinkMacSystemFont,system-ui,sans-serif;overflow-wrap:anywhere}
header{display:flex;justify-content:space-between;align-items:baseline;gap:.4rem 1rem;flex-wrap:wrap;border-bottom:2px solid var(--green);padding-bottom:.8rem}
header strong{font:bold 1.8rem Georgia,serif;color:var(--green)}header span,footer,.muted{font-size:.97rem;color:var(--soft)}
h1{margin:1.9rem 0 .7rem;line-height:1.05;font-family:Georgia,serif;font-weight:400;letter-spacing:-.022em;font-size:clamp(2.4rem,6vw,3.45rem);text-wrap:balance}
p{margin:.45em 0}label{display:block;font-weight:650;margin:1.35rem 0 .4rem}
select,button{font:inherit;max-width:100%;min-height:48px;border:1px solid var(--soft);border-radius:.38rem;color:inherit;padding:.67rem .82rem;background:var(--white)}
select{width:100%;min-width:0}button{cursor:pointer;font-weight:600}button:disabled{cursor:default;opacity:.6}
#pick{background:var(--green);color:var(--bg);border-color:var(--green)}
:focus-visible{outline:3px solid var(--focus);outline-offset:3px}
#name{display:block;font-weight:680;margin-top:.55rem}#expected{margin:1.1rem 0 1.3rem;border-inline-start:3px solid var(--green);padding-inline-start:1rem}
.actions{display:flex;gap:.65rem 1rem;align-items:center;flex-wrap:wrap;margin:1.25rem 0}
#result{background:var(--white);padding:1rem 1.1rem;border:1px solid var(--line)}
#status{font:bold 1.25rem/1.3 Georgia,serif}#why{margin-bottom:0}
#result[data-state=match]{background:var(--ok);border-color:var(--green)}
#result[data-state=hold],noscript p{background:var(--wash);color:var(--warn);border-color:var(--warn)}
footer{border-top:1px solid var(--line);padding-top:.7rem;margin-top:1.35rem}
@media print{#result,.actions,#expected,label,select{display:none}body{background:white;color:black}}
`;

export function build(entries) {
  const records = reference(entries);
  const script = `"use strict";\n(${install.toString()})(${JSON.stringify(records)},document,window);`;
  const csp = (text) => `'sha256-${createHash("sha256").update(text).digest("base64")}'`;
  const options = Object.entries(records)
    .map(([key, record]) => `<option value="${key}">${record.title}</option>`)
    .join("");
  return `<!doctype html>
<html lang="en"><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="referrer" content="no-referrer">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; base-uri 'none'; form-action 'none'; connect-src 'none'; style-src ${csp(css)}; script-src ${csp(script)}">
<title>Check a ZIP · Homer private review</title>
<style>${css}</style></head>
<body>
<header><strong>Homer</strong><span>Owner only · 30 December 2026</span></header>
<main>
<h1>Check a ZIP before sharing</h1>
<p>Choose the reader, then check one blank ZIP from this folder. Keep the full review packet, source, camera project and completed records private.</p>
<noscript><p>This check needs JavaScript. Use the separate checksum list if scripts are unavailable.</p></noscript>
<label for="audience">Who is the file for?</label>
<select id="audience" autocomplete="off"><option value="">Choose a reader</option>${options}</select>
<div id="expected" hidden><span class="muted">Look for this file</span><strong id="name"></strong><p id="inside"></p><p class="muted" id="scope"></p></div>
<div class="actions">
<input id="file" type="file" accept=".zip" aria-label="One blank ZIP" autocomplete="off" hidden>
<button id="pick" type="button" disabled>Choose ZIP to check</button>
<button id="clear" type="button">Clear check</button>
</div>
<div id="result" role="status" aria-live="polite" aria-atomic="true" data-state="idle"><strong id="status">No file checked</strong><p id="why">Choose the intended reader first.</p></div>
</main>
<footer><p>This page compares the original name, file size and SHA-256 checksum here on your device. It does not unpack files, save results or send anything.</p>
<p>A match applies to the file you selected at that moment. It cannot verify an email attachment, recipient, signature or approval. Only use this page from a trusted copy of the packet.</p></footer>
<script>${script}</script></body></html>\n`;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  if (process.argv.length !== 2) throw new Error("Build from the private packet.");
  process.stdout.write(build(JSON.parse(readFileSync(0, "utf8"))));
}
