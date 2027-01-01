import * as I from "./codes.mjs";
import * as O from "./methods.mjs";
import * as W from "./rates.mjs";
import * as R from "./records.mjs";

export const ROLES = {
  carrier: "Carrier",
  broker: "Broker",
  both: "Both roles claimed",
  labor: "Labor only",
  unknown: "Role unclear",
};
export const ORIGINS = {
  state_directory: "Washington UTC directory",
  federal_directory: "Federal mover search",
  referral: "Referral",
  incoming: "They contacted me",
  other: "Other source",
};
export const NOTES = {
  called: "Called",
  survey: "Survey scheduled",
  awaiting: "Awaiting reply",
  replied: "Received a reply",
  declined: "Passed on this business",
  unavailable: "Business unavailable",
  reopen: "Resume contact",
};
export const ROUTES = {
  washington: "Within Washington",
  interstate: "Between US states",
  other_state: "Within another state",
  unknown: "Route unclear",
};
export const CHANGES = {
  trip: "The route, access, packing, loading needs or schedule changed.",
  load: "The inventory or measurements changed.",
  sources: "A price, service or reservation changed.",
};

export function blank() {
  return { costs: [], groups: [], counts: [], stickers: [], leads: [], contacts: [] };
}
export function use(b) {
  R.use(b);
  b.planning ??= blank();
  return b.planning;
}
export const amount = (b, id) => b.planning?.groups.find((g) => g.itemId === id)?.quantity ?? 1;
export const quantities = (b) =>
  new Map((b.planning?.groups ?? []).map((g) => [g.itemId, g.quantity]));
export const countFor = (b, id) => b.planning?.counts.find((c) => c.conditionId === id) ?? null;
export const stickers = (b, id) =>
  b.planning?.stickers.find((s) => s.subjectId === id)?.codes ?? [];
export function status({ point, tally: t }) {
  if (point === "pickup") return t.present === t.expected ? "loaded" : "unchecked";
  if (t.missing) return "missing";
  if (t.damaged) return "damaged";
  return t.present === t.expected ? "received" : "unchecked";
}
export function summary({ point, tally: t }) {
  const left = t.expected - t.present - t.missing;
  return point === "pickup"
    ? `${t.present} of ${t.expected} loaded · ${left} unchecked`
    : `${t.present} of ${t.expected} received · ${t.damaged} damaged · ${t.missing} missing · ${left} unchecked`;
}
function check(
  test,
  error = "This working record is missing information or points to the wrong subject.",
) {
  if (!test) throw new Error(error);
}
function unique(list, max) {
  check(
    Array.isArray(list) && list.length <= max && new Set(list).size === list.length,
    "Check the number of entries and remove repeated values.",
  );
}
export function code(value) {
  const bad =
    "Use the short printed number with its prefix, for example B-003. Skip links and access codes.";
  check(typeof value === "string" && /^[ -~]{1,24}$/.test(value), bad);
  const m =
    /^((?:[A-Z]{1,2}|RED|BLU|ORG|WHT|GRN|YEL|BLK|PNK|GLD|SLV|BRN|TAN|PUR)[ -]?)?([0-9]{1,6})$/.exec(
      value.trim().toUpperCase(),
    );
  check(m, bad);
  return (m[1] ?? "").replace(/[ -]/, "") + m[2];
}
export function checkTally(c) {
  const t = c.tally;
  W.exact(t, ["expected", "present", "damaged", "missing"]);
  check(["pickup", "delivery"].includes(c.point));
  check(
    Object.values(t).every((x) => Number.isInteger(x) && x >= 0 && x <= 500) &&
      t.expected >= 2 &&
      t.present + t.missing <= t.expected,
    "Use whole numbers. Present and missing together cannot exceed this group.",
  );
  check(t.damaged <= t.present, "Count damaged pieces among the pieces received.");
  check(
    c.point === "delivery" || (t.damaged === 0 && t.missing === 0),
    "Use only the number loaded at pickup.",
  );
}

function validateProfile(p, { fields, member, textValue }) {
  fields(p, "name tradeName role origin utcId permit usdot mc");
  member(p.role, ROLES);
  member(p.origin, ORIGINS);
  for (const name of [p.name, p.tradeName]) {
    if (name === null && p.name !== null) continue;
    textValue(name, 160);
    check(
      I.publicField(name) &&
        name === name.normalize("NFKC") &&
        /\p{L}/u.test(name) &&
        (name.match(/\p{N}/gu)?.length ?? 0) <= 5 &&
        !/[\p{Default_Ignorable_Code_Point}\p{Cc}@:/\\<>#|]|\p{L}+\.[a-z]{2,}(?:\s|\.|$)|\b(?:www|pin|passcode|password|unit|apt|suite)\b|\b[0-9]+\s+.*\b(?:st|ave|road|street|way|blvd|dr|avenue)\b/iu.test(
          name,
        ),
      "Use only the public business name. Leave out addresses, links, phone numbers and codes.",
    );
  }
  for (const key of ["utcId", "permit", "usdot", "mc"]) {
    const value = p[key];
    if (value === null) continue;
    const pattern =
      key === "permit"
        ? /^T?HG[0-9]{3,12}$/
        : key === "utcId"
          ? /^[1-9][0-9]{0,7}$/
          : /^[0-9]{1,8}$/;
    check(
      typeof value === "string" && pattern.test(value) && /[1-9]/.test(value),
      "Check every registration number against its label. Leave uncertain numbers blank.",
    );
  }
}

export function validate(b, helpers) {
  const { fields, member, rows, flag, dateValue, textValue, method } = helpers;
  const p = b.planning;
  fields(p, Object.keys(blank()).join(" "));
  const items = new Map(b.items.map((i) => [i.id, i]));
  const offers = new Set(b.offers.map((o) => o.id));
  const reservations = new Set(b.worksheets.reservations.map((r) => r.id));
  const old = new Set(
    [
      ...b.offers.map((o) => o.baselineId),
      ...b.worksheets.reservations.map((r) => r.supersedesId),
    ].filter(Boolean),
  );
  rows(
    "costs",
    24,
    "sheet changed",
    (r) => {
      const s = r.sheet;
      fields(s, "title method offerId reservationIds lines checked aligned");
      textValue(s.title, 60);
      const title = s.title.normalize("NFKC");
      check(
        /^[\p{L}\p{M}\p{Nd} &–—.'’()+/-]+$/u.test(title) &&
          /\p{L}/u.test(title) &&
          Array.from(title).length <= 60 &&
          new TextEncoder().encode(title).length <= 240 &&
          (title.match(/\p{N}/gu)?.length ?? 0) <= 3 &&
          I.publicField(title),
        "Give this option a short name. Leave out codes, phone numbers, addresses and links.",
      );
      member(s.method, method);
      flag(s.aligned);
      unique(r.changed, 3);
      for (const c of r.changed) member(c, CHANGES);
      unique(s.reservationIds, 30);
      check(
        (s.offerId === null || offers.has(s.offerId)) &&
          s.reservationIds.every((id) => reservations.has(id)),
      );
      check(
        r.changed.includes("sources") ||
          ![s.offerId, ...s.reservationIds].some((id) => old.has(id)),
        "A selected price has been revised. Confirm its current version.",
      );
      unique(s.checked, 8);
      for (const k of s.checked) member(k, W.AREAS);
      check(
        !s.aligned || s.checked.length === Object.keys(W.AREAS).length,
        "Review every cost area before confirming the comparison.",
      );
      W.total(s.lines);
    },
    p,
  );
  check(
    Array.isArray(p.groups) &&
      p.groups.length <= 1000 &&
      Array.isArray(p.counts) &&
      p.counts.length <= 3000,
  );
  const groups = new Map();
  for (const g of p.groups) {
    fields(g, "itemId quantity");
    check(
      items.get(g.itemId)?.type === "item" &&
        !groups.has(g.itemId) &&
        Number.isInteger(g.quantity) &&
        g.quantity >= 2 &&
        g.quantity <= 500,
      "Use groups of 2–500 loose pieces. Give every carton its own tag.",
    );
    groups.set(g.itemId, g.quantity);
  }
  const assigned = new Set(),
    used = new Set();
  rows(
    "stickers",
    1000,
    "subjectId codes",
    (r) => {
      check(items.get(r.subjectId)?.disposition === "move" && !assigned.has(r.subjectId));
      assigned.add(r.subjectId);
      unique(r.codes, groups.get(r.subjectId) ?? 1);
      check(r.codes.length > 0);
      for (const value of r.codes) {
        check(
          code(value) === value && !used.has(value),
          "Check the printed stickers. Each number can belong to only one piece.",
        );
        used.add(value);
      }
    },
    p,
  );
  const counts = new Map(),
    arrived = new Set();
  for (const c of p.counts) {
    fields(c, "conditionId point tally");
    checkTally(c);
    check(!counts.has(c.conditionId));
    counts.set(c.conditionId, c);
  }
  for (const r of b.conditions) {
    const c = counts.get(r.id),
      qty = groups.get(r.subjectId);
    if (qty && r.status !== "withheld") {
      check(
        c?.tally.expected === qty && status(c) === r.status,
        "A group needs matching counts on every pickup and delivery observation.",
      );
      if (c.point === "delivery" && c.tally.present === qty) arrived.add(r.subjectId);
    } else {
      check(!c);
      if (["received", "damaged"].includes(r.status)) arrived.add(r.subjectId);
    }
    counts.delete(r.id);
  }
  for (const r of b.separate ?? []) if (r.choice === "here") arrived.add(r.subjectId);
  check(!counts.size && b.worksheets.placements.every((r) => arrived.has(r.itemId)));
  const leads = new Set(),
    associated = new Set();
  rows(
    "leads",
    100,
    "profile offerIds",
    (r) => {
      validateProfile(r.profile, helpers);
      unique(r.offerIds, 100);
      check(
        !r.offerIds.length || r.profile.role !== "labor",
        "Moving help alone cannot supply a transport offer.",
      );
      for (const id of r.offerIds) {
        check(offers.has(id) && !associated.has(id));
        associated.add(id);
      }
      leads.add(r.id);
    },
    p,
  );
  rows(
    "contacts",
    500,
    "leadId kind route surveyOn followUpOn",
    (r) => {
      check(leads.has(r.leadId));
      member(r.kind, NOTES);
      member(r.route, ROUTES);
      dateValue(r.surveyOn);
      dateValue(r.followUpOn);
      check(
        (r.kind === "survey") === !!r.surveyOn &&
          (!r.followUpOn ||
            (!["declined", "unavailable"].includes(r.kind) &&
              (!r.surveyOn || r.followUpOn >= r.surveyOn))),
        "Check the survey and follow-up dates. A follow-up cannot precede a survey or remain on a paused business.",
      );
    },
    p,
  );
}

// Record changes to the sources of a working option without copying any
// old private text, amount, access detail or inventory into the worksheet.
function signatures(b) {
  const s = b.worksheets,
    p = b.profile,
    chosen = b.offers.find((o) => o.id === b.selected)?.terms;
  const itinerary = [
    p.fromCity,
    p.fromState,
    p.toCity,
    p.toState,
    p.pickupOn,
    p.deliveryOn,
    chosen?.pickup,
    chosen?.delivery,
    O.scope(b.choices),
    // Utility handoffs don't affect trip prices or access.
    b.bookings.filter((r) => !["services_old", "services_new"].includes(r.kind)),
    s?.needs,
  ];
  const items = b.items.filter((i) => i.disposition === "move");
  const ids = new Set(items.map((i) => i.id));
  const load = [
    items.map((i) => [i.id, i.type, i.label, i.room, i.fragile]),
    s?.sizes.filter((i) => ids.has(i.itemId)),
    b.planning?.groups.filter((i) => ids.has(i.itemId)),
  ];
  return { trip: JSON.stringify(itinerary), load: JSON.stringify(load) };
}
function selected(b, sheet) {
  const w = b.worksheets;
  const versions = sheet.offerId ? offerFamily(b, sheet.offerId) : new Set();
  const picked = b.offers.find((o) => o.id === sheet.offerId);
  return JSON.stringify([
    picked ? related(b, picked).map((l) => [l.id, l.profile]) : [],
    b.offers.filter((o) => versions.has(o.id)),
    w?.scopes.filter((r) => r.offerId === sheet.offerId),
    w?.measurements.filter((r) => r.entryId === sheet.offerId),
    w?.reservations.filter(
      (r) => sheet.reservationIds.includes(r.id) || sheet.reservationIds.includes(r.supersedesId),
    ),
  ]);
}
export function offerFamily(b, id) {
  const family = new Set([id]);
  let offer = b.offers.find((o) => o.id === id);
  while (offer?.baselineId && !family.has(offer.baselineId)) {
    family.add(offer.baselineId);
    offer = b.offers.find((o) => o.id === offer.baselineId);
  }
  for (const o of b.offers) if (family.has(o.baselineId)) family.add(o.id);
  return family;
}
export function latestOffers(b) {
  const older = new Set(b.offers.map((o) => o.baselineId));
  return b.offers.filter((o) => !older.has(o.id));
}
export function reopen(record, changes) {
  record.changed = [...new Set([...record.changed, ...changes])];
  record.sheet.checked = [];
  record.sheet.aligned = false;
}
export function updateReferences(before, b) {
  const old = before.planning,
    p = b.planning;
  if (!p || !old) return;
  const erased = (a, z) => {
    const live = new Set(z.map((r) => r.id));
    return new Set(a.map((r) => r.id).filter((id) => !live.has(id)));
  };
  const gone = erased(before.offers, b.offers);
  const bookings = erased(before.worksheets.reservations, b.worksheets.reservations);
  if (gone.size)
    for (const lead of p.leads) lead.offerIds = lead.offerIds.filter((id) => !gone.has(id));
  if (!old.costs.length) return;
  const then = signatures(before),
    now = signatures(b);
  for (const r of p.costs) {
    const saved = old.costs.find((o) => o.id === r.id);
    if (!saved) continue;
    const changes = [];
    for (const key of ["trip", "load"]) if (then[key] !== now[key]) changes.push(key);
    if (selected(before, saved.sheet) !== selected(b, saved.sheet)) changes.push("sources");
    const s = r.sheet;
    if (gone.has(s.offerId)) s.offerId = null;
    if (bookings.size) s.reservationIds = s.reservationIds.filter((id) => !bookings.has(id));
    if (changes.length) reopen(r, changes);
  }
}
export function detach(b, key, id, removed) {
  const p = b.planning;
  if (!p) return;
  if (key === "items") {
    p.groups = p.groups.filter((g) => g.itemId !== id);
    p.stickers = p.stickers.filter((r) => r.subjectId !== id);
  }
  p.counts = p.counts.filter((r) => !removed.has(r.conditionId));
  const byID = new Map(p.counts.map((c) => [c.conditionId, c]));
  const delivered = new Set(
    b.conditions
      .filter((r) => {
        const c = byID.get(r.id);
        return c
          ? c.point === "delivery" && c.tally.present === c.tally.expected
          : ["damaged", "received"].includes(r.status);
      })
      .map((r) => r.subjectId),
  );
  for (const r of b.separate ?? []) if (r.choice === "here") delivered.add(r.subjectId);
  b.worksheets.placements = b.worksheets.placements.filter((r) => delivered.has(r.itemId));
}

export const leads = (b) => b.planning?.leads ?? [];
export const contacts = (b, id) => (b.planning?.contacts ?? []).filter((x) => x.leadId === id);
export const paused = (kind) => ["declined", "unavailable"].includes(kind);
export const identity = (p) => [p.name, p.tradeName].filter(Boolean);
export function numbers(p, route) {
  const selected =
    route === "washington"
      ? [p.permit]
      : route === "interstate"
        ? [p.usdot ? `USDOT ${p.usdot}` : null, p.mc ? `MC ${p.mc}` : null]
        : [];
  return selected.filter(Boolean);
}
export const identifiers = (p) =>
  [
    p.utcId ? `UTC ID ${p.utcId}` : null,
    ...numbers(p, "washington"),
    ...numbers(p, "interstate"),
  ].filter(Boolean);
// Similar public names are only a reason to check for overlap. Registration
// types are separate. Do not merge two firms or certify a matching identity.
export function keys(p) {
  const result = identifiers(p);
  for (const name of identity(p)) {
    const words = name.toLowerCase().match(/[\p{L}\p{N}]+/gu) ?? [];
    const joined = words.join("");
    if (joined) result.push(`name/${joined}`);
    while (
      ["llc", "inc", "corp", "corporation", "ltd", "limited", "company", "co"].includes(
        words.at(-1),
      )
    )
      words.pop();
    if (words.length) result.push(`name/${words.join("")}`);
  }
  return result;
}
export function duplicates(b, p, id) {
  const current = new Set(keys(p));
  return leads(b).filter((l) => l.id !== id && keys(l.profile).some((k) => current.has(k)));
}
export function related(b, row) {
  const ids = new Set();
  for (let o = row; o && !ids.has(o.id); o = b.offers.find((item) => item.id === o.baselineId))
    ids.add(o.id);
  return leads(b).filter((l) => l.offerIds.some((id) => ids.has(id)));
}
export function companyConflicts(b, o, route, same) {
  const matches = related(b, o);
  const warnings = [];
  if (matches.length > 1)
    warnings.push("Competing company links. Check the original offer and every revision.");
  for (const lead of matches) {
    const p = lead.profile,
      t = o.terms;
    if (!identity(p).some((name) => same(name, t.vendor)))
      warnings.push("The name differs from the shortlisted company.");
    if (["carrier", "broker"].includes(p.role) && p.role !== t.role)
      warnings.push(
        "The role changed between the shortlist and the offer. Confirm who will actually take custody.",
      );
    const expected = numbers(p, route);
    if (expected.length && t.identifier && !expected.some((number) => same(number, t.identifier)))
      warnings.push(
        "The registration differs from the shortlist. Confirm the label and number directly.",
      );
  }
  return [...new Set(warnings)];
}
export function schedule(b) {
  const latest = new Map((b.planning?.contacts ?? []).map((row) => [row.leadId, row]));
  const dates = [];
  for (const l of leads(b)) {
    const n = latest.get(l.id);
    if (!n || paused(n.kind)) continue;
    for (const [key, safeTitle] of [
      ["surveyOn", "Prepare for a survey"],
      ["followUpOn", "Follow up about moving services"],
    ]) {
      if (n[key]) dates.push({ key, day: n[key], safeTitle, lead: l });
    }
  }
  return dates.sort((a, z) => a.day.localeCompare(z.day));
}
