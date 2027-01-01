import * as Match from "./countreview.mjs";
import * as E from "./engine.mjs";
import * as X from "./planning.mjs";
import * as R from "./records.mjs";
import * as S from "./scope.mjs";
import * as U from "./ui.mjs";

const { html, button, group, pair, input, select, check, money, warning, datalist } = U;
const read = (fd, key) => String(fd.get(key) ?? "").trim();
const count = (fd, key, name, max = 100000) => R.readNumber(read(fd, key), name, max, true);
const whole = (key, label, value, options = {}) =>
  input(key, label, value, { mode: "numeric", max: 6, ...options });
const hint = (text) => html`<p class="caption">${text}</p>`;
const answers = { "": "Still checking", yes: "Yes", no: "No" };

function endFields(key, label, c) {
  const value = c ?? S.emptyAccess();
  return group(
    label,
    html`
    ${pair(whole(`${key}Stairs`, "Flights of stairs", value.stairs), select(`${key}Elevator`, "Elevator needed?", value.elevator === null ? "" : value.elevator ? "yes" : "no", answers))}
    ${pair(whole(`${key}Carry`, "Curb to door (ft)", value.carryFeet), select(`${key}Truck`, "Truck access", value.truck, R.TRUCK))}`,
  );
}
function readEnd(data, key) {
  const answer = read(data, `${key}Elevator`);
  const truck = read(data, `${key}Truck`) || "unknown";
  if (!Object.hasOwn(answers, answer)) throw new Error("Check the elevator answer.");
  return {
    stairs: count(data, `${key}Stairs`, "Flights", 200),
    elevator: answer === "" ? null : answer === "yes",
    carryFeet: count(data, `${key}Carry`, "Feet"),
    truck,
  };
}
export function access(b) {
  const old = S.needs(b);
  return {
    title: E.withMover(b) ? "What should every bid cover?" : "Access at both homes",
    label: E.withMover(b) ? "Use for all offers" : "Save access needs",
    body: html`<p>Count only stairs where someone will carry things. Leave unknowns blank. Skip street addresses, names of buildings and access codes.</p>
    ${endFields("origin", "At pickup", old?.origin)}
    ${endFields("destination", "At delivery", old?.destination)}
    ${group(
      "Services to check",
      html`${hint("People using stairs, an elevator, curb space away from the door or a restricted driveway should ask about related fees. Homer includes these topics automatically. Add anything else you want to check.")}
      ${Object.entries(R.SERVICE).map(([key, name]) => check(`need-${key}`, name, old?.services.includes(key)))}`,
    )}
    ${hint(E.withMover(b) ? "Changes update every comparison. Earlier answers for services you remove stay visible outside the subtotal." : "Ask each building about access, paperwork and times. Keep elevator dates separately on the timeline.")}`,
    apply(n, fd) {
      const services = Object.keys(R.SERVICE).filter((k) => fd.has(`need-${k}`));
      R.use(n).needs = [
        E.make({
          origin: readEnd(fd, "origin"),
          destination: readEnd(fd, "destination"),
          services,
        }),
      ];
      return {
        page: "movers",
        anchor: "needs",
        message: "Access and services updated for all bids.",
      };
    },
  };
}

export function accessSummary(b) {
  const req = S.needs(b),
    topics = S.topics(req);
  return html`<section id="needs" tabindex="-1" class="needs">
    ${U.section("One list for every bid", button("access", req ? "Edit needs" : "Set needs", "outline small", "edit"))}
    ${
      !req
        ? html`<p>Include the same stairs, elevator trips, carry distances and services in every request.</p>`
        : html`${datalist([
            ["Pickup", S.describe(req.origin) || "Still checking"],
            ["Delivery", S.describe(req.destination) || "Still checking"],
          ])}
      <p class="subtle">${topics.length ? topics.map((k) => R.SERVICE[k]).join(" · ") : "No extra services marked"}</p>`
    }
    <div class="actions">${button("estimateRequest", "Draft a request for estimates", "link", "file")}${U.go("items", "Check my list")}</div></section>`;
}

function serviceFields(key, term, active) {
  const title = R.SERVICE[key];
  return html`<div class="service">
    ${select(`answer-${key}`, title, term?.treatment ?? "", { "": "Unchecked", ...R.TREATMENT })}
    ${active ? null : hint("Outside today’s needs. Clear this answer to remove it from the worksheet.")}
    <div id="prices-${key}" ${term?.treatment === "extra" ? "" : "hidden"}>
     ${pair(money(`low-${key}`, `${title} · low`, term?.low), money(`high-${key}`, `${title} · high`, term?.high))}
     ${hint("Use total charges. Enter a flat charge twice, or leave both prices blank if unknown.")}</div>
  </div>`;
}

export function scope(b, id) {
  const o = E.byId(b.offers, id);
  const old = S.scope(b, id),
    lines = S.loose(b),
    topics = S.topics(S.needs(b));
  const keys = [...new Set([...topics, ...(old?.terms ?? []).map((t) => t.service)])];
  const values = new Map((old?.counts ?? []).map((c) => [c.itemId, c.quantity]));
  const numbered = S.boxes(b);
  const prior = old?.plannedBoxes;
  const previous = S.scope(b, o.baselineId);
  const skipped = E.byId(b.offers, o.baselineId) && previous && !old;
  const stamp = S.scopeVersion(b, id);
  return {
    countSheet: true,
    stamp,
    offer: id,
    title: "Check the written list",
    label: "Keep this comparison",
    body: html`<div id="scope-fields" class="list-guide"><h3>${E.offerLabel(o)}</h3>
    <p>Work from this version of the bid. A blank means unchecked. Enter <strong>0</strong> for an explicit omission.</p>
    ${skipped ? hint("This is a revision. Recheck the counts, rates and exclusions against the new paperwork.") : null}
    ${Match.entry(lines.length)}
    ${group(
      "Cartons",
      html`
      ${whole("quotedBoxes", "Boxes on this bid", old?.quotedBoxes)}
      ${select("boxBasis", "Compare against", prior !== null && prior !== undefined ? "manual" : "numbered", { numbered: `Use my numbered boxes (${numbered || "none yet"})`, manual: "Enter a planned total" })}
      <div id="manual-total" ${prior !== null && prior !== undefined ? "" : "hidden"}>${whole("plannedBoxes", "Boxes I plan to move", prior)}</div>
      ${hint("Use the same total for each offer. The manual count replaces your numbered total. They are never added together.")}`,
    )}
    ${group(
      "Loose pieces",
      html`
      ${Match.finder(lines.length)}
      ${lines.length > 1 ? html`<div class="actions">${button("markListed", "The rest match · fill blanks with my counts", "link", "check")}</div>` : null}
      ${
        lines.length
          ? lines.map(
              (piece) => html`<div class="count-line" data-expected="${X.amount(b, piece.id)}">
        ${whole(`count-${piece.id}`, html`${piece.label}<small>${E.tag(piece)} · ${piece.room} · expecting ${X.amount(b, piece.id)}</small>`, values.get(piece.id), { max: 5, placeholder: "?" })}</div>`,
            )
          : hint("No loose pieces yet. Add them under Belongings and return to this comparison.")
      }`,
    )}
     ${group(
       "Services",
       html`
       ${
         keys.length
           ? html`${hint("Only mark an extra when the charge is separate from the total. Check each service against the written terms.")}
       ${keys.map((k) =>
         serviceFields(
           k,
           old?.terms.find((t) => t.service === k),
           topics.includes(k),
         ),
       )}`
           : hint(
               "Use Set needs on the Movers page to add access and service questions for all offers.",
             )
       }`,
     )}
    ${hint(S.method)}
    ${old ? hint("Saving replaces this worksheet. To record new paperwork, add a revision instead.") : null}</div><div id="scope-review" hidden></div>`,
    apply(n, data) {
      if (stamp !== S.scopeVersion(n, id))
        throw new Error(
          "The offer, household or saved comparison changed. Review this version again.",
        );
      const boxBasis = read(data, "boxBasis") || "numbered";
      const plannedBoxes =
        boxBasis === "manual" ? count(data, "plannedBoxes", "Planned count") : null;
      if (boxBasis === "manual" && plannedBoxes === null)
        throw new Error("Enter the total you expect, or choose numbered boxes.");
      const terms = [];
      for (const service of keys) {
        const treatment = read(data, `answer-${service}`);
        const low = E.readUSD(read(data, `low-${service}`));
        const high = E.readUSD(read(data, `high-${service}`));
        if (treatment !== "extra" && (low || high))
          throw new Error(
            `${R.SERVICE[service]} has a price. Review the service or clear both prices.`,
          );
        if (treatment) terms.push({ service, treatment, low, high });
      }
      const counts = [];
      for (const i of lines) {
        const quantity = count(data, `count-${i.id}`, i.label, 10000);
        if (quantity !== null) counts.push({ itemId: i.id, quantity });
      }
      const row = E.make({
        offerId: id,
        boxBasis,
        plannedBoxes,
        quotedBoxes: count(data, "quotedBoxes", "Quoted boxes"),
        terms,
        counts,
      });
      R.put(n, "scopes", "offerId", id, row);
      return {
        page: "movers",
        anchor: `offer-${id}`,
        message: "Compared against your moving list.",
      };
    },
  };
}

// A separate sheet makes the worked example repeatable. Its three answers
// never enter a household. The ordinary comparison owns the saved counts.
export function quoteExercise() {
  const b = E.blank();
  b.demo = true;
  Object.assign(b.profile, {
    fromCity: "Seattle",
    fromState: "WA",
    toCity: "Tacoma",
    toState: "WA",
  });
  const offer = E.make({
    kind: "estimate",
    baselineId: null,
    terms: {
      ...E.terms("Offer A · Fictional mover"),
      role: "carrier",
      total: E.amount(85000),
      written: true,
    },
  });
  b.offers.push(offer);
  for (const [number, label, room] of [
    [1, "Dining chairs", "Dining room"],
    [2, "Lamp", "Den"],
  ]) {
    b.items.push(
      E.make({
        number,
        label,
        room,
        type: "item",
        fragile: false,
        packed: false,
        disposition: "move",
      }),
    );
  }
  const chairs = b.items[0].id;
  X.use(b).groups.push({ itemId: chairs, quantity: 6 });
  const book = E.validate(b);
  const original = JSON.stringify(book);
  const editor = scope(book, offer.id);
  const sheet = {
    title: "What does $850 cover?",
    label: "Compare counts",
    body: html`<p>At home you have <strong>6 dining chairs</strong> and <strong>1 lamp</strong>. You plan to move <strong>34 boxes</strong>.</p>
    <table class="offer-exercise">
      <caption>Fictional offer A · $850</caption>
      <thead><tr><th scope="col">Row</th><th scope="col">Item</th><th scope="col">Quantity</th></tr></thead>
      <tbody>
        <tr><td>77</td><th scope="row">Dining chairs</th><td>4</td></tr>
        <tr><td>78</td><th scope="row">Boxes</th><td>18</td></tr>
        <tr><td>79</td><th scope="row">Lamp</th><td>Unclear</td></tr>
        <tr><td>80</td><th scope="row">Rug · optional, priced separately</th><td>1</td></tr>
      </tbody>
    </table>
    ${group(
      "What did the mover include?",
      html`
      ${pair(whole("tryChairs", "Dining chairs on offer", ""), whole("tryBoxes", "Boxes on offer", ""))}
      ${select("tryLamp", "Lamp on offer", "", { "": "Choose one", none: "None", one: "One", ask: "Ask the mover" })}`,
    )}
    <p class="caption">This changes only the fictional comparison. No message is sent.</p>`,
    apply(next, answers) {
      if (!next.demo || JSON.stringify(next) !== original)
        throw new Error("Restart this fictional example to check the original offer.");
      const chairsOnBid = count(answers, "tryChairs", "Dining chairs");
      const boxesOnBid = count(answers, "tryBoxes", "Boxes");
      if (chairsOnBid !== 4 || boxesOnBid !== 18)
        throw new Error(
          "Use the Quantity column. Rows 77 and 78 identify the lines. Check both counts against the offer.",
        );
      if (read(answers, "tryLamp") !== "ask")
        throw new Error(
          "The offer leaves the lamp count unclear. Ask the mover before recording a number.",
        );
      const checked = new Map([
        ["boxBasis", "manual"],
        ["plannedBoxes", "34"],
        ["quotedBoxes", String(boxesOnBid)],
        [`count-${chairs}`, String(chairsOnBid)],
      ]);
      const result = editor.apply(next, checked);
      return {
        ...result,
        message:
          "Check both differences. The lamp still needs an answer. Choose Request corrections to see a draft.",
      };
    },
  };
  return { book, sheet };
}

function marginText(included, expected) {
  return `${Math.abs(included - expected)} ${included < expected ? "fewer" : "more"} on bid`;
}

function countGaps(r) {
  const pieces = r.differences.slice(0, 3);
  const boxes = r.quoted !== null && r.planned !== null && r.quoted !== r.planned;
  if (!pieces.length && !boxes) return null;
  return html`<ul class="count-gaps">
    ${pieces.map(({ piece, count, expected }) => html`<li>${piece.label} · ${count === 0 ? "omitted" : `${count} on bid`}, ${expected} expected · <strong>${marginText(count, expected)}</strong></li>`)}
    ${boxes ? html`<li>Boxes · ${r.quoted} on bid, ${r.planned} planned · <strong>${marginText(r.quoted, r.planned)}</strong></li>` : null}
  </ul>`;
}

export function scopeCard(b, o, value) {
  const r = value ?? S.review(b, o);
  const active = r.saved || r.required || r.planned !== null || r.unchecked.length;
  if (!active)
    return html`<div class="actions">${button("scope", "Check counts & services", "link", "check", o.id)}</div>`;
  return html`<div class="scope-panel">
    <p><strong>${r.summary}</strong></p>
    ${r.priced.length ? html`<p>Quoted price + priced additions · <strong>${r.subtotal}</strong></p>` : null}
    ${countGaps(r)}
    ${r.saved && r.unchecked.length ? hint(`Still unchecked · ${r.unchecked.length} loose ${r.unchecked.length === 1 ? "line" : "lines"}`) : null}
    ${
      r.saved
        ? html`<details><summary>What the bid covers</summary>
      ${datalist(comparableRows(r))}
      ${hint(S.method)}
      ${r.differences.length > 3 ? html`<ul>${r.differences.slice(3).map(({ piece, count, expected }) => html`<li>${piece.label} · ${count} on bid, ${expected} expected · <strong>${marginText(count, expected)}</strong></li>`)}</ul>` : null}
      ${r.oldTerms.length ? warning(`Outside this subtotal · ${r.oldTerms.map((t) => `${R.SERVICE[t.service]} · ${S.termDescription(t)}`).join(", ")}`) : null}
      </details>`
        : null
    }
    <div class="actions">${button("scope", r.saved ? "Edit comparison" : "Check counts & services", "link", "check", o.id)}
    ${r.saved ? button("correction", "Request corrections", "link", "file", o.id) : null}
    ${r.saved ? U.iconBtn("eraseScope", "Remove this comparison", "bin", o.id) : null}</div>
  </div>`;
}

export function comparableRows(r) {
  return [
    [
      "Loose counts",
      `${r.matched} matched · ${r.unchecked.length} unchecked · ${r.differences.length} differ`,
    ],
    ["Cartons quoted", r.quoted ?? "Unchecked"],
    [
      "Cartons planned",
      r.planned === null
        ? "Unknown"
        : `${r.planned} · ${r.saved?.boxBasis === "manual" ? "manual" : "numbered"}`,
    ],
    ...r.services.map((t) => [R.SERVICE[t.service], t.summary]),
    ["Priced additions", r.additions],
    ["Subtotal", r.subtotal],
  ];
}

export function eraseScope(b, id) {
  return {
    title: "Remove this comparison?",
    label: "Remove worksheet",
    danger: true,
    body: html`<p>${E.offerLabel(E.byId(b.offers, id))}</p><p>This removes the box count, checked lines and service answers for this offer. The original offer, inventory and other comparisons stay.</p>
   ${warning("Earlier downloads stay on your device.")}`,
    apply(n) {
      R.put(n, "scopes", "offerId", id, null);
      return { anchor: `offer-${id}`, message: "Comparison removed." };
    },
  };
}

export function previewCounts(b, form) {
  const raw = form.elements.pasted?.value.trim();
  if (!raw) return { fields: [], body: null };
  try {
    const { candidates, total } = E.suggestCounts(b, raw);
    const fields = candidates.filter((c) => form.elements.namedItem(c.field)?.value.trim() === "");
    return {
      fields,
      body: html`<p>${fields.length} available · ${total - fields.length} skipped</p>
      ${fields.length ? html`<ul>${fields.map((c) => html`<li>${c.quantity} × ${c.label}</li>`)}</ul>` : null}
      ${hint("Check everything before saving. Repeated, unmatched and already reviewed lines stay out.")}`,
    };
  } catch (error) {
    return { fields: [], body: warning(error.message) };
  }
}
