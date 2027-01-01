import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { destination, source } from "../make-services.mjs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as P from "../src/pages.mjs";
import * as Services from "../src/services.mjs";
import * as U from "../src/ui.mjs";
import * as Utilities from "../src/utilities.mjs";
import { dataFor, reopen, show } from "./helpers.mjs";

const sample = () =>
  E.parseBook(
    readFileSync(
      new URL("../../schemas/fixtures/SeattleServiceFile/seattle.json", import.meta.url),
      "utf8",
    ),
  );
const sheet = (view) => U.content(F.sheet(view));
const renter = { role: "renter", payer: "shared", electric: "cityLight", water: "spu" };
function pages(b, home = "old", lang = "en") {
  const next = (view, action, values = {}) => Utilities.advance(b, view, dataFor(values), action);
  const page = Utilities.open(b, home, lang);
  return { next, page };
}
test("all 162 answers use identical decision branches in English, Spanish and Swift", () => {
  assert.equal(readFileSync(destination, "utf8"), source());
  let n = 0;
  for (const home of ["old", "new"])
    for (const role of Services.choices.role)
      for (const electric of Services.choices.electric)
        for (const payer of Services.choices.payer)
          for (const water of Services.choices.water) {
            const answers = { role, electric, payer, water };
            const { power, water: waterPlan, links, ask } = Services.plan({ home, ...answers });
            assert.equal(power.length, 2);
            assert.equal(power.includes("reportPower"), electric === "cityLight");
            assert.equal(power.includes("verifyPower"), electric === "unsure");
            assert.equal(power.includes("endDirect"), payer === "direct" && home === "old");
            assert.equal(power.includes("startDirect"), payer === "direct" && home === "new");
            assert.equal(power.includes("findPayer"), payer === "unsure");
            assert.equal(power.includes("othersAccount"), payer === "shared");
            assert.equal(waterPlan.includes("tenantWater"), role === "renter" && water === "spu");
            assert.equal(
              waterPlan.includes("tenantOld"),
              role === "renter" && water === "spu" && home === "old",
            );
            assert.equal(
              waterPlan.includes("tenantNew"),
              role === "renter" && water === "spu" && home === "new",
            );
            assert.equal(waterPlan.includes("ownerWater"), role === "owner" && water === "spu");
            assert.equal(waterPlan.includes("unsureWater"), role === "unsure" && water === "spu");
            assert.equal(waterPlan.includes("split"), water === "spu");
            assert.equal(waterPlan.includes("verifyWater"), water === "unsure");
            assert.deepEqual(ask, [home === "old" ? "askOld" : "askNew"]);
            assert.equal(links.includes("cityPortal"), electric === "cityLight" || water === "spu");
            for (const lang of ["en", "es"]) {
              const { next, page } = pages(null, home, lang);
              const r = sheet(next(page, "next", answers));
              const expected = Services.text(lang);
              for (const key of [
                ...ask,
                ...power,
                ...waterPlan,
                ...links,
                "pause",
                "scamSource",
                "support",
                "billHelp",
                "proof",
              ])
                assert.ok(r.includes(U.content(U.html`${expected[key]}`)), key);
              assert.equal(/10 (business days|días hábiles)/u.test(r), electric === "cityLight");
              assert.equal(r.includes(Services.sites.ownerSource), water === "spu");
              assert.ok(!r.includes("utilityOn"));
              assert.ok(!r.includes('data-id="date"'));
            }
            n++;
          }
  assert.equal(n, 162);
});
test("take immediate action without a move, never tailor links or collect account or payment data", () => {
  assert.match(show(null, "plan"), /Utilities &amp; suspicious bills/);
  assert.match(show(null, "plan"), /Servicios y cobros sospechosos/);
  for (const home of ["old", "new"]) {
    const { page, next } = pages(null, home);
    for (const view of [page, next(page, "language", renter), next(page, "next", renter)]) {
      const txt = sheet(view);
      assert.ok(view.temporary);
      assert.match(txt, /206-684-3000/);
      assert.match(txt, /City Light/);
      assert.match(txt, /scams/);
      assert.match(txt, /data-act="contacts"/);
      assert.doesNotMatch(txt, /<input|textarea|<script|https:[^"]*[?@]/);
      for (const [, url] of txt.matchAll(/href="([^"]+)"/g))
        assert.ok(url === "tel:+1206-684-3000" || Object.values(Services.sites).includes(url));
      assert.equal(
        (txt.match(/target="_blank"/g) ?? []).length,
        (txt.match(/referrerpolicy="no-referrer"/g) ?? []).length,
      );
    }
    const changed = next(page, "language", renter);
    assert.deepEqual(changed.services.answers, renter);
    assert.match(sheet(changed), /data-act="contacts" data-id="es"/);
    assert.match(sheet(next(changed, "next", renter)), /data-act="contacts" data-id="es"/);
    assert.match(sheet(page), /data-act="contacts" data-id=""/);
    const other = next(changed, "home", renter);
    assert.deepEqual(other.services.answers, {});
    assert.equal(other.services.lang, "es");
    const fixed = sheet(
      next(other, "next", { ...renter, water: "malicious", payer: "direct", electric: "another" }),
    );
    assert.doesNotMatch(fixed, /10 días hábiles|malicious|Solo los propietarios/);
    assert.match(fixed, /Consulta al proveedor de luz/);
  }
});
test("reviewing one date never saves the questionnaire or prints the move", () => {
  const b = sample();
  b.profile.fromCity = "Fictional Hidden Town";
  const clone = structuredClone(b);
  const { page, next } = pages(b);
  const old = next(page, "next", renter);
  const editing = next(old, "date");
  assert.match(sheet(editing), /name="utilityOn" value=""/);
  const spanish = next(editing, "language", { utilityOn: "2027-01-15" });
  assert.match(sheet(spanish), /name="utilityOn" value="2027-01-15"/);
  for (const day of ["", "2027-02-29", "2201-01-01", "2027-01-13"])
    assert.throws(() => next(spanish, "next", { utilityOn: day }), /fecha/);
  const review = next(spanish, "next", { utilityOn: "2027-01-15" });
  assert.match(sheet(review), /2027/);
  assert.match(sheet(review), /Guardar en la cronología/);
  const back = next(review, "back");
  assert.equal(back.services.day, "2027-01-15");
  const prior = next(back, "back", { utilityOn: "2027-01-15" });
  assert.equal(prior.services.step, "steps");
  assert.match(sheet(prior), /Solo los propietarios/);
  assert.deepEqual(clone, b);
  for (const view of [old, editing, spanish, review, prior]) {
    const copy = U.content(Utilities.paper(view, dataFor({})));
    assert.doesNotMatch(copy, /Fictional Hidden|a0300000|2027|Cost|2026|Sunday|pickup|utilityOn/);
    assert.match(copy, /206-684-3000/);
    assert.ok(copy.includes("SPU"));
  }
  assert.throws(() => E.update(b, (n) => Utilities.commit(n, b, back)));
  assert.throws(() => E.update(b, (n) => Utilities.commit(n, clone, review)), /plan cambió/);
  let after;
  const kept = E.update(b, (n) => {
    after = Utilities.commit(n, b, review);
  });
  assert.equal(after.anchor, "task-services-old");
  assert.match(after.message, /copia/);
  assert.deepEqual(kept, reopen(kept));
  assert.equal(E.utilityStop(kept, "old").date, "2027-01-15");
  assert.deepEqual(kept.done, ["services-new"]);
  assert.deepEqual(kept.profile, b.profile);
  assert.doesNotMatch(
    E.serialize(kept),
    /renter|spu|cityLight|shared|payer|water|myutilities|billing/i,
  );
  const timeline = show(kept, "plan");
  assert.match(timeline, /data-act="utilities" data-id="old"/);
  assert.match(timeline, /data-act="utilities" data-id="new" data-extra="date"/);
  const preview = U.content(P.openPreview(kept, false, false));
  assert.match(preview, /Old home · utility date/);
  assert.match(preview, /Marked done in the copy/);
  assert.match(preview, /each provider/);
});

test("a suggested start that passed is actionable without implying an agency deadline", () => {
  const b = E.update(sample(), (n) => {
    n.bookings[1].startOn = "2001-01-01";
    n.bookings[1].endOn = "2001-01-01";
    n.done = [];
  });
  const task = E.tasks(b).find((t) => t.key === "services-new");
  assert.equal(E.startUtilityNow(task, task.day), null);
  assert.equal(E.startUtilityNow(task, "2001-01-01"), "Start now");
  assert.equal(E.startUtilityNow({ ...task, done: true }, "2001-01-01"), null);
  const timeline = show(b, "plan");
  const row = timeline.split('id="task-services-new"')[1].split("</li>")[0];
  assert.match(row, /Start now/);
  assert.doesNotMatch(row, /Overdue/);
  const { page, next } = pages(b, "new", "es");
  assert.match(sheet(page), /Empieza ahora/);
  const review = next(next(page, "date"), "next", { utilityOn: "2001-01-02" });
  assert.match(sheet(review), /Empieza ahora/);
  assert.match(sheet(review), /2001/);
});
