import * as I from "./codes.mjs";

export const states = Object.freeze(
  "AL AK AZ AR CA CO CT DE DC FL GA HI ID IL IN IA KS KY LA ME MD MA MI MN MS MO MT NE NV NH NJ NM NY NC ND OH OK OR PA RI SC SD TN TX UT VT VA WA WV WI WY".split(
    " ",
  ),
);
const names =
  "Alabama|Alaska|Arizona|Arkansas|California|Colorado|Connecticut|Delaware|District of Columbia|Florida|Georgia|Hawaii|Idaho|Illinois|Indiana|Iowa|Kansas|Kentucky|Louisiana|Maine|Maryland|Massachusetts|Michigan|Minnesota|Mississippi|Missouri|Montana|Nebraska|Nevada|New Hampshire|New Jersey|New Mexico|New York|North Carolina|North Dakota|Ohio|Oklahoma|Oregon|Pennsylvania|Rhode Island|South Carolina|South Dakota|Tennessee|Texas|Utah|Vermont|Virginia|Washington|West Virginia|Wisconsin|Wyoming"
    .toUpperCase()
    .split("|");

function safe(text) {
  return typeof text === "string" && !/[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]/u.test(text);
}

function code(text) {
  if (!safe(text)) return null;
  const key = text.trim().toUpperCase();
  if (key === "D.C.") return "DC";
  if (key === "WASHINGTON STATE") return "WA";
  return states.includes(key) ? key : (states[names.indexOf(key)] ?? null);
}

export function read(city, state) {
  if (!safe(city) || !safe(state)) return null;
  const parts = city.split(","),
    name = parts[0].trim();
  let region = state.trim() ? code(state) : "";
  if (
    region === null ||
    parts.length > 2 ||
    (name && (!I.city(name) || I.redact(name) !== name || name.length > 80))
  )
    return null;
  if (parts.length === 2) {
    const given = code(parts[1]);
    if (!given || (region && given !== region)) return null;
    region = given;
  }
  return [name, region];
}

// Split only the first city field, and only after a separate choice in setup.
// Never infer a state from a city or replace a conflicting state.
export function suggest(p) {
  const { fromCity, fromState, toCity, toState } = p;
  if (![fromCity, fromState, toCity, toState].every(safe) || fromCity.length > 240 || toCity.trim())
    return null;
  const stops = fromCity.split(/ +to +|->|→/iu);
  if (stops.length !== 2 || !stops.every((s) => s.includes(","))) return null;
  const first = read(stops[0], fromState),
    last = read(stops[1], toState);
  return first?.every(Boolean) && last?.every(Boolean) ? [...first, ...last] : null;
}

export function direct(p) {
  const start = read(p.fromCity, p.fromState);
  const end = read(p.toCity, p.toState);
  return start && end ? [...start, ...end] : null;
}

export function fill(p, [fromCity, fromState, toCity, toState]) {
  return { ...p, fromCity, fromState, toCity, toState };
}

export function accept(p) {
  const stops = direct(p);
  if (stops) return fill(p, stops);
  if (suggest(p)) throw new Error("Choose Use both cities or enter one city per field.");
  const label = read(p.fromCity, p.fromState) ? "To" : "From";
  throw new Error(
    `Check ${label}. Use city names with an optional matching US state, or leave it open.`,
  );
}

export function fallbackState(city, state) {
  return typeof city === "string" && !city.includes(",") ? (code(state) ?? "") : "";
}
