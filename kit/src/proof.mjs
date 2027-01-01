import * as E from "./engine.mjs";
import * as M from "./measure.mjs";
import * as X from "./planning.mjs";
import * as R from "./records.mjs";
import * as ReleaseView from "./releaseui.mjs";
import * as U from "./ui.mjs";

const { html, input, button, datalist, warning, money, check } = U;
const hint = (value) => html`<p class="caption">${value}</p>`;

const fields = (reading) => html`
  ${U.pair(
    input("volumeCuFt", "Volume (ft³)", reading?.volumeCuFt, {
      mode: "decimal",
      max: 14,
      placeholder: "1,240",
    }),
    input("weightLb", "Weight (lb)", reading?.weightLb, {
      mode: "decimal",
      max: 14,
      placeholder: "8,500",
    }),
  )}
  ${hint("Use the figures reported for this version. Leave units you weren’t given blank. Homer never converts between weight and volume.")}`;
export function optionalFields() {
  return html`<details class="reading" id="shipment-fields"><summary>Shipment size, if stated</summary>${fields(null)}</details>`;
}
export function add(b, id, data, allowed = true) {
  const entry = M.read(data);
  if (!entry) return;
  if (!allowed)
    throw new Error(
      "Shipment size belongs on an offer or extra request. Check the event or clear the figures.",
    );
  R.put(b, "measurements", "entryId", id, E.make({ entryId: id, ...entry }));
}
function revision(book, id) {
  // The copy being saved is a fresh clone. Check the specific parent and
  // measurement, including a possible withdrawal or changed reference.
  const entry = E.byId(book.entries, id);
  const parent = entry?.offerId ? E.byId(book.offers, entry.offerId) : null;
  return JSON.stringify([E.byId(book.offers, id), entry, parent, M.measurement(book, id)]);
}

export function edit(b, id) {
  const old = M.measurement(b, id);
  const offer = E.byId(b.offers, id);
  const request = E.byId(b.entries, id);
  if (!offer && request?.kind !== "extra_requested")
    throw new Error("This record is no longer available.");
  const title = offer
    ? E.offerLabel(offer)
    : `${E.priceText(request.amount)} requested · ${E.instant(request.occurredAt)}`;
  const expected = revision(b, id);
  const session = E.localJourney(b);
  const linkedID = request?.offerId ?? null;
  const choices = new Map(
    b.offers.filter((o) => o.kind !== "proposed").map((o) => [o.id, JSON.stringify(o)]),
  );
  const canLink = !!request && choices.size > 0;
  const linkedOffer = E.byId(b.offers, linkedID);
  return {
    title: "What size did they give?",
    label: "Update record",
    body: html`<p>${title}</p>
     ${linkedOffer ? hint(`Linked to ${E.offerLabel(linkedOffer)}`) : null}
     ${fields(old)}
     ${
       old
         ? html`${warning("This replaces the current figures in this copy. Keep the original paperwork. To withdraw both, clear both fields and confirm below.")}
       ${check("clearFigures", "Remove both figures from this copy", false)}`
         : null
     }
     ${
       !canLink
         ? null
         : linkedID
           ? html`<details><summary>Correct the linked offer</summary>
       ${U.offerSelect(b, linkedID)}
       ${hint("Check the original request against the company and terms. Payments and their links stay unchanged.")}
       ${check("changeReference", "I checked the paperwork and want to change this link", false)}</details>`
           : html`${U.offerSelect(b, null)}
       ${hint("Only link a document after checking who requested the charge and which terms applied then. This leaves the time and payments unchanged.")}`
     }
       `,
    apply(n, fd) {
      const stale = "These terms or figures changed. Reopen the record before saving.";
      if (E.localJourney(n) !== session || revision(n, id) !== expected) throw new Error(stale);
      const nextID = fd.has("offerId") ? fd.get("offerId") || null : linkedID;
      const changing = nextID !== linkedID;
      if (changing) {
        if (
          !canLink ||
          (nextID &&
            (!choices.has(nextID) ||
              choices.get(nextID) !== JSON.stringify(E.byId(n.offers, nextID))))
        )
          throw new Error(stale);
        if (linkedID && fd.get("changeReference") !== "on")
          throw new Error("Confirm that you checked the paperwork before changing this link.");
      }
      const row = M.read(fd);
      const withdraw = fd.get("clearFigures") === "on";
      if (withdraw && (!old || row))
        throw new Error("Clear both fields to remove the figures, or uncheck the removal.");
      if (old && !row && !withdraw)
        throw new Error("Confirm that you want to remove both figures, or enter a value.");
      if (!old && !row && !changing)
        throw new Error("Add a reported size or link a relevant offer.");
      if (changing) E.byId(n.entries, id).offerId = nextID;
      if (
        withdraw ||
        (row && (old?.weightLb !== row.weightLb || old?.volumeCuFt !== row.volumeCuFt))
      )
        R.put(n, "measurements", "entryId", id, row ? E.make({ entryId: id, ...row }) : null);
      return {
        anchor: offer ? `offer-${id}` : null,
        message: withdraw ? "Figures removed from this copy." : "Shipment record updated.",
      };
    },
  };
}
export function sizeKey(b, o) {
  return ["Reported shipment", M.summary(M.measurement(b, o.id))];
}
export function offerControl(b, o) {
  const size = M.measurement(b, o.id);
  return html`<div class="line size-key">${size ? html`<span>Reported · ${M.summary(size)}</span>` : null}
    ${button("measurement", size ? "Edit shipment size" : "Add shipment size", "link", null, o.id)}</div>`;
}
export function demand(b, row) {
  const detail = M.comparison(b, row);
  const offer = E.byId(b.offers, row.offerId);
  const totals = E.balance(b, row.offerId);
  const ledger = E.receipts(b, row.offerId);
  const linked = ledger.included;
  const data = [];
  if (offer) {
    data.push(
      [E.OFFER[offer.kind], E.priceText(offer.terms.total)],
      [
        "Net paid on linked terms",
        linked ? E.dollars(totals.linked) : "No linked payments or refunds",
      ],
    );
    if (totals.difference !== null && linked && !ledger.warning)
      data.push(["Reference less net paid", E.dollars(totals.difference)]);
  }
  if (detail.original || detail.reported) {
    data.push(
      ["Stated on offer", M.summary(detail.original)],
      ["Stated at request", M.summary(detail.reported)],
    );
    if (detail.change) data.push(["Change reported", detail.change]);
  }
  return html`<div class="basis">
    ${ledger.warning ? warning(ledger.warning) : null}
    ${data.length ? datalist(data) : null}
    ${detail.note ? hint(detail.note) : null}
    ${detail.gap ? hint(detail.gap) : null}
    ${hint("Compare the inventory on the original paperwork with the list at the request. This guide has no saved history of your items at those dates.")}
    ${hint("The request hasn’t been added to the price or counted as a payment. Check your receipts.")}
    <div class="actions">${offer ? button("measurement", detail.original ? "Edit size on offer" : "Size on offer", "link", null, offer.id) : null}
    ${button("measurement", detail.reported ? "Edit request figures" : offer ? "Size at request" : "Link offer or size", "link", null, row.id)}</div>
    <div class="actions">${button("checkPrice", "Check a price change", "outline")}</div>
    ${hint("Use public guidance without including your move or saving your answers.")}
  </div>`;
}

export function lossForm(b, id) {
  const issue = E.byId(E.issues(b), id);
  if (!issue?.line || issue.state === "resolved") throw new Error("The issue is no longer open.");
  const old = M.loss(b, id);
  return {
    title: "Record loss values",
    label: "Save values",
    body: html`<p>${issue.title} · ${issue.line.item.label}</p>
   <p>${issue.line.quantity > 1 ? "Enter the combined values for this report. Homer won’t multiply by the group count." : "Enter values for this piece only."} Leave unknowns blank. Set the amount you are asking for separately in Outcome & status.</p>
   ${Object.entries(M.VALUES).map(([key, label]) => money(key, label, old?.[key]))}
   ${hint("Keep receipts, the valuation terms and any repair quote. A value here does not establish what is covered or payable.")}
   ${old ? hint("This replaces the earlier values for this issue.") : null}`,
    apply(n, fd) {
      const values = Object.fromEntries(
        Object.keys(M.VALUES).map((k) => [k, E.readUSD(String(fd.get(k) ?? ""))]),
      );
      if (!Object.values(values).some(Boolean))
        throw new Error(
          "Enter at least one value. To remove earlier values use Remove loss values.",
        );
      R.put(n, "losses", "entryId", id, E.make({ entryId: id, ...values }));
      return {
        anchor: `issue-${id}`,
        message: "Loss values recorded. The amount requested is unchanged.",
      };
    },
  };
}
export function erase(b, id) {
  const vals = M.loss(b, id);
  if (!vals) throw new Error("These values are no longer available.");
  return {
    title: "Remove loss values?",
    label: "Remove values",
    danger: true,
    body: html`${datalist(M.lossRows(vals))}
    ${warning("This keeps the report, your requested remedy and any earlier downloads. You can’t undo the removal here.")}`,
    apply(n) {
      R.put(n, "losses", "entryId", id, null);
      return { message: "Values removed from this copy." };
    },
  };
}
export function detail(b, i) {
  if (i.kind === "release") return ReleaseView.card(b, i);
  if (!i.line) return demand(b, i.source);
  const vals = M.loss(b, i.id);
  return html`${vals ? datalist(M.lossRows(vals)) : null}
    <div class="actions">
    ${i.state === "resolved" ? null : button("loss", vals ? "Edit loss values" : "Record loss values", "link", null, i.id)}
    ${vals ? button("eraseValues", "Remove loss values", "link", "bin", i.id) : null}</div>`;
}
export function historicalValues(b, issues) {
  const active = new Set(issues.map((i) => i.id));
  const previous = b.worksheets?.losses.filter((v) => !active.has(v.entryId)) ?? [];
  if (!previous.length) return null;
  return html`<details><summary>Earlier loss values (${previous.length})</summary>
   ${hint("A later report replaced these issues. These amounts are left out of new drafts.")}
   ${previous.map((row) => {
     const report = E.byId(b.conditions, row.entryId);
     return html`<article><h3>${E.tag(E.byId(b.items, report.subjectId))} · ${E.observation({ ...report, count: X.countFor(b, report.id) })}</h3><small>${E.instant(report.occurredAt)}</small>
       ${datalist(M.lossRows(row))}${button("eraseValues", "Remove loss values", "link", "bin", row.entryId)}</article>`;
   })}</details>`;
}
export function options(b, i) {
  const ledger = E.receipts(b, i.offer?.id ?? null);
  const count = ledger.included;
  return html`<fieldset data-review="${i.id}"><legend>Include in this draft</legend>
    ${hint("Only add information you want the recipient to read. Changing a choice rebuilds the text below.")}
    ${i.kind === "release" ? ReleaseView.options(b, i) : check("includeNotes", i.line ? "Pickup and delivery notes for this piece" : "My note about this request", false)}
    ${M.loss(b, i.id) ? check("includeLoss", "Declared, replacement and repair values on this report", false) : null}
    ${ledger.warning ? warning(ledger.warning) : null}
    ${count ? check("includePayments", `Linked payments and refunds (${count}), without notes`, false) : null}
  </fieldset>`;
}
export function rebuild(b, id, fd) {
  return E.draft(b, E.byId(E.issues(b), id), {
    includeNotes: fd.has("includeNotes"),
    includeReleaseAmounts: fd.has("includeReleaseAmounts"),
    followups: [...fd.keys()].filter((k) => k.startsWith("follow-")).map((k) => k.slice(7)),
    includeLoss: fd.has("includeLoss"),
    includePayments: fd.has("includePayments"),
  }).text;
}
