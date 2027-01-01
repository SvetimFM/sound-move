import assert from "node:assert/strict";
import test from "node:test";
import { bytes, delay, erased, paper } from "./paper-adapter.mjs";

test("B2751 B2752 B2759 B2766 deliberate choice, bounded draw, no edit, keep a view on cancel", async () => {
  const a = await paper();
  assert.equal(a.chosen, 0);
  assert.equal(a.sources.length, 0);
  const before = [...a.main.descendants()].filter((e) => e.name).map((e) => [e.name, e.value]);
  const input = await a.pick();
  assert.equal(a.chosen, 1);
  assert.equal(a.decoded, 0);
  await a.change(input);
  assert.equal(input.value, "");
  assert.equal(a.closed, 1);
  assert.equal(a.sources.length, 1);
  assert.deepEqual(a.fill, [0, 0, 64, 48]);
  assert.equal(a.draws.length, 2);
  assert.equal(a.draws[1].picture, a.sources[0]);
  const preview = a.find("view");
  assert.deepEqual([preview.width, preview.height], [64, 9]);
  assert.equal(a.find("tools").hidden, false);
  assert.match(a.status(), /Photo ready/);
  await a.panel.send("cancel", await a.pick());
  assert.equal(a.find("view"), preview);
  assert.equal(preview.width, 64);
  await a.change(await a.pick(), null);
  assert.equal(preview.width, 64);
  await a.press("type");
  assert.equal(a.focus, a.field);
  assert.equal(a.field.selectionStart, 9);
  assert.equal(a.field.selectionEnd, 12);
  assert.deepEqual(
    a.main
      .descendants()
      .filter((e) => e.name)
      .map((e) => [e.name, e.value]),
    before,
  );
  assert.equal(await a.window.send("beforeunload"), false);
  assert.deepEqual(a.files, []);
});

test("B2754–2758 B2761 first and last rows, zoom, turn, switch language and keep the draft", async () => {
  const a = await paper();
  await a.load();
  assert.equal(a.control("up").disabled, true);
  await a.press("down");
  assert.equal(a.find("position").value, "5");
  await a.slide(99);
  await a.press("down");
  assert.deepEqual(a.turns.at(-1), [1, 0, 0, 1, 0, -39]);
  assert.equal(a.control("down").disabled, true);
  assert.equal(a.find("position").getAttribute("aria-valuetext"), "100%");
  for (const n of ["2", "3", "1", "3"]) {
    await a.press(n);
    assert.equal(a.control(n).getAttribute("aria-pressed"), "true");
    assert.equal(a.find("port").getAttribute("data-width"), n);
    assert.equal(a.find("position").value, "100");
  }
  assert.equal(a.find("port").getAttribute("tabindex"), "0");
  a.find("port").scrollLeft = 45;
  const old = a.find("view");
  await a.press("lang");
  erased(old);
  assert.match(a.status(), /Foto lista/);
  assert.equal(a.find("port").scrollLeft, 45);
  assert.equal(a.find("position").value, "100");
  assert.equal(a.focus, a.control("lang"));
  assert.equal(a.control("3").getAttribute("aria-pressed"), "true");
  await a.press("view");
  assert.equal(a.find("view").height, 48);
  assert.equal(a.find("port").getAttribute("data-whole"), "true");
  assert.equal(a.find("strip").hidden, true);
  await a.slide(46);
  await a.press("up");
  await a.press("view");
  assert.equal(a.find("position").value, "100");
  await a.press("view");
  for (const [w, h] of [
    [48, 64],
    [64, 48],
    [48, 64],
    [64, 48],
  ]) {
    await a.press("rotate");
    const image = a.find("view");
    assert.deepEqual([image.width, image.height], [w, h]);
  }
  await a.press("view");
  assert.equal(a.find("position").value, "0");
  await a.press("lang");
  assert.match(a.status(), /Photo ready/);
  assert.equal(a.field.value, "Kitchen:\n2 × Chair");
  assert.equal(a.decoded, 1);
  assert.equal(a.closed, 1);
});

test("B2752 B2753 damaged bytes and failures discard every canvas and private diagnostic", async () => {
  const no = await paper(null);
  await no.press("lang");
  await no.press("choose");
  assert.equal(no.chosen, 0);
  assert.match(no.status(), /no puede mostrar/);
  const a = await paper();
  await a.load();
  const source = a.sources[0];
  await a.load(new File(["a".repeat(128)], "Private.svg", { type: "image/svg+xml" }));
  erased(source);
  erased(a.find("view"));
  assert.equal(a.decoded, 1);
  assert.doesNotMatch(a.status(), /Private/);
  assert.match(a.status(), /Couldn’t open/);
  a.failSource = true;
  await a.load();
  erased(a.sources.at(-1));
  erased(a.find("view"));
  assert.equal(a.closed, 2);
  assert.match(a.status(), /Couldn’t open/);
  a.failSource = false;
  await a.load();
  assert.equal(a.closed, 3);
  a.failTurn = true;
  await a.press("rotate");
  erased(a.sources.at(-1));
  erased(a.find("view"));
  assert.equal(a.find("tools").hidden, true);
  assert.doesNotMatch(a.status(), /Private/);
  assert.equal(a.field.value, "Kitchen:\n2 × Chair");
  const bad = await paper(() => {
    throw new Error("Private decoder detail");
  });
  await bad.load();
  assert.match(bad.status(), /Couldn’t open/);
  assert.doesNotMatch(bad.status(), /Private/);
});

test("B2760 a slow CSV still arrives after using a photo, and only list edits cancel that file", async () => {
  const a = await paper();
  const content = new TextEncoder().encode("Room,Item\nHall,Lamp");
  const start = async () => {
    const wait = delay(),
      reading = delay();
    const el = a.main.querySelector("#list-file");
    el.files = [
      {
        name: "chosen.csv",
        size: content.length,
        slice: () => ({
          arrayBuffer: () => {
            reading.resolve();
            return wait.promise;
          },
        }),
      },
    ];
    const received = a.dialog.send("change", el);
    await reading.promise;
    return async () => {
      wait.resolve(content.buffer);
      await received;
    };
  };
  a.window.confirm = () => true;
  const first = await start();
  const submit = a.main.querySelector('button[type="submit"]');
  assert.equal(submit.disabled, true);
  await a.load();
  await a.slide(83);
  await a.press("lang");
  assert.equal(submit.disabled, true);
  assert.equal(a.field.value, "Kitchen:\n2 × Chair");
  await first();
  assert.equal(submit.disabled, false);
  assert.equal(a.field.value, "Room,Item\nHall,Lamp");
  assert.equal(a.field.form.elements.namedItem("format").value, "csv");
  assert.equal(a.find("position").value, "83");
  const second = await start();
  a.field.value += "\nKitchen,Pot";
  await a.dialog.send("input", a.field);
  assert.equal(submit.disabled, false);
  await second();
  assert.match(a.field.value, /Kitchen,Pot$/);
  assert.equal(await a.window.send("beforeunload"), true);
});

test("B2762 stop, replace and resolve the earlier decode last", async () => {
  const wait = delay(),
    started = delay();
  const a = await paper((app) => {
    if (app.decoded !== 1) return app.bitmap();
    started.resolve();
    return wait.promise;
  });
  const opening = a.load();
  await started.promise;
  assert.equal(a.control("stop").hidden, false);
  assert.equal(a.find("source").value, "");
  await a.press("stop");
  assert.match(a.status(), /Stopped/);
  await a.load();
  await a.slide(66);
  await a.press("rotate");
  await a.slide(73);
  wait.resolve(a.bitmap());
  await opening;
  assert.equal(a.sources.length, 1);
  assert.equal(a.closed, 2);
  assert.equal(a.find("view").width, 48);
  assert.equal(a.find("position").value, "73");
  assert.match(a.status(), /90/);
});

const leave = {
  async fold(a) {
    a.panel.open = false;
    await a.panel.send("toggle");
    a.panel.open = true;
  },
  async tab(a) {
    a.document.hidden = true;
    await a.document.send("visibilitychange");
    a.document.hidden = false;
  },
  async print(a) {
    await a.window.send("beforeprint");
  },
  async page(a) {
    await a.window.send("pagehide");
  },
  async close(a) {
    await a.dialog.send("cancel");
  },
  async replace(a) {
    await a.click("quickPicks");
  },
};
for (const [name, exit] of Object.entries(leave)) {
  test(`B2763 B2764 B2765 ${name} clears both canvases and old controls`, async () => {
    const a = await paper();
    await a.load();
    const old = a.find("view"),
      source = a.sources[0],
      type = a.control("type"),
      choose = a.control("choose");
    assert.equal(old.width, 64);
    assert.equal(source.width, 64);
    await exit(a);
    erased(old);
    erased(source);
    a.focus = null;
    await a.press(type);
    await a.press(choose);
    assert.notEqual(a.focus, a.field);
    assert.equal(a.chosen, 1);
    assert.equal(a.field.value, "Kitchen:\n2 × Chair");
    assert.equal(a.files.length, 0);
    assert.doesNotMatch(a.printer.innerHTML, /Private|paper-view|paper-reference/);
    if (["tab", "fold", "print"].includes(name)) {
      assert.equal(a.find("tools").hidden, true);
      await a.load();
      assert.equal(a.sources.length, 2);
    }
  });
}

test("B2763 B2765 remove, start upright, and ignore obsolete, hidden and covered controls", async () => {
  const a = await paper();
  a.math.open = true;
  await a.pick();
  a.math.open = false;
  a.panel.open = false;
  await a.pick();
  a.panel.open = true;
  assert.equal(a.chosen, 0);
  const late = await a.pick();
  await leave.tab(a);
  await a.change(late);
  assert.equal(a.decoded, 0);
  await a.load();
  await a.press("rotate");
  await a.slide(81);
  await a.press("3");
  const old = a.find("view");
  await a.press("remove");
  erased(old);
  erased(a.sources[0]);
  assert.equal(a.focus, a.control("choose"));
  await a.press("type");
  assert.notEqual(a.focus, a.field);
  await a.load();
  assert.equal(a.find("view").width, 64);
  assert.equal(a.find("position").value, "0");
  assert.equal(a.find("port").getAttribute("data-width"), "1");
  assert.equal(a.find("port").getAttribute("tabindex"), null);
});

test("B2762 B2764 neither a delayed decoder nor a delayed byte read can reopen a hidden photo", async () => {
  const wait = delay(),
    started = delay();
  const a = await paper(() => {
    started.resolve();
    return wait.promise;
  });
  const opening = a.load();
  await started.promise;
  await leave.tab(a);
  wait.resolve(a.bitmap());
  await opening;
  assert.equal(a.sources.length, 0);
  assert.equal(a.closed, 1);
  assert.match(a.status(), /removed/);
  const reading = delay();
  const el = await a.pick();
  const another = a.change(el, {
    size: bytes.length,
    type: "image/png",
    slice: () => ({ arrayBuffer: () => reading.promise }),
  });
  await leave.print(a);
  reading.resolve(new Uint8Array(bytes).buffer);
  await another;
  assert.equal(a.decoded, 1);
  assert.equal(a.sources.length, 0);
  assert.equal(a.find("tools").hidden, true);
});
