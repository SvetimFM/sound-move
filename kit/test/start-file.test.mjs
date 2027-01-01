import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { phones, sites, words } from "../src/assistance.mjs";
import { words as call } from "../src/callwords.mjs";

const source = readFileSync(new URL("../start.txt", import.meta.url), "utf8");
const [card, rest] = source.split("\n\nHOMER SEATTLE  /  MOVING GUIDE\n");
const lines = card.split("\n");
const printed = (s) => s.toLowerCase().replace(/\s+/gu, " ");
const includes = (where, value) => assert.ok(printed(where).includes(printed(value)), value);

test("B2453–2457 · first text view works before opening anything else", () => {
  assert.ok(source.startsWith("HOMER SEATTLE  /  HELP NOW · AYUDA AHORA\n"));
  assert.ok(rest);
  for (const line of lines) assert.ok([...line].length <= 40, line);
  const lead = lines.slice(0, 18).join("\n");
  assert.deepEqual(lead.match(/911/g), ["911", "911"]);
  assert.match(lead, /Immediate danger in the US\?\nGet to safety and call 911\./);
  assert.match(lead, /Peligro inmediato en EE\. UU\.\?\nPonte a salvo y llama al 911\./);
  assert.match(lead, /whole trip/);
  assert.match(lead, /todos los tramos del viaje/);
  assert.deepEqual(source.match(/\b1-\d{3}-\d{3}-\d{4}\b/g), [
    phones.washington,
    phones.interstate,
  ]);
  assert.ok(
    lead.includes(
      `Only within Washington\nSolo dentro de Washington\nWashington UTC    ${phones.washington}`,
    ),
  );
  assert.ok(
    lead.includes(
      `Between US states\nEntre estados de EE. UU.\nFMCSA             ${phones.interstate}`,
    ),
  );
  assert.doesNotMatch(lead, /\.html|PDF|desktop|computadora|https:|account|contraseña/iu);
});

test("B2458, B2459 · each office has its own current days, times, zone and destination", () => {
  const wa = card.slice(card.indexOf("UTC · Pacific"), card.indexOf("FMCSA · Eastern"));
  const federal = card.slice(card.indexOf("FMCSA · Eastern"), card.indexOf("\nENGLISH\n"));
  for (const [text, days, time, site] of [
    [wa, words.waHours, words.waClock, sites.waHelp],
    [federal, words.federalHours, words.federalClock, sites.federalHelp],
  ]) {
    for (const label of days) for (const part of label.split(" · ")) includes(text, part);
    for (const clock of time) includes(text, clock);
    assert.deepEqual(text.match(/https:\S+/g), [site]);
  }
  assert.deepEqual(source.match(/https?:\S+/g), [sites.waHelp, sites.federalHelp]);
  assert.doesNotMatch(wa, /Eastern|hora del Este/iu);
  assert.doesNotMatch(federal, /Pacific|Pacífico/iu);
});

test("B2463 · both PDF handouts work from the ZIP with no browser or computer", () => {
  const lead = card.split("\nENGLISH\n")[0];
  const [en, es] = rest.split("HOMER SEATTLE  /  GUÍA PARA LA MUDANZA");
  assert.ok(lead.includes("English · page 1\nEspañol · página 2"));
  for (const name of ["Moving day - Seattle.pdf", "Rent help - Seattle and King County.pdf"]) {
    assert.ok(lead.split("\n").includes(name));
    for (const block of [en, es]) assert.ok(block.includes(name));
  }
  assert.match(en, /Moving day - Seattle\.pdf[^\n]*\n?.{0,30}page 1/iu);
  assert.match(es, /Moving day - Seattle\.pdf[^\n]*\n?.{0,30}página 2/iu);
  assert.match(en, /Rent help - Seattle and King County\.pdf[^\n]*\n?.{0,30}page 1/iu);
  assert.match(es, /Rent help - Seattle and King County\.pdf[^\n]*\n?.{0,30}página 2/iu);
  assert.ok(en.indexOf("Moving day - Seattle.pdf") < en.indexOf("Homer Seattle.html"));
  assert.ok(es.indexOf("Moving day - Seattle.pdf") < es.indexOf("Homer Seattle.html"));
});

test("B2456, B2494 · with just the text file, protect the account before or after giving a code", () => {
  const first = card.split("\nENGLISH\n")[0];
  const marker = "Money or codes / Dinero o códigos";
  const offset = first.indexOf(marker);
  assert.ok(offset > first.indexOf("Rent help - Seattle and King County.pdf"));
  assert.equal(first.indexOf(marker, offset + 1), -1);
  const steps = first.slice(offset).trim();
  assert.ok(steps.split("\n").length <= 20);
  const [en, es] = steps.split("\n\n");
  for (const part of [
    "Never share a login code",
    "suspect a scam",
    "bank or payment service now",
    "ask if they can reverse the payment",
    "shared a code",
    "provider of that account right away",
    "your usual app or the number on your card or statement",
  ]) {
    includes(en, part);
  }
  for (const part of [
    "No compartas códigos de acceso",
    "sospechas una estafa",
    "avisa ya al banco o servicio de pago",
    "pregunta si pueden revertir el pago",
    "diste un código",
    "de inmediato al proveedor de esa cuenta",
    "tu aplicación habitual o el número de tu tarjeta o estado de cuenta",
  ]) {
    includes(es, part);
  }
  assert.doesNotMatch(steps, /[0-9@]|https?:|\.pdf|\.html|\.com|www\.|\.gov/iu);
});

test("B2460, B2496 · call the listed office about a deposit without opening the planner", () => {
  const [en, es] = card.split("\nENGLISH\n")[1].split("\nESPAÑOL\n");
  for (const part of [
    "before paying a deposit",
    "call the company at the number in the official registry",
    "Did you issue this estimate?",
    "Who will move my things?",
    "Who gets paid?",
    "ask for written answers",
    "compare offers on page 3 of the EN worksheet",
  ]) {
    includes(en, part);
  }
  for (const part of [
    "antes de dar un anticipo",
    "llama a la empresa al número del registro oficial",
    "¿Este presupuesto es de ustedes?",
    "¿Quién hará la mudanza?",
    "¿Quién cobra?",
    "Pide las respuestas por escrito",
    "compara ofertas en la página 3 de la hoja de trabajo en español",
  ]) {
    includes(es, part);
  }
  for (const block of [en, es]) assert.doesNotMatch(block, /https?:|\.html|@|www\./iu);
});

test("B2456–2461 · a caller with a PDF reader and someone with the full guide each have a path in either language", () => {
  const [en, es] = card.split("\nENGLISH\n")[1].split("\nESPAÑOL\n");
  for (const word of [
    "Hours can change",
    "whole trip",
    "supervisor",
    "where your things are",
    "payments made or offered",
    "claim with the mover",
    "EN file",
    "Page 1",
    "page 4",
    "copy private",
  ])
    includes(en, word);
  for (const word of [
    "horarios pueden cambiar",
    "todo el trayecto",
    "supervisor",
    "dónde están tus cosas",
    "pagaste u ofreciste pagar",
    "reclamo a la empresa",
    "de ES",
    "página 1",
    "la 4",
    "en privado",
  ])
    includes(es, word);
  const [full, spanish] = rest.split("HOMER SEATTLE  /  GUÍA PARA LA MUDANZA");
  for (const [copy, index] of [
    [full, 0],
    [spanish, 1],
  ]) {
    for (const text of [
      words.talk[index],
      call.entry[0],
      "Report 7",
      "Find an issue",
      "Find reports",
      "Save copy",
      "Open a copy",
      "Homer Seattle.html",
    ])
      includes(copy, text);
  }
});
