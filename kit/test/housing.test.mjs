import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import test from "node:test";
import { housingFile } from "../build-housing.mjs";
import { destination, source } from "../make-housing.mjs";
import * as Aid from "../src/assistance.mjs";
import { find } from "../src/helpmatch.mjs";
import { results, route } from "../src/helpview.mjs";
import * as Housing from "../src/housing.mjs";
import * as Guide from "../src/housingview.mjs";
import { content, html } from "../src/markup.mjs";

const read = (name) => readFileSync(new URL(name, import.meta.url));
const samples = JSON.parse(read("../../schemas/vectors/renter-help.json"));
const langs = ["en", "es"];
const text = (pair, i) => content(html`${pair[i]}`);
const labels = Housing.topics.map((row) => row.key);
const numbers = {
  screening: ["1-855-657-8387", "tel:+18556578387"],
  family: ["206-245-1026", "tel:+12062451026"],
  youth: ["1-800-495-7802", "tel:+18004957802"],
  referral: ["211", "tel:211"],
  backup: ["1-877-211-9274", "tel:+18772119274"],
  city: ["206-684-5700", "tel:+12066845700"],
};
// Deliberate second list. Verify destination, scope and phone numbers
// with the source review before editing the public directory or this list.
const pages = {
  state: [
    "www.washingtonlawhelp.org/en/respond-eviction-lawsuit",
    "www.washingtonlawhelp.org/es/respondiendo-una-demanda-de-desalojo",
  ],
  shelter: ["kcrha.org/find-services/for-people-experiencing-homelessness/"],
  weather: ["kcrha.org/severe-weather-shelter/"],
  family: ["www.marysplaceseattle.org/get-help"],
  youth: ["youthcare.org/contact/"],
  seattle: [
    "www.seattle.gov/rentinginseattle/renters/managing-the-rental-relationship/receiving-notice-from-your-landlord",
  ],
  county: [
    "kingcounty.gov/en/dept/dchs/human-social-services/housing-homeless-services/homeowners-renter-resources",
  ],
  intake: ["www.uwkc.org/renthelp/"],
  increase: [
    "www.seattle.gov/rentinginseattle/renters/moving-out/economic-displacement-relocation-assistance/edra-application",
  ],
  terms: ["www.seattle.gov/a/130804"],
  development: [
    "seattle.gov/construction-and-inspections/codes/codes-we-enforce-%28a-z%29/tenant-relocation-assistance-ordinance",
  ],
  charges: ["app.leg.wa.gov/RCW/default.aspx?cite=59.18.610"],
  city: ["seattle.gov/construction-and-inspections/codes/common-code-questions/move-in-charges"],
  listing: [
    "consumer.ftc.gov/articles/rental-listing-scams",
    "consumidor.ftc.gov/articulos/estafas-de-listados-de-propiedades-en-alquiler",
  ],
  recovery: [
    "consumer.ftc.gov/articles/what-do-if-you-were-scammed",
    "consumidor.ftc.gov/articulos/que-hacer-si-lo-estafaron",
  ],
  hours: ["crisisconnections.org/programs/211-basic-needs-resources/"],
  statewide: ["wa211.org/"],
  writ: [
    "www.washingtonlawhelp.org/en/i-received-writ-restitution",
    "www.washingtonlawhelp.org/es/recibi-una-orden-judicial-de-restitucion",
  ],
  storage: ["app.leg.wa.gov/RCW/default.aspx?cite=59.18.312"],
  lockout: [
    "www.washingtonlawhelp.org/en/illegal-lock-outs-and-utility-shut-offs",
    "www.washingtonlawhelp.org/es/cierres-de-puertas-y-cortes-de-servicios-publicos-ilegales",
  ],
};
const pageURL = (key, i) => `https://${pages[key][i] ?? pages[key][0]}`;
const attrs = (markup, attr) =>
  Array.from(markup.matchAll(new RegExp(`\\s${attr}="([^"]*)"`, "gi")), (m) => m[1]);
const contacts = {
  court: ["scopeWA", "screening"],
  shelter: ["scopeKing", "family", "referral", "backup", "youth"],
  notice: ["scopeNotice", "city", "referral", "backup"],
  arrears: ["scopeKing", "referral", "backup"],
  increase: ["scopeCity", "city"],
  building: ["scopeCity", "city"],
  deposit: ["scopeBoth", "city", "referral", "backup"],
  listing: ["scopeUS"],
};
test("B1608–1617, B1629, B1637–1641 • each script has the reviewed scope and only deliberate contact actions", () => {
  assert.deepEqual(labels, Object.keys(contacts));
  assert.deepEqual(Object.keys(Housing.phones), Object.keys(numbers));
  assert.deepEqual(Object.keys(Housing.resources), Object.keys(pages));
  for (const [key, sites] of Object.entries(pages))
    assert.deepEqual(
      Housing.resources[key].slice(2),
      sites.map((s) => `https://${s}`),
    );
  for (const [i, lang] of langs.entries()) {
    const menu = Guide.sheet(lang);
    const body = content(menu.body);
    for (const key of ["screening", "family", "referral", "backup"])
      assert.ok(body.includes(numbers[key][1]));
    assert.ok(body.indexOf(text(Aid.words.danger, i)) < body.indexOf("tel:"));
    for (const row of Housing.topics) {
      assert.deepEqual([row.scope, ...row.contacts], contacts[row.key]);
      const detail = Guide.next(menu.housing, "open", row.key);
      assert.equal(Guide.title(row.key, lang), row.title[i]);
      const view = content(detail.body);
      for (const phrase of [
        Housing.words[row.scope],
        row.title,
        row.lead,
        row.script,
        ...row.detail,
        Aid.words.danger,
        Housing.words.check,
        Housing.words.note,
        Housing.words.reminder,
      ]) {
        assert.ok(view.includes(text(phrase, i)), phrase[i]);
      }
      assert.doesNotMatch(
        view,
        /<(?:form|input|textarea|select|iframe|script|img)\b|tel:911|mailto:/i,
      );
      const sites = row.contacts.includes("referral")
        ? [...row.resources, "hours", "statewide"]
        : row.resources;
      assert.deepEqual(attrs(view, "href"), [
        ...row.contacts.map((key) => numbers[key][1]),
        ...sites.map((key) => pageURL(key, i)),
      ]);
      for (const key of row.contacts) {
        const [printed, dial] = numbers[key];
        const label = text(Housing.phones[key], i + 1);
        assert.ok(view.includes(`href="${dial}"><span>${label}</span><strong>${printed}</strong>`));
        assert.match(view, /<q lang="en">Spanish interpreter, please\.<\/q>/);
      }
      assert.equal(
        view.includes(text(Housing.words.phoneHours, i)),
        row.contacts.includes("referral"),
      );
      for (const site of sites) {
        assert.ok(view.includes(text(Housing.resources[site], i)));
        assert.ok(
          view.includes(
            `href="${pageURL(site, i)}" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer"`,
          ),
        );
      }
      assert.equal(
        (view.match(/<small>\(En inglés\)<\/small>/g) ?? []).length,
        i ? sites.filter((k) => pages[k].length === 1).length : 0,
      );
      const cross = Guide.next(detail.housing, "open", "court");
      assert.equal(cross !== null, ["notice", "arrears"].includes(row.key));
      assert.equal(!!cross, view.includes('data-id="open" data-extra="court"'));
      assert.deepEqual(Guide.next(detail.housing, "switch").housing, {
        lang: langs[1 - i],
        topic: row.key,
      });
      assert.deepEqual(Guide.next(detail.housing, "all").housing, menu.housing);
      for (const [act, other] of [
        ["open", "submit"],
        ["open", "listing"],
        ["all", "other"],
        ["switch", "gone"],
        ["packet", "EN"],
        ["share", ""],
      ]) {
        assert.equal(Guide.next(detail.housing, act, other), null);
      }
    }
  }
});

test("B1610–1628, B1647–1651 • distinguish immediate help, separate notices, uncertain aid and timing in both languages", () => {
  const detail = (key, i) => {
    const row = Housing.topics.find((t) => t.key === key);
    return [row.lead, ...row.detail, row.paper].map((pair) => pair[i]).join(" ");
  };
  for (const [key, en, es] of [
    [
      "court",
      /Unlawful Detainer.+does not count as a response.+attend the hearing/,
      /Unlawful Detainer.+no.+respuesta.+asiste a la audiencia/,
    ],
    [
      "court",
      /Notice of Appearance.+Order to Show Cause.+Writ of Restitution.+written request.+landlord.+three days after service of the writ.+storage costs.+disability/,
      /Aviso de Comparecencia.+Order to Show Cause.+orden de restitución.+solicitud escrita.+propietario.+tres días después.+costos.+discapacidad/,
    ],
    [
      "notice",
      /locked you out or cut services.+legal help immediately/,
      /impide entrar o cortó servicios.+ayuda legal de inmediato/,
    ],
    ["shelter", /each day.+guaranteed/, /cada día.+garantiza/],
    ["notice", /review the notice.+court date/, /revisar el aviso.+fecha de audiencia/],
    [
      "arrears",
      /selection.+uncertain.+previous address.+new move-in costs/,
      /selección.+inciert.+otra vivienda.+gastos de entrada/,
    ],
    [
      "increase",
      /written notice.+before the increase.+later of 180 days.+receiving.+60 days.+takes effect/,
      /por escrito.+antes de.+más tarde.+180 días.+recib.+60 días/,
    ],
    ["building", /30 days.+tenant packet.+TRAO/, /30 días.+paquete.+TRAO/],
    [
      "deposit",
      /at most 25%.+and no last month.+Holding fees.+six months.+six equal/,
      /máximo el 25 %.+y no.+seis meses.+seis cuotas/,
    ],
    [
      "listing",
      /bank or payment provider.+number or app you know.+Recovery is uncertain/,
      /banco o servicio.+conozcas.+recu/i,
    ],
  ]) {
    assert.match(detail(key, 0), en);
    assert.match(detail(key, 1), es);
  }
});

test("B1613, B1631–1633, B1652–1654 • reach every section in ordinary words and keep safety ahead of a second topic", () => {
  assert.deepEqual(Object.keys(samples.topics), labels);
  for (const row of Housing.topics) {
    const prompts = samples.topics[row.key];
    assert.ok(prompts.length >= 20);
    for (const question of [...prompts, ...row.title]) {
      const found = find(question);
      const emergency =
        samples.safety.includes(question) || question === "necesitamos albergue de emergencia";
      const first = found.choices[emergency ? 1 : 0];
      assert.equal(!!found.choices[0].safety, emergency, question);
      assert.deepEqual(first, { key: "housing", housing: row.key, concern: null }, question);
      for (const [i, l] of langs.entries()) {
        const items = content(results(found, l, "closed"));
        assert.ok(
          items.includes(text(row.title, i)) && items.includes(text(row.summary, i)),
          question,
        );
        assert.deepEqual(route(first.key, l, first.concern, first.housing), [
          "rentHelp",
          l,
          row.key,
        ]);
      }
    }
  }
  for (const question of samples.safety) {
    const { choices } = find(question);
    assert.deepEqual(choices[0], { key: "urgent", concern: null, safety: true }, question);
    assert.equal(choices[1].key, "housing", question);
    assert.ok(["shelter", "notice"].includes(choices[1].housing));
  }
  for (const question of samples.unknown)
    assert.deepEqual(find(question).choices[0], { key: "housing", concern: null }, question);
  for (const [goal, questions] of Object.entries(samples.others))
    for (const q of questions) assert.equal(find(q).choices[0]?.key, goal, q);
  for (const q of samples.unrelated) assert.notEqual(find(q).choices[0]?.key, "housing", q);
  for (const q of samples.also)
    assert.deepEqual(
      find(q)
        .choices.map((m) => m.key)
        .slice(0, 2),
      ["housing", "mail"],
    );
  for (const q of samples.otherService) {
    const ranking = find(q).choices;
    assert.equal(ranking[0].housing, "notice");
    assert.equal(ranking[1].key, "utility");
  }
  assert.ok(samples.unrelated.length >= 118 && Object.values(samples.topics).flat().length >= 207);
  assert.deepEqual(route("housing", "es", null, "__proto__"), ["rentHelp", "es", ""]);
});

test("B1635–1640 • generation rejects unsafe website, extra phone data, missing scope and silent drift", () => {
  assert.equal(source(), readFileSync(destination, "utf8"));
  for (const mutate of [
    (d) => (d.resources.state[2] = "http://www.washingtonlawhelp.org/"),
    (d) => (d.resources.intake[2] = "https://www.uwkc.org.example.invalid/"),
    (d) => (d.resources.state[2] = "https://other@www.washingtonlawhelp.org/"),
    (d) => (d.resources.state[2] += "?address=location"),
    (d) => (d.resources.state[3] += "#send"),
    (d) => d.resources.listing.push("https://example.invalid"),
    (d) => (d.resources.listing[3] = ""),
    (d) => d.words.quick.pop(),
    (d) => (d.words.title[0] = "control\ntext"),
    (d) => (d.phones.backup[0] = "211"),
    (d) => (d.phones.screening[0] = "911"),
    (d) => d.phones.screening.push("tel:911"),
    (d) => (d.phones.family[0] = "206-245-1026,4"),
    (d) => (d.topics[0].scope = "title"),
    (d) => (d.topics[0].resources = []),
    (d) => d.topics[0].contacts.push("notAContact"),
    (d) => d.topics[0].contacts.push("screening"),
    (d) => (d.topics[0].key = d.topics[1].key),
    (d) => d.topics[1].contacts.pop(),
    (d) => d.topics[2].contacts.splice(2, 1),
    (d) => (d.topics[3].detail = []),
  ]) {
    const sample = structuredClone({ ...Housing });
    mutate(sample);
    assert.throws(() => source(sample));
  }
});
test("B1640–1643 • one borrowed-phone page, no script, upload, remote content, or dependency on an open move", () => {
  const doc = housingFile();
  assert.equal(doc, housingFile());
  assert.ok(Buffer.byteLength(doc) < 120 * 1024);
  assert.match(doc, /meta name="viewport" content="width=device-width,initial-scale=1"/);
  assert.match(doc, /meta name="referrer" content="no-referrer"/);
  assert.match(doc, /meta name="format-detection" content="telephone=no"/);
  assert.doesNotMatch(
    doc,
    /<(?:script|input|form|button|object|link|video|audio|iframe|embed|img|svg|base|canvas|textarea)\b|\s(?:src|style|on[a-z]+|ping|action)=|@import|url\s*\(|mailto:|javascript:/i,
  );
  const style = doc.match(/<style>([\s\S]+)<\/style>/)[1];
  const hash = createHash("sha256").update(style).digest("base64");
  assert.ok(
    doc.includes(
      `default-src 'none'; style-src 'sha256-${hash}'; script-src 'none'; connect-src 'none'; form-action 'none'; base-uri 'none'; object-src 'none'; frame-src 'none'`,
    ),
  );
  assert.deepEqual(attrs(doc, "id"), ["es", "en"]);
  assert.match(style, /#es,\s*\.phone-view#es:target ~ #en\s*\{\s*display: none;/);
  assert.match(style, /\.phone-view#es:target\s*\{\s*display: block;/);
  assert.match(style, /@media print[\s\S]*main\s*\{\s*display: none;/);
  const raw = read(`../../ios/Homer/Paper/${Guide.sheetName}`);
  for (const [i, lang] of langs.entries()) {
    const article = doc.split(`id="${lang}" tabindex="-1">`)[1].split("</article>")[0];
    assert.equal(article.match(/<h1>/g)?.length, 1);
    assert.equal(article.match(/<details>/g)?.length, 8);
    assert.equal(article.match(/<summary>/g)?.length, 8);
    assert.ok(article.indexOf("911") < article.indexOf("tel:"));
    const anchors = attrs(article, "href");
    const expected = [
      `#${langs[1 - i]}`,
      ...Object.values(numbers).map((p) => p[1]),
      ...Object.keys(pages).map((k) => pageURL(k, i)),
    ];
    const sep = "data:application/pdf;base64,";
    assert.deepEqual(new Set(anchors.filter((url) => !url.startsWith(sep))), new Set(expected));
    const copies = anchors.filter((url) => url.startsWith(sep));
    assert.equal(copies.length, 1);
    assert.deepEqual(attrs(article, "download"), [Guide.sheetName]);
    assert.deepEqual(Buffer.from(copies[0].slice(sep.length), "base64"), raw);
    const checked = anchors.filter((url) => url.startsWith("https:")).length;
    assert.equal(
      attrs(article, "referrerpolicy").filter((v) => v === "no-referrer").length,
      checked,
    );
    assert.equal(attrs(article, "rel").filter((v) => v === "noopener noreferrer").length, checked);
    for (const row of Housing.topics) {
      for (const pair of [row.title, row.summary, row.lead, row.script, ...row.detail])
        assert.ok(article.includes(text(pair, i)), row.key);
    }
  }
  const print = content(Guide.paper());
  assert.ok(doc.includes(print));
  assert.doesNotMatch(print, /id=|href=|<button|<input|data-act|<details|<summary/);
  for (const [digits] of Object.values(numbers))
    assert.equal(print.split(`<strong>${digits}</strong>`).length - 1, 2);
  for (const row of Housing.topics)
    for (const i of [0, 1]) assert.ok(print.includes(text(row.paper, i)));
});

function luminance(hex) {
  const rgb = hex.match(/[a-f0-9]{2}/g).map((value) => Number.parseInt(value, 16) / 255);
  return rgb
    .map((x) => (x <= 0.04045 ? x / 12.92 : ((x + 0.055) / 1.055) ** 2.4))
    .reduce((sum, v, k) => sum + v * [0.2126, 0.7152, 0.0722][k], 0);
}
test("B1642 • both palettes, focus, large text and narrow window accommodations", () => {
  const css = read("../src/housing.css").toString(),
    phone = read("../src/housingphone.css").toString();
  for (const section of phone.split("@media screen and (prefers-color-scheme: dark)")) {
    const colors = Object.fromEntries(
      Array.from(section.matchAll(/--(\w+): (#\w+);/g), (m) => [m[1], luminance(m[2])]),
    );
    for (const name of ["ink", "secondary", "pine", "umber", "ring"]) {
      for (const bg of ["paper", "wash"]) {
        const [a, b] = [colors[name], colors[bg]].sort((a, b) => a - b);
        assert.ok((b + 0.05) / (a + 0.05) >= (name === "ring" ? 3 : 4.5), `${name} on ${bg}`);
      }
    }
  }
  assert.match(css, /min-height: 44px/);
  assert.match(css, /white-space: normal;\s*overflow-wrap: anywhere/);
  assert.match(css, /:focus-visible\s*\{\s*outline:/);
  assert.match(css, /max-height: 32rem[^{]+max-width: 20rem[\s\S]*overflow-y: auto/);
  assert.match(css, /forced-colors: active/);
  assert.doesNotMatch(css + phone, /user-scalable=no|maximum-scale|text-overflow:\s*ellipsis/);
});
