// A public, disposable conversation. No clock, booking, move or payment data.
import * as PickupWords from "./pickupwords.mjs";

const custody = ["keepCare", "tookSome", "unclear"];
const office = ["waiting", "newWindow", "canceled", "substitute"];
const answers = {
  tookSome: ["findItems", "trace", "findAsk"],
  unclear: ["checkFirst", "traceUnknown", "checkAsk"],
  waiting: ["checkStatus", "waitNote", "waitAsk"],
  newWindow: ["confirmTime", "laterNote", "laterAsk"],
  canceled: ["getStatus", "cancelNote", "cancelAsk"],
  substitute: ["verifyCrew", "crewNote", "crewAsk"],
};

// Accept exactly a reachable sequence. The worksheet only follows a
// confirmed lack of handoff and a reply (including no reply).
export function review(path) {
  if (!Array.isArray(path) || path.length > 3) return null;
  const page = {
    path: [...path],
    options: [],
    issues: [],
    script: null,
    access: false,
    sheet: false,
  };
  if (!path.length)
    return { ...page, title: "custody", note: "custodyHint", options: [...custody] };
  const [care, reply, next] = path;
  if (!custody.includes(care)) return null;
  const access = care === "keepCare";
  if (!access && path.length !== 1) return null;
  if (access) {
    if (path.length === 1)
      return { ...page, title: "office", note: "officeHint", options: [...office] };
    if (!office.includes(reply)) return null;
    if (path.length === 3)
      return next === "timing"
        ? { ...page, title: "timing", note: "minutesHint", sheet: true }
        : null;
  }
  const [title, note, script] = answers[access ? reply : care];
  return {
    ...page,
    access,
    title,
    note,
    script,
    options: access ? ["timing"] : [],
    issues: [access ? "crew" : "held", "pressure", "sent"],
  };
}

export const fields = ["left", "wait", "need"];
export const errorsFor = {
  left: ["badLeft"],
  wait: ["badWait", "missingPair"],
  need: ["badNeed", "missingPair"],
};

// The empty string alone means "unknown". Never round, trim, truncate,
// evaluate or parse a clock string. Fail phone and web pastes alike.
function number(value, min, optional) {
  if (optional && value === "") return null;
  if (typeof value !== "string" || !value.length || value.length > 4 || /[^0-9]/.test(value))
    return NaN;
  const n = Number(value);
  return n >= min && n <= 1440 ? n : NaN;
}
export function calculate(input) {
  const left = number(input?.left, 0, false);
  const wait = number(input?.wait, 0, true);
  const need = number(input?.need, 1, true);
  const errors = [];
  if (Number.isNaN(left)) errors.push("badLeft");
  if (Number.isNaN(wait)) errors.push("badWait");
  if (Number.isNaN(need)) errors.push("badNeed");
  if (left > 0 && wait === null && need === null) errors.push("missingPair");
  if (errors.length) return { errors, result: null };
  const after = wait === null ? null : Math.max(0, left - wait);
  const show = (kind, advice, amount = null) => ({
    errors,
    result: { kind, amount, advice, left, wait, need, after },
  });
  if (!left) return show("expired", "avoidRush");
  if (wait === null) {
    const spare = left - need;
    if (spare < 0) return show("tooLong", "avoidRush", -spare);
    return spare === 0 ? show("now", "askStart") : show("latest", "askStart", spare);
  }
  if (!after) return show("noRoom", "avoidRush");
  if (need === null) return show("available", "askNeed", after);
  const margin = after - need;
  if (margin < 0) return show("shortBy", "avoidRush", -margin);
  return margin === 0 ? show("exact", "verifyBoth") : show("margin", "verifyBoth", margin);
}

export function minutes(n, lang) {
  const t = PickupWords.language(lang);
  return n === 1 ? t("minute") : t("many").replace("{n}", String(n));
}

export function summary(result, lang) {
  const text = PickupWords.language(lang)(result.kind);
  return result.amount === null ? text : text.replace("{n}", minutes(result.amount, lang));
}

export function details(result, lang) {
  const t = PickupWords.language(lang);
  return [
    ["leftLabel", result.left],
    ["startLabel", result.wait],
    ["afterWait", result.after],
    ["loadLabel", result.need],
  ]
    .filter(([, val]) => val !== null)
    .map(([label, val]) => [t(label), minutes(val, lang)]);
}
