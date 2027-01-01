import * as E from "./engine.mjs";
import * as X from "./planning.mjs";
import * as W from "./rates.mjs";
import * as RateWords from "./ratewords.mjs";
import * as R from "./records.mjs";
import * as S from "./scope.mjs";
import * as T from "./transport.mjs";

export const tradeoffs = {
  professional:
    "Check the carrier, crew, arrival windows and who handles stairs, packing and setup.",
  rental:
    "Allow time for collection, loading, driving, unloading, refueling and return. Check fit and payload.",
  container: "Check placement, pickup, storage months, delivery dates and who loads and unloads.",
  self_move: "Check trips, vehicle space, reliable help at both ends and a backup plan.",
};
export const costs = (b) => b?.planning?.costs ?? [];
export const read = (fd, key) => String(fd.get(key) ?? "").trim();
export function row(b, id) {
  const found = costs(b).find((o) => o.id === id);
  if (!found) throw new Error("That option changed. Reopen it before continuing.");
  return found;
}
export function line(fd, lang = "en") {
  const text = (key) => RateWords.say(key, lang);
  const basis = read(fd, "basis");
  function price(key) {
    try {
      return E.readUSD(read(fd, key));
    } catch {
      throw W.entryError(text("badMoney"), key);
    }
  }
  const rateLow = price("rateLow");
  const rateHigh = price("rateHigh") ?? rateLow;
  if (!rateLow) throw W.entryError(text("badLow"), "rateLow");
  if (rateLow.amountCents > rateHigh.amountCents) throw W.entryError(text("badHigh"), "rateHigh");
  if (!Object.hasOwn(W.UNITS, basis)) throw W.entryError(text("badChoice"), "basis");
  const recording = read(fd, "recording");
  if (W.hourly(basis)) {
    if (!recording || !Object.hasOwn(W.RULES, recording))
      throw W.entryError(text("badRecording"), "recording");
    if (recording !== "up" && read(fd, "increment")) throw new Error(text("badOtherStep"));
  } else if (recording) throw new Error(text("badOtherRate"));
  const result = {
    category: read(fd, "category") || "transport",
    part: read(fd, "part") || "whole_move",
    basis,
    rateLow,
    rateHigh,
  };
  const base = { high: "low", mpgHigh: "mpgLow", travelHigh: "travelLow" };
  for (const key of Object.keys(W.fields)) {
    const raw =
      key === "increment" && recording && recording !== "up"
        ? recording === "nearest"
          ? "15"
          : "1"
        : read(fd, key);
    if (!W.required[basis].includes(key)) {
      if (raw) throw new Error(text("badOther"));
      result[key] = null;
    } else if (!raw && Object.hasOwn(base, key)) result[key] = result[base[key]];
    else {
      if (!/^[0-9]{1,6}$/.test(raw))
        throw W.entryError(
          RateWords.phrase("needInteger", lang, W.fieldName(basis, key, lang).toLowerCase()),
          key,
        );
      result[key] = Number(raw);
    }
  }
  if (recording === "nearest")
    result.basis = basis === "worker_time" ? "worker_quarter" : "crew_quarter";
  if (recording === "up" && result.increment <= 1)
    throw W.entryError(text("badSingle"), "increment");
  W.calculate(result, lang);
  return result;
}

export function review(b, r, now = new Date()) {
  const s = r.sheet,
    offer = E.byId(b.offers, s.offerId);
  const selected = T.current(b).filter((t) => s.reservationIds.includes(t.id));
  const updates = r.changed.map((k) => X.CHANGES[k]);
  if (E.importedOption(b, r))
    updates.unshift("Recheck this imported option against the move and your original prices.");
  const earlier =
    (s.offerId && !X.latestOffers(b).some((o) => o.id === s.offerId)) ||
    selected.length !== s.reservationIds.length;
  if (earlier) updates.push("Select the current offer or booking before using these prices.");
  const gaps = [],
    notes = [],
    sources = [];
  const calculations = s.lines.map(W.calculate);
  const subtotal = W.total(s.lines);
  let paid = null,
    known = s.lines.length > 0;
  function source(title, value) {
    sources.push({ title, cents: value });
    if (value === null) {
      gaps.push(`${title} needs a price.`);
      return;
    }
    known = true;
    subtotal[0] += value[0];
    subtotal[1] += value[1];
  }
  const fixed = (m) => (m ? [m.amountCents, m.amountCents] : null);
  const schedule = E.dates(b);
  if (offer) {
    const t = offer.terms,
      scope = S.review(b, offer);
    const checks = E.handoff(b, offer, now);
    gaps.push(...checks.concerns, ...checks.gaps);
    if (t.role === "broker") notes.push("Check the final carrier separately from the broker.");
    if (!scope.required) gaps.push("Review access and services for this move.");
    if (!scope.saved) gaps.push("Review the list against this offer in Movers.");
    gaps.push(...scope.findings);
    if (!t.written || !t.surveyed || t.blankFields)
      gaps.push("Confirm a complete written offer covering the surveyed load.");
    if (t.cashOnly) gaps.push("Check any cash-only request independently.");
    if (["nonbinding", "hourly", "unknown"].includes(t.quoteType))
      notes.push("The price may change. Ask how the final amount will be set.");
    if (t.deposit)
      notes.push(
        `Listed deposit · ${E.priceText(t.deposit)}. Check credit and refund terms. It isn’t added to the price.`,
      );
    const family = X.offerFamily(b, offer.id);
    if (X.latestOffers(b).filter((o) => family.has(o.id)).length > 1)
      gaps.push("Competing offers remain in this revision history. Confirm the current terms.");
    for (const end of ["pickup", "delivery"])
      if (!t[end]) gaps.push(`Confirm the ${end} window.`);
      else notes.push(`Offer ${end} · ${E.when(t[end].earliestOn, t[end].latestOn)}`);
    const ledger = E.receipts(b, offer.id);
    if (ledger.included) paid = ledger.linkedCents;
    if (ledger.warning) gaps.push(ledger.warning);
    const chain = E.chain(b, offer.id);
    const resolved = new Map(b.updates.map((u) => [u.entryId, u.state]));
    if (
      b.entries.some(
        (e) =>
          e.kind === "extra_requested" && chain.has(e.offerId) && resolved.get(e.id) !== "resolved",
      )
    )
      gaps.push("Resolve the extra request in Issues. It hasn’t been added to the price.");
    source(`${t.vendor} · ${E.OFFER[offer.kind]}`, fixed(t.total));
    for (const item of scope.priced)
      source(R.SERVICE[item.service], [item.term.low.amountCents, item.term.high.amountCents]);
    for (const item of scope.services)
      if (item.term?.treatment === "included")
        notes.push(`${R.SERVICE[item.service]} already included in the offer.`);
  } else if (s.method === "professional")
    gaps.push("Link the written offer and check the carrier before comparing.");
  for (const r of selected) {
    const t = r.terms;
    source(`${R.RENTAL[t.kind]} · ${t.vendor}`, fixed(t.total));
    if (!t.startWindow) gaps.push(`${t.vendor} · Check the service date and time.`);
    if (!t.endWindow && ["truck", "trailer", "container", "storage"].includes(t.kind))
      gaps.push(`${t.vendor} · Check when this period ends.`);
    gaps.push(...T.issues(t, schedule).map((message) => `${t.vendor} · ${message}`));
    notes.push(...T.questions(t).map((message) => `${t.vendor} · ${message}`));
  }
  // Do not pull unrelated reservations or another carrier's dates into an option.
  const candidate = {
    ...b,
    selected: offer?.id ?? null,
    profile: { ...b.profile, pickupOn: schedule.pickup, deliveryOn: schedule.delivery },
    worksheets: { ...b.worksheets, reservations: [] },
  };
  gaps.push(...E.conflicts(candidate, false));
  if (!schedule.pickup) gaps.push("Choose a move date in Plan.");
  if (E.route(b.profile).key === "unknown") gaps.push("Confirm the route for this comparison.");
  if (!b.items.some((i) => i.disposition === "move"))
    gaps.push("List the belongings you plan to move.");
  if (!known) gaps.push("Enter one price or use an explicit zero for free help.");
  if (subtotal[1] > W.LIMIT)
    updates.push("Check the rate units and selections. The total exceeds $9,999,999.99.");
  const missing = Object.keys(W.AREAS).filter((k) => !s.checked.includes(k));
  if (missing.length) gaps.push(`Still to check · ${missing.map((k) => W.AREAS[k]).join(", ")}.`);
  if (!s.aligned)
    gaps.push("Confirm the same belongings, access, dates and services, counting each cost once.");
  const cents = known && !updates.length ? subtotal : null;
  return {
    id: r.id,
    s,
    calculations,
    gaps: [...new Set(gaps)],
    updates,
    notes,
    earlier,
    paid,
    sources,
    cents,
    comparable: !gaps.length ? cents : null,
  };
}
export function compare(b, id, other, now = new Date()) {
  if (!id || !other || id === other)
    throw new Error("Choose two different options for the same move.");
  const left = review(b, row(b, id), now),
    right = review(b, row(b, other), now);
  const x = left.comparable,
    y = right.comparable;
  const pair = { left, right, difference: null, lower: null };
  if (!x || !y)
    return {
      ...pair,
      message: "Review the open items first. A partial subtotal can look less expensive.",
    };
  if (x[1] >= y[0] && y[1] >= x[0])
    return {
      ...pair,
      message:
        x[0] === y[0] && x[1] === y[1]
          ? "The prices match. Compare labor, coverage and timing."
          : "The ranges overlap. A lower cost is uncertain. Compare labor, coverage and timing.",
    };
  const first = x[1] < y[0];
  const [l, h] = first ? [x, y] : [y, x];
  const difference = [h[0] - l[1], h[1] - l[0]];
  const lower = first ? left : right;
  const named =
    left.s.title === right.s.title
      ? first
        ? "The first option"
        : "The second option"
      : lower.s.title;
  return {
    ...pair,
    difference,
    lower: lower.id,
    message: `${named} is lower by ${W.display(difference)} on these figures. Confirm the work and dates before choosing.`,
  };
}
