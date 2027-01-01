// The same dated US examples and low-confidence envelopes as EquipmentSizing
// and PackedSize. Values describe cargo limits. No model is a guarantee of fit.

import * as M from "./measure.mjs";
import * as X from "./planning.mjs";

const truck = (feet, capacity, payload, length, door) => ({
  key: `truck-${feet}`,
  family: "truck",
  name: `U-Haul ${feet} ft`,
  capacity,
  payload,
  length,
  door,
  note:
    feet === 10
      ? "No loading ramp on this example."
      : "Length includes space above the cab. Confirm usable floor length.",
  urls: [`https://www.uhaul.com/Truck-Rentals/${feet}ft-Moving-Truck/`],
});
const pods = (feet, l, w, h, payload) => ({
  key: `pod-${feet}`,
  family: "container",
  name: `PODS ${feet} ft`,
  capacity: l * w * h,
  payload,
  length: Math.max(l, w, h) * 12,
  door: null,
  note: `Approximate interior ${l} × ${w} × ${h} ft. Ask which models and routes are available.`,
  urls: [
    "https://www.pods.com/faqs/containers-and-storage",
    "https://www.pods.com/portable-container-sizes",
  ],
});
const trailer = (size, path, capacity, payload, length, door) => ({
  key: `trailer-${size[0]}`,
  family: "trailer",
  name: `U-Haul ${size} ft`,
  capacity,
  payload,
  length,
  door,
  note: "Have the rental company check the tow vehicle, hitch and actual load together.",
  urls: [`https://www.uhaul.com/Trailers/${path}/`],
});

export const models = [
  truck(10, 402, 2850, 119, "71 × 67 in"),
  truck(15, 764, 6385, 180, "87 × 77 in"),
  truck(20, 1016, 5700, 233, "87 × 77 in"),
  truck(26, 1682, 12859, 314, "93 × 82 in"),
  {
    key: "ubox",
    family: "container",
    name: "U-Haul U-Box",
    capacity: 257,
    payload: 2000,
    length: 91.5,
    door: null,
    note: "Advertised capacity. The shortest listed model is 91.5 inches long. Check the actual unit.",
    urls: ["https://www.uhaul.com/UBox/Dimensions/"],
  },
  pods(8, 6.5, 6, 7.5, 5200),
  pods(12, 11.5, 7, 7.5, 4700),
  pods(16, 15.5, 7, 7.5, 4200),
  trailer("5 × 8", "5x8-Cargo-Trailer-Rental/AV", 208, 1800, 97, "47 × 58 in"),
  trailer("6 × 12", "6x12-Cargo-Trailer-Rental/RV", 396, 2480, 139, "64 × 61 in"),
];
export function sourceKey(model, index) {
  return `spec-${model.key}-${index}`;
}
export const links = Object.fromEntries(
  models.flatMap((m) => m.urls.map((v, i) => [sourceKey(m, i), v])),
);
export const method =
  "Homer adds estimated packed sizes for the pieces you’re taking, allowing 75–85% of the listed space for cargo after padding and gaps. It rounds up counts for space and weight separately and uses the larger at each end. The math assumes the cargo can be split evenly.";
export const caveat =
  "Low confidence. Check packaging, actual weight, doors, ramps, clearances and the assigned equipment’s rating before booking. A load count can miss awkward shapes or uneven weight distribution.";

// Loose pieces may share a line. A marked box always counts once,
// regardless of its contents label. User ranges replace matching estimates.
const defaults = [
  ["Packed box", "box boxes carton cartons", 2, 5, 5, 45],
  ["Sofa", "sofa couch sectional", 40, 95, 80, 300],
  ["Bed", "bed mattress", 30, 85, 50, 240],
  ["Chair", "chair chairs", 5, 18, 8, 60],
  ["Table", "table desk", 10, 45, 15, 130],
  ["Appliance", "washer dryer fridge refrigerator", 12, 60, 50, 350],
  ["Book", "book books", 0.03, 0.14, 0.4, 3],
  ["Dish", "plate plates glass glasses mug mugs dishes", 0.08, 0.35, 0.2, 2],
  ["Clothing", "sweater shirt shirts clothes pants", 0.1, 0.6, 0.2, 3],
  ["Large item", "tv mirror dresser shelf", 5, 30, 8, 90],
  ["Medium item", "", 1, 3, 2, 20],
];
export function suggested(item) {
  const words = new Set(
    item.label
      .toLowerCase()
      .split(/[^\p{L}]+/u)
      .filter(Boolean),
  );
  const match =
    item.type === "box"
      ? defaults[0]
      : (defaults.find((row) => row[1].split(" ").some((word) => words.has(word))) ??
        defaults.at(-1));
  const [label, , lowCuFt, highCuFt, lowLb, highLb] = match;
  return { label, lowCuFt, highCuFt, lowLb, highLb, longestIn: null };
}
export function readRanges(data, wholeLoad = false) {
  const fields = {};
  for (const [suffix, label, limit] of [
    ["CuFt", "volume", wholeLoad ? 1000000 : 2000],
    ["Lb", "weight", wholeLoad ? 2000000 : 5000],
  ]) {
    const low = M.parse(data.get(`low${suffix}`), label, limit);
    const high = M.parse(data.get(`high${suffix}`), label, limit);
    if ((low === null) !== (high === null) || (low !== null && low > high))
      throw new Error(`Enter low and high ${label} in order. Enter a single figure twice.`);
    fields[`low${suffix}`] = low;
    fields[`high${suffix}`] = high;
  }
  if (!wholeLoad) fields.longestIn = M.parse(data.get("longestIn"), "length", 600);
  return Object.values(fields).some((v) => v !== null) ? fields : null;
}
const cent = (n) => Math.round(n * 100);
// The portable record always holds line totals and a single object's length.
// Work in hundredths so 6 × 0.29 survives a save and reimport exactly.
export function scaled(values, quantity) {
  const scaled = { ...values };
  for (const k of ["lowCuFt", "highCuFt", "lowLb", "highLb"])
    if (values[k] !== null) scaled[k] = (cent(values[k]) * quantity) / 100;
  return scaled;
}
export function lineSize(fd, qty) {
  const size = readRanges(fd);
  if (!size || qty === 1) return size;
  const basis = fd.get("sizeBasis");
  if (!["each", "total"].includes(basis))
    throw new Error("Choose whether the ranges describe one piece or the whole group.");
  const totals = basis === "each" ? scaled(size, qty) : size;
  if (totals.highCuFt > 2000 || totals.highLb > 5000)
    throw new Error(
      "Divide this group into smaller lines. A line can hold up to 2,000 ft³ or 5,000 lb.",
    );
  return totals;
}
export function inventory(b) {
  const amounts = X.quantities(b);
  const sizes = new Map((b.worksheets?.sizes ?? []).map((r) => [r.itemId, r]));
  const pieces = b.items
    .filter((i) => i.disposition === "move")
    .map((item) => {
      const quantity = amounts.get(item.id) ?? 1,
        base = scaled(suggested(item), quantity),
        edit = sizes.get(item.id);
      const value = {
        ...base,
        item,
        quantity,
        estimated: edit?.lowCuFt == null || edit?.lowLb == null,
      };
      if (edit)
        for (const k of ["lowCuFt", "highCuFt", "lowLb", "highLb", "longestIn"])
          if (edit[k] !== null) value[k] = edit[k];
      return value;
    });
  const sum = (key) => (!pieces.length ? null : pieces.reduce((s, v) => s + cent(v[key]), 0) / 100);
  const cartons = pieces.filter((p) => p.item.type === "box").length;
  const expected = Math.max(0, ...(b.worksheets?.scopes ?? []).map((s) => s.plannedBoxes ?? 0));
  return {
    pieces,
    total: pieces.reduce((s, p) => s + p.quantity, 0),
    lowCuFt: sum("lowCuFt"),
    highCuFt: sum("highCuFt"),
    lowLb: sum("lowLb"),
    highLb: sum("highLb"),
    cartons,
    unlisted: Math.max(0, expected - cartons),
    estimated: pieces.reduce((s, p) => s + (p.estimated ? p.quantity : 0), 0),
    unknownDimensions: pieces.reduce((s, p) => s + (p.longestIn === null ? p.quantity : 0), 0),
  };
}

export function range(low, high, unit = "") {
  if (low === null || high === null) return "Unknown";
  return (
    (low === high ? M.number(low) : `${M.number(low)}–${M.number(high)}`) + (unit ? ` ${unit}` : "")
  );
}
export const describe = (band) =>
  `${range(band.lowCuFt, band.highCuFt, "ft³")} · ${range(band.lowLb, band.highLb, "lb")}`;
export const count = (pair) => (pair ? range(...pair) : "Unknown");
export function custom(fd) {
  return {
    key: "custom",
    family: "custom",
    name: "Your equipment",
    capacity: M.parse(fd.get("capacity"), "capacity", 1000000),
    payload: M.parse(fd.get("payload"), "payload", 2000000),
    length: M.parse(fd.get("length"), "inside length", 10000),
    door: null,
    note: "Based on the numbers you entered. Confirm the actual rating and openings.",
    urls: [],
  };
}

export function compare(band, model) {
  function loads(lo, hi, capacity, low = 100, high = 100) {
    if (!(capacity > 0) || !(lo > 0) || hi < lo) return null;
    return [
      Math.ceil((cent(lo) * 100) / (cent(capacity) * high)),
      Math.ceil((cent(hi) * 100) / (cent(capacity) * low)),
    ];
  }
  const bySpace = loads(band.lowCuFt, band.highCuFt, model.capacity, 75, 85);
  const byWeight = loads(band.lowLb, band.highLb, model.payload);
  const long = [],
    heavy = [];
  for (const piece of band.pieces) {
    if (model.length && piece.longestIn > model.length) long.push(piece.item);
    // Above this bound even an even split at the high weight exceeds the payload.
    if (model.payload && cent(piece.highLb) > cent(model.payload) * (piece.quantity ?? 1))
      heavy.push(piece.item);
  }
  const units =
    bySpace && byWeight && !long.length && !heavy.length
      ? bySpace.map((n, i) => Math.max(n, byWeight[i]))
      : null;
  const summary = heavy.length
    ? "Check individual weights"
    : long.length
      ? "Check long pieces"
      : !model.capacity || !model.payload
        ? "Need both ratings"
        : !units
          ? "Need space and weight estimates"
          : `${count(units)} ${model.family === "container" ? "container" : "load"}${units[1] === 1 ? "" : "s"}`;
  return { model, units, bySpace, byWeight, long, heavy, summary, partial: !!band.unlisted };
}
