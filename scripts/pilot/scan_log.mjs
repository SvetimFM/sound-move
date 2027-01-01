// Private device notes. The single local file contains neither test data nor camera APIs.
import { createHash } from "node:crypto";
import { writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";

function definition(subject) {
  if (!["homer", "camera"].includes(subject)) throw new Error("Choose Homer or Camera Check");
  const camera = subject === "camera";
  const profiles = {
    phone: "LiDAR iPhone",
    tablet: "LiDAR iPad",
    basic: "iPhone without RoomPlan",
    tabletBasic: "iPad without RoomPlan",
  };
  const verdicts = {
    ok: "As expected",
    issue: "Problem seen",
    blocked: "Couldn’t run",
    stop: "Stop the trial",
  };
  const outcomes = {
    seen: "Measured",
    missed: "Table missed",
    error: "Scan failed",
    stopped: "Interrupted",
  };
  const pieces = {
    ok: "Matched",
    fewer: "Missed pieces",
    more: "Extra pieces",
    both: "Missing and extra",
    wrong: "Wrong type",
  };
  const homer = [
    [
      "samples",
      "words",
      "Three lines of print",
      "Check 2 Chairs, 4 Platos and 3 Lamps, including all three counts.",
    ],
    [
      "samples",
      "code",
      "Generated box label",
      "Check the sample QR result. Try a live carton separately.",
    ],
    ["samples", "jpeg", "JPEG", "Check the picture was written and reopened."],
    ["samples", "heic", "HEIC", "Record the separate result for the other format."],
    [
      "lidar",
      "discard",
      "Discard the first selection",
      "Reopen the room. Expect no new scan or items.",
    ],
    [
      "lidar",
      "one",
      "Choose just one chair",
      "Leave appliances out. Check that saving measurements alone adds nothing.",
    ],
    [
      "lidar",
      "saved",
      "Confirm the chair, then restart offline",
      "Find one chair with its measurements. Check for a repeat warning after a rescan.",
    ],
    [
      "lidar",
      "layout",
      "Review the layout in trial 2 only",
      "Check the floor bounds and an opening against a tape. Reopen and read the saved result.",
    ],
    [
      "basic",
      "fallback",
      "No LiDAR",
      "Verify that room scanning is absent. Try Quick picks, lists and ordinary photos.",
    ],
    [
      "basic",
      "shared",
      "Open an existing measurement",
      "Use only a previously authorized test household. Check the saved item without starting a scanner.",
    ],
    [
      "paper",
      "enCamera",
      "Paper list in English · camera",
      "Page 2. Check the two chair lines, missed labels and excluded code before correcting.",
    ],
    [
      "paper",
      "esCamera",
      "Paper list in Spanish · camera",
      "Page 3. Repeat in a fresh test move. Do not count manual corrections as a successful reading.",
    ],
    [
      "paper",
      "enLibrary",
      "English · photo library",
      "Try the original page again through Choose a photo.",
    ],
    [
      "paper",
      "esLibrary",
      "Spanish · photo library",
      "Compare five item lines with the original. The mirror needs a count.",
    ],
    [
      "paper",
      "manual",
      "Type from a sideways page",
      "Rotate it. Keep two chairs and two lamps. Check four pieces after restarting.",
    ],
    [
      "paper",
      "documents",
      "Document camera · two pages",
      "Pages 4–5. Verify order, corner marks, small print, the unpaid $240 and $100 paid after reopening.",
    ],
    [
      "paper",
      "offer",
      "Offer in English",
      "Page 6. Keep 4 chairs and 18 boxes. Skip the lamp and rug. Expect $850 and no inventory changes.",
    ],
    [
      "paper",
      "offerEs",
      "Offer in Spanish",
      "Page 7. Use a fresh comparison. Skip row numbers 77 and 78. Inspect both matches by hand.",
    ],
    [
      "other",
      "still",
      "Count in a photo",
      "Check manual markers, undo and cancellation. Keep no picture from counting.",
    ],
    [
      "other",
      "photo",
      "Keep a room photo",
      "Check the selected room, purpose, privacy choices, rotation and offline reopen.",
    ],
    [
      "other",
      "live",
      "Read a real carton label",
      "Use one staged carton. Turn on collection first. A single tap outside collection can record immediately.",
    ],
    [
      "other",
      "firstLabel",
      "Pause before the first label",
      "Change the person, then the stage in another test window. Check for a pause after each change arrives. No late additions.",
    ],
    [
      "other",
      "discardBatch",
      "Discard a repeated label",
      "Collect the same carton twice. Review one entry and discard. Stop for any unexpected handoff on reopening.",
    ],
    [
      "other",
      "number",
      "Use a printed number",
      "Refuse the camera. Verify the same handoff by number, after approval only.",
    ],
    [
      "other",
      "permission",
      "Deny access and interrupt",
      "Check the manual exit, a canceled permission prompt where possible and no late additions after lock.",
    ],
    [
      "other",
      "access",
      "Read with VoiceOver and large text",
      "Rotate and check dark mode, labels, controls, units, confidence in object type and focus.",
    ],
    [
      "preview",
      "startView",
      "Start and interrupt",
      "Test a cold start, grant permission, switch away and return. No late document or photo.",
    ],
    [
      "preview",
      "window",
      "Check the active window",
      "Use another window where possible. The original camera must stop on loss of activity.",
    ],
    [
      "preview",
      "shelves",
      "Room walkthrough · shelf edges",
      "Try the same shelf in both orientations. Compare missed views and request counts.",
    ],
    [
      "preview",
      "seams",
      "Carton pass · box seams",
      "Turn a test carton. Check the retained pictures and their orientation in review.",
    ],
    [
      "preview",
      "soft",
      "Lose and recover detail",
      "Try soft focus, hold steady and recover. Check the spoken tip and whether an unusable view went through.",
    ],
    [
      "preview",
      "late",
      "Ask for a fresh picture",
      "In a controlled build, delay a frame acquired before the tap. It cannot answer the new request.",
    ],
    [
      "preview",
      "stalled",
      "Stop local analysis",
      "Simulate lost analysis after one suggestion. Check the stop, earlier suggestions and manual exit.",
    ],
  ];
  const cameraOnly = [
    ...homer.filter(([group]) => group === "samples"),
    [
      "lidar",
      "repeat",
      "Compare repeated views",
      "Measure the same asymmetric table. Check two similar chairs, type confidence, repeats and missed pieces.",
    ],
    [
      "lidar",
      "bounds",
      "Room measurements and exclusions",
      "Check any floor bounds, opening and omitted measurements. An absent size must stay absent.",
    ],
    [
      "lidar",
      "clearScan",
      "Cancel, clear and restart",
      "Cancel while measuring, try again, then clear the result. Check for a clean start.",
    ],
    [
      "basic",
      "noScan",
      "No room measurement",
      "The explanation should replace the room camera action. Try the other exercises.",
    ],
    [
      "paper",
      "english",
      "English list · page 2",
      "Check 2 Chairs, 4 Lamps, Mirror with no number, 2 Chairs and 3 Plates.",
    ],
    [
      "paper",
      "spanish",
      "Lista en español · page 3",
      "Check 2 Sillas, 4 Lámparas, Espejo with no number, 2 Sillas and 3 Platos.",
    ],
    [
      "paper",
      "order",
      "Two chair lines and one omission",
      "Each chair line must remain distinct and in order. An omission count alone cannot identify the missing line.",
    ],
    [
      "paper",
      "redaction",
      "Unrelated text stays hidden",
      "Check for the invented access code or unrelated text on the results screen. A disclosure stops the trial.",
    ],
    [
      "paper",
      "pair",
      "Pickup then delivery · pages 4 and 5",
      "Check both paper previews. Look for $240 requested and $100 paid. Check all four corners.",
    ],
    [
      "paper",
      "quantity",
      "One page, three pages and cancel",
      "No partial pair should appear. For the list reader, two pages should not be accepted as one.",
    ],
    [
      "other",
      "upright",
      "Picture upright in both directions",
      "Compare the top edge and detail in portrait and landscape.",
    ],
    [
      "other",
      "tagA",
      "Tap A then B",
      "Use Test tags on another screen. The result should name just the tapped letter. Resume for B.",
    ],
    [
      "other",
      "tagB",
      "Tap B then A",
      "Keep both in view. Change the tapping order, then clear the result.",
    ],
    [
      "other",
      "tagPair",
      "Collect both tags without tapping",
      "Cover B. Show A twice. Uncover B. Check for one of each practice letter and an automatic pause.",
    ],
    [
      "other",
      "tagRetry",
      "Restart with only one tag",
      "Pause after A. Restart with B alone. Check that A stays out. Switch to Tap one and look for a clear result.",
    ],
    [
      "other",
      "foreign",
      "Try an unrelated practice code",
      "Expect a generic message. An exposed payload or opened URL stops the trial.",
    ],
    [
      "other",
      "denied",
      "Deny access and retry",
      "Test a cancel, denial, and a deliberate retry. Use only an authorized test device.",
    ],
    [
      "other",
      "a11y",
      "VoiceOver and large text",
      "Check names, units, spoken status, focus, dark appearance and rotation.",
    ],
    [
      "preview",
      "started",
      "Live preview",
      "Check for a visible preview before any local frames are counted.",
    ],
    [
      "preview",
      "detail",
      "Change and hold",
      "Show a detailed shelf, hold still, then turn. Check first or changed views and steady holds separately.",
    ],
    [
      "preview",
      "blur",
      "Lose and recover detail",
      "Try a blank view and return to the shelf. Record the hint and whether local frames resumed.",
    ],
    [
      "preview",
      "reset",
      "Stop and switch away",
      "Clear the count and leave the exercise. A new start must have no retained results.",
    ],
    [
      "preview",
      "local",
      "Local steps only",
      "Run offline. Stop for an unexpected request, persisted image, household record or disclosure.",
    ],
  ];
  const privacy = [
    [
      "privacy",
      "cover",
      "Private in the app switcher",
      "Interrupt a camera, a sheet and a full-screen review. Stop for any exposed image, number or address.",
    ],
    [
      "privacy",
      "quiet",
      "Camera stops on exit",
      "Check the system camera indicator. An unrequested camera start or capture after leaving stops the trial.",
    ],
    [
      "tablet",
      "twoWindows",
      "Inactive tablet window stays covered",
      "Open two windows in either order. Restore only one and check both thumbnails. Stop if private content appears.",
    ],
    [
      "tablet",
      "activeWindow",
      "Active tablet window remains usable",
      "Close the other window and try again. Check keyboard focus, VoiceOver and controls.",
    ],
  ];
  const checks = [...(camera ? cameraOnly : homer), ...privacy];
  const groups = {
    samples: "Four generated examples",
    lidar: "After each room scan",
    basic: "On this device without RoomPlan",
    paper: "Practice pages",
    other: camera ? "Picture and practice tags" : "Photos and handoffs",
    preview: "Window and live preview",
    privacy: "Switch away and return",
    tablet: "Two iPad windows",
  };
  return { camera, profiles, verdicts, outcomes, pieces, checks, groups };
}

export function trialKit(subject = "homer") {
  return runtime(definition(subject));
}

function runtime({ camera, profiles, verdicts, outcomes, pieces, checks, groups }) {
  const axes = ["Width", "Depth", "Height"];
  const attempts = ["First", "Second", "Third"];
  const guard = { clear: "No incident observed", stop: "Stop the trial" };
  const roles = (profile) =>
    ["basic", "tabletBasic"].includes(profile)
      ? "basic"
      : Object.hasOwn(profiles, profile)
        ? "lidar"
        : "";
  const visible = (profile, group) =>
    group === "tablet"
      ? ["tablet", "tabletBasic"].includes(profile)
      : !["lidar", "basic"].includes(group) || roles(profile) === group;
  const mustStop = (key, status) =>
    status === "stop" ||
    (status === "issue" &&
      ["redaction", "foreign", "local", "cover", "quiet", "twoWindows"].includes(key));
  const value = (map, key) => (Object.hasOwn(map, key) ? map[key] : "Not checked");

  // The printed report compares the numbers shown on the device. Work
  // in hundredths of the tape unit. Never convert rounded cm back to feet.
  const scales = { in: "Inches", ...(camera ? {} : { cm: "Centimeters" }) };
  const unitInfo = (mode) => ({
    tape: mode === "cm" ? "centimeters" : "inches",
    source: mode === "cm" ? "centimeters" : mode === "in" ? "inches" : "feet",
    symbol: mode === "cm" ? "cm" : "in",
    readout: mode || "ft",
    divisor: mode ? 100 : 1200,
    hint:
      mode === "cm"
        ? "Enter whole centimeters from Homer."
        : `Enter the ${mode ? "inches" : "feet"} shown in ${camera ? "Camera Check" : "Homer"} with up to one decimal place.`,
  });
  function length(raw, fromDisplay, mode = "") {
    if (mode && !Object.hasOwn(scales, mode)) return null;
    const s = String(raw ?? "")
      .trim()
      .replace(",", ".");
    const pattern = !fromDisplay
      ? /^\d{1,4}(?:\.\d{1,2})?$/
      : mode === "cm"
        ? /^\d{1,4}$/
        : mode === "in"
          ? /^\d{1,4}(?:\.\d)?$/
          : /^\d{1,3}(?:\.\d)?$/;
    if (!pattern.test(s)) return null;
    const n = Math.round(Number(s) * (fromDisplay ? unitInfo(mode).divisor : 100));
    return n > 0 && n <= (mode === "cm" ? 304800 : 120000) ? n : null;
  }
  function show(n, scale = 100) {
    return n == null ? "—" : String(n / scale);
  }
  function fmtDiff(n) {
    return n == null ? "—" : (n > 0 ? "+" : "") + show(n);
  }
  function read(raw, previous = new Set()) {
    const invalid = new Set();
    const string = (key) => String(raw[key] ?? "").trim();
    const pick = (key, map) => {
      const field = string(key);
      if (field && !Object.hasOwn(map, field)) invalid.add(key);
      return Object.hasOwn(map, field) ? field : "";
    };
    const parse = (key, test) => {
      const field = string(key);
      if (!field || test(field)) return field;
      invalid.add(key);
      return "";
    };
    const version = (s) => /^\d{1,4}(?:\.\d{1,4}){0,2}$/.test(s) && Number(s.split(".")[0]) > 0;
    const profile = pick("profile", profiles);
    const os = parse("os", version);
    const build = parse("build", (s) => version(s) || (/^\d{1,9}$/.test(s) && Number(s) > 0));
    const app = parse("app", version);
    const date = parse("date", (s) => {
      if (!/^20\d\d-\d\d-\d\d$/.test(s)) return false;
      const parsed = new Date(`${s}T00:00:00Z`);
      if (!Number.isFinite(parsed.getTime()) || parsed.toISOString().slice(0, 10) !== s)
        return false;
      // Use the tester's local civil day, even at the ends of a time zone.
      const now = new Date();
      const today = Date.UTC(now.getFullYear(), now.getMonth(), now.getDate());
      return parsed.getTime() <= today;
    });
    const safety = pick("incident", guard);
    const selected = roles(profile);
    const rows = checks
      .filter(([group]) => visible(profile, group))
      .map(([group, key, title]) => ({ group, key, title, status: pick(key, verdicts) }));
    // Keep only distinct, predefined choices for this open sheet. A correction
    // is a reason to review, not proof that another attempt took place.
    const findings = [];
    const earlier = [];
    const remember = (key, code, label) => {
      const token = `${key}:${code}`;
      if (string(key) === code) findings.push(token);
      else if (previous.has(token)) earlier.push(label);
    };
    for (const { key, title } of rows) {
      for (const code of ["issue", "blocked"]) {
        remember(key, code, `${verdicts[code]}   ·   ${title}`);
      }
    }
    if (selected === "lidar") {
      for (const [i, name] of attempts.entries()) {
        for (const [code, label] of Object.entries(outcomes)) {
          if (code !== "seen") remember(`outcome${i}`, code, `${name} scan · ${label}`);
        }
        for (const [code, label] of Object.entries(pieces)) {
          if (code !== "ok") remember(`pieces${i}`, code, `${name} scan · ${label}`);
        }
      }
    }
    const incident = rows.some((x) => mustStop(x.key, x.status)) ? "stop" : safety;
    const report = [
      camera ? "CAMERA CHECK  /  PRIVATE LOCAL TRIAL" : "HOMER  /  PRIVATE TEST NOTES",
      camera
        ? "Independent camera project. Repeat all checks in the full Homer app."
        : "Full Homer app. Keep independent Camera Check results separate.",
      "Reported by a tester. No automatic device verification or release decision.",
      "",
      (date || "Date missing") +
        "   ·   " +
        (profiles[profile] || "Device missing") +
        "   ·   OS " +
        (os || "—"),
      `App ${app || "—"}   ·   Build ${build || "—"}`,
      `Safety check   ${value(guard, incident)}`,
    ];
    const fatal = incident === "stop";
    const flags = [];
    if (earlier.length)
      flags.push(
        "Earlier selections changed. Check for a correction or a repeat. Keep each trial separately.",
      );
    const open = [];
    if (!profile || !os || !build || !app || !date)
      open.push("Complete the build, system, date and device.");
    if (!incident) open.push("Record the safety check.");
    const entered = rows.filter((r) => r.status).length;
    const problems = rows.filter((r) => r.status && r.status !== "ok");
    if (entered < rows.length) open.push(`${rows.length - entered} checks still open.`);
    if (problems.length)
      flags.push(
        problems.length === 1
          ? "One check needs follow-up."
          : `${problems.length} checks need follow-up.`,
      );
    const scale = selected === "lidar" ? string("scale") : "";
    const known = !scale || Object.hasOwn(scales, scale);
    const units = unitInfo(known ? scale : "");
    const measure = (key, fromDisplay) => {
      const field = string(key);
      const n = length(field, fromDisplay, scale);
      if (field && n == null) invalid.add(key);
      return n;
    };
    const complete = (a) => a.every((n) => n != null);
    const scaled = (array, unit = 100) => array.map((n) => show(n, unit)).join(" × ");
    const trials = [];
    const agreement = [];
    if (!known) {
      invalid.add("scale");
      flags.push("Check the units. No measurements were compared.");
      trials.push(
        ...attempts.map(() => ({
          ready: false,
          swap: false,
          changes: [null, null, null],
          result: "Check the units.",
        })),
      );
    } else if (selected === "lidar") {
      const tape = axes.map((_, j) => measure(`t${j}`, false));
      const taped = complete(tape);
      report.push(
        "",
        "TABLE   /   width × depth × height",
        `Tape in ${units.tape}   ${scaled(tape)}`,
      );
      if (!taped) open.push("Measure all three sides by hand.");
      else if (tape[0] === tape[1])
        flags.push("A square top can hide an axis swap. Use a long table for the next trial.");
      else if (tape[0] < tape[1])
        flags.push("Check the tape dimensions. Use the longer side as the width.");
      for (const [i, name] of attempts.entries()) {
        const outcome = pick(`outcome${i}`, outcomes);
        const items = pick(`pieces${i}`, pieces);
        const scan = axes.map((_, j) => measure(`s${i}${j}`, true));
        const measured = outcome === "seen";
        const ready = measured && complete(scan) && taped;
        const changes = scan.map((n, j) => (ready ? n - tape[j] : null));
        const swap = ready && (scan[0] - scan[1]) * (tape[0] - tape[1]) < 0;
        // A gross mismatch may be a transcription mistake. A smaller
        // difference never implies acceptable accuracy or a safe fit.
        const mismatch = ready && scan.some((n, j) => n >= 2 * tape[j] || tape[j] >= 2 * n);
        const label = value(outcomes, outcome);
        let result = label;
        if (!outcome) open.push(`${name} scan needs an outcome.`);
        else if (!measured) flags.push(`${name} scan · ${label}`);
        if (measured && !complete(scan))
          open.push(`${name} scan needs all three ${units.source} readings.`);
        if (["seen", "missed"].includes(outcome) && !items)
          open.push(`${name} scan needs a piece check.`);
        if (items && items !== "ok") flags.push(`${name} scan · ${pieces[items]}`);
        if (swap) flags.push(`${name} scan · check width and depth.`);
        if (mismatch)
          flags.push(
            `${name} scan · At least one side differs by a factor of two or more. Check the object and units.`,
          );
        if (ready)
          result =
            changes.map((n, j) => `${axes[j]} ${fmtDiff(n)} ${units.symbol}`).join("   ·   ") +
            (swap ? "   ·   Possible width and depth swap" : "") +
            (mismatch ? "   ·   Check the object and units" : "");
        else if (measured) result = "Enter all tape and scan measurements to compare.";
        const hasNumbers = scan.some((n) => n != null);
        if (!measured && hasNumbers) result += " · readings retained without a comparison";
        trials.push({ result, ready, swap, changes, mismatch });
        report.push("", `${name} scan   ${label}   ·   Other pieces   ${value(pieces, items)}`);
        if (hasNumbers) report.push(`Displayed ${units.source}   ${scaled(scan, units.divisor)}`);
        if (ready) report.push(result);
        else if (hasNumbers) report.push("Incomplete or unconfirmed readings. No comparison.");
      }
      report.push(
        "",
        trials.filter((t) => t.ready).length +
          " of 3 readings compared. Each difference is scan minus tape.",
      );
      if (trials.every((trial) => trial.ready)) {
        const deltas = axes.map((_, j) => trials.map((trial) => trial.changes[j]));
        const largest = deltas.map((array) => Math.max(...array.map(Math.abs)));
        // The tape is the same for all three attempts, so it cancels here.
        const spread = deltas.map((array) => Math.max(...array) - Math.min(...array));
        agreement.push(
          "Width × depth × height",
          `Largest absolute difference   ${scaled(largest)} ${units.symbol}`,
          `Highest minus lowest scan   ${scaled(spread)} ${units.symbol}`,
        );
        report.push(...agreement);
      }
      report.push("Measure the actual item and opening by hand. No accuracy or fit guarantee.");
    }
    if (invalid.size)
      flags.push("Correct the highlighted fields. Invalid entries have been omitted.");
    if (!selected) open.push("Choose a device to see the remaining checks.");
    const status = fatal
      ? "Stop this trial"
      : flags.length
        ? "Review needed"
        : open.length
          ? "Work in progress"
          : "Ready for human review";
    if (fatal)
      flags.unshift(
        "Stop testing. Preserve the record privately. Tell the release owner what happened.",
      );
    report.push("", status.toUpperCase(), ...flags, ...open);
    if (earlier.length)
      report.push("", "EARLIER SELECTIONS   /   CHECK AGAINST CURRENT RESULTS", ...earlier);
    for (const [group, title] of Object.entries(groups)) {
      if (!visible(profile, group)) continue;
      report.push("", title.toUpperCase());
      for (const row of rows.filter((r) => r.group === group))
        report.push(`${value(verdicts, row.status)}   ·   ${row.title}`);
    }
    report.push(
      "",
      camera
        ? "This trial does not cover saved inventory, sharing, sync, or online recognition."
        : "Use alongside the full test protocol. Keep all attempts, including missed and interrupted readings.",
    );
    return {
      status,
      findings,
      changes: earlier.length ? ["Earlier selections", ...earlier].join("\n") : "",
      entered,
      total: rows.length,
      fatal,
      flags,
      open,
      profile,
      trials,
      agreement: agreement.join("\n"),
      invalid,
      report: `${report.join("\n")}\n`,
    };
  }
  return {
    camera,
    mustStop,
    read,
    profiles,
    groups,
    checks,
    guard,
    outcomes,
    pieces,
    verdicts,
    attempts,
    axes,
    roles,
    visible,
    scales,
    unitInfo,
    length,
  };
}

// Use only the fixed controls below. No result is loaded, attached, shared or persisted by the page.
export function activate(kit, doc, win) {
  const byId = (id) => doc.getElementById(id);
  const form = byId("trial");
  const inputs = Array.from(form.querySelectorAll("input,select"));
  const scoped = Array.from(form.querySelectorAll("[data-profile]"));
  let profile = "";
  let scale = null;
  let fixedUnits = null;
  const stopped = new Map();
  const findings = new Set();
  let stopSeen = false;
  const read = () => Object.fromEntries(inputs.map((el) => [el.id, el.value]));
  const set = (id, text) => {
    byId(id).textContent = text;
  };
  function update() {
    const wasStopped = stopSeen;
    const raw = read();
    const proposed = raw.profile;
    const hasNotes = inputs.some(
      (el) =>
        !["profile", "app", "os", "build", "date", "scale"].includes(el.id) && el.value !== "",
    );
    if (profile && proposed !== profile && (hasNotes || stopSeen || findings.size > 0)) {
      byId("profile").value = profile;
      raw.profile = profile;
      set(
        "profileHint",
        "This sheet already has results. Save it privately, then open a new copy for another device.",
      );
    } else if (kit.roles(proposed) !== "") {
      if (profile !== proposed)
        set("profileHint", "Keep one sheet per device. Save a separate record for each attempt.");
      profile = proposed;
    } else profile = "";
    const mode = kit.roles(profile);
    const filled = inputs.some((el) => /^(t[0-2]|s[0-2][0-2])$/.test(el.id) && el.value !== "");
    if (!filled) fixedUnits = null;
    if (fixedUnits !== null && raw.scale !== fixedUnits) {
      byId("scale").value = fixedUnits;
      raw.scale = fixedUnits;
    }
    const valid = !raw.scale || Object.hasOwn(kit.scales, raw.scale);
    if (filled && valid) fixedUnits = raw.scale;
    byId("scale").disabled = fixedUnits !== null;
    if (valid && scale !== raw.scale) {
      scale = raw.scale;
      const units = kit.unitInfo(scale);
      set("tapeTitle", `Tape · actual ${units.tape}`);
      set(
        "unitFormat",
        `Enter tape measurements in ${units.tape} with up to two decimal places. ${units.hint}`,
      );
      set("differenceUnit", units.tape);
      for (let j = 0; j < kit.axes.length; j++) {
        set(`unitt${j}`, units.symbol);
        for (let i = 0; i < kit.attempts.length; i++) set(`units${i}${j}`, units.readout);
      }
    }
    const scaleHint = filled
      ? "Keep these units for all three scans. To change them, save your notes, then clear the measurements or start a fresh sheet."
      : "Choose the units on the device before entering any measurements.";
    if (byId("scaleHint").textContent !== scaleHint) set("scaleHint", scaleHint);
    for (const block of scoped) {
      const kind = block.dataset.profile;
      block.hidden = kind === "tablet" ? !kit.visible(profile, "tablet") : kind !== mode;
    }
    for (const [group, key] of kit.checks) {
      if (!kit.visible(profile, group)) continue;
      if (kit.mustStop(key, raw[key]) && !stopped.has(key)) stopped.set(key, raw[key]);
      if (stopped.has(key)) {
        byId(key).value = stopped.get(key);
        raw[key] = stopped.get(key);
      }
    }
    if (raw.incident === "stop" || stopped.size) stopSeen = true;
    if (stopSeen) {
      byId("incident").value = "stop";
      raw.incident = "stop";
    }
    const result = kit.read(raw, findings);
    for (const token of result.findings) findings.add(token);
    if (byId("changes").textContent !== result.changes) set("changes", result.changes);
    byId("changes").hidden = !result.changes;
    for (const input of inputs) {
      if (result.invalid.has(input.id)) input.setAttribute("aria-invalid", "true");
      else input.removeAttribute("aria-invalid");
    }
    set("status", result.status);
    set("progress", `${result.entered} of ${result.total} checks recorded`);
    byId("statusBox").dataset.state = result.fatal
      ? "stop"
      : result.flags.length
        ? "check"
        : "open";
    byId("urgent").hidden = !result.fatal;
    if (!wasStopped && result.fatal) byId("urgent").focus();
    byId("invalid").hidden = result.invalid.size === 0;
    set(
      "details",
      [...result.flags, ...result.open].join(" ") ||
        (kit.camera
          ? "Repeat the checks in Homer. Keep this record with Camera Check only."
          : "Compare the notes with the full protocol and investigate discrepancies before signing off."),
    );
    for (const [index, trial] of result.trials.entries()) {
      const output = byId(`result${index}`);
      output.textContent = trial.result;
      output.dataset.warning = trial.swap || trial.mismatch ? "yes" : "no";
    }
    byId("agreement").hidden = !result.agreement;
    set("agreement", result.agreement);
    byId("notes").value = result.report;
    set("printed", result.report);
    return result;
  }
  form.addEventListener("submit", (event) => event.preventDefault());
  const onEdit = () => {
    set("saveHint", "");
    update();
  };
  form.addEventListener("input", onEdit);
  form.addEventListener("change", onEdit);
  win.addEventListener("beforeprint", update);
  win.addEventListener("pageshow", update);
  byId("select").addEventListener("click", () => {
    update();
    byId("notes").focus();
    byId("notes").select();
    set("saveHint", "Use Copy on your device. Keep the notes with the private review materials.");
  });
  byId("download").addEventListener("click", () => {
    const result = update();
    try {
      const file = new win.Blob([result.report], { type: "text/plain;charset=utf-8" });
      const href = win.URL.createObjectURL(file);
      try {
        const link = doc.createElement("a");
        link.href = href;
        link.download = `${kit.camera ? "Camera Check" : "Homer"} - ${result.profile || "device"} - private trial.txt`;
        doc.body.append(link);
        try {
          link.click();
        } finally {
          link.remove();
        }
        set(
          "saveHint",
          "Check the saved text file before closing this tab. If it didn’t save, choose Select notes and copy them.",
        );
      } finally {
        win.setTimeout(() => win.URL.revokeObjectURL(href), 30000);
      }
    } catch {
      set(
        "saveHint",
        "Choose Select notes, then copy them to a private file. Downloads may be unavailable here.",
      );
    }
  });
  update();
}

export function tableDrawing() {
  return `<svg class="table-drawing" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 464 270" role="img" aria-labelledby="table-title table-desc">
<title id="table-title">Measuring a long table</title>
<desc id="table-desc">Use the long side as the tape width. Measure depth from front to back and height from the floor to the top.</desc>
<g stroke="currentColor" color="#17594b" stroke-width="2.2" stroke-linejoin="round" stroke-linecap="round">
<path d="M139 45v111l12 1V48m-12 108-7-4V44M385 65v109l13-7V59l-13 6-9-1v107l9 3" fill="#dcebe0"/>
<path d="m60 102 234 20v17L60 119zm242 23 83-55v17l-83 55z" fill="#9cbcab"/>
<path d="M51 101v104l13 2 7-5V103zm240 24v104l13 1 7-5V118z" fill="#e4ebdc"/>
<path d="M64 104v103m240-85v108" fill="none"/>
<path d="m42 90 268 24 95-58-268-24z" fill="#fff7de"/>
<path d="m42 90 268 24 95-58v11l-95 58-268-24z" fill="#ebd8aa"/>
<path d="M310 114v11" fill="none"/>
</g>
<g stroke="currentColor" fill="none" stroke-width="1.9" stroke-linecap="round">
<path d="M42 220 310 244M43 214l-2 12M311 238l-2 12M324 227l85-52M321 222l6 10M406 170l6 10M424 56v116m-6-116h12m-12 116h12"/>
<path d="M42 110v99M314 226h6M413 56h5m-15 116h15" stroke-dasharray="2 5" opacity=".55"/>
</g>
<g fill="currentColor" font-size="21" font-weight="600" font-family="Helvetica, Arial, sans-serif" text-anchor="middle">
<text transform="translate(175 257) rotate(5)">Width</text>
<text transform="translate(381 225) rotate(-31)">Depth</text>
<text transform="translate(450 114) rotate(-90)">Height</text>
</g>
</svg>`;
}

function style() {
  return `
:root{color-scheme:light dark;--paper:#faf8f1;--ink:#172b27;--brand:#075848;--secondary:#435b54;--rule:#b6bfb4;--field:#fffefa;--soft:#e6f1e7;--warn:#923514;--wash:#fff0e5;--ring:#815308}
*{box-sizing:border-box}
body{margin:0;background:var(--paper);color:var(--ink);font:1.04rem/1.52 -apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;overflow-wrap:anywhere}
main,header,footer{width:min(58rem,92%);margin-inline:auto}
header{display:flex;flex-wrap:wrap;align-items:baseline;justify-content:space-between;gap:.5rem;padding:1.35rem 0 .9rem;border-bottom:2px solid var(--brand)}
.mark{font:bold 1.6rem Georgia,serif;text-decoration:none;color:var(--brand)}
.tag,legend,.index{font-size:.79rem;line-height:1.4;letter-spacing:.075em;text-transform:uppercase;font-weight:650;color:var(--brand)}
nav,.actions{display:flex;align-items:center;gap:.35rem 1.5rem;flex-wrap:wrap}
nav a{padding:.65rem 0;min-height:44px;color:var(--brand);text-underline-offset:.26em;font-size:.99rem}
h1,h2,h3{font:normal clamp(1.65rem,4.1vw,2.35rem)/1.15 Georgia,serif;text-wrap:balance;color:var(--ink)}
h1{font-size:clamp(2.65rem,7.5vw,4.35rem);line-height:1.04;margin:1.8rem 0 1.3rem;letter-spacing:-.025em}
h2{margin:.14rem 0 .8rem}h3{font-size:1.6rem;margin-bottom:.5rem}
p{margin:.38rem 0 .85rem;max-width:67ch}
.lead{font-size:1.16rem;max-width:60ch}
.note,small{font-size:.97rem;color:var(--secondary);line-height:1.48}
section,fieldset{min-inline-size:0;margin:0;padding:0;border:0}
section{margin-top:2.1rem;padding:1.6rem 0 0;border-top:1px solid var(--rule);scroll-margin-top:1rem}
[hidden]{display:none!important}
#statusBox{background:var(--soft);border-left:.32rem solid var(--brand);margin:1.3rem 0 0;padding:1rem 1.3rem}
#statusBox p{margin:.25rem 0;max-width:75ch}
#changes{white-space:pre-line;overflow-wrap:anywhere}
#statusBox strong{display:block;font-size:1.15rem}
#statusBox[data-state=stop],#statusBox[data-state=check],.alert,output[data-warning=yes]{background:var(--wash);border-color:var(--warn);color:var(--warn)}
.alert{padding:1rem;font-weight:650}
.rows{margin:.85rem 0 0}
.row{border-top:1px solid var(--rule);padding:.94rem 0;display:grid;align-items:center;grid-template-columns:minmax(0,1fr) minmax(12.5rem,32%);gap:.75rem 1.4rem}
.row label,.fields label{min-width:0;display:block;line-height:1.35;font-weight:600}
label small{display:block;margin:.25rem 0 0;font-weight:400}
.fields{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,12rem),1fr));gap:.9rem 1rem;margin:.9rem 0 1.2rem}
.fields.three{grid-template-columns:repeat(3,minmax(0,1fr))}
input,select,button,textarea{font:inherit;line-height:1.3;min-width:0;max-width:100%;color:var(--ink);background:var(--field);border:1px solid var(--secondary);border-radius:.4rem;padding:.72rem .7rem;min-height:46px}
input,select,textarea{display:block;width:100%;font-variant-numeric:tabular-nums}
select{white-space:normal}
.fields input,.fields select{margin-top:.45rem;font-weight:400}
[aria-invalid=true]{border:2px solid var(--warn);background:var(--wash)}
:focus-visible{outline:.2rem solid var(--ring);outline-offset:.18rem}
button{font-weight:600;cursor:pointer;border-color:var(--brand);color:var(--brand)}
#download{background:var(--brand);color:var(--paper)}
button:hover{box-shadow:inset 0 0 0 1px currentColor}
fieldset{margin:1.35rem 0}
legend{padding:0}
.measure{display:grid;grid-template-columns:1fr minmax(15rem,40%);align-items:center;gap:1rem 1.4rem}
.table-drawing{display:block;width:100%;max-width:25rem;color:var(--brand);margin:0 auto}
.alert:focus{outline:3px solid var(--ring);outline-offset:.1rem}
@media(max-width:45em){.measure{grid-template-columns:1fr}}
.reading{padding:1.1rem 0 .5rem;border-top:1px dashed var(--rule)}
output{display:block;background:var(--soft);padding:.85rem 1rem;border-radius:.3rem;font-variant-numeric:tabular-nums}
#agreement{white-space:pre-line;margin-top:1rem}
textarea{margin-top:.6rem;resize:vertical;white-space:pre-wrap;font:1rem/1.52 ui-monospace,monospace}
.actions{margin:1rem 0;gap:.8rem}#saveHint{min-height:2.8rem;color:var(--brand)}
footer{padding:1.3rem 0 2rem;color:var(--secondary);border-top:1px solid var(--rule)}
#printed{display:none}
@media(max-width:37em){.row{grid-template-columns:minmax(0,1fr)}.fields.three{gap:.55rem}.fields.three label{font-size:.94rem}.fields.three input{font-size:1rem;padding:.7rem .45rem}}
@media(max-width:22em){.fields.three{grid-template-columns:minmax(0,1fr)}}
@media(prefers-color-scheme:dark){:root{--paper:#112722;--ink:#f7f6ed;--brand:#94e3c7;--secondary:#c5d6cc;--rule:#597368;--field:#1c362e;--soft:#193d32;--warn:#ffbc9c;--wash:#4b2a1e;--ring:#ffd376}}
@media(forced-colors:active){[aria-invalid=true]{outline:3px double Mark}button{border:1px solid ButtonText}}
@media print{body{background:white;color:black}header,main,footer{display:none}#printed{display:block;font:10pt/1.42 -apple-system,sans-serif;white-space:pre-wrap;overflow-wrap:anywhere;orphans:3;widows:3}}
`;
}

// Every literal interpolated into this template belongs to this source file.
// Values from a trial go only to value and textContent at run time.
export function build(subject = "homer") {
  const definitionData = definition(subject);
  const kit = runtime(definitionData);
  const camera = kit.camera;
  const name = camera ? "Camera Check" : "Homer";
  const data = JSON.stringify(definitionData).replaceAll("<", "\\u003c");
  const body = `"use strict";\n(${activate.toString()})((${runtime.toString()})(${data}),document,window);`;
  const css = style();
  const token = (s) => `'sha256-${createHash("sha256").update(s).digest("base64")}'`;
  const select = (id, options, first = "Not checked", label = "") => `<select id="${id}"${label}>
      <option value="">${first}</option>${Object.entries(options)
        .map(([k, t]) => `<option value="${k}">${t}</option>`)
        .join("")}
    </select>`;
  // Validate the whole paste. Truncating to a plausible prefix can change
  // an installed build or a measurement before we have seen it.
  const numeric = (id, title, mode = "decimal") =>
    `<div><label for="${id}">${title}</label><input id="${id}" type="text" inputmode="${mode}" autocomplete="off" spellcheck="false" aria-describedby="${mode === "text" ? "identityFormat" : "lengthFormat"}"></div>`;
  const line = (key, title, detail, options = kit.verdicts) =>
    `<div class="row"><label for="${key}">${title}<small>${detail}</small></label>${select(key, options)}</div>`;
  const rows = (group) =>
    `<div class="rows">${kit.checks
      .filter(([g]) => g === group)
      .map(([, key, name, detail]) => line(key, name, detail))
      .join("")}</div>`;
  const lengths = (prefix, unit) =>
    `<div class="fields three">${kit.axes.map((axis, j) => numeric(prefix + j, `${axis} (<span id="unit${prefix}${j}">${unit}</span>)`)).join("")}</div>`;
  const scans = kit.attempts
    .map(
      (word, i) => `<fieldset class="reading">
    <legend>${word} scan · ${(camera ? ["Check both chairs", "Measure the same edges", "Check for missing objects"] : ["Discard the selection", "Include the layout", "Leave the layout out"])[i]}</legend>
    <div class="fields"><div><label for="outcome${i}">Table</label>${select(`outcome${i}`, kit.outcomes)}</div>
      <div><label for="pieces${i}">Other pieces</label>${select(`pieces${i}`, kit.pieces)}</div></div>
    ${lengths(`s${i}`, "ft")}
    <output aria-label="${word} scan compared with tape" id="result${i}">Not checked</output>
    </fieldset>`,
    )
    .join("");
  return `<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src ${token(body)}; style-src ${token(css)}; base-uri 'none'; form-action 'none'; connect-src 'none'; object-src 'none'">
<title>${name} · Private scanner trials</title><style>${css}</style></head>
<body>
<header><span class="mark">${name}</span><span class="tag">${camera ? "Local practice only" : "Full app trial"}</span></header>
<main>
<noscript><p class="alert">Open this file in a browser with JavaScript to calculate differences and save the notes. The printed practice sheets also work by hand.</p></noscript>
<h1>${camera ? "Test the camera on its own" : "Did the scan match?"}</h1>
<p class="lead">${camera ? "Use this sheet only with the amber Camera Check app. Keep it on a second screen. Repeat every check separately in Homer." : "Use this sheet with the full Homer app. Keep Camera Check results on their own separate sheet. Try the same long table on both LiDAR devices."}</p>
<p class="note">One device per sheet. No uploads, camera access or automatic saving here. Changes to a problem or a missed check stay in the notes while this sheet is open. Save your notes before closing or reloading. ${camera ? "Use the private practice pages and tags. No household needed." : "Use a private test area and a separate test household."}</p>
<nav aria-label="On this page"><a href="#device">Device</a><a href="#samples">Samples</a><a href="#room">Room</a><a href="#paper">Paper</a><a href="#other">Photos &amp; boxes</a><a href="#preview">Preview</a><a href="#privacy">Privacy</a><a href="#record">Notes</a></nav>
<form id="trial" autocomplete="off" novalidate>
<section id="device"><div class="index">01 / Test setup</div><h2>Which device are you testing?</h2>
<p id="identityFormat" class="note">${camera ? "Scroll to the bottom of Camera Check’s opening screen." : "In Homer, scroll to the bottom of Check scanning on this device or Privacy."} Copy the three numbers exactly, including dots. Leave unavailable fields empty. Keep simulator notes separate. Leave out serial numbers, account names and addresses.</p>
<div class="fields"><div><label for="profile">Device</label>${select("profile", kit.profiles, "Choose a device", ' aria-describedby="profileHint"')}</div><div><label for="date">Trial date</label><input type="date" id="date" autocomplete="off"></div></div>
<p id="profileHint" class="note" role="status">Use the same build on all three test devices.</p>
<div class="fields three">${numeric("os", "OS version", "text")}${numeric("app", "App version", "text")}${numeric("build", "Build", "text")}</div>
${line("incident", "Safety check", "Stop for an unexpected camera start, exposed data, unintended sharing or an unexplained change. A stop stays on this sheet.", kit.guard)}
<div id="urgent" role="alert" tabindex="-1" hidden class="alert">Stop testing now. Save these notes privately. Keep the original data and contact the release owner before another trial.</div>
</section>
<section id="samples"><div class="index">02 / No camera</div><h2>${kit.groups.samples}</h2>
<p>${camera ? "In Camera Check, tap <strong>Run four examples</strong> and choose <strong>Run examples</strong>." : "In Homer, open <strong>Check scanning on this device</strong> and choose <strong>Run sample check</strong>."} Record each actual result. Leave untouched steps at <strong>Not checked</strong>.</p>
${rows("samples")}</section>
<section id="room"><div class="index">03 / The room</div>
<div data-profile="" hidden><h2>Choose a device first</h2><p>The room checks depend on your <a href="#device">device selection</a>.</p></div>
<div data-profile="basic" hidden><h2>${kit.groups.basic}</h2>${rows("basic")}</div>
<div data-profile="lidar" hidden>
<h2>Measure the same table three times</h2>
<div class="measure"><div><p>Start with a tape. Use the long side as the width for this test. Measure front to back for depth and from floor to tabletop for height.</p>
<p>Keep a clear path. Check two similar chairs as well. ${camera ? "Repeat each measurement from the same position." : "Follow the full device protocol for interruptions and saves."}</p></div>
${tableDrawing()}</div>
<div class="row"><label for="scale">Units shown on the device<small role="status" id="scaleHint"></small></label>${select("scale", kit.scales, "Feet", ' aria-describedby="lengthFormat"')}</div>
<p id="lengthFormat" class="note"><span id="unitFormat"></span> Use a point or comma. Omit thousands separators. Keep width, depth and height in order. Never swap numbers to improve a result.</p>
<fieldset><legend id="tapeTitle">Tape · actual inches</legend>${lengths("t", "in")}</fieldset>
<p>Each difference is the displayed size minus the tape measurement, in <span id="differenceUnit">inches</span>. A plus sign means the scan was larger. Keep every failed or missed attempt.</p>
${scans}
<output hidden id="agreement" aria-label="All three scan readings"></output>
<h3>${kit.groups.lidar}</h3>${rows("lidar")}</div>
</section>
<section id="paper"><div class="index">04 / Real paper</div><h2>${kit.groups.paper}</h2>
<p>${camera ? "Use only the list corners on page 2 or 3. Scan pages 4 and 5 together for the PDF check." : "Print pages 2–7 of Homer’s practice pack. Keep the languages and offers separate. Record a failed reading before trying a manual correction."}</p>
${rows("paper")}</section>
<section id="other"><div class="index">05 / Hands on</div><h2>${kit.groups.other}</h2>
<p>${camera ? "Use practice pictures and the two codes in Test tags.html." : "Use test pictures and a printed test carton number."} Test the camera independently from the generated examples. Mark unsupported tools as <strong>Couldn’t run</strong>.</p>
${rows("other")}</section>
<section id="preview"><div class="index">06 / Camera timing</div><h2>${kit.groups.preview}</h2>
<p>${camera ? "Work offline. These counts show local activity only." : "Use a signed test build and invented subjects. Keep online recognition off for the first two checks. Use an authorized test responder for all remaining checks here. Never send household pictures. Mark missing equipment or a missing test environment as <strong>Couldn’t run</strong>."}</p>
${rows("preview")}</section>
<section id="privacy"><div class="index">07 / Privacy</div><h2>${kit.groups.privacy}</h2>
<p>Mark an exposed screen or an unexpected camera start as <strong>Problem seen</strong> to stop the trial. Record a missing setup as <strong>Couldn’t run</strong>. Keep all test notes free of personal details.</p>
${rows("privacy")}
<div data-profile="tablet" hidden><h3>${kit.groups.tablet}</h3>${rows("tablet")}</div></section>
</form>
<section id="record"><div class="index">08 / Private record</div><h2>Keep a copy of this trial</h2>
<div id="statusBox"><strong id="status">Work in progress</strong><p id="progress" role="status"></p><p id="details"></p><p id="changes" role="status" hidden></p></div>
<p class="alert" id="invalid" hidden>Check the marked entries. Use today’s date or an earlier day. Use digits and dots for versions and builds, starting above zero. Use positive measurements. For this check, stay within 100 feet or 1,200 inches${camera ? "" : " or 3,048 centimeters"}.</p>
<p>Review your entries. Save each trial in a separate file, including partial and interrupted trials. Keep the notes with the build’s private records. Completing this sheet gives no release approval.</p>
<label class="tag" for="notes">Trial notes</label><textarea id="notes" rows="14" readonly spellcheck="false"></textarea>
<div class="actions"><button id="download" type="button">Save text file</button><button id="select" type="button">Select notes</button></div>
<p role="status" id="saveHint"></p>
</section></main>
<footer>${name} · Internal testing only. The browser’s print command prints the current notes. Open the original file again for a fresh sheet.</footer>
<pre id="printed"></pre>
<script>${body}</script></body></html>\n`;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  if (
    (process.argv.length !== 3 &&
      !(process.argv.length === 4 && process.argv[3] === "--camera-check")) ||
    !process.argv[2].endsWith(".html")
  )
    throw new Error("Give a new .html path outside the repository");
  writeFileSync(process.argv[2], build(process.argv[3] ? "camera" : "homer"), { flag: "wx" });
}
