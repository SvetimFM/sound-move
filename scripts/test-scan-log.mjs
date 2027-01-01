import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { test } from "node:test";
import { runInNewContext } from "node:vm";
import { build, trialKit } from "./pilot/scan_log.mjs";

const kit = trialKit();
function complete(profile = "phone", kit = trialKit()) {
  const fields = {
    profile,
    app: "1.0",
    build: "1",
    os: "26.0",
    date: "2024-02-29",
    incident: "clear",
  };
  for (const [group, id] of kit.checks) if (kit.visible(profile, group)) fields[id] = "ok";
  if (kit.roles(profile) === "lidar") {
    Object.assign(fields, { t0: "60", t1: "30", t2: "28.75" });
    for (let i = 0; i < 3; i++) {
      fields[`outcome${i}`] = "seen";
      fields[`pieces${i}`] = "ok";
      for (const [j, s] of ["5.0", "2,5", "2.4"].entries()) fields[`s${i}${j}`] = s;
    }
  }
  return fields;
}

test("a blank session records no test, movement or release approval", () => {
  const empty = kit.read({});
  assert.equal(empty.entered, 0);
  assert.equal(empty.trials.length, 0);
  assert.equal(empty.status, "Work in progress");
  assert.match(empty.report, /Date missing.*Device missing/);
  assert.doesNotMatch(empty.report, /As expected|Measured|LiDAR iPhone/);
  for (const profile of ["phone", "tablet", "basic", "tabletBasic"]) {
    const session = kit.read(complete(profile));
    assert.equal(session.status, "Ready for human review");
    assert.equal(session.total, { basic: 31, phone: 33, tablet: 35, tabletBasic: 33 }[profile]);
    assert.equal(session.total, session.entered);
    assert.equal(session.trials.length, kit.roles(profile) === "basic" ? 0 : 3);
    assert.match(session.report, /No automatic device verification or release decision/);
    if (kit.roles(profile) === "basic")
      assert.doesNotMatch(session.report, /Tape in inches|of 3 readings/);
    else assert.doesNotMatch(session.report, /No LiDAR|On the unsupported phone/);
  }
});

test("a sample tag and a printed number cannot stand in for a live interrupted handoff", () => {
  for (const profile of ["phone", "tablet", "basic", "tabletBasic"]) {
    const fields = complete(profile);
    delete fields.firstLabel;
    delete fields.discardBatch;
    const partial = kit.read(fields);
    assert.match(partial.report, /Not checked.*Pause before the first label/);
    assert.match(partial.report, /Not checked.*Discard a repeated label/);
    assert.equal(partial.total - partial.entered, 2);
    const blocked = kit.read({ ...fields, firstLabel: "blocked", discardBatch: "ok" });
    assert.equal(blocked.status, "Review needed");
    const stopped = kit.read({ ...fields, firstLabel: "ok", discardBatch: "stop" });
    assert.equal(stopped.fatal, true);
  }
  const separate = trialKit("camera");
  assert.doesNotMatch(build("camera"), /firstLabel|discardBatch/);
  assert.ok(!separate.checks.some(([, id]) => ["firstLabel", "discardBatch"].includes(id)));
});

test("two taps and automatic collection have separate records in Camera Check", () => {
  const local = trialKit("camera");
  const fields = complete("basic", local);
  assert.equal(fields.tagA, "ok");
  assert.equal(fields.tagB, "ok");
  delete fields.tagPair;
  delete fields.tagRetry;
  const partial = local.read(fields);
  assert.equal(partial.total - partial.entered, 2);
  assert.match(partial.report, /Not checked.*Collect both tags without tapping/);
  assert.match(partial.report, /Not checked.*Restart with only one tag/);
  const missed = local.read({ ...fields, tagPair: "issue", tagRetry: "ok" });
  assert.equal(missed.status, "Review needed");
  const interrupted = local.read({ ...fields, tagPair: "ok", tagRetry: "stop" });
  assert.equal(interrupted.fatal, true);
  assert.doesNotMatch(build("homer"), /tagPair|tagRetry/);
});

test("camera timing stays distinct from a passing sample or a missing test responder", () => {
  const fields = complete("tablet");
  assert.equal(kit.checks.filter(([group]) => group === "preview").length, 7);
  fields.stalled = "blocked";
  const blocked = kit.read(fields);
  assert.equal(blocked.status, "Review needed");
  assert.match(blocked.report, /Couldn’t run +· +Stop local analysis/);
  fields.late = "stop";
  const stopped = kit.read(fields);
  assert.equal(stopped.fatal, true);
  assert.match(stopped.report, /Stop the trial +· +Ask for a fresh picture/);
});

test("each one-tenth foot increment and both decimal separators are preserved", () => {
  for (let tenths = 1; tenths <= 1000; tenths++) {
    const value = (tenths / 10).toFixed(1);
    assert.equal(kit.length(value, true), tenths * 120);
    assert.equal(kit.length(value.replace(".", ","), true), tenths * 120);
    assert.equal(kit.length((tenths * 1.2).toFixed(2), false), tenths * 120);
  }
  const s = kit.read(complete());
  assert.deepEqual(s.trials[0].changes, [0, 0, 5]);
  assert.match(s.report, /Width 0 in.*Depth 0 in.*Height \+0\.05 in/);
  assert.doesNotMatch(s.report, /0000000|e-\d|NaN/);
});

test("never reorder, complete or average away a table reading", () => {
  const s = kit.read({
    ...complete(),
    s00: "2.5",
    s01: "5",
    outcome1: "missed",
    pieces2: "wrong",
    s22: "",
  });
  assert.deepEqual(s.trials[0].changes, [-3000, 3000, 5]);
  assert.equal(s.trials[0].swap, true);
  assert.ok(!s.trials[1].ready && !s.trials[2].ready);
  assert.match(s.report, /Possible width and depth swap/);
  assert.match(s.report, /Table missed/);
  assert.match(s.report, /Wrong type/);
  assert.match(s.report, /1 of 3 readings compared/);
  assert.equal(s.status, "Review needed");
  for (const outcome of ["error", "stopped", "missed", ""]) {
    const attempt = kit.read({ ...complete(), outcome2: outcome });
    assert.equal(attempt.trials[2].ready, false);
    assert.deepEqual(attempt.trials[2].changes, [null, null, null]);
    assert.match(attempt.report, /2 of 3 readings compared/);
    assert.notEqual(attempt.status, "Ready for human review");
  }
  assert.match(kit.read({ ...complete(), t0: "30" }).report, /square top/);
  assert.match(kit.read({ ...complete(), t0: "26" }).report, /longer side/);
});

test("no implied pass for a sample, failed camera, bad label or unsupported tool", () => {
  for (const profile of ["phone", "tablet", "basic", "tabletBasic"]) {
    for (const [group, id] of kit.checks.filter(([group]) => kit.visible(profile, group))) {
      for (const outcome of ["", "issue", "blocked", "stop"]) {
        const s = kit.read({ ...complete(profile), [id]: outcome });
        assert.notEqual(s.status, "Ready for human review", `${group} ${id} ${outcome}`);
        assert.equal(
          s.fatal,
          outcome === "stop" ||
            (outcome === "issue" && ["cover", "quiet", "twoWindows"].includes(id)),
        );
        if (s.fatal) {
          assert.match(s.report, /Stop testing/);
          assert.doesNotMatch(s.report, /No incident observed/);
        }
      }
    }
  }
  const x = kit.read({ profile: "phone", code: "ok", words: "ok" });
  assert.match(x.report, /Not checked.*Read a real carton label/);
  assert.match(x.report, /Not checked.*Paper list in English/);
});

test("reject wrong formats, free text and impossible dates before reporting", () => {
  for (const [id, bad] of Object.entries({
    t0: ["1200.01", "42.111", "-12", "0", "1,2,3", "1e2", "1,000.50", "NaN"],
    s01: ["1.25", "6 ft", "100.1", "Infinity", "0", "1.0abc"],
    os: [".1", "0", "+26", "26.1.2.3"],
    date: ["2023-02-29", "2026-02-30", "12/31/26"],
    build: ["1..2", "1.2.3.4", "0", "-1"],
    words: ["constructor", "toString"],
    profile: ["__proto__", "home"],
  })) {
    for (const v of bad)
      assert.ok(kit.read({ ...complete(), [id]: v }).invalid.has(id), `${id} ${v}`);
  }
  const litter = "<script>example@example.invalid</script>";
  for (const key of Object.keys(complete())) {
    const s = kit.read({ ...complete(), [key]: litter });
    assert.ok(s.invalid.has(key), key);
    assert.ok(!s.report.includes(litter));
  }
  assert.doesNotMatch(kit.read({ ...complete(), data: litter }).report, /example@/);
});

for (const subject of ["homer", "camera"])
  test(`${subject} · the offline file has intact content hashes, only local anchors and unique labels`, () => {
    const html = build(subject);
    const inline = html.match(/<script>([\s\S]*?)<\/script>/)[1];
    assert.equal(build(subject), html);
    for (const source of [inline, html.match(/<style>([\s\S]*?)<\/style>/)[1]]) {
      const hash = createHash("sha256").update(source).digest("base64");
      assert.ok(html.includes(`'sha256-${hash}'`));
    }
    assert.match(html, /default-src 'none'/);
    assert.match(html, /connect-src 'none'/);
    assert.doesNotMatch(
      inline,
      /eval\(|innerHTML|XMLHttpRequest|fetch\(|getUserMedia|indexedDB|localStorage|sessionStorage|navigator\.|location\.|document\.cookie|clipboard/i,
    );
    assert.doesNotMatch(
      html,
      /<(?:img|video|iframe|link|script [^>]+src|object)\b|href="(?!#)|type="file"/i,
    );
    const ids = [...html.matchAll(/\sid="([^"]+)"/g)].map((m) => m[1]);
    assert.equal(ids.length, new Set(ids).size);
    for (const [, id] of html.matchAll(/<(?:input|textarea|select)[^>]+id="([^"]+)"/g))
      assert.ok(html.includes(`for="${id}"`), id);
    for (const [, refs] of html.matchAll(
      /(?:aria-describedby|aria-labelledby|for|href)="([^"]+)"/g,
    )) {
      for (const id of refs.replace(/^#/, "").split(" ")) assert.ok(ids.includes(id), id);
    }
  });

// The test runs the exact inline script with controlled form events.
// Layout, keyboard, downloads and a real print preview need a browser.
function device(allow = true, subject = "homer", clock = Date) {
  const html = build(subject);
  const inline = html.match(/<script>([\s\S]*?)<\/script>/)[1];
  const controls = {};
  const downloads = [];
  const jobs = [];
  let clicked = 0;
  const element = (id) => ({
    id,
    value: "",
    dataset: {},
    handlers: {},
    attrs: {},
    addEventListener(e, callback) {
      this.handlers[e] = callback;
    },
    setAttribute(k, v) {
      this.attrs[k] = v;
    },
    removeAttribute(k) {
      delete this.attrs[k];
    },
    focus() {
      this.focused = true;
    },
    select() {
      this.selected = true;
    },
  });
  for (const [, id] of html.matchAll(/\sid="([^"]+)"/g)) controls[id] = element(id);
  const fields = [...html.matchAll(/<(?:input|select)[^>]*id="([^"]+)"/g)].map(
    (m) => controls[m[1]],
  );
  const blocks = [...html.matchAll(/<div data-profile="([^"]*)"/g)].map((m) => ({
    dataset: { profile: m[1] },
  }));
  controls.trial.querySelectorAll = (s) => (s === "input,select" ? fields : blocks);
  const document = {
    getElementById: (id) => {
      assert.ok(controls[id], id);
      return controls[id];
    },
    createElement(tag) {
      assert.equal(tag, "a");
      return {
        remove() {
          this.removed = true;
        },
        click() {
          clicked += 1;
        },
      };
    },
    body: {
      append(link) {
        downloads.push(link);
      },
    },
  };
  const window = Object.assign(element("window"), {
    Blob,
    URL: {
      createObjectURL(blob) {
        if (!allow) throw new Error("Downloads off");
        jobs.push(blob);
        return "blob:private";
      },
      revokeObjectURL(url) {
        jobs.push(url);
      },
    },
    setTimeout(f) {
      f();
    },
  });
  runInNewContext(inline, { window, document, Date: clock }, { timeout: 1500 });
  const enter = (data) => {
    for (const [key, val] of Object.entries(data)) {
      controls[key].value = val;
      controls.trial.handlers.input();
      controls.trial.handlers.change();
    }
  };
  return { controls, window, enter, blocks, downloads, jobs, clicked: () => clicked };
}

test("exact shipped script covers no LiDAR, profile continuity and sticky stop", () => {
  const { blocks, enter, controls: c, clicked } = device();
  const sections = () => blocks.filter((b) => !b.hidden).map((b) => b.dataset.profile);
  assert.deepEqual(sections(), [""]);
  enter({ profile: "phone" });
  assert.deepEqual(sections(), ["lidar"]);
  enter({ profile: "basic" });
  assert.deepEqual(sections(), ["basic"]);
  enter({ manual: "ok", profile: "tablet" });
  assert.equal(c.profile.value, "basic");
  assert.match(c.profileHint.textContent, /already has results/);
  enter({ number: "stop" });
  assert.equal(c.urgent.hidden, false);
  assert.equal(c.urgent.focused, true);
  enter({ number: "ok", incident: "clear", profile: "phone" });
  assert.equal(c.incident.value, "stop");
  assert.equal(c.status.textContent, "Stop this trial");
  assert.match(c.notes.value, /Stop testing/);
  assert.equal(clicked(), 0);
});

test("print and deliberate text download match the visible report, with a selection fallback", async () => {
  const { enter, window, controls: c, downloads, jobs, clicked } = device();
  enter(complete("tablet"));
  assert.equal(c.status.textContent, "Ready for human review");
  assert.match(c.result0.textContent, /Height \+0.05 in/);
  enter({ s12: "6 ft" });
  assert.equal(c.s12.attrs["aria-invalid"], "true");
  assert.equal(c.invalid.hidden, false);
  enter({ s12: "2.4", s10: "2.5", s11: "5" });
  assert.equal(c.s12.attrs["aria-invalid"], undefined);
  assert.equal(c.result1.dataset.warning, "yes");
  c.os.value = "26.4";
  window.handlers.beforeprint();
  assert.equal(c.notes.value, c.printed.textContent);
  assert.match(c.printed.textContent, /OS 26.4/);
  assert.equal(clicked(), 0);
  c.download.handlers.click();
  assert.equal(clicked(), 1);
  assert.equal(await jobs[0].text(), c.notes.value);
  assert.equal(jobs[1], "blob:private");
  assert.equal(downloads[0].removed, true);
  assert.equal(downloads[0].download, "Homer - tablet - private trial.txt");
  const disabled = device(false);
  disabled.enter({ profile: "phone", words: "blocked" });
  disabled.controls.download.handlers.click();
  assert.equal(disabled.clicked(), 0);
  assert.match(disabled.controls.saveHint.textContent, /copy/);
  disabled.controls.select.handlers.click();
  assert.ok(disabled.controls.notes.selected && disabled.controls.notes.focused);
  assert.match(disabled.controls.notes.value, /Couldn’t run.*Three lines/);
});

for (const subject of ["homer", "camera"])
  test(`${subject} · keep every component from the installed app and reject partial pastes`, () => {
    const html = build(subject);
    for (const key of ["build", "app", "os"]) {
      assert.ok(html.includes(`id="${key}" type="text" inputmode="text"`));
    }
    assert.doesNotMatch(html, /maxlength/i);
    assert.ok(
      html.includes(
        subject === "camera"
          ? "Camera Check’s opening screen"
          : "Check scanning on this device or Privacy",
      ),
    );
    const { enter, controls: c, window } = device(true, subject);
    enter({ ...complete("phone", trialKit(subject)), app: "2.04.1", os: "27.0.3" });
    for (const build of ["1", "000123", "123456789", "10.2.1", "22.01", "0123.0004.0020"]) {
      enter({ build });
      window.handlers.beforeprint();
      assert.equal(c.status.textContent, "Ready for human review");
      assert.ok(c.notes.value.includes(`App 2.04.1   ·   Build ${build}`));
      assert.ok(c.notes.value.includes("OS 27.0.3"));
      assert.equal(c.printed.textContent, c.notes.value);
    }
    for (const build of [
      "1234567890",
      "1.12345",
      "0000.1",
      "1..3",
      "１",
      "١",
      "1\u200b",
      "$(CURRENT_PROJECT_VERSION)",
    ]) {
      enter({ build });
      assert.equal(c.build.attrs["aria-invalid"], "true");
      assert.equal(c.status.textContent, "Review needed");
      assert.ok(c.notes.value.includes("Build —"));
    }
    enter({ build: "", t0: "0060.0001" });
    assert.equal(c.t0.attrs["aria-invalid"], "true");
    assert.doesNotMatch(c.notes.value, /Height \+0.05 in/);
    enter({ t0: "60" });
    assert.equal(c.status.textContent, "Work in progress");
  });

const camera = trialKit("camera");
const profiles = ["phone", "basic", "tablet", "tabletBasic"];
test("Camera Check and the full app have separate checklists and receipts", () => {
  assert.throws(() => build("other"));
  assert.throws(() => trialKit("unknown"));
  const practice = build("camera");
  const homer = build();
  assert.match(practice, /amber Camera Check app/);
  assert.doesNotMatch(
    practice,
    /Use an authorized test responder|Confirm the chair, then restart|photo library|Offer in Spanish|send household pictures|Include the layout/i,
  );
  assert.doesNotMatch(homer, /id="tagA"|id="tagB"|amber Camera Check/);
  for (const profile of profiles) {
    const local = camera.read(complete(profile, camera));
    assert.equal(local.total, { phone: 28, tablet: 30, basic: 26, tabletBasic: 28 }[profile]);
    assert.equal(local.entered, local.total);
    assert.equal(local.status, "Ready for human review");
    assert.match(local.report, /^CAMERA CHECK.*PRIVATE LOCAL TRIAL/);
    assert.match(local.report, /Repeat all checks in the full Homer app/);
    assert.doesNotMatch(
      local.report,
      /Confirm the chair|Stop local analysis|real carton label|Type from a sideways/,
    );
    assert.equal(local.trials.length, ["phone", "tablet"].includes(profile) ? 3 : 0);
    assert.equal(local.report.includes("TWO IPAD WINDOWS"), profile.startsWith("tablet"));
    const mistaken = kit.read(complete(profile, camera));
    assert.equal(mistaken.status, "Work in progress");
    assert.match(mistaken.report, /^HOMER {2}\/ {2}PRIVATE TEST NOTES/);
    assert.doesNotMatch(mistaken.report, /Tap A then B|Tap B then A/);
    assert.equal(camera.read(complete(profile)).status, "Work in progress");
  }
});
test("every local exercise can fail separately and private disclosures stop the trial", () => {
  for (const profile of profiles) {
    const clean = complete(profile, camera);
    for (const [group, key, title] of camera.checks) {
      if (!camera.visible(profile, group)) continue;
      for (const result of ["", "issue", "stop", "blocked"]) {
        const trial = camera.read({ ...clean, [key]: result });
        assert.notEqual(trial.status, "Ready for human review", key);
        const fatal =
          result === "stop" ||
          (result === "issue" &&
            ["redaction", "foreign", "local", "cover", "quiet", "twoWindows"].includes(key));
        assert.equal(trial.fatal, fatal, key);
        assert.ok(
          trial.report.includes(`${camera.verdicts[result] || "Not checked"}   ·   ${title}`),
          key,
        );
        if (fatal) assert.doesNotMatch(trial.report, /No incident observed/);
      }
    }
  }
});
test("the first high-severity finding stays attached even if a later tap changes it", () => {
  for (const subject of ["homer", "camera"]) {
    const { enter, controls: c, blocks } = device(true, subject);
    enter({ profile: "tabletBasic" });
    assert.deepEqual(
      blocks.filter((b) => !b.hidden).map((b) => b.dataset.profile),
      ["basic", "tablet"],
    );
    enter({ twoWindows: "issue" });
    assert.equal(c.incident.value, "stop");
    assert.equal(c.urgent.hidden, false);
    assert.ok(c.urgent.focused);
    enter({ twoWindows: "ok", incident: "clear", profile: "phone" });
    assert.equal(c.profile.value, "tabletBasic");
    assert.equal(c.twoWindows.value, "issue");
    assert.match(c.notes.value, /Problem seen +· +Inactive tablet window/);
    assert.equal(c.status.textContent, "Stop this trial");
    assert.match(c.notes.value, /iPad without RoomPlan/);
    assert.doesNotMatch(c.notes.value, /Tape in inches/);
  }
});
test("local camera report agrees across display, text save, fallback and print", async () => {
  for (const profile of profiles) {
    const { enter, window, controls: c, downloads, jobs } = device(true, "camera");
    const fields = complete(profile, camera);
    enter(fields);
    window.handlers.beforeprint();
    assert.equal(c.printed.textContent, camera.read(fields).report);
    assert.equal(c.notes.value, c.printed.textContent);
    c.download.handlers.click();
    assert.equal(downloads[0].download, `Camera Check - ${profile} - private trial.txt`);
    assert.equal(await jobs[0].text(), c.notes.value);
    assert.equal(c.status.textContent, "Ready for human review");
    if (camera.roles(profile) === "lidar") {
      enter({ s10: "2.5", s11: "5" });
      assert.match(c.notes.value, /Possible width and depth swap/);
      assert.equal(c.status.textContent, "Review needed");
    }
  }
  const noFiles = device(false, "camera");
  noFiles.enter({ profile: "phone", english: "blocked", tagA: "issue" });
  noFiles.controls.download.handlers.click();
  assert.equal(noFiles.clicked(), 0);
  assert.match(noFiles.controls.saveHint.textContent, /copy/);
  noFiles.controls.select.handlers.click();
  assert.ok(noFiles.controls.notes.selected);
  assert.match(noFiles.controls.notes.value, /Couldn’t run +· +English list/);
  assert.match(noFiles.controls.notes.value, /Problem seen +· +Tap A then B/);
});

function displayed(scale, subject = "homer") {
  const fields = { ...complete("tablet", trialKit(subject)), scale };
  const cm = scale === "cm";
  const tape = cm ? ["167,64", "85.34", "73.15"] : ["66", "33,60", "28.8"];
  const scan = cm ? ["168", "85", "73"] : ["66", "33,6", "28.8"];
  for (let j = 0; j < 3; j++) {
    fields[`t${j}`] = tape[j];
    for (let i = 0; i < 3; i++) fields[`s${i}${j}`] = scan[j];
  }
  return fields;
}

test("compare the displayed centimeters directly without rounding or reconstructing feet", () => {
  const cm = kit.read(displayed("cm"));
  assert.equal(cm.status, "Ready for human review");
  assert.match(cm.report, /Tape in centimeters +167\.64 × 85\.34 × 73\.15/);
  assert.match(cm.report, /Displayed centimeters +168 × 85 × 73/);
  assert.match(cm.report, /Width \+0\.36 cm.*Depth -0\.34 cm.*Height -0\.15 cm/);
  assert.deepEqual(cm.trials[0].changes, [36, -34, -15]);
  assert.doesNotMatch(cm.report, /Tape in inches|Displayed feet|\d in\b|0{6}|NaN/);
  const swap = kit.read({ ...displayed("cm"), s00: "85", s01: "168" });
  assert.equal(swap.trials[0].swap, true);
  assert.deepEqual(swap.trials[0].changes, [-8264, 8266, -15]);
  assert.match(swap.report, /Displayed centimeters +85 × 168 × 73/);
  assert.equal(swap.status, "Review needed");
});

for (const subject of ["homer", "camera"])
  test(`${subject} · record the inch display and keep labels beside every reading`, async () => {
    const { controls: c, enter, window, jobs } = device(true, subject);
    enter({ profile: "tablet", scale: "in" });
    enter(displayed("in", subject));
    assert.equal(c.status.textContent, "Ready for human review");
    assert.match(c.notes.value, /Displayed inches +66 × 33\.6 × 28\.8/);
    assert.match(c.result0.textContent, /Width 0 in.*Depth 0 in.*Height 0 in/);
    assert.doesNotMatch(c.notes.value, /Displayed feet/);
    for (const id of ["t0", "s00", "s10", "s20"]) assert.equal(c[`unit${id}`].textContent, "in");
    enter({ scale: "" });
    assert.equal(c.scale.value, "in");
    assert.match(c.scaleHint.textContent, /Keep these units/);
    assert.match(c.notes.value, /Displayed inches/);
    window.handlers.beforeprint();
    c.download.handlers.click();
    assert.equal(c.printed.textContent, await jobs[0].text());
    assert.equal(c.printed.textContent, c.notes.value);
  });

test("protect all twelve fields against a scale change, including partial or invalid entries", () => {
  for (const key of Object.keys(complete()).filter((s) => /^(t\d|s\d\d)$/.test(s))) {
    const { controls: c, enter } = device();
    enter({ profile: "phone", scale: "cm", [key]: "58." });
    enter({ scale: "in" });
    assert.equal(c.scale.value, "cm");
    assert.equal(c[key].attrs["aria-invalid"], "true");
    assert.equal(c[`unit${key}`].textContent, "cm");
    enter({ [key]: "", scale: "in" });
    assert.equal(c.scale.value, "in");
    assert.equal(c[`unit${key}`].textContent, "in");
    assert.equal(c[key].value, "");
  }
});

test("invalid or unavailable scales never get a comparison", () => {
  for (const [subject, scale] of [
    ["homer", "constructor"],
    ["homer", "ft/in"],
    ["camera", "cm"],
  ]) {
    const session = trialKit(subject).read(displayed(scale, subject));
    assert.equal(session.status, "Review needed");
    assert.ok(session.invalid.has("scale"));
    assert.ok(session.trials.every((trial) => !trial.ready));
    assert.doesNotMatch(
      session.report,
      /Displayed (inches|centimeters|feet)|Tape in|constructor|ft\/in/,
    );
    assert.match(session.report, /Check the units/);
  }
  assert.doesNotMatch(build("camera"), /value="cm"/);
  assert.match(build("homer"), /value="cm"/);
});

test("a centimeter tape can record fractions, a displayed centimeter is whole", () => {
  for (const [scale, key, bad] of [
    ["cm", "s00", ["1,0", "1.5", "3,048", "3049", "0", "-2", "<1", "85 cm"]],
    ["cm", "t0", ["1,000.00", "3048.01", "3 048", "3e1", "1.254"]],
    ["in", "s00", ["1.25", "1,200", "1200.1", "∞", "<0.1"]],
    ["in", "t0", ["1,000.00", "1200.01"]],
  ]) {
    for (const val of bad) {
      const s = kit.read({ ...displayed(scale), [key]: val });
      assert.ok(s.invalid.has(key), `${key} ${val}`);
      assert.ok(!s.trials[0].ready);
    }
  }
  for (const [scale, n] of [
    ["in", "1200"],
    ["cm", "3048"],
  ]) {
    const s = kit.read({ ...displayed(scale), t0: n, s00: n });
    assert.equal(s.trials[0].changes[0], 0);
    assert.equal(s.invalid.size, 0);
  }
});

test("show the largest absolute difference along each axis and repeat spread only for complete sets", () => {
  const fields = { ...displayed("cm"), s10: "165", s11: "82", s22: "76" };
  const session = kit.read(fields);
  assert.match(session.report, /Largest absolute difference +2\.64 × 3\.34 × 2\.85 cm/);
  assert.match(session.report, /Highest minus lowest scan +3 × 3 × 3 cm/);
  assert.match(session.report, /Width -2\.64 cm.*Depth -3\.34 cm/);
  for (const incident of [
    { s10: "" },
    { s22: "0" },
    { outcome1: "missed" },
    { outcome0: "stopped" },
  ]) {
    const partial = kit.read({ ...fields, ...incident });
    assert.match(partial.report, /2 of 3 readings compared/);
    assert.doesNotMatch(partial.report, /Highest minus lowest scan|Largest absolute difference/);
  }
});

test("restored measurements retain metric labels on first display and after print", () => {
  const { controls: c, window, enter } = device();
  for (const [key, value] of Object.entries(displayed("cm"))) c[key].value = value;
  window.handlers.pageshow();
  assert.equal(c.scale.value, "cm");
  assert.equal(c.scale.disabled, true);
  assert.equal(c.unitt1.textContent, "cm");
  assert.equal(c.units22.textContent, "cm");
  assert.match(c.agreement.textContent, /0\.36 × 0\.34 × 0\.15 cm/);
  assert.equal(c.agreement.hidden, false);
  c.scale.value = "";
  window.handlers.beforeprint();
  assert.match(c.printed.textContent, /Tape in centimeters/);
  assert.equal(c.scale.value, "cm");
  enter({ outcome2: "error" });
  assert.equal(c.agreement.hidden, true);
  assert.equal(c.agreement.textContent, "");
  assert.doesNotMatch(c.printed.textContent, /Highest minus lowest scan/);
});

test("flag a twofold mismatch without changing or dropping a single reading", () => {
  const { controls: c, enter } = device();
  enter(complete());
  for (const value of ["10", "2.5", "60"]) {
    enter({ s00: value });
    assert.equal(c.status.textContent, "Review needed");
    assert.equal(c.result0.dataset.warning, "yes");
    assert.match(c.result0.textContent, /Check the object and units/);
    assert.match(c.notes.value, /First scan · At least one/);
    assert.ok(c.notes.value.includes(`Displayed feet   ${value} × 2.5 × 2.4`));
  }
  enter({ s00: "9.9" });
  assert.equal(c.result0.dataset.warning, "no");
  assert.match(c.notes.value, /Largest absolute difference +58\.8 × 0 × 0\.05 in/);
  enter({ s00: "60", incident: "stop" });
  assert.equal(c.status.textContent, "Stop this trial");
  assert.match(c.notes.value, /Displayed feet +60 × 2\.5 × 2\.4/);
});

test("compare each tenth of a foot through 100 feet in all three displayed scales", () => {
  const cm = displayed("cm");
  const inch = displayed("in");
  for (let tenth = 1; tenth <= 1000; tenth++) {
    // Read the rounded values of the same object at each precision.
    // Reference arithmetic uses only integer tenths of feet and micrometers.
    const micrometers = tenth * 30480;
    const roundedCM = Math.floor((micrometers + 5000) / 10000);
    const tape = Math.floor((micrometers + 50) / 100);
    const s = kit.read({ ...cm, s00: String(roundedCM), t0: String(tape / 100) });
    assert.equal(s.trials[0].changes[0], roundedCM * 100 - tape);
    const inches = String((tenth * 12) / 10);
    const u = kit.read({ ...inch, s00: inches, t0: inches });
    assert.equal(u.trials[0].changes[0], 0);
  }
});

test("an edited problem and an unrun check remain visible beside the current results", async () => {
  for (const subject of ["homer", "camera"]) {
    const { controls: c, enter, window, jobs } = device(true, subject);
    const sheet = trialKit(subject);
    const fields = complete("basic", sheet);
    enter({ ...fields, jpeg: "issue" });
    assert.equal(c.status.textContent, "Review needed");
    assert.doesNotMatch(c.notes.value, /EARLIER SELECTIONS/);
    enter({ jpeg: "blocked" });
    enter({ jpeg: "issue" });
    enter({ jpeg: "ok" });
    assert.equal(c.status.textContent, "Review needed");
    assert.match(c.notes.value, /As expected +· +JPEG/);
    assert.equal((c.notes.value.match(/Problem seen +· +JPEG/g) || []).length, 1);
    assert.equal((c.notes.value.match(/Couldn’t run +· +JPEG/g) || []).length, 1);
    assert.match(c.notes.value, /EARLIER SELECTIONS/);
    assert.match(c.changes.textContent, /Problem seen +· +JPEG/);
    assert.equal(c.changes.hidden, false);
    window.handlers.beforeprint();
    c.download.handlers.click();
    assert.equal(c.printed.textContent, c.notes.value);
    assert.equal(await jobs[0].text(), c.notes.value);
    const fresh = device(true, subject);
    fresh.enter(fields);
    assert.equal(fresh.controls.status.textContent, "Ready for human review");
    assert.doesNotMatch(fresh.controls.notes.value, /EARLIER SELECTIONS/);
  }
});

test("changing a missed table or missing pieces cannot produce a clean attempt", () => {
  for (const subject of ["homer", "camera"]) {
    const { controls: c, enter, window } = device(true, subject);
    const fields = complete("tablet", trialKit(subject));
    enter({ ...fields, outcome0: "missed", pieces1: "fewer", outcome2: "stopped" });
    enter({ outcome0: "seen", pieces1: "ok", outcome2: "seen" });
    assert.equal(c.status.textContent, "Review needed");
    for (const phrase of [
      "First scan · Table missed",
      "Second scan · Missed pieces",
      "Third scan · Interrupted",
    ]) {
      assert.ok(c.notes.value.includes(phrase));
      assert.ok(c.changes.textContent.includes(phrase));
    }
    enter({ pieces2: "more" });
    c.pieces2.value = "ok";
    window.handlers.beforeprint();
    assert.match(c.printed.textContent, /Third scan · Extra pieces/);
    enter({ incident: "stop" });
    assert.equal(c.status.textContent, "Stop this trial");
    assert.match(c.notes.value, /Stop testing[\s\S]*EARLIER SELECTIONS/);
  }
});

test("erasing a negative result cannot move it to another profile", () => {
  const { controls: c, enter } = device();
  enter({ profile: "tablet", jpeg: "blocked" });
  enter({ jpeg: "", profile: "basic" });
  assert.equal(c.profile.value, "tablet");
  assert.match(c.notes.value, /Couldn’t run +· +JPEG/);
  assert.match(c.notes.value, /Not checked +· +JPEG/);
  assert.equal(c.status.textContent, "Review needed");
  assert.match(c.progress.textContent, /^0 of /);
});

test("a future date cannot represent a completed trial", () => {
  for (const subject of ["homer", "camera"]) {
    const { controls: c, enter } = device(true, subject);
    const fields = complete("tabletBasic", trialKit(subject));
    enter({ ...fields, date: "2099-12-31" });
    assert.notEqual(c.status.textContent, "Ready for human review");
    assert.equal(c.date.attrs["aria-invalid"], "true");
    assert.match(c.notes.value, /Date missing/);
    assert.doesNotMatch(c.notes.value, /2099/);
    enter({ date: fields.date });
    assert.equal(c.status.textContent, "Ready for human review");
  }
});

test("the cutoff follows the local day when UTC already changed or is still yesterday", () => {
  for (const [local, utc] of [
    ["2026-12-31", "2027-01-01T07:59:59Z"],
    ["2027-01-01", "2026-12-31T10:00:00Z"],
  ]) {
    const day = new Date(`${local}T00:00:00Z`);
    class DeviceDay extends Date {
      constructor(...args) {
        super(...(args.length ? args : [utc]));
      }
      getFullYear() {
        return day.getUTCFullYear();
      }
      getMonth() {
        return day.getUTCMonth();
      }
      getDate() {
        return day.getUTCDate();
      }
    }
    const { enter, controls: c } = device(true, "homer", DeviceDay);
    enter({ ...complete(), date: local });
    assert.equal(c.status.textContent, "Ready for human review");
    const next = new Date(day.getTime() + 86400000).toISOString().slice(0, 10);
    enter({ date: next });
    assert.equal(c.status.textContent, "Review needed");
    assert.equal(c.date.attrs["aria-invalid"], "true");
  }
});

test("only known visible problems survive an edit and each is recorded once", () => {
  for (const sheet of [kit, camera]) {
    for (const profile of profiles) {
      const fields = complete(profile, sheet);
      for (const [group, key, title] of sheet.checks) {
        for (const verdict of ["blocked", "issue"]) {
          const trial = sheet.read({ ...fields, [key]: verdict });
          const seen = new Set([...trial.findings, ...trial.findings, "example@example.invalid"]);
          const final = sheet.read(fields, seen);
          assert.doesNotMatch(final.report, /example@example/);
          const visible = sheet.visible(profile, group);
          assert.equal(final.status, visible ? "Review needed" : "Ready for human review");
          assert.equal(
            final.changes.includes(`${sheet.verdicts[verdict]}   ·   ${title}`),
            visible,
          );
          assert.equal(final.changes.split("\n").length, visible ? 2 : 1);
        }
      }
      for (const raw of ["ok", "", "constructor", "example@example.invalid"]) {
        assert.deepEqual(sheet.read({ ...fields, jpeg: raw }).findings, []);
      }
    }
  }
});
