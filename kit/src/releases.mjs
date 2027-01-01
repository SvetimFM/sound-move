// One incident describes the entire shipment. Its three amounts are
// recollections. Never sum them, post them or infer a financial threshold.
import * as I from "./codes.mjs";
import * as R from "./records.mjs";

export const KIND = {
  late: "The delivery window passed",
  no_reply: "I haven’t heard back",
  delivery_refused: "They declined to deliver",
  location_refused: "They declined to give the location",
  both_refused: "They declined delivery and the location",
};
export const BASIS = {
  unknown: "Basis unclear",
  invoice: "Full bill",
  due_now: "Amount requested now",
  extra: "Extra charge",
};
export const CONTACT = {
  office: "Company contact",
  agency: "Agency contact",
  refusal: "Refusal reported",
  location: "Location provided",
  promise: "Delivery promised",
  partial: "Partial delivery reported",
  released: "Release reported",
  correction: "Correction",
  other: "Other update",
};

export function use(b) {
  b.deliveryReports ??= { reports: [], contacts: [], outcomes: [] };
  return b.deliveryReports;
}

export function validate(
  b,
  { rows, fields, member, moneyValue, requireThat, textValue, usable, issue },
) {
  const h = b.deliveryReports;
  fields(h, "reports contacts outcomes");
  requireThat(
    Array.isArray(h.reports) && h.reports.length > 0,
    "This file needs a delivery report.",
  );
  const owners = new Set();
  rows(
    "reports",
    100,
    "offerId report",
    (r) => {
      requireThat(usable(r.offerId), "Choose an existing estimate or agreement.");
      const v = r.report;
      fields(v, "kind company basis demanded offered paid note");
      member(v.kind, KIND);
      member(v.basis, BASIS);
      textValue(v.company, 120, false);
      requireThat(
        I.publicField(v.company) && !/[\r\n\u0085\u2028\u2029]/u.test(v.company ?? ""),
        "Use only the public company name. Remove contact details.",
      );
      textValue(v.note, 500, false);
      for (const m of [v.demanded, v.offered, v.paid]) moneyValue(m);
      requireThat(
        v.demanded !== null || v.basis === "unknown",
        "Enter the amount requested or leave its basis unclear.",
      );
      owners.add(r.id);
    },
    h,
  );
  rows(
    "contacts",
    500,
    "reportId contact",
    (u) => {
      requireThat(owners.has(u.reportId), "This delivery report no longer exists.");
      fields(u.contact, "kind detail");
      member(u.contact.kind, CONTACT);
      textValue(u.contact.detail, 500);
    },
    h,
  );
  rows(
    "outcomes",
    500,
    "entryId state remedy amount",
    (u) => {
      requireThat(owners.has(u.entryId), "This delivery report no longer exists.");
      member(u.state, issue);
      textValue(u.remedy, 300, false);
      moneyValue(u.amount);
    },
    h,
  );
}

// Preserve entry order even if another device has a different wall clock.
export const outcomes = (b, id) =>
  (b.deliveryReports?.outcomes ?? []).filter((u) => u.entryId === id);
export const contacts = (b, id) =>
  (b.deliveryReports?.contacts ?? []).filter((u) => u.reportId === id);
export function pending(b) {
  const state = new Map((b.deliveryReports?.outcomes ?? []).map((u) => [u.entryId, u.state]));
  return b.deliveryReports?.reports.findLast((r) => state.get(r.id) !== "resolved");
}

export function revision(b, id) {
  const r = b.deliveryReports?.reports.find((v) => v.id === id);
  if (!r) return null;
  const offer = b.offers.find((o) => o.id === r.offerId);
  return JSON.stringify([r, offer, outcomes(b, id), contacts(b, id)]);
}
export function requireCurrent(b, id, expected) {
  if (!expected || revision(b, id) !== expected)
    throw new Error("This report changed. Review it again before continuing.");
}
export function remove(b, id) {
  const h = b.deliveryReports;
  h.reports = h.reports.filter((r) => r.id !== id);
  h.contacts = h.contacts.filter((u) => u.reportId !== id);
  h.outcomes = h.outcomes.filter((u) => u.entryId !== id);
  if (!h.reports.length) delete b.deliveryReports;
}

// An update records a separate observation. The original wording belongs
// in the history once someone has reported a change or submitted a request.
export function notice(kind, updates, state) {
  const corrected = updates.has("correction");
  const released = updates.has("partial") || updates.has("released");
  const initialRefusal = ["delivery_refused", "location_refused", "both_refused"].includes(kind);
  const refusal = !corrected && (initialRefusal || updates.has("refusal"));
  const prior = { corrected, released, initialRefusal, refusal };
  if (corrected)
    return {
      ...prior,
      focus: "correction",
      title: "Review the delivery correction",
      detail: released
        ? "Compare the correction with earlier notes. If anything arrived, check each piece separately."
        : "Compare the correction with earlier notes before preparing a request.",
    };
  if (state === "resolved")
    return {
      ...prior,
      focus: "closed",
      title: "Resolved delivery report",
      detail: "Review the outcome you recorded.",
    };
  if (released)
    return {
      ...prior,
      focus: "arrival",
      title: "Review a reported delivery",
      detail: "Check each piece separately. Close the report only when your concern is resolved.",
    };
  if (state === "submitted")
    return {
      ...prior,
      focus: "submitted",
      title: "Follow up on delivery",
      detail: "Keep the response and any reference number. Check when to follow up.",
    };
  if (updates.size)
    return {
      ...prior,
      focus: "update",
      title: "Review delivery updates",
      detail: "Check the latest information and ask for any remaining details in writing.",
    };
  return {
    ...prior,
    focus: "original",
    title: KIND[kind],
    detail:
      "Ask for a location, delivery status and any release terms in writing. Keep the response.",
  };
}

export function current(b, r, state = outcomes(b, r.id).at(-1)?.state, log = contacts(b, r.id)) {
  return notice(r.report.kind, new Set(log.map((u) => u.contact.kind)), state);
}

export function reportLabel(b, r) {
  const index = b.deliveryReports.reports.findIndex((row) => row.id === r.id);
  return index < 0 ? "Delivery report" : `Report ${index + 1}`;
}

export function prompt(b, r) {
  const { title, detail } = current(b, r);
  return { title, detail, section: "issues", incident: r.id, reportLabel: reportLabel(b, r) };
}

export function review(b, r) {
  const log = contacts(b, r.id);
  const { focus, corrected, refusal, released } = current(b, r, undefined, log);
  const question =
    corrected || released
      ? "Please confirm the current delivery status, the location of anything still in transit and the next steps in writing."
      : "Please confirm which carrier holds my shipment, where it is and when delivery is expected. If there is a hold, please send the reason, amount and release terms in writing, with a supervisor’s number.";
  const { demanded, offered, paid, basis } = r.report;
  const demand = demanded
    ? `Reported request · ${BASIS[basis]} · ${R.dollars(demanded.amountCents)}`
    : null;
  const details = [];
  if (offered) details.push(`I recorded offering · ${R.dollars(offered.amountCents)}`);
  if (paid) details.push(`I recorded paying · ${R.dollars(paid.amountCents)}`);
  return { log, focus, corrected, refusal, released, question, demand, details };
}

export function draft(b, issue, opts, instant) {
  const { source: r } = issue;
  const { log, corrected, question, demand, details } = review(b, r);
  const lines = [`My record of a delivery problem · ${instant(r.occurredAt)}`],
    gaps = [];
  const selected = new Set(opts.followups ?? []);
  if (corrected) {
    gaps.push("A correction was recorded. Review the earlier facts separately.");
  } else {
    lines.push(`My observation at the time · ${KIND[r.report.kind]}`);
    if (r.report.company) lines.push(`Reported company · ${r.report.company}`);
    if (demand) lines.push(demand);
  }
  if (opts.includeNotes && r.report.note) lines.push(`Original note · ${r.report.note}`);
  if (opts.includeReleaseAmounts) {
    if (corrected || !details.length)
      throw new Error("Review the current amounts and any corrections first.");
    lines.push(
      "These recollections may overlap with receipts. Please compare them separately.",
      ...details,
    );
  }
  for (const update of log) {
    if (selected.delete(update.id)) {
      lines.push(
        `${CONTACT[update.contact.kind]} · ${instant(update.occurredAt)}\n${update.contact.detail}`,
      );
    }
  }
  if (selected.size) throw new Error("A chosen update is no longer available for this report.");
  lines.push(question, "This is a request for information. I’m not agreeing to a change in terms.");
  gaps.push(
    "Check the recipient and any delivery terms. Keep the original shipping papers, requests, payment records and replies.",
  );
  return { lines, gaps };
}
