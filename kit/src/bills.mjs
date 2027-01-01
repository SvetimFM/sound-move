import * as G from "./cautions.mjs";
import * as E from "./engine.mjs";
import * as M from "./measure.mjs";
import * as S from "./scope.mjs";
import * as U from "./ui.mjs";

const { html, button, link, datalist, warning } = U;
const { dollars } = E;
const keys = ["bill", "credit", "requested"];
const reason = (key) => G.BILL_BLOCKS.find((r) => r.key === key);
const block = (key) => html`<h3>${reason(key).name}</h3><p>${reason(key).action}</p>`;

export function compare(input, linked = null) {
  const [bill, credit, requested] = keys.map((k) => E.readUSD(input[k])?.amountCents ?? null);
  const net = bill !== null && credit !== null ? bill - credit : null;
  const difference = net !== null && net >= 0 && requested !== null ? requested - net : null;
  const creditDifference = linked !== null && credit !== null ? credit - linked : null;
  let entry = "consistent";
  if (bill === null || credit === null || requested === null) entry = "incomplete";
  else if (net < 0) entry = "over";
  else if (bill === 0) entry = "zero";
  else if (credit !== (linked ?? 0)) entry = "credits";
  else if (difference > 0) entry = "above";
  return { bill, credit, requested, linked, net, difference, creditDifference, entry };
}

// No rounding assumption. Keep both neighboring cents for fractional results.
export function interval(estimate, gross) {
  if ([estimate, gross].some((v) => !Number.isSafeInteger(v) || v < 1 || v > 999999999))
    return null;
  const scaled = estimate * 11;
  const low = Math.floor(scaled / 10),
    high = Math.ceil(scaled / 10);
  const comparison =
    gross > high ? "more" : gross < low ? "less" : low === high ? "same" : "rounding";
  return { low, high, comparison };
}

export function obstacle(b, now = new Date()) {
  if (!E.withMover(b)) return "service";
  if (!["washington", "interstate"].includes(E.route(b.profile).key)) return "route";
  if (b.stage !== "delivery") return "stage";
  const o = E.chosen(b),
    t = o?.terms;
  if (
    o?.kind !== "agreed" ||
    !t.written ||
    !t.total ||
    t.total.currency !== "USD" ||
    t.total.amountCents <= 0
  )
    return "agreement";
  if (t.quoteType !== "nonbinding") return "pricing";
  if (t.blankFields || t.cashOnly || (t.deposit?.amountCents ?? 0) > t.total.amountCents)
    return "paper";
  const check = E.handoff(b, o, now);
  if (t.role !== "carrier" || E.secondParty(t) || check.concerns.length || check.gaps.length)
    return "company";
  if (o.baselineId) {
    const earlier = E.byId(b.offers, o.baselineId);
    if (
      !earlier ||
      earlier.baselineId ||
      earlier.kind !== "estimate" ||
      Object.keys(t).some((k) => JSON.stringify(t[k]) !== JSON.stringify(earlier.terms[k]))
    )
      return "revision";
  }
  if (
    b.offers.some(
      (r) =>
        r.id !== o.id &&
        r.id !== o.baselineId &&
        (r.baselineId === o.id || E.same(r.terms.vendor, t.vendor)),
    )
  )
    return "revision";
  const load = E.cargo(b);
  if (
    load.partialPickup ||
    load.missing ||
    load.damaged ||
    load.held ||
    load.separateConflicts ||
    (load.received && load.unchecked)
  )
    return "cargo";
  const scope = S.review(b, o);
  if (
    (scope.saved && scope.unchecked.length) ||
    scope.differences.length ||
    scope.excluded ||
    scope.quoted !== scope.planned ||
    scope.services.some(
      (row) =>
        row.term?.treatment !== "included" || ["additional_stop", "storage"].includes(row.service),
    ) ||
    scope.saved?.terms.some((row) => row.treatment !== "included")
  )
    return "scope";
  const chain = E.chain(b, o.id);
  if (
    b.entries.some(
      (r) => r.kind === "extra_requested" && chain.has(r.offerId) && M.measurement(b, r.id),
    )
  )
    return "scope";
  return null;
}

function checks(r) {
  const list = [];
  if (r.entry === "incomplete")
    list.push("Ask for all three figures in writing. Unknown amounts stay blank.");
  if (r.net !== null && r.net < 0)
    list.push("The credits exceed this bill. Ask which charges and refunds they cover.");
  if (r.bill === 0) list.push("Recheck the zero total before using this bill.");
  if (r.creditDifference)
    list.push(
      `The credit is ${dollars(Math.abs(r.creditDifference))} ${r.creditDifference > 0 ? "higher" : "lower"} than linked payments after refunds. Check each receipt.`,
    );
  else if (r.linked === null && r.credit > 0)
    list.push(
      "There are no linked receipts to compare with that credit. Reconcile each payment and refund first.",
    );
  if (r.difference !== null)
    list.push(
      r.difference === 0
        ? "The request matches the subtraction. Verify the charges and payee separately."
        : r.difference > 0
          ? `They’re asking for ${dollars(r.difference)} more than the bill less credits. Ask what is missing from the invoice.`
          : `They’re asking for ${dollars(-r.difference)} less than the bill less credits. Ask what will be billed later.`,
    );
  return list;
}

export function readBack(r) {
  const lines = ["Could you check these figures with me?"];
  if (r.bill !== null) lines.push(`Full bill before payments · ${dollars(r.bill)}.`);
  if (r.credit !== null) lines.push(`Credits shown · ${dollars(r.credit)}.`);
  if (r.requested !== null) lines.push(`Payment requested now · ${dollars(r.requested)}.`);
  lines.push(
    "Please send the itemized charges, receipts credited, the basis for any change and the timing of any later bill. This is a request for information only.",
  );
  return lines.join(" ");
}

function example({ low, high, comparison }, gross) {
  const value = low === high ? dollars(low) : `Between ${dollars(low)} and ${dollars(high)}`;
  let text;
  if (comparison === "rounding")
    text = "The bill is within the rounding interval. Confirm how cents are handled.";
  else if (comparison === "same") text = "The full bill equals this reference.";
  else if (low === high)
    text = `The full bill is ${dollars(Math.abs(gross - low))} ${comparison === "more" ? "above" : "below"} this reference.`;
  else
    text = `The full bill is ${comparison === "more" ? "above" : "below"} this interval. Confirm how cents are handled.`;
  return html`<p>${G.LINES.release}</p>${datalist([["110% arithmetic", value]])}<p>${text}</p>${warning(G.LINES.releaseLimit)}`;
}

const values = (fd) => Object.fromEntries(keys.map((k) => [k, String(fd.get(k) ?? "").trim()]));
const field = (k, title) =>
  html`<label class="field"><span>${title}</span><input type="text" name="${k}" inputmode="decimal" placeholder="USD"></label>`;
const capture = (b, now) => ({
  offer: E.chosen(b)?.id,
  terms: E.chosen(b)?.terms,
  balance: E.balance(b),
  route: E.route(b.profile).key,
  states: [b.profile.fromState, b.profile.toState],
  stage: b.stage,
  status: obstacle(b, now),
  ids: [
    ...b.checks,
    ...b.items,
    ...b.conditions,
    ...(b.separate ?? []),
    ...b.offers,
    ...b.entries,
    ...Object.values(b.worksheets ?? {}).flat(),
  ].map((r) => r.id),
});
const same = (b, original, snapshot, now) =>
  b === original && JSON.stringify(capture(b, now)) === snapshot;

export function sheet(b, now = new Date()) {
  const snapshot = JSON.stringify(capture(b, now));
  const route = E.route(b.profile);
  const wa = route.key === "washington";
  const routeNote = wa ? G.LINES.wa : route.key === "interstate" ? G.LINES.federal : null;
  const obstacleKey = obstacle(b, now);
  const o = E.chosen(b);
  const balance = E.balance(b);
  const ledger = E.receipts(b);
  const linked = ledger.included ? ledger.linkedCents : null;
  let checked = null;
  return {
    title: "Check a bill",
    temporary: true,
    label: "Check figures",
    body: html`<p>${G.LINES.receipt}</p>
     ${ledger.warning ? warning(ledger.warning) : null}
     ${field("bill", "Full bill before payments")}
     ${field("credit", "Credits shown on the bill")}
     ${field("requested", "Payment requested now")}
     <p class="caption">${G.LINES.receiptLimit}</p>
     <div id="bill-result" tabindex="-1"></div>
     ${obstacleKey ? block(obstacleKey) : null}
     ${routeNote ? html`<p>${routeNote}</p>${link(wa ? "localEstimate" : "federalEstimate", "Official estimate guidance")}` : null}
     <p>${G.LINES.ask}</p>
     <div class="actions">${button("paymentHelp", "Payment help", "link", "money")}${button("contacts", "Mover help", "link", "help")}</div>`,
    reset() {
      checked = null;
    },
    bill(fd, current = b, time = new Date()) {
      checked = null;
      if (!same(current, b, snapshot, time)) return block("stale");
      const input = values(fd);
      if (!Object.values(input).some(Boolean))
        throw new Error("Enter at least one figure from the bill.");
      const r = compare(input, linked);
      const rows = [];
      if (r.net !== null)
        rows.push([
          r.net < 0 ? "Credits exceed full bill" : "Full bill less stated credits",
          dollars(Math.abs(r.net)),
        ]);
      if (linked !== null) rows.push(["Linked payments, net", dollars(linked)]);
      const ready = !obstacleKey && r.entry === "consistent";
      if (ready) checked = input;
      return html`<h3>Your figures</h3>
     ${rows.length ? datalist(rows) : null}
     ${balance.otherCount ? html`<p>${balance.otherCount} other payments or refunds left out.</p>` : null}
     ${checks(r).map((v) => html`<p>${v}</p>`)}
     <details><summary>Read back to the office</summary><p>${readBack(r)}</p></details>
     ${
       ready
         ? html`<h3>Release at delivery</h3><p>${routeNote}</p>
       ${datalist([
         ["Carrier", o.terms.vendor],
         ["Nonbinding estimate", E.priceText(o.terms.total)],
       ])}
       ${U.group(
         "Only check what you can confirm",
         html`
         ${G.BILL_QUESTIONS.map((q) => U.check(`confirm-${q.key}`, html`<strong>${q.name}</strong> ${q.action}`, false))}
       `,
       )}
       <div id="bill-example" role="status" aria-live="polite"></div>`
         : null
     }`;
    },
    example(fd, current = b, time = new Date()) {
      if (
        !checked ||
        !same(current, b, snapshot, time) ||
        keys.some((k) => values(fd)[k] !== checked[k])
      )
        return block("stale");
      if (!G.BILL_QUESTIONS.every((q) => fd.has(`confirm-${q.key}`))) return html``;
      const r = compare(checked, linked);
      const band = interval(balance.reference, r.bill);
      return band ? example(band, r.bill) : block("stale");
    },
  };
}
