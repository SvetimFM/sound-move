import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as Listed from "../src/listed.mjs";

const decode = (file) =>
  JSON.parse(readFileSync(new URL(`../../schemas/vectors/${file}.json`, import.meta.url)));
const samples = decode("mover-listing");
const tasks = decode("listed-fields");
const textFor = (example) =>
  example.edits.reduce((v, [k, s]) => v.replaceAll(k, s), samples.raw[example.route]);
const routeFor = (key) => (key === "wa" ? "washington" : "interstate");
const deskFor = (task, route) => {
  const subject = task.party ?? "company";
  const business = task.business ?? "Río Example Moving LLC";
  return {
    route,
    subject,
    terms: {
      vendor: subject === "carrier" ? "Fictional Cedar" : business,
      carrier: subject === "carrier" ? business : null,
      identifier:
        task.printed ??
        (subject === "carrier"
          ? "MC 074110"
          : route === "washington"
            ? "HG000719"
            : "USDOT 0007341"),
      role: task.role ?? (subject === "carrier" ? "broker" : "carrier"),
    },
  };
};

test("all supported temporary reader shapes keep the same public fields in an entirely new review", () => {
  assert.equal(samples.cases.length, 81);
  for (const example of samples.cases) {
    const entry = Listed.read(routeFor(example.route), textFor(example));
    const expected = example.expected;
    if (!expected) {
      assert.equal(entry, null, example.title);
      continue;
    }
    assert.ok(entry, example.title);
    assert.equal(entry.name, expected.name);
    assert.equal(entry.number, (example.route === "us" ? "USDOT " : "") + expected.number);
    assert.equal(entry.kind, expected.kind);
    assert.equal(entry.phone ?? null, expected.phone ?? null);
    assert.equal(entry.accountInactive, expected.accountInactive);
    assert.doesNotMatch(
      JSON.stringify(entry),
      /Marker |Example Way|Office@|P\.O\. Box|206-555-0119|Email|9807643|1010101/i,
    );
  }
});

test("before touching a field, compare the listed, offered and typed values for one company and role", () => {
  assert.ok(tasks.length >= 57);
  for (const task of tasks) {
    const example = samples.cases.find((e) => e.title === task.record);
    assert.ok(example, task.label);
    const route = task.route ?? routeFor(example.route);
    const source = textFor(example);
    const copy = task.duplicate
      ? `${source}\n${source}`
      : task.long
        ? source + " ".repeat(16385)
        : (task.source ?? source);
    const registry = deskFor(task, route);
    const fields = {
      registeredName: task.name ?? "",
      registration: task.number ?? "",
      phoneOffered: task.offeredPhone ?? "2065550138",
      phoneListed: task.listedPhone ?? "",
      carrierPaper: task.paper ?? "",
      permitLine: task.permitLine ?? "",
    };
    const input = JSON.stringify([fields, registry]);
    const read = Listed.read(route, copy);
    const { stop, values, notes } = Listed.assess(
      registry,
      read,
      fields,
      task.includePhone ?? true,
    );
    assert.equal(stop, task.stop ?? null, task.label);
    if (task.note) assert.ok(notes.includes(task.note), task.label);
    assert.equal(Object.keys(values).length, task.count ?? 0, task.label);
    for (const [key, v] of Object.entries(values)) {
      assert.ok(["registeredName", "registration", "phoneListed"].includes(key));
      assert.equal(fields[key], "");
      assert.equal(
        v,
        read[{ registeredName: "name", registration: "number", phoneListed: "phone" }[key]],
      );
    }
    assert.equal(JSON.stringify([fields, registry]), input);
    if (stop) assert.deepEqual(values, {});
  }
});

test("never promote access instructions, contact strings or unreadable material to a public name", () => {
  for (const bad of [
    "Gate code 2468 LLC",
    "Door code 8472",
    "Call 2065550118 LLC",
    "hello@example.invalid",
    "https://example.invalid",
    "123 Example Road",
    "Untrusted\u202e LLC",
    "Test\\nChanged",
  ]) {
    const text = samples.raw.wa.replace("Río Example Moving LLC", bad);
    assert.equal(Listed.read("washington", text), null, bad);
  }
  for (const source of [null, {}, undefined, ["a"], "", "a".repeat(16385)])
    assert.equal(Listed.read("interstate", source), null);
});
