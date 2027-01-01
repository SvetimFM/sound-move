import * as W from "./rates.mjs";

// Wall-clock entries are minute readings, each with its own offset.
// Only elapsed UTC minutes may be subtracted. Date.now() is never
// consulted while replaying or computing a comparison.
export const PARTS = {
  whole_move: "Whole move",
  packing: "Packing",
  pickup: "Loading",
  delivery: "Unloading",
  unpacking: "Unpacking",
};
export const ACTIVITY = {
  work: "Working",
  drive: "Driving",
  pause: "Crew break",
  wait: "Waiting",
  unseen: "Out of sight",
  end: "Finished",
};
export const NEXT = {
  work: "Work",
  drive: "Drive",
  pause: "Crew break",
  wait: "Wait",
  unseen: "I’m away",
  end: "Finish",
};
export const SOURCES = { clock: "Device clock", entered: "Entered later", corrected: "Corrected" };
export const INCLUSION = {
  unknown: "Still checking",
  include: "Included at this rate",
  exclude: "Excluded from this rate",
};
export const BASIS = {
  unknown: "Still checking",
  crew: "Whole crew per hour",
  worker: "Each worker per hour",
};
export const RULES = {
  unknown: "Still checking",
  nearest: W.RULES.nearest,
  minute: W.RULES.minute,
  up: W.RULES.up,
};
export const ZONES = {
  seattle: "Seattle time",
  earlier: "Seattle · first occurrence",
  later: "Seattle · second occurrence",
  fixed: "Another UTC offset",
};
export const blank = () => ({
  recording: "unknown",
  increment: null,
  minimum: null,
  outside: null,
  drive: "unknown",
  wait: "unknown",
  basis: "unknown",
  rate: null,
  workers: null,
  varies: false,
  chargedMinutes: null,
  chargedAmount: null,
});
const dateMessage =
  "Use a real date and 24-hour time, like 2027-01-08 and 09:05. Keep to 2000–2099.";
const offsetMessage = "Use the UTC offset at that time, like −08:00 or +05:45. Use +00:00 for UTC.";
const durationMessage =
  "Enter whole minutes, 3:30 or 3.5 h. Use an exact whole minute up to 10,080.";
const changed = "This log changed. Reopen it and review the latest marks.";
const range = (n, low, high) => Number.isInteger(n) && n >= low && n <= high;
const known = (obj, key) => typeof key === "string" && Object.hasOwn(obj, key);
function requireThat(ok, message = "Check the time record and the bill.") {
  if (!ok) throw new Error(message);
}
function checkMoment({ minute, offset }) {
  requireThat(range(minute, 15778080, 68374079), dateMessage);
  requireThat(range(offset, -720, 840) && offset % 15 === 0, offsetMessage);
}
const pad = (n) => String(n).padStart(2, "0");
export function reading(mark) {
  checkMoment(mark);
  const d = new Date((mark.minute + mark.offset) * 60000).toISOString();
  const n = Math.abs(mark.offset);
  const offset = `${mark.offset < 0 ? "-" : "+"}${pad(Math.floor(n / 60))}:${pad(n % 60)}`;
  const date = d.slice(0, 10),
    time = d.slice(11, 16);
  return { date, time, offset, local: `${date} ${time}`, full: `${date} ${time} UTC${offset}` };
}
let pacific;
function civilSeattle(at) {
  pacific ??= new Intl.DateTimeFormat("en-CA", {
    timeZone: "America/Los_Angeles",
    calendar: "gregory",
    numberingSystem: "latn",
    hourCycle: "h23",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
  });
  const fields = Object.fromEntries(
    pacific.formatToParts(new Date(at * 60000)).map(({ type, value }) => [type, Number(value)]),
  );
  return Date.UTC(fields.year, fields.month - 1, fields.day, fields.hour, fields.minute) / 60000;
}
export function wall(local, zone) {
  requireThat(
    typeof local === "string" && /^(?:1999|20\d\d|2100)-\d\d-\d\d \d\d:\d\d$/.test(local),
    dateMessage,
  );
  const d = new Date(`${local.replace(" ", "T")}:00.000Z`);
  requireThat(
    Number.isFinite(d.getTime()) && d.toISOString().slice(0, 16).replace("T", " ") === local,
    dateMessage,
  );
  const civil = d.getTime() / 60000;
  let offset;
  if (["seattle", "earlier", "later"].includes(zone)) {
    const sides = [civil - 1440, civil + 1440].map((side) => civilSeattle(side) - side);
    const options = [...new Set(sides)]
      .filter((o) => civilSeattle(civil - o) === civil)
      .sort((a, b) => b - a);
    requireThat(
      options.length > 0,
      "Seattle clocks skipped this minute. Check the time before saving.",
    );
    requireThat(
      options.length === 1 || zone !== "seattle",
      "This Seattle time occurred twice. Choose the first or second occurrence.",
    );
    requireThat(
      options.length !== 1 || zone === "seattle",
      "This time occurred once. Choose Seattle time without a first or second occurrence.",
    );
    offset = options[zone === "later" ? 1 : 0];
  } else {
    const parts = typeof zone === "string" && /^([+−-])(\d\d):([0-5]\d)$/.exec(zone);
    requireThat(parts, offsetMessage);
    offset = (Number(parts[2]) * 60 + Number(parts[3])) * (parts[1] === "+" ? 1 : -1);
    requireThat(!Object.is(offset, -0), offsetMessage);
  }
  const chosen = { minute: civil - offset, offset };
  checkMoment(chosen);
  return chosen;
}

export function stamp(
  activity,
  at = new Date(),
  moment = null,
  source = moment ? "entered" : "clock",
) {
  requireThat(Number.isFinite(at.getTime()), dateMessage);
  const minute = moment === null ? Math.floor(at.getTime() / 60000) : moment.minute;
  const offset = moment === null ? -at.getTimezoneOffset() || 0 : moment.offset;
  const value = { minute, offset, activity, source, enteredAt: at.toISOString() };
  checkMark(value);
  return value;
}
function checkMark(m) {
  W.exact(m, ["minute", "offset", "activity", "source", "enteredAt"]);
  checkMoment(m);
  const written = m.enteredAt;
  requireThat(known(ACTIVITY, m.activity) && known(SOURCES, m.source));
  requireThat(
    typeof written === "string" &&
      /^20\d\d-/.test(written) &&
      written.length === 24 &&
      Number.isFinite(Date.parse(written)) &&
      new Date(written).toISOString() === written,
    "Check when the mark was entered.",
  );
  const captured = Math.floor(Date.parse(written) / 60000);
  requireThat(
    m.source !== "clock" || m.minute === captured,
    "The clock mark and its entry time disagree.",
  );
  requireThat(
    m.minute <= captured,
    "This mark is later than the device clock. Check the day and time zone.",
  );
}

export function duration(input) {
  const s = input.trim().toLowerCase();
  if (!s) return null;
  requireThat(s.length <= 24, durationMessage);
  const numbers = /^(\d{1,6})(?: *min)?$/.exec(s);
  const pair = /^(\d{1,3}):([0-5]\d)$/.exec(s);
  const hours = /^(\d{1,3})(?:\.(\d{1,6}))? *h$/.exec(s);
  let n;
  if (numbers) n = Number(numbers[1]);
  if (pair) n = Number(pair[1]) * 60 + Number(pair[2]);
  if (hours) {
    const fraction = hours[2] ?? "";
    n = 60 * Number(hours[1]) + (60 * Number(fraction)) / 10 ** fraction.length;
  }
  requireThat(range(n, 0, 10080), durationMessage);
  return n;
}

function checkBill(b) {
  W.exact(b, Object.keys(blank()));
  requireThat(
    known(BASIS, b.basis) &&
      known(RULES, b.recording) &&
      known(INCLUSION, b.drive) &&
      known(INCLUSION, b.wait) &&
      typeof b.varies === "boolean",
  );
  for (const money of [b.rate, b.chargedAmount]) {
    if (money === null) continue;
    W.exact(money, ["amountCents", "currency"]);
    requireThat(
      money.currency === "USD" && range(money.amountCents, 0, W.LIMIT),
      "Use a USD price up to $9,999,999.99.",
    );
  }
  requireThat(
    b.increment === null || (b.recording === "up" && range(b.increment, 2, 1440)),
    "Round-up needs an increment of 2–1,440 minutes.",
  );
  requireThat(
    b.minimum === null || range(b.minimum, 0, 10080),
    "Enter a minimum of 0–10,080 minutes.",
  );
  requireThat(
    b.minimum === null || b.increment === null || b.minimum % b.increment === 0,
    "Use a minimum that’s a multiple of your billing increment.",
  );
  requireThat(
    b.outside === null || range(b.outside, 0, 1440),
    "Use 0–1,440 minutes for additional travel outside this log.",
  );
  requireThat(
    b.workers === null || (b.basis === "worker" && !b.varies && range(b.workers, 1, 100)),
    "Enter 1–100 people for a constant per-worker rate only.",
  );
  requireThat(!b.varies || b.basis === "worker", "Check whether the rate covers each worker.");
  requireThat(
    b.chargedMinutes === null || range(b.chargedMinutes, 0, 10080),
    "Use 0–10,080 billed minutes.",
  );
}
export function check(log) {
  W.exact(log, ["part", "offerId", "marks", "retired", "bill"]);
  const { marks, retired, part } = log;
  requireThat(known(PARTS, part) && (log.offerId === null || typeof log.offerId === "string"));
  requireThat(
    Array.isArray(marks) &&
      Array.isArray(retired) &&
      marks.length <= 64 &&
      retired.length <= 64 &&
      (marks.length < 64 || marks.at(-1)?.activity === "end"),
    "Keep up to 64 marks including the finish, and 64 earlier readings per log.",
  );
  const first = marks[0];
  requireThat(
    ["work", "drive"].includes(first?.activity),
    "Start with work or a drive. To remove the only mark, erase the log.",
  );
  for (const m of [...marks, ...retired]) checkMark(m);
  requireThat(
    marks.filter((m) => m.source === "corrected").length <= retired.length,
    "A corrected mark needs an earlier reading.",
  );
  for (let i = 1; i < marks.length; i++) {
    const a = marks[i - 1],
      b = marks[i];
    requireThat(
      a.minute !== b.minute,
      "There’s already a mark at this minute. Correct it or enter a different minute.",
    );
    requireThat(
      a.minute < b.minute,
      "Keep a correction between its neighbors. Use Add missed time for an earlier mark.",
    );
    requireThat(a.activity !== "end", "Finish must be the last mark. Undo it to continue the log.");
    requireThat(
      a.activity !== b.activity,
      "That activity is already in progress. Check the marks on either side.",
    );
    requireThat(
      b.minute - first.minute <= 1440 && (b.activity === "end" || b.minute - first.minute < 1440),
      "Keep one log within 24 elapsed hours. Check the date before starting another.",
    );
  }
  checkBill(log.bill);
  return log;
}

export function start(mark, part = "whole_move") {
  requireThat(mark.source !== "corrected", "Start the log before entering corrections.");
  return check({ part, offerId: null, marks: [mark], retired: [], bill: blank() });
}
export const finished = (log) => log.marks.at(-1).activity === "end";
const sameMark = (a, b) => !!a && !!b && Object.keys(a).every((key) => a[key] === b[key]);
export function restartAfterExcluding(log, old) {
  const { marks } = log;
  const i = marks.findIndex((item) => sameMark(item, old));
  if (i > 0 && marks[i + 1] && marks[i - 1].activity === marks[i + 1].activity) return marks[i + 1];
  return null;
}
export function canReuse(b) {
  return (
    b.basis === "unknown" &&
    !b.varies &&
    b.workers === null &&
    b.rate === null &&
    b.recording === "unknown" &&
    b.increment === null &&
    b.minimum === null
  );
}
export function plannedTerms(line, part) {
  if (
    !["labor", "transport"].includes(line.category) ||
    line.part !== part ||
    !W.hourly(line.basis) ||
    line.rateLow.amountCents !== line.rateHigh.amountCents
  )
    return null;
  W.calculate(line);
  const recording = W.rule(line);
  return {
    recording,
    increment: recording === "up" ? line.increment : null,
    minimum: line.minimum,
    basis: W.unit(line.basis) === "worker_time" ? "worker" : "crew",
    rate: { ...line.rateLow },
  };
}
export function change(log, action) {
  check(log);
  const { marks, retired } = structuredClone(log);
  if (action.type === "details")
    return check({ ...log, part: action.part, offerId: action.offerId, bill: action.bill });
  if (action.type === "mark") {
    const mark = action.mark;
    checkMark(mark);
    requireThat(mark.source !== "corrected");
    requireThat(
      mark.source !== "clock" || mark.minute >= marks.at(-1).minute,
      "Use Add missed time for an earlier mark. Check the device clock.",
    );
    const before = marks.findIndex((v) => v.minute >= mark.minute);
    requireThat(
      before < 0 || marks[before].minute !== mark.minute,
      "There’s already a mark at this minute. Correct it or enter a different minute.",
    );
    marks.splice(before < 0 ? marks.length : before, 0, mark);
  } else {
    const old = action.old;
    checkMark(old);
    const index = marks.findIndex((item) => sameMark(item, old));
    requireThat(index >= 0, changed);
    retired.push(marks[index]);
    if (action.type === "remove") marks.splice(index, 1);
    else if (action.type === "join") {
      requireThat(sameMark(restartAfterExcluding(log, old), action.restart), changed);
      retired.push(marks[index + 1]);
      marks.splice(index, 2);
    } else {
      const mark = action.mark;
      requireThat(action.type === "correct" && mark.source === "corrected");
      requireThat(
        mark.minute !== old.minute || mark.offset !== old.offset || mark.activity !== old.activity,
        "Change the time or activity before saving.",
      );
      marks[index] = mark;
    }
  }
  return check({ ...log, marks, retired });
}

function difference(n, range) {
  if (n == null || !range) return null;
  const [a, b] = range;
  if (n > b) return { direction: "above", delta: [n - b, n - a] };
  if (n < a) return { direction: "below", delta: [a - n, b - n] };
  return { direction: "within", delta: [0, 0] };
}
export function direction(result, money = false) {
  if (result.direction === "within") return "Within this comparison";
  const delta = money ? W.display(result.delta) : `${W.band(...result.delta)} min`;
  return `${delta} ${result.direction} this comparison`;
}
export function review(log) {
  check(log);
  const { marks, bill: b } = log;
  const times = { work: 0, drive: 0, pause: 0, wait: 0, unseen: 0 };
  for (let i = 1; i < marks.length; i++) {
    const a = marks[i - 1];
    times[a.activity] += marks[i].minute - a.minute;
  }
  const elapsed = marks.at(-1).minute - marks[0].minute;
  const questions = [];
  if (!finished(log))
    questions.push(
      "Finish this log before comparing the bill. The current interval is still open.",
    );
  if (times.unseen)
    questions.push(
      `You missed ${times.unseen} min. Ask for the time entries before comparing this shift.`,
    );
  if (!times.work && finished(log))
    questions.push("No work interval here. Check how the trip was priced separately.");
  const complete = questions.length === 0;
  let low = times.work,
    high = times.work;
  for (const key of ["drive", "wait"]) {
    if (b[key] === "include") low += times[key];
    if (b[key] !== "exclude") high += times[key];
  }
  if (times.drive && b.drive === "unknown")
    questions.push(`Does the rate include the ${times.drive} min drive?`);
  if (times.wait && b.wait === "unknown")
    questions.push(`How did the company count the ${times.wait} min wait?`);
  if (b.outside === null) questions.push("Check travel outside this log. Enter 0 for none.");
  if (b.recording === "unknown") questions.push("How does the company record time?");
  if (b.recording === "up" && b.increment === null) questions.push("Check the round-up increment.");
  if (b.minimum === null) questions.push("What minimum applies? Enter 0 for none.");
  const increment = { nearest: 15, minute: 1, up: b.increment, unknown: null }[b.recording];
  let time = null,
    price = null;
  if (complete && b.minimum !== null && increment !== null && b.outside !== null) {
    try {
      time = W.duration(b.recording, low, high, b.outside, b.outside, b.minimum, increment);
    } catch (error) {
      questions.push(error.message);
    }
    if (time) {
      if (b.basis === "unknown") questions.push("Is the rate per worker or for the whole crew?");
      if (b.varies)
        questions.push(
          "The crew size changed. Ask for separate hours per person before comparing the amount.",
        );
      else if (b.basis === "worker" && b.workers === null)
        questions.push("How many workers were at this rate for the full shift?");
      if (!b.rate) questions.push("Check the written hourly rate for a dollar comparison.");
      if (b.rate && (b.basis === "crew" || b.workers !== null)) {
        try {
          price = W.calculate({
            category: "labor",
            part: log.part,
            basis: `${b.basis}_${b.recording === "nearest" ? "quarter" : "time"}`,
            rateLow: b.rate,
            rateHigh: b.rate,
            count: b.workers,
            low,
            high,
            travelLow: b.outside,
            travelHigh: b.outside,
            minimum: b.minimum,
            increment,
            allowance: null,
            mpgLow: null,
            mpgHigh: null,
          });
        } catch (error) {
          questions.push(error.message);
        }
      }
    }
  }
  return {
    log,
    times,
    elapsed,
    counted: [low, high],
    time,
    price,
    questions,
    timeDiff: difference(b.chargedMinutes, time?.billed),
    priceDiff: difference(b.chargedAmount?.amountCents, price?.cents),
  };
}
