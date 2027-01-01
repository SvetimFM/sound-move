// An editing session has no persistence. One click on an exact private
// review may produce an immutable replacement book. Older pages can never
// write again, even if the resident opens another file with similar homes.
import * as E from "./engine.mjs";
import * as Rental from "./rentaldata.mjs";
import * as Walk from "./walkthrough.mjs";

function freshArea(part) {
  return { part, condition: null, concerns: [], detail: null, hasPhoto: false };
}
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const populated = (a) => a.hasPhoto || a.detail !== null || a.concerns.length > 0;

export class RoomVisit {
  #origin;
  #homes;
  #initial;
  #change;
  #snapshot;
  #spent = false;
  #back;
  #notice;
  lang;
  step = "choose";
  walk = null;
  area = null;
  selected = null;
  include = false;
  reusing = false;

  constructor(book = null, lang = "en", selected = null, notice = null) {
    this.lang = lang === "es" ? "es" : "en";
    this.#origin = book;
    this.#homes = JSON.stringify(book?.profile);
    if (selected) this.#open(selected);
    this.#notice = notice;
  }
  toJSON() {
    return undefined;
  }
  #open(id) {
    const row = E.byId(this.rows, id);
    if (!row) this.#error("stale");
    this.selected = row;
    this.step = "saved";
    this.walk = structuredClone(row.walk);
    this.#snapshot = structuredClone(row.walk);
  }
  #begin(walk) {
    this.#initial = structuredClone(walk);
    this.walk = walk;
    this.step = "guide";
    this.selected = null;
    this.#snapshot = null;
    this.#back = null;
    this.area = null;
    this.include = false;
  }
  #error(key) {
    throw new Error(this.t(key));
  }
  t(key) {
    return Walk.text(key, this.lang);
  }
  get rows() {
    return this.#origin?.walks ?? [];
  }
  get privateMove() {
    return !!this.#origin;
  }
  get demo() {
    return this.#origin?.demo === true;
  }
  get notice() {
    return this.#notice;
  }
  get changed() {
    return !!this.#initial && (!same(this.walk, this.#initial) || this.areaChanged);
  }
  get areaChanged() {
    return this.area !== null && !same(this.area, this.#change);
  }
  get existing() {
    return this.walk?.areas.some((a) => a.part === this.area?.part) ?? false;
  }
  get report() {
    return this.step === "report" && same(this.#snapshot, this.walk)
      ? Walk.report(this.#snapshot, this.lang, { include: this.include, demo: this.demo })
      : null;
  }
  #current(book) {
    if (
      this.#spent ||
      !book ||
      book !== this.#origin ||
      JSON.stringify(book.profile) !== this.#homes
    )
      this.#error("stale");
    if (
      this.selected &&
      (!same(this.#snapshot, this.selected.walk) || !book.walks?.includes(this.selected))
    )
      this.#error("stale");
  }
  #prepared() {
    if (!this.#snapshot || !same(this.#snapshot, this.walk) || Rental.issue(this.walk, E.validDay))
      this.#error("stale");
  }
  printed(book) {
    if (this.#origin) this.#current(book);
    if (this.#spent || !this.report) this.#error("stale");
    return this.report;
  }
  permitClose(ask) {
    return !this.changed || ask(this.t("abandon"));
  }
  #backToRoom() {
    this.step = "room";
    this.area = null;
    this.#change = null;
  }
  // Update the active surface in place while the keyboard stays open.
  input(name, value, checked) {
    if (this.#spent) return null;
    this.#notice = null;
    const w = this.walk;
    const a = this.area;
    if (
      this.step === "guide" &&
      Walk.fields.includes(name) &&
      Rental.choices[name].includes(value)
    ) {
      w[name] = value;
      return "advice";
    }
    if (this.step === "room") {
      if (name === "room" && Rental.choices.room.includes(value)) w.room = value;
      if (name === "number" && /^(?:[1-9]|[1-3]\d|40)$/.test(value)) w.number = Number(value);
      if (name === "observedOn") w.observedOn = value || null;
    }
    if (this.step === "report" && name === "includeText" && w.areas.some((k) => k.detail)) {
      this.include = checked === true;
      return "copy";
    }
    if (this.step !== "area" || !a?.condition) return null;
    if (name === "detail" && ["concern", "blocked"].includes(a.condition)) a.detail = value || null;
    if (name === "hasPhoto" && a.condition !== "absent") a.hasPhoto = checked === true;
    if (
      name === "concerns" &&
      a.condition === "concern" &&
      Rental.choices.concerns.includes(value)
    ) {
      const on = new Set(a.concerns);
      if (checked) on.add(value);
      else on.delete(value);
      a.concerns = Rental.choices.concerns.filter((k) => on.has(k));
    }
    return null;
  }

  turn(action, key, book, ask = () => false) {
    if (this.#spent) this.#error("stale");
    const a = this.area;
    const w = this.walk;
    const step = this.step;
    this.#notice = null;
    switch (action) {
      case "language":
        this.lang = this.lang === "es" ? "en" : "es";
        break;
      case "home":
        if (step !== "choose" || !Rental.choices.home.includes(key)) return;
        this.#begin(Walk.begin(key));
        this.reusing = false;
        break;
      case "open":
        if (step !== "choose") return;
        this.#current(book);
        this.#open(key);
        break;
      case "another":
      case "again": {
        if (step !== "saved") return;
        this.#current(book);
        const start = Walk.begin(w.home);
        for (const k of Walk.fields) start[k] = w[k];
        if (action === "again") {
          start.room = w.room;
          start.number = w.number;
        }
        this.#begin(start);
        this.reusing = true;
        break;
      }
      case "room":
        if (step !== "guide") return;
        this.step = "room";
        break;
      case "area":
        if (step !== "room" || !Rental.choices.part.includes(key)) return;
        this.#change = w.areas.find((k) => k.part === key) ?? freshArea(key);
        this.area = structuredClone(this.#change);
        this.step = "area";
        break;
      case "condition":
        if (step !== "area" || !Rental.choices.condition.includes(key) || key === a.condition)
          return;
        if (populated(a) && !ask(this.t("changeHint"))) return;
        this.area = { ...freshArea(a.part), condition: key };
        break;
      case "keep": {
        if (step !== "area") return;
        if (!a.condition) this.#error("pickStatus");
        const issue = Rental.areaIssue(a);
        if (issue) this.#error(issue);
        const index = w.areas.findIndex((k) => k.part === a.part);
        if (index === -1) w.areas.push(a);
        else w.areas[index] = a;
        this.#backToRoom();
        return { focus: a.part };
      }
      case "clear":
        if (step !== "area" || !this.existing || !ask(this.t("clearHint"))) return;
        w.areas = w.areas.filter((k) => k.part !== a.part);
        this.#backToRoom();
        return { focus: a.part };
      case "review": {
        if (step !== "room") return;
        const issue = Rental.issue(w, E.validDay);
        if (issue) this.#error(issue);
        this.#snapshot = structuredClone(w);
        this.step = "review";
        break;
      }
      case "report":
        if (!["review", "saved"].includes(step)) return;
        this.#prepared();
        this.#back = step;
        this.include = false;
        this.step = "report";
        break;
      case "back":
        if (step === "area") {
          if (this.areaChanged && !ask(this.t("editHint"))) return;
          this.#backToRoom();
          return { focus: a.part };
        }
        if (step === "report") {
          this.include = false;
          this.step = this.#back;
        } else if (step === "review") {
          this.#snapshot = null;
          this.step = "room";
        } else if (step === "room") {
          this.step = "guide";
        } else if (step === "guide" || step === "saved") {
          if (!this.permitClose(ask)) return;
          this.#initial = this.#snapshot = this.selected = this.walk = null;
          this.step = "choose";
        } else return;
        break;
      case "save":
      case "remove": {
        const add = action === "save";
        if (step !== (add ? "review" : "saved") || !this.privateMove) return;
        this.#current(book);
        this.#prepared();
        if (add && this.rows.length >= Rental.maximum) this.#error("limitReached");
        if (!add && !ask(`${this.t("removeTitle")}\n\n${this.t("removeHint")}`)) return;
        const row = add ? E.make({ walk: structuredClone(this.#snapshot) }) : this.selected;
        let next;
        try {
          next = E.update(book, (n) => {
            if (add) {
              n.walks ??= [];
              n.walks.push(row);
            } else {
              n.walks = n.walks.filter((k) => k.id !== row.id);
              if (!n.walks.length) delete n.walks;
            }
          });
        } catch {
          this.#error("savingError");
        }
        this.#spent = true;
        const visit = new RoomVisit(
          next,
          this.lang,
          add ? row.id : null,
          add ? "saveSuccess" : "cleared",
        );
        return { next, visit };
      }
      default:
        return;
    }
    return {};
  }
}
