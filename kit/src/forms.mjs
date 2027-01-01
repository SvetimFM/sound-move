import * as Agreement from "./agreement.mjs";
import * as D from "./bookings.mjs";
import * as C from "./capacity.mjs";
import * as N from "./companies.mjs";
import * as Q from "./compare.mjs";
import * as Y from "./costs.mjs";
import * as E from "./engine.mjs";
import * as FileView from "./fileview.mjs";
import * as FileWords from "./filewords.mjs";
import * as Finder from "./finder.mjs";
import * as H from "./home.mjs";
import * as L from "./labels.mjs";
import * as ListedView from "./listedview.mjs";
import * as Locality from "./locality.mjs";
import * as Loss from "./loss.mjs";
import * as X from "./planning.mjs";
import * as V from "./proof.mjs";
import * as R from "./records.mjs";
import * as Registration from "./registration.mjs";
import * as Release from "./releases.mjs";
import * as ReleaseView from "./releaseui.mjs";
import * as Roster from "./roster.mjs";
import * as S from "./scope.mjs";
import * as Apart from "./separate.mjs";
import * as TripWords from "./tripwords.mjs";
import * as U from "./ui.mjs";
import * as Urgent from "./urgent.mjs";
import * as Verify from "./verify.mjs";
import * as Ways from "./ways.mjs";

const { html, button, iconBtn, group, pair, input, money, date, select, check, warning } = U;
const hint = (text) => html`<p class="caption">${text}</p>`;
export const read = (data, name) => String(data.get(name) ?? "").trim();
const optional = (data, name) => read(data, name) || null;
const stamp = (now = new Date()) =>
  E.dayLocal(now) +
  "T" +
  [now.getHours(), now.getMinutes()].map((n) => String(n).padStart(2, "0")).join(":");
function timeField() {
  return input("time", "When it happened", stamp(), {
    type: "datetime-local",
    required: true,
    hint: "Local time on this device. Adjust for an earlier event.",
  });
}
function readTime(data) {
  const value = read(data, "time");
  const time = new Date(value);
  if (!Number.isFinite(+time) || stamp(time) !== value)
    throw new Error("Check the date and local time.");
  return time;
}
const publicNote = () =>
  hint("Leave out street addresses, account details, access codes and personal identifiers.");
export function profile(data, original) {
  const p = { ...original };
  for (const k of ["fromCity", "toCity", "fromState", "toState", "method"])
    p[k] = String(data.get(k) ?? "");
  for (const k of ["pickup", "delivery"]) if (data.has(k)) p[`${k}On`] = optional(data, k);
  return p;
}
export function dateProfile(data, original) {
  const next = { ...original };
  for (const k of ["pickup", "delivery"]) if (data.has(k)) next[`${k}On`] = optional(data, k);
  return next;
}
function editMove(b, id) {
  const p = b.profile,
    focused = id === "dates",
    dayReview = new D.DateReview(b, focused);
  return {
    dayReview,
    title: focused ? "Review a date change" : "Edit your move",
    label: "Update plan",
    body: html`
    ${
      focused
        ? D.currentDays(b)
        : html`<p>City names only. If a state is unknown or outside the US, leave it marked Unsure.</p>
    ${U.locations(p)}`
    }
    ${D.proposalInput(focused)}
    ${focused ? html`<h3>Dates to use</h3>` : null}
    ${pair(date("pickup", "Pickup", p.pickupOn), date("delivery", "Delivery", p.deliveryOn))}
    ${!focused ? select("method", "How you’ll move", p.method, E.METHOD) : null}
    <div id="date-review" role="status" tabindex="-1">${D.reviewDates(b, p).body}</div>
    <div id="clear-history" hidden>${check("confirmed", "Clear the selected day and its earlier dates from this move", false)}</div>
    ${hint("Reservations keep their dates. Open days use the selected offer’s window. Preparation dates count back from the first possible day. Update any calendar you exported.")}
    <div id="accept-days" hidden>${check("acceptDates", "I reviewed these dates and want them on my timeline", false)}</div>
    ${
      focused
        ? null
        : html`${S.needs(b) ? hint("Changing a city or state clears the access answers for that end of the move. Your service list stays.") : null}
    ${b.choices ? hint("Changing a city or state also reopens container placement. Review your answers in Compare ways to move.") : null}
    ${check("differentSites", "An address changed within the same city. Recheck mail, essentials, access, parking, utility dates, container space and prices at both homes.", false)}
    ${b.selected ? html`<div id="clear-selection" hidden>${warning("Changing methods clears the selected mover. Offers and payments stay on file. No booking will be canceled.")}${check("release", "Clear the mover selection", false)}</div>` : null}`
    }`,
    apply(n, data) {
      const next = focused
        ? dateProfile(data, n.profile)
        : Locality.accept(profile(data, n.profile));
      dayReview.validate(n, next, data);
      if (n.selected && next.method !== "professional" && !data.has("release"))
        throw new Error("Confirm clearing the mover selection or keep Hire movers.");
      E.changeProfile(n, next, data.has("confirmed"));
      if (!focused && data.has("differentSites")) {
        const needs = S.needs(n);
        if (needs) {
          needs.origin = S.emptyAccess();
          needs.destination = S.emptyAccess();
        }
        if (n.choices) n.choices.placement = null;
        E.reopenUtilities(n);
        E.reopenEssentials(n);
        E.setAddressTask(n, false);
        n.done = n.done.filter(
          (key) =>
            !key.startsWith("plan-") &&
            ![
              "access",
              "curb-pickup",
              "curb-delivery",
              "post-pickup",
              "post-delivery",
              "container-pickup",
              "container-delivery",
            ].includes(key),
        );
        for (const r of n.planning?.costs ?? []) X.reopen(r, ["trip"]);
      }
      return focused
        ? {
            page: "plan",
            anchor: "dates",
            message: "Timeline updated. Your reservations are unchanged.",
          }
        : { message: "Move updated." };
    },
  };
}
function stage(b) {
  const load = E.cargo(b),
    lists = ["pickup", "delivery"];
  const unfinished = lists
    .map((key) => ({ key, count: Finder.pending(load, key) }))
    .filter(({ count }) => count);
  return {
    stageBook: b,
    title: "Change move stage",
    label: "Change stage",
    body: html`
    <p>Current stage · <strong>${E.STAGES[b.stage]}</strong></p>
    ${load.lines.length ? U.datalist(lists.map((key) => [E.STAGES[key], Finder.summary(load, key)])) : html`<p>No belongings on the list yet.</p>`}
    ${
      unfinished.length
        ? html`<div class="inspect-pending"><p>Keep this stage and show all unchecked lines. This clears list filters.</p>
      <div class="actions">${unfinished.map(({ key, count }) => button("inspectPending", `${E.STAGES[key]} · ${count} unchecked ${count === 1 ? "line" : "lines"}`, "outline", null, key))}</div></div>`
        : null
    }
    ${select("stage", "Where are you now?", b.stage, E.STAGES)}
    <p>At home keeps your room list and shifts the plan to unpacking. You can return to an earlier stage at any time.</p>
    ${warning("Changing stages leaves the receipt count and all issues as recorded. No claim will be filed.")}`,
    apply(n, data) {
      n.stage = read(data, "stage");
      return {
        page: "plan",
        mode: ["delivery", "closed"].includes(n.stage) ? "delivery" : "pickup",
        message: "Stage updated.",
      };
    },
  };
}
function booking(b, id) {
  const row = E.byId(b.bookings, id);
  const claim = id === "claim" && !row;
  if (row && E.utilityHome(row.kind))
    throw new Error("Change this day from the utility checklist.");
  const ordinary = Object.fromEntries(
    Object.entries(E.BOOK).filter(([kind]) => !E.utilityHome(kind)),
  );
  return {
    title: row ? "Change reservation" : claim ? "Plan a follow-up" : "Add a date",
    label: row ? "Save new dates" : "Add to plan",
    body: html`
    ${row ? html`<p>${E.BOOK[row.kind]} · ${E.when(row.startOn, row.endOn)}</p>` : select("kind", "Reservation or reminder", claim ? "reminder" : "elevator_origin", ordinary)}
    ${input("label", "Short description", claim ? "Follow up on claim" : row?.label, { max: 120, required: true, placeholder: "Freight elevator, 9–11 am" })}
    ${pair(date("startOn", "First day", claim ? null : row?.startOn || b.profile.pickupOn, true), date("endOn", "Last day, if different", row && row.endOn !== row.startOn ? row.endOn : null))}
    ${hint(claim ? "Choose your own reminder date. This does not set a filing deadline or submit a claim." : "This adds a reminder to Homer. Contact the building or provider directly to make a reservation.")}`,
    apply(n, data) {
      const startOn = read(data, "startOn");
      const endOn = optional(data, "endOn") || startOn;
      if (!E.validDay(startOn) || !E.validDay(endOn) || endOn < startOn)
        throw new Error(
          "Check the first day. Leave the last day empty for one day, or choose a later date.",
        );
      if (row && !E.byId(E.reservations(n), row.id))
        throw new Error("This reminder has changed. Reopen it on the timeline.");
      if (!row && E.utilityHome(read(data, "kind"))) throw new Error("Use the utility checklist.");
      n.bookings.push(
        E.make({
          kind: row?.kind || read(data, "kind"),
          label: read(data, "label"),
          startOn,
          endOn,
          supersedesId: row?.id ?? null,
        }),
      );
      return { page: "plan", anchor: "dates", message: "Reminder saved." };
    },
  };
}
function leadOffer(b, id) {
  return offer(b, "", id);
}
export function fromText(b, id, reading) {
  return offer(b, id, "", reading);
}
function offer(b, id, leadId = "", reading = null) {
  const existing = E.byId(b.offers, id),
    t = reading?.terms ?? existing?.terms ?? E.terms();
  if (id && !existing) throw new Error("Reopen the earlier offer first.");
  const p = leadId ? N.row(b, leadId).profile : null;
  if (p) {
    if (p.role === "labor")
      throw new Error("Use a labor-only booking for a helper who won’t transport your things.");
    t.vendor = p.name;
    t.role = ["carrier", "broker"].includes(p.role) ? p.role : "unknown";
    t.identifier = X.numbers(p, E.route(b.profile).key)[0] ?? null;
  }
  return {
    title: existing ? "Add a revision" : "Record a quote",
    label: "Review terms",
    saveLabel: existing ? "Save revision" : "Save quote",
    reviewTerms: "offer",
    reading,
    body: html`
    ${
      reading
        ? html`${existing ? html`<p>Compared with ${Agreement.label(b, existing)}. Missing entries stay open.</p>` : null}
    ${Agreement.suggestions(reading, existing)}`
        : html`
    ${!p ? button("readOffer", "Paste an estimate or agreement", "outline", "file", id || "") : null}
    ${
      existing
        ? html`<p>Starts from ${Agreement.label(b, existing)}. Check every field against the new copy and clear anything no longer stated.</p>`
        : html`<p>Use names and amounts from the offer. Only the company name is required. Clear any unknown amounts. Zero means explicitly zero.</p>`
    }
    `
    }
    ${p ? warning("Starts with your shortlist entry. Check the name, number and role against the offer. Saving links this offer for review.") : null}
    ${input("vendor", "Company on the offer", t.vendor, { required: true })}
    <fieldset class="offer-kind"><legend>Record as</legend>
    <div>${Object.entries(E.OFFER).map(([key, title]) => html`<label class="check"><input type="radio" name="kind" value="${key}" ${key === (existing ? "proposed" : "estimate") ? "checked" : ""}><span>${title}</span></label>`)}</div>
    ${hint("Use agreed terms only after both sides agree. A proposed change stays out of your plan.")}
    </fieldset>
    ${select("role", "Company’s role", t.role, E.ROLE)}
    ${input("identifier", "Permit, USDOT or MC on the offer", t.identifier, { max: 64 })}
    ${input("carrier", "Actual carrier, if named separately", t.carrier, { hint: "A broker arranges the move. The carrier takes custody of your things." })}
    ${group(
      "Price & protection",
      html`
      ${pair(money("total", "Total quoted", t.total), money("deposit", "Deposit requested", t.deposit))}
      ${button("checkMath", "Check charges & credits", "link", "money")}
      ${pair(select("quoteType", "Type of estimate", t.quoteType, E.PRICE), select("valuation", "Loss protection", t.valuation, E.COVER))}
      <p class="caption">Compare the protection language and any signed choice. A listed option alone does not establish what you chose.</p>
      ${Loss.link()}`,
    )}
    ${V.optionalFields()}
    ${group(
      "Dates & services",
      html`
      ${pair(date("pickup1", "Pickup starts", t.pickup?.earliestOn), date("pickup2", "Pickup ends", U.separateEnd(t.pickup)))}
      ${pair(date("delivery1", "Delivery starts", t.delivery?.earliestOn), date("delivery2", "Delivery ends", U.separateEnd(t.delivery)))}
      ${hint("For one day, fill in just the start. Add an end only for a range.")}
      ${date("cancellationOn", "Cancel by", t.cancellationOn)}
      ${input("terms", "Included services, exclusions and cancellation", t.terms, { type: "area", max: 600 })}`,
    )}
    ${group(
      "What you noticed",
      html`${check("written", "I have a written estimate", t.written)}${check("surveyed", "The mover surveyed my things", t.surveyed)}
      ${check("cashOnly", "They require cash only", t.cashOnly)}${check("blankFields", "There are blank fields to sign", t.blankFields)}`,
    )}
    ${publicNote()}`,
    apply(n, data) {
      const t = E.terms(read(data, "vendor"));
      for (const key of ["role", "quoteType", "valuation"]) t[key] = read(data, key);
      for (const key of ["carrier", "identifier", "cancellationOn", "terms"])
        t[key] = optional(data, key);
      for (const key of ["total", "deposit"]) t[key] = E.readUSD(read(data, key));
      for (const key of ["pickup", "delivery"])
        t[key] = E.windowOf(read(data, `${key}1`), read(data, `${key}2`));
      for (const key of ["written", "surveyed", "cashOnly", "blankFields"]) t[key] = data.has(key);
      const o = E.make({ kind: read(data, "kind"), baselineId: existing?.id ?? null, terms: t });
      n.offers.push(o);
      if (p) N.row(n, leadId).offerIds.push(o.id);
      V.add(n, o.id, data);
      return {
        page: "movers",
        anchor: `offer-${o.id}`,
        message: "Saved for review. Your selection hasn’t changed.",
      };
    },
  };
}

function choose(b, id) {
  const o = E.byId(b.offers, id);
  const prior = E.chosen(b);
  const target = o?.id ?? null;
  const stale = "The plan changed. Close this review and check the offer again.";
  if (id ? !o || o.kind === "proposed" : !prior) throw new Error(stale);
  const prospective = { ...b, selected: target };
  const facts = (offer) => {
    const check = offer ? E.handoff(b, offer) : null;
    const credit = E.receipts(b, offer?.id ?? null);
    const day = (key) => {
      const planned = b.profile[`${key}On`],
        window = offer?.terms[key];
      if (planned) return `${E.dayName(planned)} · Timeline`;
      return window ? `${E.when(window.earliestOn, window.latestOn)} · Offer` : "Open";
    };
    return html`<h3>${offer ? E.offerReference(b, offer) : "No offer selected"}</h3>
        ${offer ? html`<p class="subtle">${E.ROLE[offer.terms.role]}${offer.terms.carrier ? ` · Carrier ${offer.terms.carrier}` : null}</p>` : null}
        ${check?.concerns.map(warning)}
        ${check?.gaps.length ? html`<p>${check.gaps[0]}</p>` : null}
        ${U.datalist([
          [
            "Net paid",
            credit.included ? E.dollars(credit.linkedCents) : "No linked payments or refunds",
          ],
          ["Pickup", day("pickup")],
          ["Delivery", day("delivery")],
        ])}
        ${credit.warning ? warning(credit.warning) : null}`;
  };
  return {
    choiceFrom: b,
    title: o ? "Use this reference?" : "Clear your selection?",
    label: o ? "Select for planning" : "Clear selection",
    body: html`
      <p class="kicker">After this change</p>${facts(o)}
      ${o && !E.withMover(b) ? warning(`Your move will change to Hire movers. Current method · ${E.METHOD[b.profile.method]}.`) : null}
      ${E.conflicts(prospective).map(warning)}
      <p>${o ? "New payments start linked to this version. Dates you set in Timeline take priority." : "Future charges start without a link. Your moving method stays the same."} Homer won’t accept terms, make a payment, book or contact a mover.</p>
      ${prior ? html`<p class="kicker">Current plan</p>${facts(prior)}` : null}
      <p class="caption">Offers and past payments stay on file. Keep payments with the company that received them. Only earlier linked revisions for the same parties carry over.</p>`,
    apply(n) {
      if (
        n.selected !== b.selected ||
        n.profile.method !== b.profile.method ||
        (o &&
          (n.offers[b.offers.indexOf(o)]?.id !== target ||
            E.byId(n.offers, target)?.kind === "proposed"))
      )
        throw new Error(stale);
      n.selected = target;
      if (o) n.profile.method = "professional";
      return {
        page: "movers",
        anchor: o ? `offer-${o.id}` : prior ? `offer-${prior.id}` : null,
        message: o ? "Planning reference selected." : "Selection cleared.",
      };
    },
  };
}
function registration(b, id, subject) {
  const o = E.byId(b.offers, id),
    t = o.terms;
  const name = subject === "carrier" ? t.carrier : t.vendor;
  const route = E.route(b.profile).key;
  const wa = route === "washington";
  const second = subject === "carrier" && Registration.separate(t);
  const prior = E.authority(b, o, subject).concerns;
  const registry = { book: b, offerId: id, terms: t, subject, route, pending: null };
  return {
    registry,
    title: subject === "carrier" ? "Check the carrier" : "Check the company",
    label: "Keep my check",
    body: html`
    <p>Offer #${b.offers.indexOf(o) + 1} · ${E.OFFER[o.kind]} · ${E.priceText(t.total)}</p>
    <p>On the offer · <strong>${name}</strong>${!second && t.identifier ? ` · ${t.identifier}` : null}</p>
    ${second ? input("carrierPaper", "Number on the carrier’s paperwork", null, { max: 64, hint: "Use the carrier’s own document. The arranger’s registration belongs to another party. Only the result of this comparison is kept." }) : null}
    ${U.regulator(b.profile)}
    ${group(
      "1. Compare the official record",
      html`
      <p>Open the company’s detail record. Read the authority for this service. A copied name or number can look right.</p>
      ${hint(Registration.hint(route, subject === "carrier" ? "carrier" : t.role))}
      ${ListedView.control(registry)}
      ${
        wa
          ? html`<details><summary>Read a WA permit line</summary>
      ${input("permitLine", "One row from the UTC company detail page", null, { type: "area", max: 400, placeholder: "207 Household Goods Carriers …", hint: "Paste the entire household goods row. The account status alone isn’t enough." })}
      <p class="caption" role="status" id="permitHint"></p>
      ${button("usePermit", "Use this permit number", "outline small")}
      ${hint("Compare the record with the current listing. An active row won’t confirm authority for you. Pasted text is discarded.")}</details>`
          : null
      }
      ${input("registeredName", "Name on the official record")}
      ${input("registration", "Official permit or registration", null, { max: 64 })}
      <p class="caption" role="status" id="registrationHint"></p>
      ${select("authority", "Household goods authority", "unclear", R.STATUS)}
      ${select("result", second ? "Carrier’s name and number on the paperwork" : "Name and registration on this offer", "unresolved", E.RESULT)}`,
    )}
    ${group(
      "2. Compare phone numbers",
      html`
      <p>Use the official listing or another trusted source you found yourself. An incoming caller ID can be misleading.</p>
      ${pair(input("phoneOffered", "On the offer", null, { type: "tel", max: 40 }), input("phoneListed", "Independent number", null, { type: "tel", max: 40 }))}
      <p id="phoneHint" class="verdict" role="status">Phone not compared</p>
      ${hint("Optional. Use ten US digits, with or without the country code 1. Leave extensions out. Only the result goes in your move file.")}`,
    )}
    ${group(
      "3. Call the independent number",
      html`
      <p>“I received a moving offer in the name of ${name}. Can you confirm who issued it? Who will take custody, which crew should I expect, and what legal name should be on the receipt?”</p>
      ${select("callback", "What did the office say?", "unanswered", R.CALLBACK)}`,
    )}
    ${
      prior.length
        ? group(
            "Unresolved on this offer",
            html`
      ${prior.map(warning)}
      ${hint("A new check by itself leaves these open. To close them, match the name and number on the offer, check authority for this role and route, match both phones and confirm the offer and payee with the office.")}
      ${check("resolveConcerns", "I resolved these concerns independently", false)}
      ${hint("This review applies to this tab. When opening a saved copy, check the earlier discrepancy again.")}`,
          )
        : null
    }
    ${hint("Homer records what you found. It cannot verify the person on the phone or approve a mover. Recheck any payee change.")}
    ${U.link("impersonation", "FMCSA · avoiding impersonation")}`,
    apply(n, data) {
      if (registry.pending)
        throw new Error("Review or set aside the copied listing before saving.");
      const label = (key) => String(data.get(key) ?? "").replace(/^ +| +$/g, "") || null;
      const row = E.make({
        offerId: id,
        source: E.route(n.profile).source,
        subject,
        result: read(data, "result"),
        registeredName: label("registeredName"),
        registration: label("registration"),
      });
      const inquiry = {
        authority: read(data, "authority") || "unclear",
        phone: E.comparePhone(data.get("phoneOffered") ?? "", data.get("phoneListed") ?? ""),
        callback: read(data, "callback") || "unanswered",
      };
      const pasted = data.get("permitLine");
      if (pasted) {
        const match = E.permitRow(pasted);
        if (
          !wa ||
          !match ||
          match.permit !== row.registration?.toUpperCase() ||
          (match.authority !== inquiry.authority &&
            !(match.authority === "carrier_active" && inquiry.authority === "unclear"))
        )
          throw new Error(
            "The pasted permit row and your fields don’t agree. Check the full row or clear the pasted text to enter your own reading.",
          );
      }
      if (inquiry.phone === "unknown" && (label("phoneOffered") || label("phoneListed")))
        throw new Error(
          "Enter both full US numbers without extensions, or clear both to keep the rest of the check.",
        );
      E.addCheck(n, row, inquiry, data.has("resolveConcerns"), label("carrierPaper"));
      const review = E.authority(n, o, subject);
      return {
        anchor: `offer-${id}`,
        message: review.concerns[0] ?? "Your own check is recorded.",
      };
    },
  };
}

function nextNumber(items) {
  const used = new Set(items.map((i) => i.number));
  let number = 1;
  while (used.has(number)) number++;
  return number;
}
function item(b, id, room) {
  const old = E.byId(b.items, id);
  const locked = id && b.conditions.some((c) => c.subjectId === id);
  const quantity = X.amount(b, id),
    stickers = X.stickers(b, id);
  if (locked) throw new Error("This piece already has truck records. Add a note instead.");
  return {
    title: old ? "Edit piece" : "Add a piece",
    label: old ? "Update piece" : "Add to list",
    body: html`
    ${pair(select("type", "What is it?", old?.type ?? "box", { box: "Box", item: "Loose pieces" }), input("number", "Tag number", old?.number ?? nextNumber(b.items), { required: true, max: 4 }))}
    <div id="quantity" ${old?.type === "item" ? "" : "hidden"}>
     ${input("quantity", "Number of identical loose pieces", quantity, { max: 3, mode: "numeric", hint: "Use 1–500. Choose separate lines if they have different destinations or need separate records." })}
    </div>
    ${input("room", "Room", old?.room || room || b.items.at(-1)?.room, { placeholder: "Kitchen", max: 60, required: true })}
    ${input("label", "Piece or box contents", old?.label, { placeholder: "Plates and bowls", max: 120, required: true })}
    ${select("disposition", "Your plan", old?.disposition ?? "move", E.DISPOSITION)}
    ${check("fragile", "Fragile", old?.fragile)}${check("packed", "Already packed", old?.packed)}
    ${old && old.type === "item" && b.worksheets ? hint("Changing a loose piece into a box clears its old size and any count recorded on bids.") : null}
    ${old?.type === "item" && R.lookup(b, "sizes", "itemId", old.id) ? warning("Changing the quantity clears the size. Enter new totals for the revised count.") : null}
    ${stickers.length ? check("clearStickers", "If I change the quantity, type or take this line off the truck, remove its mover stickers.", false) : null}
    ${hint("Give each box its own tag. Only pieces you’re taking appear at the truck.")}`,
    apply(n, data) {
      const number = read(data, "number");
      if (!/^\d{1,4}$/.test(number)) throw new Error("Use a number from 1 to 9999.");
      const fields = {
        number: Number(number),
        type: read(data, "type"),
        room: read(data, "room"),
        label: read(data, "label"),
        disposition: read(data, "disposition"),
        packed: data.has("packed"),
        fragile: data.has("fragile"),
      };
      const total = R.readNumber(read(data, "quantity"), "Quantity", 500, true, 1) ?? 1;
      if (fields.type === "box" && total !== 1)
        throw new Error("Every box needs its own tag. Use a separate line per box.");
      if (
        old &&
        stickers.length &&
        (total !== quantity || old.type !== fields.type || fields.disposition !== "move")
      ) {
        if (!data.has("clearStickers"))
          throw new Error(
            "Confirm removal of the existing mover stickers or keep the original pieces.",
          );
        n.planning.stickers = n.planning.stickers.filter((r) => r.subjectId !== id);
      }
      if (old && old.type !== fields.type) R.removePiece(n, old.id);
      else if (old && total !== quantity && n.worksheets)
        n.worksheets.sizes = n.worksheets.sizes.filter((r) => r.itemId !== id);
      const row = old ? Object.assign(E.byId(n.items, old.id), fields) : E.make(fields);
      if (!old) n.items.push(row);
      if (total !== quantity) {
        const p = X.use(n);
        p.groups = p.groups.filter((r) => r.itemId !== row.id);
        if (total > 1) p.groups.push({ itemId: row.id, quantity: total });
      }
      const review = ["delivery", "closed"].includes(n.stage) && row.disposition === "move";
      return {
        page: "items",
        anchor: review ? `unpack-${row.id}` : `piece-${row.id}`,
        message: old ? "Piece updated." : "Piece added.",
      };
    },
  };
}
function entry(b, kind) {
  return {
    title: kind === "extra_requested" ? "Log an extra charge" : "Record a payment",
    label: "Add to ledger",
    body: html`
    <p>A request records what someone asked for. If you paid it, add a separate payment.</p>
    ${select("kind", "Event", kind || "extra_requested", E.CASH)}
    ${money("amount", "Amount", null, true)}
    ${input("reason", "What happened? (optional)", null, { max: 300, type: "area", placeholder: "Who asked, what for and any receipt reference" })}
    ${timeField()}${b.offers.length ? U.offerSelect(b, b.selected) : hint("No linked offer. You can still keep a timed record.")}
    ${b.offers.length ? hint("Choose the exact offer and payee. If you’re unsure, leave it unlinked.") : null}
    <div id="extra-figures" ${kind === "extra_requested" ? "" : "hidden"}>${V.optionalFields()}</div>
    ${hint("Other moving expenses are always separate from mover payments.")}${publicNote()}`,
    apply(n, data) {
      const kind = read(data, "kind");
      const row = E.make(
        {
          kind,
          amount: E.readUSD(read(data, "amount"), true),
          reason: read(data, "reason") || E.CASH[kind],
          offerId: kind === "expense" ? null : optional(data, "offerId"),
        },
        readTime(data),
      );
      n.entries.push(row);
      V.add(n, row.id, data, kind === "extra_requested");
      return {
        page: "money",
        anchor: `entry-${row.id}`,
        message:
          kind === "extra_requested" ? "Request recorded. No payment added." : "Ledger updated.",
      };
    },
  };
}
export function groupCount(data, quantity, mode) {
  const delivery = mode === "delivery";
  if (!delivery && data.has("kept")) return null;
  const value = (name) => {
    const raw = read(data, name);
    if (!/^[0-9]{1,3}$/.test(raw)) throw new Error("Enter whole counts. Use 0 for none.");
    return Number(raw);
  };
  const tally = {
    expected: quantity,
    present: value("present"),
    damaged: delivery ? value("damaged") : 0,
    missing: delivery ? value("missing") : 0,
  };
  const result = { point: mode, tally };
  X.checkTally(result);
  return result;
}
function groupObservation(line, mode) {
  const { item, quantity } = line;
  const delivery = mode === "delivery";
  const old = delivery ? line.delivery : line.restored ? null : line.pickup;
  const fields = (key, label, value) => input(key, label, value, { max: 3, mode: "numeric" });
  return {
    title: `${E.STAGES[mode]} · ${E.tag(item)}`,
    label: "Save count",
    count: { quantity, mode },
    body: html`<h3>${item.label} × ${quantity}</h3>
 <p>${delivery ? "Enter the totals here now, including earlier arrivals. Damaged pieces are part of the number received. Leave any pieces you haven’t checked out of both counts." : "Enter the total loaded so far. Pickup and arrival are separate checks."}</p>
 ${old ? hint(`Last entry · ${E.observation(old)}. Changing it keeps the earlier report in history.`) : null}
 ${!delivery && !line.delivery ? check("kept", "I kept this whole group off the load", false) : null}
 <div id="group-values" ${old?.status === "withheld" ? "hidden" : ""}>
 ${fields("present", delivery ? "Received so far" : "Loaded so far", delivery ? line.arrived : line.loadedUnits)}
 ${delivery ? pair(fields("damaged", "Damaged among received", line.damaged), fields("missing", "Confirmed missing", line.missing)) : null}
 ${button("completeCount", delivery ? `All ${quantity} here` : `All ${quantity} loaded`, "link", "check", item.id)}
 ${delivery ? hint("“All here” clears the missing count. It keeps the damage count.") : null}
 <p id="count-review" aria-live="polite" class="caption">${E.observation(old) ?? `${quantity} unchecked`}</p>
 </div>
 ${input("detail", "Condition or photo reference", null, { type: "area", max: 400, placeholder: "Keep original photos separately." })}
 ${timeField()}
 ${
   delivery && line.issue
     ? html`${warning("Changing the missing or damaged count ends the previous issue. Prior outcomes and loss values stay in history. They won’t be used for a new claim.")}
 ${check("reviewedLoss", "I checked the revised loss and damage counts.", false)}`
     : null
 }`,
    apply(n, fd) {
      const counted = groupCount(fd, quantity, mode);
      if (
        delivery &&
        line.issue &&
        (counted.tally.missing !== line.missing || counted.tally.damaged !== line.damaged) &&
        !fd.has("reviewedLoss")
      )
        throw new Error("Confirm the changed loss and damage counts before saving.");
      const row = E.make(
        {
          subjectId: item.id,
          status: counted ? X.status(counted) : "withheld",
          detail: optional(fd, "detail"),
          offerId: n.selected,
        },
        readTime(fd),
      );
      n.conditions.push(row);
      if (counted) X.use(n).counts.push({ conditionId: row.id, ...counted });
      return {
        anchor: `piece-${item.id}`,
        message: counted ? X.summary(counted) : E.STATUS.withheld,
      };
    },
  };
}
// The sheet edits one fact on a specific load. Ignore changes elsewhere
// (for example a journal note), but never reapply a count after the basis
// of that review, a sticker assignment or a remedy has changed.
function observationBasis(b, line) {
  if (!line) return null;
  const issue = line.issue?.id;
  return JSON.stringify([
    b.profile,
    b.stage,
    b.selected,
    E.byId(b.offers, b.selected),
    line.item,
    line.notes,
    line.separate,
    b.worksheets?.placements.filter((r) => r.itemId === line.item.id) ?? [],
    line.quantity,
    X.stickers(b, line.item.id),
    issue ? b.updates.filter((r) => r.entryId === issue) : [],
    issue ? b.worksheets?.losses.filter((r) => r.entryId === issue) : [],
  ]);
}
function separate(book, id, source) {
  const load = E.cargo(book);
  const line = load.lines.find((row) => row.item.id === id);
  const choices = Apart.allow(line, book.stage);
  const fromIssue = source === "issues" && line?.separateConflict && line.issue;
  if (
    !choices.length ||
    !["truck", "items", "issues"].includes(source) ||
    (source === "issues" && !fromIssue) ||
    (source === "items" && !["delivery", "closed"].includes(book.stage))
  )
    throw new Error("Reopen the original separate line.");
  const initial = observationBasis(book, line);
  const { item, quantity } = line;
  const codes = X.stickers(book, id);
  const placement = book.worksheets?.placements.filter((r) => r.itemId === id).at(-1);
  const count = choices.includes("here") && quantity > 1;
  const descriptions = {
    here: [
      "I brought it home",
      quantity === 1
        ? "I can see it here. Keep it off the load and add it to my rooms."
        : `I have all ${quantity} here. Keep the group off the load and add it to my rooms.`,
    ],
    apart: [
      "Withdraw my home check",
      "Keep it off the load. Hide the room and pause its care reminder.",
    ],
    shipment: [
      "Return to shipment list",
      line.separateConflict
        ? "I checked that it belonged on this shipment. Keep the delivery record and any report."
        : `Change the shipment total from ${load.total} to ${load.total + quantity}. I’ll check pickup and delivery separately.${line.personal ? " Hide the room and pause its care reminder." : ""}`,
    ],
  };
  return {
    title: `Kept off the load · ${E.tag(item)}`,
    label: "Save choice",
    observationBook: book,
    separate: true,
    body: html`<h3>${item.label}${quantity > 1 ? ` × ${quantity}` : null}</h3>
      <p>${item.room}${item.fragile ? " · Fragile" : null}</p>
      ${item.type === "box" ? hint("Check this carton only. Contents need their own checks.") : null}
      ${codes.length ? html`<details><summary>Compare mover stickers (${codes.length})</summary><p>${codes.join(", ")}</p></details>` : null}
      ${line.separateConflict ? warning(Apart.conflict) : null}
      <p>Pickup · ${E.instant(line.pickup.occurredAt)} · ${Apart.kept}</p>
      ${line.delivery ? html`<p>Delivery · ${E.instant(line.delivery.occurredAt)} · ${E.observation(line.delivery)}</p>` : null}
      ${line.personal ? html`<p>${Apart.labels.here}${placement ? ` · ${placement.room}` : null}</p>` : null}
      ${line.separate.length ? html`<details><summary>Earlier checks (${line.separate.length})</summary>${line.separate.map((r) => html`<p>${Apart.labels[r.choice]} · ${E.instant(r.occurredAt)}</p>`)}</details>` : null}
      ${group(
        "What have you checked?",
        choices.map(
          (
            key,
          ) => html`<label class="check"><input type="radio" name="choice" value="${key}"><span><strong>${descriptions[key][0]}</strong><br>${descriptions[key][1]}</span></label>
        ${count && key === "here" ? html`<div id="personal-count" hidden>${input("count", "Pieces I can see here", "", { max: 3, mode: "numeric", hint: "For a partial group, cancel and check again later." })}</div>` : null}`,
        ),
      )}
      ${hint("This check never marks a pickup or delivery and never submits a claim. Earlier decisions stay in the history.")}
      ${check("confirmed", "I checked the label and what will change.", false)}`,
    apply(n, data) {
      const latest = E.cargo(n);
      const current = latest.lines.find((row) => row.item.id === id);
      if (
        initial !== observationBasis(n, current) ||
        (data.get("choice") === "shipment" && latest.total !== load.total)
      )
        throw new Error("The move or status changed. Reopen this line.");
      const choice = Apart.decision(current, n.stage, data);
      n.separate ??= [];
      n.separate.push(E.make(choice));
      const anchor =
        source === "items"
          ? `${choice.choice === "here" || (choice.choice === "shipment" && line.received) ? "home" : "unpack"}-${id}`
          : fromIssue
            ? `issue-${fromIssue.id}`
            : `piece-${id}`;
      return { page: source, anchor, message: Apart.labels[choice.choice] };
    },
  };
}
function observe(b, id, mode, unpacking = false) {
  const line = E.cargo(b).lines.find((l) => l.item.id === id);
  if (
    !line ||
    !["pickup", "delivery"].includes(mode) ||
    (unpacking && !["delivery", "closed"].includes(b.stage))
  )
    throw new Error("Reopen the pickup or delivery list.");
  Apart.requireOrdinary(line);
  const initial = observationBasis(b, line);
  const editor = line.quantity > 1 ? groupObservation(line, mode) : oneObservation(line, mode);
  const codes = X.stickers(b, id);
  return {
    ...editor,
    observationBook: b,
    body: html`
      ${line.quantity > 1 ? html`<p>${line.item.room}</p>` : null}
      ${line.item.fragile ? html`<p class="caption">Fragile</p>` : null}
      ${line.item.type === "box" ? html`<p class="caption">This check covers the carton alone.</p>` : null}
      ${codes.length ? html`<details><summary>Compare mover stickers (${codes.length})</summary><p>${codes.join(", ")}</p></details>` : null}
      ${editor.body}`,
    apply(n, fd) {
      const now = E.cargo(n).lines.find((l) => l.item.id === id);
      if (initial !== observationBasis(n, now))
        throw new Error("The move or report changed. Close this review and check the piece again.");
      const keeping =
        mode === "pickup" &&
        (line.quantity === 1 ? read(fd, "status") === "withheld" : fd.has("kept"));
      if (keeping && line.delivery)
        throw new Error(
          "This line already has a delivery check. Review its history before changing pickup.",
        );
      const result = editor.apply(n, fd);
      if (!unpacking) return result;
      const received = E.cargo(n).lines.find((l) => l.item.id === id)?.received;
      return { ...result, page: "items", anchor: `${received ? "home" : "unpack"}-${id}` };
    },
  };
}
function oneObservation(line, mode) {
  const id = line.item.id;
  const keys =
    mode === "delivery"
      ? ["unchecked", "received", "damaged", "missing"]
      : line.delivery
        ? ["loaded"]
        : ["loaded", "withheld"];
  const current = mode === "delivery" ? line.status : line.restored ? null : line.pickup?.status;
  const choose = mode === "pickup" && !current;
  const options = Object.fromEntries(keys.map((k) => [k, E.STATUS[k]]));
  if (choose) options[""] = "Choose what you saw";
  return {
    title: `${E.STAGES[mode]} · ${E.tag(line.item)}`,
    label: "Record observation",
    body: html`
    <p>${line.item.room} · ${line.item.label}</p>
    ${select("status", "What you saw", choose ? "" : (current ?? keys[0]), options)}
    ${input("detail", "Condition or photo reference", null, { type: "area", max: 400, placeholder: "Describe what changed. Keep the original photo separately." })}
    ${timeField()}
    ${hint("This becomes the current status for this piece. The previous record stays in history.")}
    ${
      mode === "delivery" && line.issue
        ? html`${warning("A different status ends this report. Its previous claim and loss values stay in history.")}
      ${check("reviewedLoss", "I checked the change to this loss or damage report.", false)}`
        : null
    }`,
    apply(n, data) {
      const next = read(data, "status");
      if (!keys.includes(next)) throw new Error("Choose a status on this list.");
      if (mode === "delivery" && line.issue && next !== current && !data.has("reviewedLoss"))
        throw new Error("Confirm the changed loss or damage report before saving.");
      n.conditions.push(
        E.make(
          {
            subjectId: id,
            status: read(data, "status"),
            detail: optional(data, "detail"),
            offerId: n.selected,
          },
          readTime(data),
        ),
      );
      return { anchor: `piece-${id}`, message: "Observation recorded." };
    },
  };
}
function journal(_b, id) {
  const hold = id === "hold";
  return {
    title: hold ? "Record a delivery hold" : "Add a truck note",
    label: "Keep note",
    body: html`
    ${select("kind", "About", hold ? "note" : "crew", E.JOURNAL)}
    ${input("detail", "What happened?", null, { required: true, type: "area", max: 500, placeholder: hold ? "Who has the goods? What did they require to release them?" : "Company, truck markings, what changed or photo reference" })}
    ${timeField()}${publicNote()}`,
    apply(n, data) {
      n.journal.push(
        E.make({ kind: read(data, "kind"), detail: read(data, "detail") }, readTime(data)),
      );
      return { page: "truck", message: "Truck note added." };
    },
  };
}
function issue(b, id) {
  const i = E.byId(E.issues(b), id);
  return {
    title: "Outcome & status",
    label: "Update my record",
    body: html`
    ${i.kind === "release" ? ReleaseView.identity(b, i.source) : html`<p>${i.title}</p>`}
    ${input("remedy", "What would resolve this?", i.update?.remedy, { type: "area", max: 300 })}
    ${money("amount", "Amount you’re requesting, if known", i.update?.amount)}
    ${select("state", "Your record", i.state, E.ISSUE)}
    ${hint("Open drafts include the requested remedy and amount. This updates your local record only. It can’t submit a request, transfer money or mark an item as delivered.")}`,
    apply(n, data) {
      if (i.kind === "release") Release.requireCurrent(n, id, i.revision);
      const outcomes = i.kind === "release" ? n.deliveryReports.outcomes : n.updates;
      outcomes.push(
        E.make({
          entryId: id,
          state: read(data, "state"),
          remedy: optional(data, "remedy"),
          amount: E.readUSD(read(data, "amount")),
        }),
      );
      return { anchor: `issue-${id}`, message: "Status saved." };
    },
  };
}

function writing(b, id, action) {
  const offer = E.byId(b.offers, id);
  const title = {
    questions: "Questions for the mover",
    clarify: "Clarify the terms",
    estimateRequest: "Ask for an estimate",
    correction: "Request corrections",
    namedCorrection: "Request corrections",
    draft: "Review your draft",
  }[action];
  const incident = action === "draft" ? E.byId(E.issues(b), id) : null;
  const review =
    action === "draft"
      ? E.draft(b, incident)
      : {
          text:
            action === "estimateRequest"
              ? N.request(b, id)
              : action === "clarify"
                ? Agreement.request(b, offer)
                : action === "questions"
                  ? E.offerReview(b, offer).questions
                  : S.discrepancyRequest(b, offer, action === "namedCorrection"),
          gaps: [
            action === "estimateRequest"
              ? "Review the cities, dates and access needs you want to share."
              : "Compare this with the original and edit it before sharing.",
          ],
        };
  const lineBasis = (book, issue) =>
    issue?.line ? JSON.stringify([book.demo, issue, observationBasis(book, issue.line)]) : null;
  const checkedLine = lineBasis(b, incident);
  return {
    title,
    verifyDraft(current) {
      if (checkedLine) {
        const now = current && E.byId(E.issues(current), id);
        if (!now || checkedLine !== lineBasis(current, now))
          throw new Error(
            "The pickup, delivery or report changed. Review the current issue before sharing.",
          );
        E.draft(current, now);
      }
      if (incident?.kind !== "release") return;
      Release.requireCurrent(current, id, incident.revision);
      if (
        JSON.stringify(E.linkedPayments(current, incident.offer)) !==
        JSON.stringify(E.linkedPayments(b, incident.offer))
      )
        throw new Error("The linked payments changed. Review the current record before sharing.");
    },
    body: html`
    <p>Nothing is sent or filed. Verify dates, amounts and requirements directly. Changes to the draft last until you close it.</p>
    ${incident?.line ? html`<p>This asks about one report. To request a specific payment for lost or damaged property, go to Issues and prepare a written claim.</p>` : null}
    <ul>${review.gaps.map((g) => html`<li>${g}</li>`)}</ul>
    ${
      action === "correction" && S.review(b, offer).differences.length
        ? html`<p>Names of individual pieces are left out.</p>
    ${button("includeNames", "Include names of pieces with different counts", "outline small", null, id)}`
        : null
    }
    ${
      action === "namedCorrection"
        ? html`${warning("This draft names pieces with different counts. Review the labels for private details.")}
    ${button("excludeNames", "Return to a draft without item names", "outline small", null, id)}`
        : null
    }
    ${action === "draft" ? V.options(b, E.byId(E.issues(b), id)) : null}
    ${action === "estimateRequest" ? N.choices(b, id) : null}
    ${draftTools(review.text)}`,
  };
}

function draftTools(text) {
  return html`${input("draft", "Editable text", text, { type: "area", max: 200000 })}
    <div class="actions">${button("saveText", "Save text", "solid", "save")}${button("print", "Print draft", "outline", "print", "draft")}${button("copy", "Copy text", "link", "copy")}</div>
    <p class="caption">Leave out access codes and sensitive personal details. Homer checks common patterns before saving, copying or printing here. A separate text file is unencrypted.</p>`;
}

export function bidDraft(preview, selection) {
  return {
    title: `Questions · ${preview.label}`,
    verifyDraft: preview.verifyDraft,
    returnPair: selection,
    body: html`${preview.disputed ? warning("Check the original first. Use an independently listed office for any questions about the offer or payee.") : null}
    <p>For this version only. Read and edit before sharing. Nothing is sent. Done returns to the comparison.</p>
    ${draftTools(preview.text)}`,
  };
}
function remove(b, id, key) {
  const labels = {
    offers: "offer",
    items: "piece",
    entries: "ledger entry",
    checks: "check",
    journal: "note",
    conditions: "observation",
    updates: "outcome",
    bookings: "reservation",
  };
  const effects = {
    offers:
      "Its checks, comparisons and shipment sizes will also be removed. Revisions, payments, charges and observations stay in your records without this link." +
      (b.shifts?.some((row) => row.shift.offerId === id)
        ? " Crew logs keep their times and prices and lose this link."
        : ""),
    items:
      "This removes its size, group, mover stickers, bid counts, pickup and delivery records, personal checks, loss amounts, outcomes and new room history.",
    entries: "This also removes the linked outcome and any shipment size on this request.",
    checks: "An earlier check may become current again.",
    conditions:
      "This can change the current status. Any linked outcome or personal check will be removed. Rooms and care dates with no remaining proof will be erased.",
    bookings: "An earlier version of this reservation may become active again.",
    updates: "An earlier outcome may become current again.",
  };
  const row = E.byId(b[key], id);
  if (key === "conditions" && row.status === "withheld") {
    const related = b.separate?.filter((r) => r.pickupId === id).length ?? 0;
    if (related)
      effects.conditions = `This removes the pickup and ${related === 1 ? "one linked household check" : `all ${related} linked household checks`}. Earlier pickup records may become current. Rooms and care dates with no remaining proof will be erased.`;
  }
  const service = key === "bookings" && E.utilityHome(row.kind);
  if (service) {
    labels.bookings = "utility date";
    effects.bookings =
      "This reopens the check at this home. An earlier date may return. No service will change.";
  }
  const title = service
    ? `${row.label} · ${E.dayName(row.startOn)}`
    : row.terms
      ? E.offerReference(b, row)
      : row.label || row.reason || row.detail || row.remedy || E.instant(row.occurredAt);
  return {
    title: `Remove this ${labels[key]}?`,
    label: "Remove from this move",
    danger: true,
    body: html`<p>${title}</p><p>${effects[key]}</p>
    ${warning("This can’t be undone in this tab. Copies you’ve already saved will be unchanged.")}`,
    apply(n) {
      E.forget(n, key, id);
      return {
        ...(key === "items" ? { anchor: `piece-${id}` } : {}),
        message: "Removed from this move.",
      };
    },
  };
}

export function record(action, b, id, extra) {
  const forms = {
    profile: editMove,
    release: ReleaseView.form,
    releaseContact: ReleaseView.update,
    removeRelease: ReleaseView.remove,
    ways: Ways.form,
    rate: Y.rate,
    costOption: Y.optionForm,
    erasePrice: Y.erase,
    coverage: Y.coverage,
    stage,
    book: booking,
    offer,
    readOffer: Agreement.paste,
    leadOffer,
    lead: N.profile,
    contact: N.contact,
    eraseLead: N.remove,
    linkLead: N.connect,
    choose,
    check: registration,
    access: Q.access,
    size: C.sizing,
    loadCheck: C.loadCheck,
    rental: D.rental,
    eraseRental: D.eraseRental,
    eraseDates: D.eraseDates,
    placement: H.placement,
    erasePlacement: H.erase,
    scope: Q.scope,
    eraseScope: Q.eraseScope,
    measurement: V.edit,
    loss: V.lossForm,
    eraseValues: V.erase,
    item,
    list: Roster.entry,
    entry,
    observe,
    separate,
    unpack: (book, subject) => observe(book, subject, "delivery", true),
    journal,
    stickers: L.labels,
    eraseStickers: L.erase,
    issue,
    remove,
  };
  if (
    ["draft", "questions", "clarify", "correction", "namedCorrection", "estimateRequest"].includes(
      action,
    )
  )
    return writing(b, id, action);
  return Object.hasOwn(forms, action) ? forms[action](b, id, extra) : null;
}
export function help(state, lang) {
  return FileView.help(state, lang);
}
export function contacts(b) {
  const p = b.profile,
    r = E.route(p);
  const diy = !E.withMover(b);
  const branch = (profile, title) => {
    const record = E.route(profile);
    return html`<section class="hotline"><h3>${title}</h3>
      <p class="hotline-number">${E.SOURCE[record.source]} · <a href="tel:${record.phone}">${record.phone}</a></p>
      <div class="actions">${U.link(record.complaint, "Complaint options")}${record.key === "interstate" ? U.link("federalRefusal", "Evidence for a refusal complaint") : U.link("guide", "Moving guide")}</div></section>`;
  };
  return {
    title: "Goods held or price changed?",
    body: html`<p>Put your safety first. If you’re in immediate danger, call local emergency services.</p>
    <div class="actions">${button("quickRelease", "Record a delivery problem", "solid", "plus")}</div>
    <div class="actions">${button("paymentHelp", "Before you pay", "outline", "money")}${button("sent", "I sent money or a code", "link", "help")}</div>
    ${Verify.start()}
    ${diy ? warning("Ask the rental, labor, storage or insurance provider for the process that covers your service. These agency contacts are for household goods movers.") : null}
    ${
      r.key === "unknown"
        ? html`<p>Confirm the route for the entire shipment. Use the contact that applies.</p>
      ${branch({ ...p, fromState: "WA", toState: "WA" }, "Wholly inside Washington")}
      ${branch({ ...p, fromState: "WA", toState: "OR" }, "Between US states")}
      <p class="caption">For a move inside another state, ask that state’s transportation or consumer protection office.</p>`
        : r.key === "state"
          ? U.regulator(p, true)
          : branch(p, r.key === "washington" ? "Wholly inside Washington" : "Between US states")
    }
    <div class="actions">${button("bill", "Check a bill against receipts", "outline", "file")}</div>
    <h3>Ask the carrier</h3>
    <p>“What is the written reason for the hold? Where are my goods? Please give me the exact amount and conditions for release, the carrier’s legal name and a supervisor’s number.”</p>
    <p>“Please send an itemized change showing work, rates, quantities, credits and the approval you relied on. I’m asking for information only.”</p>
    <div class="actions">${button("holdNote", "Keep a dated note", "solid", "edit")}${button("holdCharge", "Log a demand", "outline", "money")}</div>
    <h3>Keep a record</h3>
    <ol><li>Note the company, truck markings, time and exact request. Contact the company through an independently obtained number to confirm the crew, custody and payee.</li>
    <li>Keep your estimate, bill of lading, any signed changes, receipts and evidence of payment made or offered.</li>
    <li>Keep a dated copy of messages, including any refusal to deliver or disclose the location. Ask the regulator which steps and deadlines apply to your trip.</li></ol>
    ${hint("A regulator complaint is separate from a written claim to your carrier. No call, report or payment is made by this guide.")}`,
  };
}
export function sheet(view) {
  if (view.housing || view.agency) return view.body;
  if (
    view.verify ||
    view.parking ||
    view.services ||
    view.mail ||
    view.night ||
    view.arrival ||
    view.visit ||
    view.deposit ||
    view.cleanout ||
    view.packingCheck ||
    view.briefing ||
    view.claim ||
    view.weight
  )
    return view.body;
  const l = view.worksheet;
  const locale = view.copied?.lang ?? view.fileLang ?? view.paymentPath?.lang ?? l;
  const file = FileWords.text(locale);
  const fileButton = view.fileLang
    ? html`<button type="button" data-act="fileLanguage" class="link" lang="${locale === "es" ? "en" : "es"}">${file("language")}</button>`
    : null;
  const text = (k) => TripWords.say(k, l);
  const top = html`<div class="sheet-top"><h2 id="sheet-title" tabindex="-1">${view.title}</h2>${Urgent.detour(locale)}${iconBtn("close", locale ? file("close") : "Close", "close")}</div>`;
  const worksheet = l
    ? html`<div class="actions">
  <button type="button" data-act="sheetLanguage" class="link" lang="${l === "es" ? "en" : "es"}">${text("language")}</button>
  ${button("clearSheet", text("clear"), "link")}
  </div>`
    : null;
  if (view.space)
    return html`${top}
    <div id="modal" class="space-sheet" role="group" aria-labelledby="sheet-title">
     <div class="sheet-body">${view.body}
       <p class="error" tabindex="-1" role="alert" hidden></p>
     </div>
     <div class="sheet-actions">${view.spaceActions}</div>
    </div>`;
  if (view.paymentPath)
    return html`${top}
    <div id="modal" role="group" data-payment aria-labelledby="sheet-title">
      <div class="sheet-body">
        <button type="button" class="link" data-act="paymentLanguage" lang="${locale === "es" ? "en" : "es"}">${file("language")}</button>
        ${view.body}
        <p class="error" tabindex="-1" role="alert" hidden></p>
      </div>
      <div class="sheet-actions">${button("close", file("done"), "plain")}</div>
    </div>`;
  // A file password is unrelated to a website account. Keep the fields
  // outside a submitting form, including when the user presses Return.
  if (view.copy)
    return html`${top}
    <div id="modal" role="group" data-file-choices aria-labelledby="sheet-title">
      <div class="sheet-body">${fileButton}${view.body}
        <p class="error" tabindex="-1" role="alert" hidden></p>
      </div>
      <div class="sheet-actions">
        ${button("close", view.cancelLabel ?? file(view.label ? "cancel" : "done"), "plain")}
        ${view.label ? button("copyNext", view.label, view.danger ? "danger" : "solid") : null}
      </div>
    </div>`;
  return html`${top}
    <form id="modal" autocomplete="off"${l ? html` novalidate data-worksheet` : view.fileLang ? html` data-file-choices` : null}>
      <div class="sheet-body"${view.calendar ? html` role="region" tabindex="0" aria-labelledby="sheet-title"` : null}>${worksheet}${fileButton}${view.body}
        ${view.reviewTerms ? html`<div id="term-review" tabindex="-1" hidden></div>` : null}
        <p class="error" tabindex="-1" role="alert" hidden></p>
        ${l ? html`<button type="button" class="link" data-act="correctSheet" hidden>${l === "es" ? "Ir al campo" : "Go to field"}</button>` : null}
      </div>
      <div class="sheet-actions">
        ${button("close", view.copied ? (locale === "es" ? "Volver al texto" : "Back to text") : view.returnPair && (view.trio || view.returnTrio) ? "Back to two offers" : view.returnTrio ? "Back to three offers" : l ? text("done") : file(view.label && !view.temporary ? "cancel" : "done"), "plain")}
        ${view.label ? html`<button class="${view.danger ? "danger" : "solid"}" type="submit" ${view.submitDisabled || view.roster === "review" || view.dayReview?.focused ? "disabled" : ""}>${view.label}</button>` : null}
      </div>
    </form>`;
}
