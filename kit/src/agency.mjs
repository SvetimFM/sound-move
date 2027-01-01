import * as E from "./engine.mjs";
import * as Release from "./releases.mjs";

const observations = {
  late: "late",
  no_reply: "noReply",
  delivery_refused: "noDelivery",
  location_refused: "noLocation",
  both_refused: "noBoth",
};
const requests = { invoice: "invoice", due_now: "atTime", extra: "extra" };

// No free text, identity, ledger or timestamps in a conversation. A shaky
// date belongs in the conversation as a question, not a system timestamp.
export class Call {
  #amounts = [];
  #disclosed = false;
  #checked = new Set();
  constructor({ report, updates, status, broker, wholeTrip, mover }) {
    this.route = !mover
      ? "confirmRoute"
      : wholeTrip === "washington"
        ? "utcRoute"
        : wholeTrip === "interstate"
          ? "federalRoute"
          : "confirmRoute";
    const {
      corrected: correction,
      released: arrived,
      refusal,
      initialRefusal: firstRefusal,
    } = Release.notice(report.kind, updates, status);
    const closed = status === "resolved";
    this.parties = broker && !correction ? "broker" : "desk";
    const notes = [];
    if (correction) notes.push("reviewChanges");
    else if (arrived) notes.push("checkPieces");
    else if (!closed) {
      notes.push(Object.hasOwn(observations, report.kind) ? observations[report.kind] : "noDetail");
      if (updates.has("refusal") && !firstRefusal) notes.push("checkUpdates");
      if (updates.has("location")) notes.push("locationUpdate");
    }
    if (closed) notes.push("checkClosed");
    if (status === "submitted") notes.push("checkFiled");
    if (updates.has("agency") && !correction) notes.push("priorCall");
    this.notes = Object.freeze(notes);
    this.papers = Object.freeze(
      this.route === "federalRoute" && refusal
        ? ["estimate", "bill", "proof", "afterPayment", "demand", "attempts"]
        : this.route === "confirmRoute"
          ? ["contract", "items", "attempts", "proof"]
          : ["contract", "estimate", "bill", "items", "attempts", "proof"],
    );
    if (!correction && !arrived && !closed) {
      const add = (label, value) => {
        if (
          value?.currency === "USD" &&
          Number.isSafeInteger(value.amountCents) &&
          value.amountCents >= 0 &&
          value.amountCents <= 999999999
        )
          this.#amounts.push(Object.freeze({ label, cents: value.amountCents }));
      };
      add(
        Object.hasOwn(requests, report.basis) ? requests[report.basis] : "request",
        report.demanded,
      );
      add("offered", report.offered);
      add("paid", report.paid);
    }
    Object.freeze(this.#amounts);
    Object.freeze(this);
  }
  get refusalQuestions() {
    return this.papers.includes("afterPayment");
  }
  get hasAmounts() {
    return this.#amounts.length > 0;
  }
  get disclosed() {
    return this.#disclosed;
  }
  get figures() {
    return this.#disclosed ? this.#amounts : [];
  }
  showAmounts(show) {
    this.#disclosed = this.hasAmounts && show === true;
  }
  checked(key) {
    return this.#checked.has(key);
  }
  mark(key, have) {
    if (!this.papers.includes(key)) return;
    if (have === true) this.#checked.add(key);
    else this.#checked.delete(key);
  }
  clearPapers() {
    this.#checked.clear();
  }
  conceal() {
    this.#checked.clear();
    this.#disclosed = false;
  }
}

export function fromReport(book, id) {
  const entry = book?.deliveryReports?.reports.find((r) => r.id === id);
  if (!entry) return null;
  return new Call({
    report: entry.report,
    updates: new Set(Release.contacts(book, id).map((r) => r.contact.kind)),
    status: Release.outcomes(book, id).at(-1)?.state ?? "open",
    broker: E.byId(book.offers, entry.offerId)?.terms.role === "broker",
    wholeTrip: E.route(book.profile).key,
    mover: E.withMover(book),
  });
}

// The link, number and hours come from the agency library, never the offer.
export function contact(call) {
  if (call.route === "utcRoute")
    return { line: "washington", question: "waFacts", links: ["waHelp"] };
  if (call.route === "federalRoute")
    return {
      line: "interstate",
      question: "billNumber",
      links: call.refusalQuestions ? ["federalHelp", "federalRefusal"] : ["federalHelp"],
    };
  return { line: null, question: "route", links: [] };
}

// The guide replaces the book on every edit. Check the source entries
// as well, so a delayed control cannot outlive this exact review.
export function sourceKey(book, id) {
  const r = book?.deliveryReports?.reports.find((row) => row.id === id);
  if (!r) return null;
  const { report } = r,
    p = book.profile;
  const offer = E.byId(book.offers, r.offerId);
  return JSON.stringify([
    r.id,
    p.fromState,
    p.toState,
    p.method,
    E.route(p).key,
    r.offerId,
    offer?.id,
    offer?.terms.role,
    report.kind,
    report.basis,
    ...[report.demanded, report.paid, report.offered].map((value) => [
      value?.amountCents,
      value?.currency,
    ]),
    Release.contacts(book, id).map((row) => [row.id, row.contact.kind]),
    Release.outcomes(book, id).map((row) => [row.id, row.state]),
  ]);
}
