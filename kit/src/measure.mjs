import * as R from "./records.mjs";

export const measurement = (book, id) =>
  id ? R.lookup(book, "measurements", "entryId", id) : null;
export const loss = (book, id) => R.lookup(book, "losses", "entryId", id);
const decimal = new Intl.NumberFormat("en-US", { maximumFractionDigits: 2 });
export const number = (n) => decimal.format(n);

export function parse(raw, unit, max) {
  const text = String(raw ?? "").trim();
  if (!text) return null;
  if (!/^(?:[0-9]{1,7}|[0-9]{1,3}(?:,[0-9]{3}){1,2})(?:\.[0-9]{1,2})?$/.test(text))
    throw new Error(`Enter ${unit} as a positive number with up to two decimal places.`);
  return R.readNumber(text.replaceAll(",", ""), unit, max);
}
export function read(data) {
  const volumeCuFt = parse(data.get("volumeCuFt"), "cubic feet", 1000000);
  const weightLb = parse(data.get("weightLb"), "pounds", 2000000);
  return volumeCuFt === null && weightLb === null ? null : { volumeCuFt, weightLb };
}
const units = [
  ["volumeCuFt", "ft³"],
  ["weightLb", "lb"],
];
export function summary(record) {
  return record
    ? units
        .filter(([k]) => record[k] !== null)
        .map(([k, unit]) => `${number(record[k])} ${unit}`)
        .join(" · ")
    : "Not recorded";
}
export function changes(book, prior, current) {
  if (!prior || !current) return [];
  const a = measurement(book, prior.id),
    b = measurement(book, current.id);
  return units.flatMap(([k, unit]) => {
    const before = a?.[k] ?? null,
      after = b?.[k] ?? null;
    return before === after
      ? []
      : [
          {
            name: k === "volumeCuFt" ? "Volume on offer" : "Weight on offer",
            from: before === null ? "Not recorded" : `${number(before)} ${unit}`,
            to: after === null ? "Not recorded" : `${number(after)} ${unit}`,
          },
        ];
  });
}
const gaps = {
  bothMissing: [
    "No shipment figures recorded here. Ask which units and figures were used.",
    "Please give the units and shipment figures you used for the offer and the additional request.",
  ],
  offerMissing: [
    "No shipment figures recorded here for the offer. Ask for the figures and units on both documents.",
    "Please provide the shipment figures and units on the offer so I can compare them with the request.",
  ],
  requestMissing: [
    "No shipment figures recorded here for the request. Ask for the figures and units on both documents.",
    "Please provide the shipment figures and units behind the request so I can compare them with the offer.",
  ],
  differentUnits: [
    "The units differ. Ask for figures measured on the same basis. Pounds and cubic feet cannot be compared directly.",
    "Please give comparable figures for both records in the same units and explain which basis you used.",
  ],
  offerVolume: [
    "No cubic feet recorded here for the offer. The difference covers weight alone.",
    "Please provide the volume in cubic feet on the offer or explain why it does not apply.",
  ],
  offerWeight: [
    "No pounds recorded here for the offer. The difference covers volume alone.",
    "Please provide the weight in pounds on the offer or explain why it does not apply.",
  ],
  requestVolume: [
    "No cubic feet recorded here for the request. The difference covers weight alone.",
    "Please provide the volume in cubic feet for the request or explain why it does not apply.",
  ],
  requestWeight: [
    "No pounds recorded here for the request. The difference covers volume alone.",
    "Please provide the weight in pounds for the request or explain why it does not apply.",
  ],
};

function missingUnit(offer, request, change) {
  if (!offer) return request ? "offerMissing" : "bothMissing";
  if (!request) return "requestMissing";
  if (!change) return "differentUnits";
  if (offer.volumeCuFt === null && request.volumeCuFt !== null) return "offerVolume";
  if (offer.volumeCuFt !== null && request.volumeCuFt === null) return "requestVolume";
  if (offer.weightLb === null && request.weightLb !== null) return "offerWeight";
  if (offer.weightLb !== null && request.weightLb === null) return "requestWeight";
  return "none";
}

export function comparison(book, request) {
  const linked = book.offers.find((o) => o.id === request.offerId);
  const original = linked ? measurement(book, linked.id) : null,
    reported = measurement(book, request.id);
  const differences = [];
  if (original && reported) {
    for (const [k, unit] of units) {
      if (original[k] === null || reported[k] === null) continue;
      const difference = (Math.round(reported[k] * 100) - Math.round(original[k] * 100)) / 100;
      differences.push(`${difference > 0 ? "+" : ""}${number(difference)} ${unit}`);
    }
  }
  const later = linked && linked.occurredAt > request.occurredAt;
  const note = !linked
    ? "There’s no linked offer. Do not assume the currently selected mover was involved."
    : later
      ? "You recorded the offer after the time of this request. Check which terms applied then."
      : linked.kind !== "agreed"
        ? "The reference is an estimate. Confirm which terms you agreed to."
        : null;
  const change = differences.join(" · ") || null;
  const missing = missingUnit(original, reported, change);
  const [gap, question] = !linked
    ? [
        reported
          ? "Find the terms that applied at the time and compare the same units."
          : "Find the shipment figures and units used for this request.",
        "Which offer and shipment figures did you use for this request? Please include the units.",
      ]
    : (gaps[missing] ?? [null, null]);
  const text = [];
  if (original) text.push(`Figure reported on the linked offer · ${summary(original)}.`);
  if (reported) text.push(`Figure stated with the extra request · ${summary(reported)}.`);
  if (change) text.push(`Difference between the reported figures · ${change}.`);
  if (original || reported)
    text.push(
      "Please reconcile the original list and any additions, the figures, units, method and supporting measurements or weight tickets. Identify any changes to rates or services.",
    );
  if (question) text.push(question);
  return { original, reported, change, gap, question, missing, note, text };
}
export const VALUES = {
  declaredValue: "Declared value",
  replacementCost: "Replacement cost",
  repairEstimate: "Repair estimate",
};
export function lossRows(row) {
  return row
    ? Object.entries(VALUES)
        .filter(([key]) => row[key] !== null)
        .map(([key, label]) => [label, R.dollars(row[key].amountCents)])
    : [];
}
