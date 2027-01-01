// A temporary, read-only comparison. No inference about final prices or
// the identity of a provider is made from a price or similarity score.
import * as Bids from "./bids.mjs";
import * as Decide from "./decide.mjs";
import * as E from "./engine.mjs";
import * as X from "./planning.mjs";
import * as S from "./scope.mjs";

export const letters = ["A", "B", "C"];

// Use the same first two as the pair comparison, unless the resident
// has already chosen them. Prefer another apparent provider for C.
export function opening(ids, plan, pair, providers) {
  if (
    ids.length < 3 ||
    new Set(ids).size !== ids.length ||
    (plan !== null && !ids.includes(plan)) ||
    !Array.isArray(pair) ||
    ![0, 2].includes(pair.length)
  )
    return null;
  const [a, b] = pair.length ? pair : Decide.initial(ids, plan, providers);
  if (a === b || !ids.includes(a) || !ids.includes(b)) return null;
  const others = ids.filter((id) => id !== a && id !== b);
  const different = others.filter((id) => !providers.common(a, id) && !providers.common(b, id));
  const eligible = (id) => !providers.outside.has(id);
  const c = different.find(eligible) ?? different[0] ?? others.find(eligible) ?? others[0];
  return [a, b, c];
}

function selection(book, ids) {
  if (ids?.length !== 3 || new Set(ids).size !== 3 || ids.some((id) => !E.byId(book.offers, id)))
    return null;
  return { book, versions: book.offers.slice(), ids };
}
export function start(book, pair = null) {
  if (!book || book.offers.length < 3) return null;
  return selection(
    book,
    opening(
      book.offers.map((o) => o.id),
      book.selected,
      pair ? [pair.a, pair.b] : [],
      Bids.providers(book),
    ),
  );
}
export function current(book, choice) {
  return (
    !!book &&
    choice?.book === book &&
    choice.versions?.length === book.offers.length &&
    book.offers.every((o, i) => o === choice.versions[i]) &&
    choice.ids?.length === 3 &&
    new Set(choice.ids).size === 3 &&
    choice.ids.every((id) => E.byId(book.offers, id))
  );
}
export function replace(book, choice, letter, id) {
  if (!current(book, choice) || !letters.includes(letter)) return null;
  return selection(
    book,
    choice.ids.map((old, i) => (letters[i] === letter ? id : old)),
  );
}

// Each loose line is in exactly one group. A known discrepancy, including
// zero on the paperwork, comes before an unanswered count on another offer.
export function coverage(lines) {
  let same = 0,
    different = 0,
    unchecked = 0;
  for (const [expected, ...counts] of lines) {
    if (counts.some((c) => c !== null && c !== expected)) different++;
    else if (counts.some((c) => c === null)) unchecked++;
    else same++;
  }
  return { same, different, unchecked };
}
function looseCounts(book, sides) {
  const quantities = X.quantities(book);
  const answers = sides.map(
    (s) => new Map((s.scope.saved?.counts ?? []).map((c) => [c.itemId, c.quantity])),
  );
  return coverage(
    S.loose(book).map((o) => [
      quantities.get(o.id) ?? 1,
      ...answers.map((m) => m.get(o.id) ?? null),
    ]),
  );
}

export function cartons(figures, caution = false) {
  const plans = new Set(figures.map(([p]) => p).filter((p) => p !== null));
  if (plans.size > 1) return "differentPlans";
  if (figures.some(([p, q]) => p !== null && q !== null && p !== q)) return "differentCounts";
  if (figures.some(([p]) => p === null)) return "missingPlan";
  if (figures.some(([, q]) => q === null)) return "missingQuote";
  return caution ? "checkSource" : "sameCounts";
}

export function pairs(prices) {
  return [
    [0, 1],
    [0, 2],
    [1, 2],
  ].map(([i, j]) => {
    const difference = Bids.difference(prices[i], prices[j]);
    const first = letters[i],
      second = letters[j];
    const flip = !difference.reverses
      ? null
      : difference.quoted < 0
        ? second + first
        : first + second;
    return { i, j, key: first + second, difference, flip };
  });
}

function notices(book, providers, sides, now) {
  const chosen = sides.map((s) => s.id);
  const related = book.offers.filter(
    (o) => !chosen.includes(o.id) && chosen.some((id) => providers.common(id, o.id)),
  );
  const entries = [];
  for (const offer of [...sides.map((s) => s.offer), ...related]) {
    const alert = E.handoff(book, offer, now).alert;
    if (!alert) continue;
    const prior = entries.find(
      (n) =>
        n.alert.offerId === alert.offerId &&
        n.alert.subject === alert.subject &&
        n.alert.checkId === alert.checkId &&
        n.alert.rank === alert.rank,
    );
    const letter = letters[chosen.indexOf(offer.id)];
    if (prior) {
      if (letter) prior.letters.push(letter);
      continue;
    }
    entries.push({
      alert,
      letters: letter ? [letter] : [],
      number: book.offers.indexOf(offer) + 1,
    });
  }
  return entries.sort((a, b) => a.alert.rank - b.alert.rank);
}

export function review(book, choice, now = new Date()) {
  if (!current(book, choice)) return null;
  const providers = Bids.providers(book);
  const sides = choice.ids.map((id, i) => {
    const index = book.offers.findIndex((o) => o.id === id);
    const side = Decide.side(book, letters[i], index, providers, now);
    const reason = Bids.omission[side.omission];
    const watch = side.prompts
      .filter(
        (p) =>
          p.kind === "payment" ||
          (p.kind === "document" && p.detail !== reason && side.omission !== "blanks"),
      )
      .map((p) => p.detail);
    if (reason) watch.push(`Outside the count · ${reason}`);
    const receipt = E.receipts(book, id).warning;
    if (receipt) watch.push(receipt);
    return { ...side, watch };
  });
  const matches = pairs(sides.map((s) => s.price)).map((p) => {
    const a = choice.ids[p.i],
      b = choice.ids[p.j];
    return { ...p, pair: { a, b }, common: providers.common(a, b) };
  });
  const applicable = providers.groups.filter((group) =>
    choice.ids.some((id) => group.has(id)),
  ).length;
  const numbered = S.boxes(book);
  return {
    sides,
    matches,
    applicable,
    selection: choice,
    notices: notices(book, providers, sides, now),
    loose: looseCounts(book, sides),
    cartons: cartons(
      sides.map((s) => [s.scope.planned, s.scope.quoted]),
      sides.some((s) => s.scope.planned !== null && s.scope.planned < numbered),
    ),
  };
}
