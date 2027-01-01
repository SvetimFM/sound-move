// A private reading view. Only the selected public business fields,
// recorded money, dates and counts belong here. Open the records for notes.

import * as Bids from "./bids.mjs";
import * as E from "./engine.mjs";
import * as B from "./payment.mjs";
import * as R from "./records.mjs";
import * as S from "./scope.mjs";
import * as Three from "./three.mjs";
import * as U from "./ui.mjs";

const { html, button } = U;

const boxes = {
  differentPlans: "The planned box counts differ. Ask all three to price the same load.",
  differentCounts: "At least one quoted box count differs from the plan.",
  missingPlan: "Confirm one planned box count for all three.",
  missingQuote: "At least one offer is missing its box count.",
  checkSource: "Check the plan against your numbered boxes before relying on these counts.",
  sameCounts: "The recorded box counts match the same plan.",
};

function findings(book, list) {
  if (!list.length) return null;
  const items = (entries) =>
    html`<ul>${entries.map(
      ({ alert, letters, number }) => html`<li>
   <strong>${letters.length ? letters.join(" and ") : `Possibly related · #${number}`}</strong> · ${alert.summary}
   <div>${B.concernButton(book, alert)}</div></li>`,
    )}</ul>`;
  const other = list.length - 3;
  return html`<section class="three-stop"><h3>Check before paying or handing over your things</h3>
    ${items(list.slice(0, 3))}
    ${other > 0 ? html`<details><summary>${other} more ${other === 1 ? "record" : "records"} to check</summary>${items(list.slice(3))}</details>` : null}
    <p class="caption">Contact the office independently. A finding belongs to its original record.</p></section>`;
}

function chooser(book, sides) {
  if (book.offers.length === 3) return null;
  return html`<details id="three-options"><summary>Change offers</summary>
    <p class="caption">Choose a different version for any letter. This won’t change your plan.</p>
    <div class="three-select">${sides.map((s) => {
      const options = Object.fromEntries(
        book.offers
          .filter((o) => !sides.some((row) => row.id === o.id && row.id !== s.id))
          .map((o) => [o.id, E.offerReference(book, o)]),
      );
      return U.select(`three${s.letter}`, `Offer ${s.letter}`, s.id, options);
    })}</div>
    </details><p id="three-status" role="status" class="sr"></p>`;
}

function matrix(sides, contents) {
  return html`<dl class="three-grid">${sides.map((s) => html`<div><dt>${s.label}</dt><dd>${contents(s)}</dd></div>`)}</dl>`;
}

function identity(book, s) {
  const t = s.offer.terms;
  const carrier = t.carrier
    ? `${t.role === "carrier" && E.secondParty(t) ? "Also names" : "Named carrier"} · ${t.carrier}`
    : t.role === "carrier"
      ? null
      : "Carrier not named";
  return html`<p class="caption">${E.OFFER[s.offer.kind]}${book.selected === s.id ? " · In plan" : null}</p>
   <p class="three-name">${t.vendor}</p>
   <p>${E.ROLE[t.role]}${t.identifier ? ` · ${t.identifier}` : null}</p>
   ${carrier ? html`<p>${carrier}</p>` : null}
   ${s.handoff.parties.map((party, i) => html`<p class="caption">${i ? "Carrier check" : "Company check"} · ${party.label}</p>`)}
   ${s.watch.map((line) => html`<p class="concern">${line}</p>`)}
   ${button("threeOriginal", `Open ${s.letter} · offer #${s.number}`, "link", "arrow", s.id)}`;
}

function parties(book, r) {
  const { sides, applicable, matches } = r;
  return html`<section><h3>Who takes custody?</h3>
   ${matrix(sides, (s) => identity(book, s))}
   <p><strong>${applicable} apparent ${applicable === 1 ? "provider" : "providers"} with a written total</strong> among these three.</p>
   ${matches.filter((p) => p.common).map(({ i, j, common }) => html`<p class="concern">${sides[i].letter} and ${sides[j].letter} · ${Bids.overlap[common]}</p>`)}
   <p class="caption">Check each role, registration and payee independently. Overlapping names and paperwork can affect this count.</p>
   </section>`;
}

function price(s) {
  const t = s.offer.terms,
    scope = s.scope;
  const solo = scope.priced.length === 1 ? R.SERVICE[scope.priced[0].service] : "Extras";
  const excluded = scope.services.filter((row) => row.term?.treatment === "excluded");
  const uncertain = scope.services.filter((row) => row.open && row.term?.treatment !== "excluded");
  function gap(rows, title) {
    const names = rows
      .slice(0, 2)
      .map((row) => R.SERVICE[row.service])
      .join(", ");
    return rows.length
      ? html`<p class="three-gap">${rows.length} ${title} · ${names}${rows.length > 2 ? ` and ${rows.length - 2} more` : null}</p>`
      : null;
  }
  return html`<p class="caption">${E.PRICE[t.quoteType]}</p>
   <p>Quote · ${E.priceText(t.total)}</p>
   <p>${solo} · ${scope.additions}</p>
   <p class="three-total"><span class="sr">Known subtotal · </span>${scope.subtotal}</p>
   <p class="caption">Deposit requested · ${E.priceText(t.deposit)}</p>
   ${gap(excluded, "excluded")}
   ${gap(uncertain, "unpriced or unclear")}
   ${!scope.services.length ? html`<p class="three-gap">${s.serviceStatus}</p>` : null}
   ${scope.oldTerms.length ? html`<p class="three-gap">Some service terms are outside the subtotal.</p>` : null}`;
}
function reversal({ flip, difference }) {
  if (!flip) return null;
  const [low, other] = flip;
  const [a, b] = difference.known.map(Math.abs);
  const gap = Bids.range(Math.min(a, b), Math.max(a, b));
  return html`<p class="three-flip"><strong>${low} quotes ${E.dollars(Math.abs(difference.quoted))} less than ${other}.</strong>
   With the listed extras, ${low}’s subtotal is ${gap} higher.</p>`;
}

function load(r) {
  const { sides, loose, cartons } = r;
  const total = loose.same + loose.different + loose.unchecked;
  const services = sides[0].scope.services;
  const removed = sides.some((s) => s.scope.oldTerms.length);
  const when = (w) => E.when(w?.earliestOn, w?.latestOn);
  const clashes = sides.filter((s) => s.access.length).map((s) => s.letter);
  return html`<section>
    <h3>What’s covered?</h3>
    ${
      total
        ? html`<p><strong>Loose item lines matching all three · ${loose.same} of ${total}.</strong>
        Different on at least one · ${loose.different}. Still unchecked · ${loose.unchecked}.</p>`
        : html`<p>No loose items to compare yet.</p>`
    }
    <p>${boxes[cartons]}</p>
    <details><summary>Item and box counts</summary>
     ${matrix(sides, (s) => html`<p>${s.counts}</p><p>Boxes · ${s.boxes}</p>`)}
     <p class="caption">A recorded zero means omitted. A difference takes priority over a missing answer. These counts don’t establish weight, volume or price.</p>
    </details>
    ${
      services.length || removed
        ? html`<details><summary>Services and exclusions</summary>
     ${services.map((v, i) => html`<h4>${R.SERVICE[v.service]}</h4>${matrix(sides, (s) => s.scope.services[i].summary)}`)}
     ${
       removed
         ? html`<h4>Outside your current needs and subtotal</h4>
      ${matrix(sides, (s) => s.scope.oldTerms.map((t) => R.SERVICE[t.service]).join(", ") || "None recorded")}`
         : null
     }
    </details>`
        : null
    }
    ${clashes.length ? html`<p class="concern">Check booked access against the full dates on ${clashes.join(", ")}.</p>` : null}
    <details><summary>Pickup and delivery windows</summary>
      ${matrix(
        sides,
        (
          s,
        ) => html`<p>Pickup · ${when(s.offer.terms.pickup)}</p><p>Delivery · ${when(s.offer.terms.delivery)}</p>
        ${s.access.length ? html`<p class="concern">Check access for the full window.</p>` : null}`,
      )}
    </details>
    </section>`;
}
export function panel(book, choice = Three.start(book), parent = null) {
  const r = Three.review(book, choice);
  if (!r) throw new Error("The offers changed. Reopen the comparison from Movers.");
  const selected = E.chosen(book);
  const note = selected
    ? `Offer #${book.offers.indexOf(selected) + 1} stays in your plan.`
    : "No offer selected for planning.";
  return {
    title: "Compare three offers",
    temporary: true,
    trio: { choice, parent },
    returnPair: parent,
    update: `Comparison updated. ${r.sides.map((s) => s.label).join(", ")}. ${r.notices.length ? `Check the warning above. ${r.notices[0].alert.summary}` : "Review the roles and prices below."}`,
    body: html`<div class="three-review">
     ${findings(book, r.notices)}
     <p class="caption">Showing 3 of ${book.offers.length}. ${note}</p>
     ${chooser(book, r.sides)}
     ${parties(book, r)}
     <section>
     <h3>Subtotals for known work</h3>
     ${r.matches.map(reversal)}
     ${matrix(r.sides, price)}
     <p class="caption">${S.method} Ask if the extras are already included.</p>
     </section>
     ${load(r)}
     <section><h3>Read two offers in detail</h3>
     <p>Check the differences and draft questions for one mover.</p>
     <div class="actions">${r.matches.map(({ key, i, j }) => button("threePair", html`${r.sides[i].letter} and ${r.sides[j].letter}<span class="sr"> · Compare offers #${r.sides[i].number} and #${r.sides[j].number}</span>`, "outline", "movers", key))}</div>
     ${button("threeTop", "Back to the three offers", "link", "up")}
     </section></div>`,
  };
}

// Bind actions to the comparison that generated them, including a pair
// opened from a trio. A later sheet can reuse the same letters and IDs.
export class Controls {
  #hosts = new WeakMap();
  #issued = new WeakMap();

  release(host) {
    this.#hosts.delete(host);
  }

  attach(host, book, view) {
    this.release(host);
    const chosen = view?.trio || view?.returnTrio;
    if (!book || book.offers.length < 3 || (!chosen && view && !view.bidChoice)) return;
    const selector = chosen
      ? "button[data-act],select"
      : view
        ? 'button[data-act="threeAdd"]'
        : 'button[data-act="threeStart"]';
    const stamp = {};
    this.#hosts.set(host, { stamp, book, view });
    for (const el of host.querySelectorAll(selector)) {
      const { act, id, extra } = el.dataset;
      this.#issued.set(el, { stamp, act, id, extra, name: el.name });
    }
  }

  issued(element) {
    return this.#issued.has(element);
  }
  guards(button, view) {
    return this.#issued.has(button) || !!view?.trio || button.dataset.act?.startsWith("three");
  }

  current(host, book, view, el) {
    const owner = this.#hosts.get(host),
      saved = this.#issued.get(el);
    const group = view?.trio ?? view?.returnTrio;
    return (
      !!owner &&
      !!saved &&
      owner.stamp === saved.stamp &&
      owner.book === book &&
      owner.view === view &&
      (!group || Three.current(book, group.choice)) &&
      saved.act === el.dataset.act &&
      saved.id === el.dataset.id &&
      saved.extra === el.dataset.extra &&
      saved.name === el.name &&
      host.contains(el) &&
      !el.closest?.("details:not([open])")
    );
  }
}
