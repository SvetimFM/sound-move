import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as Copies from "../src/copies.mjs";
import * as E from "../src/engine.mjs";
import * as FileView from "../src/fileview.mjs";
import * as FileWords from "../src/filewords.mjs";
import * as F from "../src/forms.mjs";
import * as U from "../src/ui.mjs";
import { guide } from "./helpers.mjs";

const page = (step) => U.content(F.sheet(step));

test("B1787, B1792, B1793 · the choice is available in Spanish before a password or a plain copy", () => {
  const b = guide();
  for (const enabled of [true, false]) {
    const form = page(Copies.save(b, false, enabled, "es"));
    assert.ok(form.includes("Guardar una copia privada"), "Offer the file choices in Spanish");
    assert.match(form, /Guardar sin contraseña/);
    assert.match(form, /inventario.*pagos/);
    assert.doesNotMatch(
      form,
      /Descargar JSON|Download plain|Keep a private|copyPass" name|<form|type="submit"/,
    );
    assert.match(form, /data-act="contacts" data-id="es"/);
    if (enabled) {
      assert.match(form, /No se puede recuperar la contraseña/);
      assert.equal(form.match(/type="password"/g)?.length, 2);
    } else {
      assert.match(form, /Web Crypto/);
      assert.doesNotMatch(form, /type="password"|data-act="copyNext"/);
    }
  }
  const plain = page(Copies.plain(b, "es"));
  assert.match(plain, /Cualquier persona.*leer.*cambiar/);
  assert.match(plain, /Descargar JSON sin contraseña/);
  assert.doesNotMatch(plain, /Anyone|Prepare|Download plain/);
});

const versions = [
  "fixtures/SeattleBook/example",
  "vectors/seattle-portable",
  "vectors/seattle-planner",
  "vectors/seattle-choices",
  "vectors/seattle-release",
  "vectors/seattle-shifts",
  "fixtures/SeattleServiceFile/seattle",
  "fixtures/SeattleRentalFile/apartment",
  "fixtures/SeattleReleaseFile/seattle",
  "fixtures/SeattleSeparateFile/example",
  "fixtures/SeattleShiftFile/seattle",
  "fixtures/SeattleDecisionFile/seattle",
  "fixtures/SeattleMailFile/complete",
  "fixtures/SeattleMailFile/closed",
  "fixtures/SeattleMailFile/example",
  "vectors/seattle-off-load",
  "vectors/seattle-mail",
  "vectors/seattle-bids",
  "vectors/seattle-counts",
  "vectors/seattle-hourly",
  "vectors/seattle-weight",
];
const imported = (id) =>
  E.parseBook(readFileSync(new URL(`../../schemas/${id}.json`, import.meta.url), "utf8"));
test("B1789–1791, B1804–1809, B1811 · bilingual file review of each supported generation leaves the move and checks untouched", () => {
  const current = guide();
  const existing = E.serialize(current);
  for (const id of versions) {
    const b = imported(id);
    const original = E.serialize(b);
    const offerFacts = b.offers.map((o) => E.versionCheck(b, o).concerns);
    const state = { pending: true, dirty: true, active: true };
    const step = FileView.preview(
      b,
      true,
      current,
      state,
      () => assert.fail("No automatic acceptance"),
      "es",
    );
    const es = page(step);
    assert.match(es, /reemplazar la mudanza/, id);
    assert.match(es, /Revisar los detalles del archivo en inglés/, id);
    assert.match(es, /Comprobar la última descarga/, id);
    assert.match(es, /class="danger"/, id);
    assert.doesNotMatch(es, /undefined|NaN|\[object Object\]|>null</, id);
    const content = U.content(FileView.comparison(b, null, "es"));
    assert.match(content, /Tipo de mudanza/);
    assert.ok(content.includes(FileWords.text("es")(b.stage)), id);
    assert.ok(content.includes(FileWords.text("es")(b.profile.method)), id);
    if (b.walks) assert.match(es, /notas del alquiler.*documentos firmados/);
    if (b.mail) assert.match(es, /Pasos revisados para el correo/);
    if (b.shifts) assert.match(es, /Registros de la cuadrilla sin terminar/);
    if (b.deliveryReports) assert.match(es, /informes de entrega, las fechas/);
    if (b.planning?.costs.length) assert.match(es, /comprobar precios, cobertura y fuentes/);
    if (E.cargo(b).held) assert.match(es, /Llevadas a casa por separado/);
    if (E.reservations(b).some((r) => E.utilityHome(r.kind)))
      assert.match(es, /aviso no activa ni cancela/);
    if (offerFacts.flat().length) assert.match(es, /contactos independientes/);
    assert.equal(FileWords.translate(step, "en"), step);
    assert.match(page(step), /Open this move/);
    assert.equal(page(FileWords.translate(step, "es")), es);
    assert.deepEqual(
      b.offers.map((o) => E.versionCheck(b, o).concerns),
      offerFacts,
      id,
    );
    assert.equal(E.serialize(b), original, id);
    assert.equal(E.serialize(current), existing, id);
    const save = page(Copies.save(b, false, true, "es"));
    if (b.walks) assert.match(save, /notas privadas del alquiler/);
    if (b.shifts) assert.match(save, /lecturas previas/);
    if (b.choices) assert.match(save, /límite de gastos/);
    if (b.deliveryReports) assert.match(save, /informes de entrega/);
  }
});
test("B1805–1808 · same route, two prices, no automatic merge, office dispute still visible", () => {
  const first = guide();
  const second = E.parseBook(
    readFileSync(new URL("../samples/delivery.json", import.meta.url), "utf8"),
  );
  const en = U.content(FileView.comparison(first, second, "en"));
  const es = U.content(FileView.comparison(first, second, "es"));
  for (const body of [en, es]) {
    for (const key of ["type", "choice", "paid", "pickup", "issues", "pieces"])
      assert.ok(body.includes(`data-compare="${key}"`), key);
    for (const same of ["route", "extra", "offers"])
      assert.ok(!body.includes(`data-compare="${same}"`), same);
    assert.match(body, /\$200\.00/); // 250 paid, 50 refunded
    assert.match(body, /\$300\.00/);
    assert.match(body, /\$2,400\.00/); // same extra requested, separate from money paid
    assert.match(body, /\$4,850\.00/);
    assert.match(body, /\$1,700\.15/);
  }
  assert.match(es, /no se combinan/);
  const visible = page(
    FileView.preview(first, false, second, { dirty: true }, () => {}, "es"),
  ).split('<div lang="en">')[0];
  assert.match(visible, /La oficina negó/);
  assert.match(visible, /inactivo o tenía restricciones/);
  assert.match(visible, /números de teléfono eran distintos/);
  const proposed = structuredClone(first);
  proposed.profile.pickupOn = null;
  const offer = E.chosen(proposed);
  offer.terms.pickup = { earliestOn: "2027-01-08", latestOn: "2027-01-09" };
  let esDates = U.content(FileView.comparison(proposed, first, "es"));
  assert.match(esDates, /8 ene 2027 – 9 ene 2027 · según la oferta/);
  offer.terms.pickup = null;
  esDates = U.content(FileView.comparison(proposed, first, "es"));
  assert.match(esDates, /Fecha pendiente/);
  proposed.profile.fromCity = `${"A".repeat(110)} <Casa>`;
  const display = U.content(FileView.comparison(proposed, first, "es"));
  assert.ok(display.includes("A".repeat(110)));
  assert.doesNotMatch(display, /<Casa>/);
  assert.match(display, /&lt;Casa&gt;/);
});
test("B1794, B1799, B1801 · translation has no download authority of its own and does not renew it", async () => {
  const b = guide(),
    session = new Copies.Session();
  let writes = 0;
  const write = () => {
    writes++;
  };
  const step = await Copies.prepare(
    b,
    "Siempre con cinco palabras nuevas",
    "Siempre con cinco palabras nuevas",
    "es",
  );
  assert.equal(session.pending(b), false);
  assert.equal(FileWords.translate(step, "en"), step);
  assert.throws(() => session.request(b, { ...step }, write), /Choose how/);
  assert.throws(() => session.request(guide(), step, write), /Choose how/);
  assert.equal(writes, 0);
  FileWords.translate(step, "es");
  const check = session.request(b, step, write);
  assert.equal(check.fileLang, "es");
  FileWords.translate(step, "en");
  assert.throws(() => session.request(b, step, write), /Choose how/);
  assert.equal(writes, 1);
  assert.equal(session.pending(b), true);
  const edited = E.update(b, (n) => {
    n.profile.fromCity = "Edmonds";
  });
  const restored = E.update(edited, (n) => {
    n.profile.fromCity = b.profile.fromCity;
  });
  assert.equal(session.pending(edited), false);
  assert.equal(session.pending(restored), false);
  assert.equal(FileWords.issue(new Error("sensitive filename")), "cancelled");
  assert.doesNotMatch(FileWords.text("es")("cancelled"), /sensitive filename/);
});
