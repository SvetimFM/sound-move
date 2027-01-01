import * as Aid from "./assistance.mjs";
import * as CallWords from "./callwords.mjs";
import * as E from "./engine.mjs";
import * as Incident from "./incident.mjs";
import * as Release from "./releases.mjs";
import * as U from "./ui.mjs";

const { html, input, money, button, select, group, warning, check } = U;
const hint = (text) => html`<p class="caption">${text}</p>`;
const read = (fd, k) => String(fd.get(k) ?? "").trim();
const saved = (id, message) => ({ page: "issues", anchor: `issue-${id}`, message });
const version = (b, o) =>
  `${b.offers.indexOf(o) + 1} · ${E.offerLabel(o)} · ${E.ROLE[o.terms.role]}${o.terms.carrier ? ` · Named carrier ${o.terms.carrier}` : ""} · ${E.instant(o.occurredAt)}`;
const entry = (b, id) => {
  const report = b.deliveryReports?.reports.find((r) => r.id === id);
  if (!report) throw new Error("This delivery report is no longer available.");
  return report;
};

export function form(b) {
  const offers = b.offers.filter((o) => o.kind !== "proposed");
  return {
    title: "Record a delivery problem",
    label: "Save report",
    body: html`<p>Choose what happened. Everything else is optional. Save the original messages and paperwork separately.</p>
      ${select("kind", "What happened?", "", { "": "Choose one", ...Release.KIND })}
      ${hint("A missed window or no reply can be recorded without assuming a refusal.")}
      ${input("company", "Company you spoke to", "", { max: 120, hint: "Public business name only" })}
      ${offers.length ? select("offerId", "Link one reviewed version", "", { "": "No linked offer", ...Object.fromEntries(offers.map((o) => [o.id, version(b, o)])) }) : null}
      ${input("note", "Your note", "", { type: "area", max: 500, hint: "Include when this happened. Leave out access codes, addresses and account details." })}
      ${group(
        "If money came up",
        html`
        ${hint("Enter only what you know. Leave unknown amounts blank. These figures stay out of the payment ledger.")}
        ${money("demand", "Amount they requested")}
        ${select("basis", "How they described it", "unknown", Release.BASIS)}
        ${money("offered", "Amount you offered")}
        ${money("paid", "Amount you actually paid")}
        ${hint("Keep proof of each amount. They can overlap. Check receipts separately under Money.")}`,
      )}
      ${hint("This records the time you save here. Nothing is filed or sent. Use Save copy before closing.")}`,
    apply(n, fd) {
      const kind = read(fd, "kind");
      if (!kind) throw new Error("Choose what happened before saving this report.");
      const offerId = read(fd, "offerId") || null;
      if (
        offerId &&
        !offers.some(
          (o) =>
            o.id === offerId && JSON.stringify(o) === JSON.stringify(E.byId(n.offers, offerId)),
        )
      )
        throw new Error("Review the current offer version first.");
      const row = E.make({
        offerId,
        report: {
          kind,
          company: read(fd, "company") || null,
          note: read(fd, "note") || null,
          basis: read(fd, "basis") || "unknown",
          demanded: E.readUSD(read(fd, "demand")),
          offered: E.readUSD(read(fd, "offered")),
          paid: E.readUSD(read(fd, "paid")),
        },
      });
      Release.use(n).reports.push(row);
      return saved(row.id, "Report added. Use Save copy to keep it.");
    },
  };
}

export function update(b, id) {
  const r = entry(b, id),
    rev = Release.revision(b, id);
  return {
    title: "Add a follow-up",
    label: "Save follow-up",
    body: html`${identity(b, r)}
      ${select("kind", "What changed?", "", { "": "Choose one", ...Release.CONTACT })}
      ${input("detail", "What happened or needs correcting?", "", { type: "area", max: 500, required: true, hint: "Include when it happened. Leave out access codes, addresses and account details." })}
      ${hint("A correction keeps the original for reference and leaves its figures out of the next draft.")}
      ${hint("A follow-up records the current time. Check the pieces separately under Truck and change Outcome & status when you’re ready.")}`,
    apply(n, fd) {
      Release.requireCurrent(n, id, rev);
      const kind = read(fd, "kind"),
        detail = read(fd, "detail");
      if (!kind || !detail) throw new Error("Choose an update and describe what happened.");
      n.deliveryReports.contacts.push(E.make({ reportId: id, contact: { kind, detail } }));
      return saved(id, "Follow-up saved. Your issue status and truck count are unchanged.");
    },
  };
}

export function remove(b, id, updateID) {
  const r = entry(b, id),
    rev = Release.revision(b, id);
  const log = Release.contacts(b, id),
    outcomes = Release.outcomes(b, id);
  const update = updateID ? E.byId(log, updateID) : null;
  if (updateID && !update) throw new Error("Review the latest follow-ups.");
  return {
    title: update ? "Remove this follow-up?" : "Remove this report?",
    label: update ? "Remove follow-up" : "Remove report",
    danger: true,
    body: html`${identity(b, r)}
      ${
        update
          ? html`<p>Follow-up ${log.indexOf(update) + 1} · ${Release.CONTACT[update.contact.kind]} · Recorded ${E.instant(update.occurredAt)}</p><p>${update.contact.detail}</p>
        ${
          update.contact.kind === "correction"
            ? warning(
                log.some((u) => u.id !== updateID && u.contact.kind === "correction")
                  ? "Another correction remains. New drafts will still leave out the original account and amounts."
                  : "Removing the last correction restores the original account and any reported request in new drafts.",
              )
            : null
        }`
          : html`<p>This removes the report, all its follow-ups (${log.length}) and its outcome history (${outcomes.length}).</p>`
      }
      ${warning("This can’t be undone here. Offers, payments, truck records and older downloads are unchanged.")}`,
    apply(n) {
      Release.requireCurrent(n, id, rev);
      if (update) {
        n.deliveryReports.contacts = n.deliveryReports.contacts.filter((u) => u.id !== updateID);
        return { ...saved(id, "Follow-up removed."), removedContact: id };
      }
      Release.remove(n, id);
      return { page: "issues", message: "Delivery report and its history removed." };
    },
  };
}

function evidence(b, refusal) {
  const route = E.withMover(b) ? E.route(b.profile).key : "other";
  const federal = route === "interstate" && refusal;
  const list = federal
    ? [
        "Written estimate",
        "Bill of lading",
        "Receipt for payment made or offered",
        "Record of refusal to deliver or give a location after payment",
        "Amount the mover asked for to deliver",
      ]
    : [
        "Agreement and delivery window",
        "Inventory and shipping papers",
        "Requests for money and proof of payment made or offered",
        "Messages, attempts to reach the office and replies",
      ];
  let info;
  if (federal)
    info = html`<p>For an interstate household shipment, ask FMCSA which complaint applies. If a document is missing, ask about another category.</p>${U.link("federalRefusal", "FMCSA document list")}`;
  else if (route === "interstate")
    info = html`<p>Check the delivery window and request the status in writing. Ask FMCSA about an interstate household shipment.</p>${U.link("federalFAQ", "FMCSA complaints and claims")}`;
  else if (route === "washington")
    info = html`<p>If the entire household move is within Washington, contact UTC. If safe, try a supervisor first.</p>${U.link("waHelp", "Washington UTC complaint help")}`;
  else info = html`<p>${Aid.words.route[0]}</p>`;
  return html`<details><summary>Records to look for</summary>
    <p>Keep the originals. A note in this guide can help you find them.</p>
    <ul>${list.map((t) => html`<li>${t}</li>`)}</ul>${info}
    ${hint("A complaint is separate from a written claim to a carrier. Homer never submits either.")}</details>`;
}

const { reportLabel } = Release;
export function identity(b, r) {
  return html`<p>${Release.current(b, r).title}</p><small>${reportLabel(b, r)} · Recorded ${E.instant(r.occurredAt)}</small>`;
}
function history(b, r, preview = false, page = 0) {
  const { log, focus, corrected, released, demand, details } = Release.review(b, r);
  const o = E.byId(b.offers, r.offerId),
    v = r.report;
  const updates = Incident.segment(log, page, preview);
  const changed = log.findLastIndex((u) => u.contact.kind === "correction");
  const correction = changed < 0 ? -1 : Math.floor((log.length - 1 - changed) / Incident.batch);
  const updated = focus !== "original";
  const original = html`
    ${updated ? html`<p>${corrected ? null : html`<strong>Original report</strong> · `}${Release.KIND[v.kind]}</p>` : null}
    ${v.company ? html`<p>Reported company · ${v.company}</p>` : null}
    <small>${o ? `Linked version ${version(b, o)}` : "No linked offer"}</small>
    ${v.note ? html`<p>${v.note}</p>` : null}
    ${
      demand || details.length
        ? html`<div class="line">${[demand, ...details].filter(Boolean).map((t) => html`<p>${t}</p>`)}
      ${hint("Reported amounts can overlap. They have no effect on the ledger.")}</div>`
        : null
    }`;
  return html`
    ${corrected ? html`${warning("A correction was recorded. Review the original and the updates together. Drafts leave out the earlier figures.")}<details><summary>Original report before correction</summary>${original}</details>` : original}
    ${
      log.length
        ? html`<details open id="records-contacts-${r.id}" tabindex="-1"><summary>Follow-ups (${log.length})</summary>
      ${Incident.steps(updates, r.id, "contacts", correction)}
      ${updates.entries.map(({ row: u, position }) => {
        const name = `Follow-up ${position}`;
        const remove = html`Remove follow-up<span class="sr"> · ${reportLabel(b, r)} · ${name}</span>`;
        return html`<div class="line"><small>${name} · ${Release.CONTACT[u.contact.kind]} · Recorded ${E.instant(u.occurredAt)}</small>
       <p>${u.contact.detail}</p>${preview ? null : button("removeRelease", remove, "link", "bin", r.id, u.id)}</div>`;
      })}</details>`
        : null
    }
    ${released ? hint("Check each piece separately. A release or partial delivery note leaves the truck count and issue status unchanged.") : null}`;
}

export function preview(b) {
  if (!b.deliveryReports) return null;
  return html`<details><summary>Delivery reports (${b.deliveryReports.reports.length})</summary>
    ${b.deliveryReports.reports.map(
      (r) => html`<section><h3>${Release.current(b, r).title}</h3>
      <small>${reportLabel(b, r)} · Recorded ${E.instant(r.occurredAt)}</small>${history(b, r, true)}
      ${Release.outcomes(b, r.id).map((u) => html`<p>${E.instant(u.occurredAt)} · ${E.ISSUE[u.state]} · ${u.remedy} ${u.amount ? E.priceText(u.amount) : null}</p>`)}</section>`,
    )}
  </details>`;
}
export function card(b, i, state = {}) {
  const r = i.source;
  const label = reportLabel(b, r);
  const describe = (title) => html`${title}<span class="sr"> · ${label}</span>`;
  const outcomes = Release.outcomes(b, i.id);
  const shown = state.history?.id === r.id ? state.history : {};
  const portion = Incident.segment(outcomes, shown.outcomes);
  const { refusal, released } = Release.review(b, r);
  return html`<li class="incident" tabindex="-1" id="issue-${r.id}">
    <small>${label} · ${E.ISSUE[i.state]} · Recorded ${E.instant(r.occurredAt)}</small>
    <h3>${i.title}</h3>
    <div class="actions">
      ${button("releaseContact", describe("Add a follow-up"), "outline", "plus", r.id)}
      ${i.state !== "resolved" ? button("draft", describe("Review delivery request"), "link", "file", r.id) : null}
      ${button("contacts", "Call options", "link", "phone")}
      ${button("agencyOpen", describe(html`${CallWords.words.entry[0]} · <span lang="es">Español</span>`), "link", null, r.id)}
      ${released ? button("checkDelivery", "Check what arrived", "link", "truck") : null}
    </div>
    ${history(b, r, false, shown.contacts)}
    ${evidence(b, refusal)}
    ${
      outcomes.length
        ? html`<details id="records-outcomes-${r.id}" tabindex="-1" ${shown.outcomes !== undefined ? "open" : null}><summary>Outcome history (${outcomes.length})</summary>
      ${Incident.steps(portion, r.id, "outcomes")}
      ${portion.entries.map(
        ({
          row: u,
          position,
        }) => html`<div class="line"><small>Outcome ${position} · Recorded ${E.instant(u.occurredAt)} · ${E.ISSUE[u.state]}</small>
      <p>${u.remedy} ${u.amount ? E.priceText(u.amount) : null}</p></div>`,
      )}</details>`
        : null
    }
    <div class="actions">${button("issue", describe("Outcome & status"), "outline", "edit", r.id)}${button("removeRelease", describe("Remove report"), "link", "bin", r.id)}</div>
  </li>`;
}
export function options(b, i) {
  const { log, details, corrected } = Release.review(b, i.source);
  return html`
    ${corrected ? warning("Review the correction before sharing earlier details. The original figures stay out.") : null}
    ${details.length && !corrected ? check("includeReleaseAmounts", details.join(" · "), false) : null}
    ${i.source.report.note ? check("includeNotes", `Original delivery note · ${i.source.report.note}`, false) : null}
    ${log.map((u) => check(`follow-${u.id}`, `${Release.CONTACT[u.contact.kind]} · Recorded ${E.instant(u.occurredAt)} · ${u.contact.detail}`, false))}`;
}
