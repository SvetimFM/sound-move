import * as Bids from "./bids.mjs";
import * as E from "./engine.mjs";
import * as M from "./measure.mjs";
import * as X from "./planning.mjs";
import * as S from "./scope.mjs";

export function initial(ids, plan, providers) {
  const first = plan ?? ids[0];
  const others = ids.filter((id) => id !== first);
  const separate = others.filter((id) => !providers.common(first, id));
  const second = separate.find((id) => !providers.outside.has(id)) ?? separate[0] ?? others[0];
  return [first, second];
}
export function start(book) {
  if (book.offers.length < 2) return null;
  const [a, b] = initial(
    book.offers.map((o) => o.id),
    E.chosen(book)?.id,
    Bids.providers(book),
  );
  return { a, b };
}

function reservations(book, t) {
  const messages = [];
  if (t.pickup && t.delivery && t.delivery.latestOn < t.pickup.earliestOn)
    messages.push("Delivery ends before pickup starts. Confirm both dates.");
  for (const row of E.reservations(book)) {
    const w = row.kind.endsWith("_origin")
      ? t.pickup
      : row.kind.endsWith("_destination")
        ? t.delivery
        : null;
    if (w && (w.earliestOn < row.startOn || w.latestOn > row.endOn))
      messages.push(
        `${row.label} covers ${E.when(row.startOn, row.endOn)}. Confirm access for ${E.when(w.earliestOn, w.latestOn)}.`,
      );
  }
  return messages;
}

function counts(s) {
  const missed = s.differences.filter((d) => d.count === 0).length,
    short = s.differences.filter((d) => d.count > 0 && d.count < d.expected).length,
    high = s.differences.length - missed - short,
    total = s.differences.length + s.matched + s.unchecked.length;
  if (!total && !s.excluded) return "No loose items to check yet";
  const parts = [`${s.matched} of ${total} match`];
  for (const [amount, label] of [
    [missed, "omitted"],
    [short, "short"],
    [high, "above list"],
    [s.unchecked.length, "unchecked"],
    [s.excluded, "outside list"],
  ])
    if (amount) parts.push(`${amount} ${label}`);
  return parts.join(" · ");
}
function serviceStatus(s) {
  if (!s.required) return "Check which services you need";
  if (!s.services.length) return "No services selected";
  const excluded = s.services.filter((row) => row.term?.treatment === "excluded").length;
  return `${excluded} excluded · ${s.services.filter((row) => row.open).length - excluded} unpriced or unclear`;
}

const priority = [
  "dispute",
  "related",
  "payment",
  "document",
  "identity",
  "amount",
  "access",
  "work",
  "price",
  "protection",
  "schedule",
  "verify",
];

export function side(book, letter, index, providers, now) {
  const offer = book.offers[index],
    source = offer.id,
    number = index + 1,
    label = `${letter} · #${number}`,
    t = offer.terms;
  const scope = S.review(book, offer),
    handoff = E.versionCheck(book, offer, now),
    access = reservations(book, t);
  const omission = providers.outside.get(source) ?? null;
  const prompts = [],
    add = (kind, detail, question) =>
      prompts.push({ kind, disputed: kind === "dispute", source, label, detail, question });
  // Questions only use the amounts for this offer. No name, inventory
  // label, competing offer, notes or call history goes into the draft.
  const verify =
    "Which office issued this offer, who takes custody and what legal name must be on the receipt?";
  for (const issue of handoff.concerns) add("dispute", issue, verify);
  if (t.deposit && t.total && t.deposit.amountCents > t.total.amountCents)
    add(
      "payment",
      "The deposit exceeds the quoted total. Check both figures before paying.",
      "Why is the deposit larger than the total and which amount is correct?",
    );
  if (t.cashOnly)
    add(
      "payment",
      "Confirm the cash-only request independently.",
      "What other payment methods do you accept and how will I get a receipt?",
    );
  if (t.blankFields)
    add(
      "document",
      "Resolve blank fields before signing.",
      "Please send a complete copy and explain any blanks.",
    );
  if (omission === "reference" || omission === "proposed")
    add(
      "document",
      Bids.omission[omission],
      "Which version is current and what has changed from the earlier paperwork?",
    );
  if (
    t.role === "unknown" ||
    (t.role !== "carrier" && !t.carrier) ||
    (t.role === "carrier" && E.secondParty(t))
  )
    add(
      "identity",
      "Clarify who takes custody and check each legal name.",
      "Who is arranging this move and which company will transport my belongings?",
    );
  if (handoff.gaps.length && !handoff.concerns.length)
    add(
      "identity",
      "Check the registration, authority and payee through an independently listed office.",
      "Please confirm each company’s role, legal name, registration and the name of the payee.",
    );
  if (!t.written || !t.surveyed || !scope.price.base)
    add(
      "amount",
      "Confirm the survey and written amount.",
      "Please send a complete written estimate based on a survey, including the item list and total price.",
    );
  if (access.length)
    add(
      "access",
      access[0],
      "Could you confirm pickup and delivery appointments and any charges for changing them?",
    );
  if (scope.price.extras)
    add(
      "price",
      `Confirm the separate charges of ${scope.additions}.`,
      `Is ${scope.additions} in separate charges already part of your total? Please send the full price.`,
    );
  const noInventory = !S.loose(book).length && scope.planned === null;
  if (
    noInventory ||
    !scope.saved ||
    scope.differences.length ||
    scope.unchecked.length ||
    scope.excluded ||
    scope.planned !== scope.quoted
  )
    add(
      "work",
      "Check the item list and carton count.",
      "Please confirm the current item and carton counts and any charges for changes.",
    );
  if (!scope.required || scope.services.some((row) => row.open) || scope.oldTerms.length)
    add(
      "work",
      "Check services, exclusions and unpriced work.",
      "Which services are included or excluded and what are the remaining charges?",
    );
  if (["hourly", "nonbinding", "unknown"].includes(t.quoteType))
    add(
      "price",
      "The price may change.",
      "What determines the final charge and how will we agree to any increase before work?",
    );
  if (t.deposit?.amountCents !== 0 || !t.cancellationOn)
    add(
      "price",
      "Confirm deposit, refunds and cancellation.",
      "How much is required up front, how is it credited and what are the cancellation deadlines and fees?",
    );
  if (t.valuation !== "full_value")
    add(
      "protection",
      "Check protection for loss and damage.",
      "Which valuation options, limits, exclusions and claims procedures apply?",
    );
  if (!t.pickup || !t.delivery)
    add(
      "schedule",
      "Confirm pickup and delivery dates.",
      "What are the earliest and latest dates for pickup and delivery?",
    );
  if (!prompts.length) add("verify", "Reconfirm crew and payee before handoff.", verify);
  const questions = [...new Set(prompts.map((p) => p.question))].slice(0, 3);
  const cost = scope.price.base === null ? "" : ` showing ${E.dollars(scope.price.base)}`;
  const draft = `Hello, could you confirm these points in writing for the moving offer${cost}?\n\n${questions.map((q) => `• ${q}`).join("\n")}\n\nThank you.`;
  const boxes = `${scope.quoted ?? "?"} quoted · ${scope.planned ?? "?"} planned`;
  return {
    offer,
    id: source,
    number,
    letter,
    label,
    omission,
    scope,
    handoff,
    access,
    prompts,
    questions,
    draft,
    boxes,
    counts: counts(scope),
    serviceStatus: serviceStatus(scope),
    price: scope.price,
  };
}

function earlier(book, selection) {
  const records = new Map(book.offers.map((o) => [o.id, o])),
    seen = new Set();
  for (const start of [selection.a, selection.b]) {
    let step = start;
    while (step && !seen.has(step) && records.has(step)) {
      seen.add(step);
      step = records.get(step).baselineId;
    }
  }
  return seen;
}

function featured(prompts) {
  const ordered = prompts.sort((a, b) => priority.indexOf(a.kind) - priority.indexOf(b.kind));
  const next = [];
  for (const disputed of [true, false]) {
    const seen = new Set(),
      available = ordered.filter((row) => row.disputed === disputed);
    for (const row of available) {
      if (!seen.has(row.source)) next.push(row);
      seen.add(row.source);
    }
    for (const row of available) if (next.length < 3 && !next.includes(row)) next.push(row);
    if (next.length >= 3) break;
  }
  return next.slice(0, 3);
}

export function pair(book, selection, now = new Date()) {
  const left = book.offers.findIndex((o) => o.id === selection?.a),
    right = book.offers.findIndex((o) => o.id === selection?.b);
  if (left < 0 || right < 0 || left === right)
    throw new Error("Choose two different offers that are still in this move.");
  const providers = Bids.providers(book),
    a = side(book, "A", left, providers, now),
    b = side(book, "B", right, providers, now);
  const common = providers.common(a.id, b.id);
  const difference = Bids.difference(a.price, b.price);
  const changes = [
    ...E.differences(a.offer.terms, b.offer.terms),
    ...M.changes(book, a.offer, b.offer),
  ];
  const map = (s) => new Map((s.scope.saved?.counts ?? []).map((c) => [c.itemId, c.quantity]));
  const one = map(a),
    two = map(b),
    quantities = X.quantities(book);
  const lines = S.loose(book)
    .filter((p) => one.get(p.id) !== two.get(p.id))
    .map((piece) => ({
      piece,
      a: one.get(piece.id) ?? null,
      b: two.get(piece.id) ?? null,
      expected: quantities.get(piece.id) ?? 1,
    }));
  const ancestors = earlier(book, selection);
  const related = [];
  for (const [index, record] of book.offers.entries()) {
    if (index === left || index === right) continue;
    if (!providers.common(a.id, record.id) && !providers.common(b.id, record.id)) continue;
    const title = ancestors.has(record.id) ? "Earlier" : "Possibly related";
    for (const detail of E.versionCheck(book, record, now).concerns)
      related.push({
        kind: "related",
        disputed: true,
        source: record.id,
        label: `${title} · #${index + 1}`,
        detail,
      });
  }
  const next = featured([...a.prompts, ...b.prompts, ...related]);
  return {
    selection: { a: a.id, b: b.id },
    a,
    b,
    common,
    providers,
    difference,
    changes,
    lines,
    related,
    next,
    disputed: next[0]?.disputed === true,
  };
}

export function preview(book, selection, id, now = new Date()) {
  const result = pair(book, selection, now),
    side = [result.a, result.b].find((s) => s.id === id);
  if (!side) throw new Error("Choose one of the two offers.");
  // Freeze the reading even if caller code mutates an object in place.
  // Check session-only findings too. Reopening a file invalidates matches.
  const snapshot = JSON.stringify(book);
  const calls = (r) => JSON.stringify([r.a.handoff, r.b.handoff, r.related]);
  const facts = calls(result);
  return {
    id,
    label: side.label,
    text: side.draft,
    disputed: result.disputed,
    verifyDraft(current, when = new Date()) {
      if (
        current !== book ||
        JSON.stringify(current) !== snapshot ||
        selection.a !== result.a.id ||
        selection.b !== result.b.id ||
        calls(pair(current, result.selection, when)) !== facts
      )
        throw new Error("The move or check changed. Review the two offers again before sharing.");
    },
  };
}
