import * as RateWords from "./ratewords.mjs";
import * as R from "./records.mjs";

export const AREAS = {
  transport: "Transport and equipment",
  labor: "Packing, loading and unloading",
  travel: "Travel, miles, fuel and tolls",
  supplies: "Cartons, supplies and tools",
  storage: "Storage and deliveries",
  access: "Permits, stairs and access",
  protection: "Protection fees",
  other: "Taxes, fees and other costs",
};
export const PARTS = {
  whole_move: "Whole move",
  packing: "Packing",
  pickup: "Loading",
  trip: "In transit",
  delivery: "Unloading",
  unpacking: "Unpacking",
};
export const UNITS = RateWords.choices(RateWords.units, "en");
export const BASIS = {
  ...UNITS,
  crew_quarter: "Hour for the crew · nearest 15 minutes",
  worker_quarter: "Hour per worker · nearest 15 minutes",
};
export const RULES = RateWords.choices(RateWords.rules, "en");
export const notes = Object.fromEntries(
  Object.entries(RateWords.rules).map(([key, value]) => [key, RateWords.say(`${value}Hint`)]),
);
export const hourly = (basis) =>
  ["crew_time", "worker_time", "crew_quarter", "worker_quarter"].includes(basis);
export const unit = (basis) =>
  basis === "crew_quarter" ? "crew_time" : basis === "worker_quarter" ? "worker_time" : basis;
export const rule = (line) =>
  !hourly(line?.basis)
    ? ""
    : unit(line.basis) !== line.basis
      ? "nearest"
      : line.increment === 1
        ? "minute"
        : "up";
export const LIMIT = 999999999;
export const explanation = RateWords.say("explain");
export const instructions = Object.fromEntries(
  Object.entries(RateWords.units).map(([key, value]) => [key, RateWords.say(`${value}Hint`)]),
);
export const fields = {
  count: "Units",
  low: "Quantity",
  high: "High quantity",
  travelLow: "Extra travel minutes",
  travelHigh: "High extra travel minutes",
  minimum: "Minimum minutes",
  increment: "Billing increment in minutes",
  allowance: "Included miles",
  mpgLow: "Miles per gallon",
  mpgHigh: "High miles per gallon",
};
const time = ["low", "high", "travelLow", "travelHigh", "minimum", "increment"];
export const required = {
  fixed: [],
  crew_time: time,
  worker_time: ["count", ...time],
  crew_quarter: time,
  worker_quarter: ["count", ...time],
  day: ["count", "low", "high"],
  month: ["count", "low", "high"],
  mile: ["low", "high", "allowance"],
  daily_miles: ["low", "high", "allowance", "count"],
  fuel: ["low", "high", "mpgLow", "mpgHigh"],
};
export const labels = {
  crew_time: { low: "Work minutes" },
  worker_time: { low: "Work minutes", count: "Workers" },
  day: { low: "Billed days" },
  month: { low: "Billed months" },
  mile: { low: "Total miles driven", allowance: "Miles included in trip" },
  daily_miles: {
    low: "Total miles driven",
    allowance: "Miles included per day",
    count: "Billed days",
  },
  fuel: { low: "Total miles driven" },
};
export function fieldName(kind, name, lang = "en") {
  if (lang === "es") {
    const priceUnit = unit(kind);
    const time = hourly(priceUnit);
    const low = time
      ? "work"
      : priceUnit === "day"
        ? "days"
        : priceUnit === "month"
          ? "months"
          : "driven";
    const counted =
      priceUnit === "worker_time" ? "workers" : priceUnit === "daily_miles" ? "days" : "units";
    const key = {
      count: counted,
      low,
      high: low,
      travelLow: "travel",
      travelHigh: "travel",
      minimum: "minimum",
      increment: "increment",
      allowance: priceUnit === "daily_miles" ? "perDay" : "allowance",
      mpgLow: "mpg",
      mpgHigh: "mpg",
    }[name];
    if (!key) return RateWords.say("badFields", lang);
    const note = ["high", "travelHigh", "mpgHigh"].includes(name)
      ? ` · ${RateWords.say("high", lang)}`
      : "";
    return RateWords.say(key, lang) + note;
  }
  if (name === "high") return `High ${fieldName(kind, "low").toLowerCase()}`;
  return labels[unit(kind)]?.[name] ?? fields[name];
}

export function entryError(message, entry) {
  return Object.assign(new Error(message), { entry });
}
function check(test, message = "Check the inputs for this rate.", entry) {
  if (!test) throw entryError(message, entry);
}
export function exact(value, keys) {
  check(
    value &&
      typeof value === "object" &&
      !Array.isArray(value) &&
      Object.keys(value).length === keys.length &&
      keys.every((k) => Object.hasOwn(value, k)),
    "Use a complete, unchanged worksheet.",
  );
}
const price = (value) => {
  exact(value, ["currency", "amountCents"]);
  check(
    value.currency === "USD" &&
      Number.isInteger(value.amountCents) &&
      value.amountCents >= 0 &&
      value.amountCents <= LIMIT,
    "Enter a valid USD rate with up to two decimal places.",
  );
  return value.amountCents;
};
export const band = (a, b) => (a === b ? String(a) : `${a}–${b}`);
export const display = (amount) =>
  amount ? band(R.dollars(amount[0]), R.dollars(amount[1])) : "No known prices";
const fraction = (a, b = 1) => [BigInt(a), BigInt(b)];
const add = ([a, b], [c, d]) => [a * d + b * c, b * d];
function rounded([a, b], [c, d], lang = "en") {
  const low = a / b,
    high = (c + d - 1n) / d;
  check(high <= BigInt(LIMIT), RateWords.say("badLimit", lang));
  return [Number(low), Number(high)];
}

// Also used when a resident has billed minutes but no written price.
export function duration(
  recording,
  low,
  high,
  travelLow,
  travelHigh,
  minimum,
  increment,
  lang = "en",
) {
  check(
    [low, high, travelLow, travelHigh, minimum, increment].every(Number.isInteger) &&
      low >= 1 &&
      high >= low &&
      high <= 10080 &&
      travelLow >= 0 &&
      travelHigh >= travelLow &&
      travelHigh <= 10080,
    RateWords.say("badTime", lang),
    low < 1 || low > 10080
      ? "low"
      : high < low || high > 10080
        ? "high"
        : travelLow > 10080
          ? "travelLow"
          : "travelHigh",
  );
  const quarter = recording === "nearest";
  check(minimum >= 0 && minimum <= 10080, RateWords.say("badMinimum", lang), "minimum");
  if (quarter) check(increment === 15, RateWords.say("badQuarter", lang));
  else
    check(
      ((recording === "minute" && increment === 1) ||
        (recording === "up" && increment >= 2 && increment <= 1440)) &&
        minimum % increment === 0,
      RateWords.say("badIncrement", lang),
      increment < 2 || increment > 1440 ? "increment" : "minimum",
    );
  const minutes = (n) => (quarter ? Math.round(n / 15) * 15 : Math.ceil(n / increment) * increment);
  const total = [low + travelLow, high + travelHigh];
  const recorded = total.map(minutes);
  const billed = recorded.map((n) => Math.max(minimum, n));
  check(billed[0] > 0, RateWords.say("badZero", lang), "low");
  return { recording, total, recorded, billed, minimum, increment };
}

// Only validated integers reach multiplication. The largest numerator is
// 100,000 miles × 999,999,999 cents and is an exact, safe JS integer.
export function calculate(line, lang = "en") {
  const text = (key) => RateWords.say(key, lang);
  const phrase = (key, ...values) => RateWords.phrase(key, lang, ...values);
  exact(line, ["category", "part", "basis", "rateLow", "rateHigh", ...Object.keys(fields)]);
  const {
    category,
    part,
    basis,
    count,
    low,
    high,
    travelLow,
    travelHigh,
    minimum,
    increment,
    allowance,
    mpgLow,
    mpgHigh,
  } = line;
  for (const [k, values] of [
    [category, AREAS],
    [part, PARTS],
    [basis, BASIS],
  ])
    check(typeof k === "string" && Object.hasOwn(values, k), text("badAll"));
  const a = price(line.rateLow),
    b = price(line.rateHigh);
  check(a <= b, RateWords.say("badHigh", lang), "rateHigh");
  const rate = display([a, b]);
  for (const key of Object.keys(fields)) {
    if (required[basis].includes(key))
      check(
        Number.isInteger(line[key]),
        phrase("needInteger", fieldName(basis, key, lang).toLowerCase()),
      );
    else check(line[key] === null, "Some values belong to a different rate.");
  }
  if (count !== null && basis !== "daily_miles")
    check(count >= 1 && count <= 100, RateWords.say("badWorkers", lang), "count");
  if (low !== null) check(low <= high, RateWords.say("badBand", lang), "high");
  let left, right, method, shift;
  switch (basis) {
    case "fixed":
      left = fraction(a);
      right = fraction(b);
      method = phrase("fixedMethod", rate);
      break;
    case "worker_quarter":
    case "crew_quarter":
    case "worker_time":
    case "crew_time": {
      shift = duration(rule(line), low, high, travelLow, travelHigh, minimum, increment, lang);
      const {
        recorded,
        recording,
        billed: [x, y],
      } = shift;
      const methodName =
        recording === "nearest"
          ? text("roundedNearest")
          : recording === "up"
            ? phrase("roundedUp", increment)
            : text("recordMinute");
      const workers = count ?? 1;
      left = fraction(a * x * workers, 60);
      right = fraction(b * y * workers, 60);
      const who = !count
        ? text("crewPrice")
        : count === 1
          ? text("oneWorker")
          : phrase("manyWorkers", count);
      method = phrase(
        "timeMethod",
        band(low, high),
        band(travelLow, travelHigh),
        band(...recorded),
        methodName,
        minimum,
        rate,
        who,
        band(x, y),
      );
      break;
    }
    case "day":
    case "month": {
      check(
        low > 0 && high <= (basis === "day" ? 366 : 120),
        RateWords.say("badPeriod", lang),
        low <= 0 ? "low" : "high",
      );
      left = fraction(a * low * count);
      right = fraction(b * high * count);
      const days = basis === "day";
      method = phrase(
        "perPeriod",
        rate,
        text(days ? "aDay" : "aMonth"),
        band(low, high),
        text(days ? (high === 1 ? "oneDay" : "manyDays") : high === 1 ? "oneMonth" : "manyMonths"),
        count,
        text(count === 1 ? "oneUnit" : "manyUnits"),
      );
      break;
    }
    case "mile":
    case "daily_miles": {
      const days = count ?? 1;
      check(
        low >= 0 &&
          high <= 100000 &&
          allowance >= 0 &&
          allowance <= 100000 &&
          days >= 1 &&
          days <= 366,
        RateWords.say("badMileage", lang),
        days < 1 || days > 366
          ? "count"
          : allowance > 100000
            ? "allowance"
            : low > 100000
              ? "low"
              : "high",
      );
      const x = Math.max(0, low - allowance * days),
        y = Math.max(0, high - allowance * days);
      left = fraction(a * x);
      right = fraction(b * y);
      const label = !count
        ? phrase("included", allowance)
        : count === 1
          ? phrase("onePooled", allowance)
          : phrase("pooled", allowance, count);
      method = phrase("mileMethod", band(low, high), label, rate, band(x, y));
      break;
    }
    case "fuel":
      check(
        low >= 0 && high <= 100000 && mpgLow > 0 && mpgLow <= mpgHigh && mpgHigh <= 150,
        RateWords.say("badFuel", lang),
        low > 100000
          ? "low"
          : high > 100000
            ? "high"
            : mpgLow < 1 || mpgLow > 150
              ? "mpgLow"
              : "mpgHigh",
      );
      left = fraction(a * low, mpgHigh);
      right = fraction(b * high, mpgLow);
      method = phrase("fuelMethod", band(low, high), band(mpgLow, mpgHigh), rate);
      break;
  }
  return {
    left,
    right,
    cents: rounded(left, right, lang),
    shift,
    method,
    heading: `${AREAS[category]} · ${PARTS[part]}`,
  };
}
export function total(lines) {
  check(Array.isArray(lines) && lines.length <= 30, "Keep at most 30 added prices in one option.");
  let low = fraction(0),
    high = fraction(0);
  for (const line of lines) {
    const { left, right } = calculate(line);
    low = add(low, left);
    high = add(high, right);
  }
  return rounded(low, high);
}

export function questions(route, miles = null, lang = "en") {
  const text = (k) => RateWords.say(k, lang);
  if (route === "washington") {
    const basis =
      Number.isInteger(miles) && miles >= 1 && miles <= 100000
        ? text(miles <= 55 ? "shortWA" : "longWA")
        : `${text("shortWA")} ${text("longWA")}`;
    return `${basis} ${text("checkWA")}`;
  }
  return text(route === "interstate" ? "checkUS" : "checkRoute");
}
