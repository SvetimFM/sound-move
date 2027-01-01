import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import * as E from "../src/engine.mjs";
import * as P from "../src/pages.mjs";
import * as U from "../src/ui.mjs";
import { show } from "./helpers.mjs";

// Extend only the public fictional examples. Link every revision to the
// preceding copy while keeping the original payment and checks in place.
export function copies(key = "delivery", count = 40) {
  assert.ok(["delivery", "bids"].includes(key));
  const b = E.parseBytes(readFileSync(new URL(`../samples/${key}.json`, import.meta.url)));
  const base = b.offers[key === "bids" ? 1 : 0];
  let baselineId = base.id;
  while (b.offers.length < count) {
    const n = b.offers.length + 1;
    const copy = {
      id: `21cf6186-80ef-4ae4-80aa-80831861${String(n).padStart(4, "0")}`,
      occurredAt: new Date(Date.UTC(2027, 2, 1, 12, n)).toISOString(),
      terms: structuredClone(base.terms),
      kind: "agreed",
      baselineId,
    };
    b.offers.push(copy);
    baselineId = copy.id;
  }
  return E.validate(b);
}

export function visibleCaution(html, id) {
  const text = html
    .split(`<details id="open-${id}"`)[0]
    .match(/<p class="first-caution">([^<]+)<\/p>\s*$/)?.[1];
  return (
    text
      ?.replaceAll("&quot;", '"')
      .replaceAll("&#39;", "'")
      .replaceAll("&lt;", "<")
      .replaceAll("&gt;", ">")
      .replaceAll("&amp;", "&") ?? null
  );
}

export function displayed(b, expanded = false) {
  const html = show(b, "movers");
  if (!expanded) return html;
  let count = 0;
  const opened = html.replace(
    /<details id="open-([a-f0-9-]+)" class="work-tools version-tools" data-version="(\d+)">(<summary>[\s\S]*?<\/summary>)<div data-offer-body><\/div>/g,
    (_, id, n, label) => {
      const o = b.offers[Number(n) - 1];
      assert.equal(o.id, id);
      count++;
      return `<details id="open-${id}" class="work-tools version-tools" data-version="${n}" open>${label}<div data-offer-body>${U.content(P.earlierVersion(b, o, visibleCaution(html, id)))}</div>`;
    },
  );
  assert.equal(count, b.offers.length - 1);
  const table = opened
    .replace('id="all-terms">', 'id="all-terms" open>')
    .replace(
      "<div data-offer-body></div>",
      () => `<div data-offer-body>${U.content(P.comparison(b))}</div>`,
    );
  assert.ok(table.includes("<td>"));
  return table;
}

export function measure(html) {
  const start = html.indexOf('<div class="offer-desk">');
  assert.notEqual(start, -1);
  const desk = html.slice(start + '<div class="offer-desk">'.length);
  const disclosures = [];
  let stops = 0,
    controls = 0;
  for (const [tag] of desk.matchAll(
    /<\/?(?:details|summary|button|select|input|textarea|a)\b[^>]*>/gi,
  )) {
    if (tag.startsWith("<details")) disclosures.push(/\sopen\b/.test(tag) ? "open" : "summary");
    else if (tag.startsWith("</details")) disclosures.pop();
    else if (tag.startsWith("</summary") && disclosures.at(-1) === "summary")
      disclosures[disclosures.length - 1] = "closed";
    else if (/^<(?:summary|button|select|input|textarea|a)\b/.test(tag)) {
      controls++;
      if (!disclosures.includes("closed")) stops++;
    }
  }
  assert.equal(disclosures.length, 0);
  const count = (re) => (desk.match(re) ?? []).length;
  return {
    bytes: Buffer.byteLength(desk),
    stops,
    controls,
    panels: count(/class="version-work"/g),
    cells: count(/<td>/g),
    concerns: count(/data-act="concern"/g),
    articles: count(/<article id="offer-/g),
  };
}
