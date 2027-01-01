import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import * as Drive from "../src/drive.mjs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as P from "../src/pages.mjs";
import * as U from "../src/ui.mjs";
import { dataFor, guide, reopen, show } from "./helpers.mjs";

const examples = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/trip-planning.json", import.meta.url), "utf8"),
);

function fields(x) {
  const obj = { loads: "1" };
  for (const [key, value] of Object.entries(x)) {
    if (Array.isArray(value)) {
      obj[key] = value[0];
      obj[`${key}High`] = value[1];
    } else obj[key] = value;
  }
  return dataFor(obj);
}

test("Phone and offline guide share each whole-mile and minute input, even for empty and excessive ranges", () => {
  assert.ok(examples.length >= 55);
  const html = U.content(F.sheet(Drive.form()));
  for (const row of examples) {
    const fd = fields(row.input);
    for (const key of fd.keys()) assert.ok(html.includes(`name="${key}"`), key);
    if (row.error) {
      assert.throws(() => Drive.calculate(row.input), { code: row.error }, row.name);
      assert.throws(() => Drive.result(fd), { code: row.error }, row.name);
      continue;
    }
    const result = Drive.calculate(row.input);
    for (const [key, value] of Object.entries(row.result))
      assert.deepEqual(result[key], value, `${row.name} · ${key}`);
    const back = row.result.returns > 0;
    assert.deepEqual(Drive.visibility(fd), { back, separate: back && !!row.input.differentReturn });
    const output = U.content(Drive.result(fd));
    assert.match(output, /low confidence/);
    assert.match(output, /mover actually bills/);
    assert.equal(output.includes("Each drive back uses"), row.result.sameReturn);
    assert.equal(output.includes("Time still missing"), !!result.missing.length);
    assert.doesNotMatch(output, /NaN|undefined|\bnull\b/);
  }
});

test("A partial result can rule a window out but cannot promise the time fits", () => {
  const estimate = (values) =>
    U.content(
      Drive.result(dataFor({ loads: 2, minutes: 28, minutesHigh: 44, available: 180, ...values })),
    );
  assert.match(estimate({}), /partial total/);
  assert.match(estimate({ available: 83 }), /shortest time/);
  const full = estimate({ handling: 20, handlingHigh: 35, extraMinutes: 25, extraMinutesHigh: 40 });
  assert.match(full, /2 hr 29 min–4 hr 2 min/);
  assert.match(full, /149–242/);
  assert.match(full, /longer estimate exceeds/);
  assert.match(full, /Mileage is open/);
  assert.match(estimate({ handling: 0, extraMinutes: 0 }), /fit on paper/);
  for (const invalid of ["<b>1", "0xa", "1111122", "3.25", "-1", "1e3"]) {
    assert.throws(() => estimate({ extraMinutes: invalid }), { code: "time" });
  }
});

test("Available before setup or mid-move without copying anything to the household file", () => {
  const b = guide(),
    original = E.serialize(b);
  for (const page of [
    U.content(P.view(null, "plan", "pickup", false, b.profile)),
    show(b, "costs"),
    show(b, "transport"),
  ]) {
    assert.match(page, /data-act="drive"/);
  }
  const form = Drive.form(b);
  assert.equal(form.temporary, true);
  assert.equal(form.apply, undefined);
  const body = U.content(F.sheet(form));
  assert.match(body, /id="modal" autocomplete="off"/);
  assert.doesNotMatch(body, /href=|data-act="save"|address|fromCity|toCity|rateLow/);
  const fd = fields(examples[0].input);
  assert.match(U.content(Drive.result(fd)), /62–81/);
  assert.equal(E.serialize(reopen(b)), original);
});
