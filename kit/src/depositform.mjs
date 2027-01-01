// A rental calculation has no move ID or persistence route. Entered
// strings never become part of a shareable message.
import * as Deposit from "./deposit.mjs";
import * as DepositWords from "./depositwords.mjs";

const groups = {
  place: "places",
  kind: "kinds",
  statement: "statements",
  returned: "returns",
  checklist: "checks",
};
export class Sheet {
  constructor(lang) {
    this.lang = lang === "es" ? "es" : "en";
    this.reset();
  }
  reset() {
    this.data = Deposit.start();
    this.stage = "form";
    this.checking = false;
    this.include = false;
  }
  t(key) {
    return Deposit.text(key, this.lang);
  }
  get changed() {
    return (
      Deposit.dirty(this.data) || this.data.place !== "elsewhere" || this.data.kind !== "unsure"
    );
  }
  permitClose(confirm) {
    return !this.changed || confirm(this.t("discard"));
  }
  get draft() {
    return this.stage === "letter" ? Deposit.request(this.data, this.lang, this.include) : null;
  }

  // Only accept the fields for this page. Changes to the question
  // can hide earlier values. Keep them for corrections, never calculate
  // with them or treat an earlier review as current.
  set(field, value) {
    if (field === "include") {
      if (
        this.stage !== "letter" ||
        typeof value !== "boolean" ||
        !Deposit.analyze(this.data).report?.amounts.length
      )
        return false;
      this.include = value;
      return true;
    }
    if (this.stage !== "form") return false;
    const s = this.data;
    if (s.kind !== "refundable" && !["place", "kind"].includes(field)) return false;
    if (field === "complete") {
      if (!Deposit.itemized(s) || typeof value !== "boolean") return false;
      s.complete = value;
      return true;
    }
    if (typeof value !== "string") return false;
    if (Object.hasOwn(groups, field)) {
      if (!DepositWords.lists[groups[field]].includes(value)) return false;
      s[field] = value;
    } else if (
      field === "paid" ||
      (field === "written" && Deposit.paperKnown(s)) ||
      (field === "amount" && s.returned === "received")
    ) {
      s[field] = value;
    } else {
      const m = /^(kind|value)-([0-9]{1,2})$/.exec(field);
      if (!Deposit.itemized(s) || !m || !s.lines[Number(m[2])]) return false;
      if (m[1] === "kind" && !DepositWords.lists.charges.includes(value)) return false;
      s.lines[Number(m[2])][m[1]] = value;
    }
    s.complete = false;
    this.include = false;
    return true;
  }

  // null means stay on this render. An empty string returns focus to
  // the heading. Otherwise return the ID of the control to focus.
  turn(id, key, confirm) {
    if (id === "language") {
      this.lang = this.lang === "es" ? "en" : "es";
      this.include = false;
      return "";
    }
    if (id === "restart") {
      if (!this.permitClose(confirm)) return null;
      this.reset();
      return "";
    }
    if (id === "edit" && this.stage === "review") {
      this.stage = "form";
      this.checking = false;
      this.include = false;
      return "";
    }
    if (id === "preview" && this.stage === "review" && Deposit.analyze(this.data).report) {
      this.stage = "letter";
      this.include = false;
      return "";
    }
    if (id === "back" && this.stage === "letter") {
      this.stage = "review";
      this.include = false;
      return "";
    }
    if (this.stage !== "form") return null;
    if (id === "review") {
      const { errors } = Deposit.analyze(this.data);
      if (errors.length) {
        this.checking = true;
        return `deposit-${errors[0].field}`;
      }
      this.stage = "review";
      this.include = false;
      return "";
    }
    const s = this.data;
    if (!Deposit.itemized(s)) return null;
    if (id === "add" && s.lines.length < Deposit.maximum) {
      s.lines.push(Deposit.freshRow());
      s.complete = false;
      return `deposit-kind-${s.lines.length - 1}`;
    }
    if (id === "remove" && /^(?:0|[1-9][0-9]?)$/.test(key)) {
      const i = Number(key);
      const line = s.lines[i];
      if (!line || ((line.value || line.kind !== "rowChoose") && !confirm(this.t("removeConfirm"))))
        return null;
      s.lines.splice(i, 1);
      s.complete = false;
      return s.lines.length ? `deposit-kind-${Math.min(i, s.lines.length - 1)}` : "deposit-lines";
    }
    return null;
  }
}
