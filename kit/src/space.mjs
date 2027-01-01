// A temporary comparison inside one open plan. All amounts below are
// whole-line totals. A trial is never a new field in the portable record.
import * as E from "./engine.mjs";
import * as K from "./equipment.mjs";
import * as Pack from "./packcheck.mjs";

export const homes = ["Studio", "1 bedroom", "2 bedrooms", "3 bedrooms", "4 or more bedrooms"];
const limits = [
  [150, 250],
  [250, 400],
  [400, 600],
  [600, 850],
  [850, 1150],
  [1150, 1500],
];
export const destinations = ["storage", "donate", "sell", "discard"];
const cents = (n) => Math.round(n * 100);
export function capacity(rooms) {
  return Number.isSafeInteger(rooms) && rooms >= 0 ? [...limits[Math.min(5, rooms)]] : null;
}
function usable(low, high) {
  return (
    Number.isFinite(low) &&
    low >= 0 &&
    Number.isFinite(high) &&
    high >= low &&
    Number.isSafeInteger(cents(high)) &&
    high === cents(high) / 100 &&
    low === cents(low) / 100 &&
    high > 0
  );
}
export function assess(rooms, low, high) {
  const band = capacity(rooms);
  if (!band || !usable(low, high)) return null;
  const [min, max] = band;
  return {
    category: high <= min ? "comfortable" : low >= max ? "over" : "tight",
    percent: Math.round((cents(low) + cents(high)) / (min + max)),
    over: low >= max ? [(cents(low) - cents(max)) / 100, (cents(high) - cents(min)) / 100] : null,
  };
}
export function total(lines) {
  let min = 0,
    max = 0,
    count = 0,
    rough = 0,
    gaps = 0;
  const rooms = new Set();
  for (const row of lines) {
    if (usable(row.lowCuFt, row.highCuFt)) {
      min += cents(row.lowCuFt);
      max += cents(row.highCuFt);
    } else gaps++;
    if (row.room?.trim()) rooms.add(row.room);
    count += row.quantity;
    if (!row.entered) rough += row.quantity;
  }
  return {
    low: gaps || !lines.length ? null : min / 100,
    high: gaps || !lines.length ? null : max / 100,
    groups: lines.length,
    rooms: rooms.size,
    count,
    rough,
    gaps,
  };
}
const words = (name) => name.toLowerCase().match(/\p{L}+/gu) ?? [];
const order = (a, b) => (a.id < b.id ? -1 : a.id > b.id ? 1 : 0);
function rows(book) {
  const handled = new Set([...book.conditions, ...(book.separate ?? [])].map((r) => r.subjectId));
  const tagged = new Set((book.planning?.stickers ?? []).map((r) => r.subjectId));
  const sizes = new Set(
    (book.worksheets?.sizes ?? []).filter((r) => r.lowCuFt != null).map((r) => r.itemId),
  );
  const originals = new Map(book.items.map((i) => [i.id, i]));
  // Use the equipment sheet's exact fallback ranges even on a return.
  const all = K.inventory({
    ...book,
    items: book.items.map((i) => ({ ...i, disposition: "move" })),
  });
  const names = new Set();
  return all.pieces
    .sort((a, b) => order(a.item, b.item))
    .map((piece) => {
      const {
        item: { id },
        lowCuFt,
        highCuFt,
        quantity,
        estimated,
      } = piece;
      const { label, room, number, type, packed, fragile, disposition } = originals.get(id);
      const moving = disposition === "move",
        entered = sizes.has(id);
      const blocked = handled.has(id)
        ? "Check the existing pickup, delivery or handoff record."
        : tagged.has(id)
          ? "Review the mover stickers in Belongings first."
          : packed
            ? "Review this packed line in Belongings first."
            : type === "box"
              ? "Check this box and its contents in Belongings first."
              : !usable(lowCuFt, highCuFt)
                ? "Update the group size in Belongings."
                : null;
      const hints = [];
      let score = blocked ? 0 : (cents(lowCuFt) + cents(highCuFt)) / 200;
      // The guide has free-text rooms and no furniture category. A shared
      // final word is a ranking clue only. Never merge or discard a row.
      if (moving) {
        const terms = words(label);
        const noun = terms.at(-1)?.replace(/s$/, "");
        if (words(room).some((s) => ["garage", "storage"].includes(s))) {
          hints.push("Garage or storage in the room name");
          score *= 1.5;
        }
        if (type !== "box" && noun) {
          if (names.has(noun)) {
            hints.push("Similar item name");
            score *= 1.25;
          }
          names.add(noun);
        }
        if (terms.some((s) => ["guest", "spare"].includes(s))) {
          hints.push("Guest or spare in the name");
          score *= 1.25;
        }
      }
      const suggest = moving && !blocked && !estimated && !fragile && !Pack.reasons(label).length;
      return Object.freeze({
        id,
        label,
        room,
        number,
        type,
        fragile,
        disposition,
        moving,
        lowCuFt,
        highCuFt,
        quantity,
        entered,
        basis: entered ? "Your group volume" : `Rough estimate · ${piece.label.toLowerCase()}`,
        blocked,
        suggest,
        score,
        hints: Object.freeze(hints),
      });
    })
    .sort((a, b) => Number(b.moving) - Number(a.moving) || b.score - a.score || order(a, b));
}
export function available(book) {
  return book?.stage === "planning" && book.items.length > 0;
}
const stale = () => new Error("The plan changed. Reopen the space check in Belongings.");
export class Trial {
  #source;
  #original;
  #rows;
  #answers = new Map();
  #rooms = null;
  #review = false;
  #planned;
  constructor(book) {
    if (!available(book)) throw stale();
    E.validate(book);
    this.#source = book;
    this.#original = JSON.stringify(book);
    this.#rows = Object.freeze(rows(book));
    this.#planned = Math.max(0, ...(book.worksheets?.scopes ?? []).map((s) => s.plannedBoxes ?? 0));
  }
  current(book) {
    return !!this.#source && this.#source === book && this.#original === JSON.stringify(book);
  }
  get rooms() {
    return this.#rooms;
  }
  get reviewing() {
    return this.#review;
  }
  get lines() {
    return this.#rows;
  }
  get chosen() {
    return this.lines.filter((r) => this.picked(r));
  }
  get count() {
    return this.#answers.size;
  }
  picked(row) {
    return this.#answers.has(row.id);
  }
  answer(row) {
    return this.#answers.get(row.id) ?? "";
  }
  get remaining() {
    return this.lines.filter((r) => r.moving !== this.picked(r));
  }
  get summary() {
    const remaining = this.remaining;
    const boxes = remaining.filter((r) => r.type === "box").length;
    const after = total(remaining);
    return {
      before: total(this.lines.filter((r) => r.moving)),
      aside: total(this.lines.filter((r) => !r.moving)),
      out: total(this.chosen.filter((r) => r.moving)),
      back: total(this.chosen.filter((r) => !r.moving)),
      after,
      boxes,
      planned: this.#planned,
      capacity: capacity(this.rooms),
      fit: assess(this.rooms, after.low, after.high),
    };
  }
  get proposal() {
    const { after, capacity } = this.summary;
    if (this.count || !capacity || after.high == null || after.high <= capacity[0]) return [];
    const choice = [];
    let high = cents(after.high);
    for (const row of this.lines) {
      if (!row.suggest || choice.length >= after.groups - 1) continue;
      choice.push(row);
      high -= cents(row.highCuFt);
      if (high <= cents(capacity[0]) || choice.length === 3) break;
    }
    return choice;
  }
  size(rooms) {
    if (this.reviewing || (rooms !== null && (!Number.isInteger(rooms) || !homes[rooms])))
      return false;
    this.#rooms = rooms;
    return true;
  }
  toggle(row) {
    if (this.reviewing || !this.lines.includes(row) || row.blocked) return false;
    if (this.picked(row)) this.#answers.delete(row.id);
    else this.#answers.set(row.id, row.moving ? "" : "move");
    return true;
  }
  tryProposal() {
    const proposal = this.proposal;
    if (!proposal.length || this.reviewing) return false;
    for (const row of proposal) this.toggle(row);
    return true;
  }
  clear() {
    this.#answers.clear();
    this.#review = false;
  }
  review(value) {
    if (typeof value !== "boolean" || (value && !this.count)) return false;
    this.#review = value;
    return true;
  }
  choose(row, answer) {
    if (
      !this.reviewing ||
      !this.lines.includes(row) ||
      !this.picked(row) ||
      !row.moving ||
      (answer !== "" && !destinations.includes(answer))
    )
      return false;
    this.#answers.set(row.id, answer);
    return true;
  }
  get unanswered() {
    return this.chosen.filter((r) => !this.answer(r)).length;
  }
  get ready() {
    return (
      !!this.#source &&
      this.reviewing &&
      this.count > 0 &&
      !this.unanswered &&
      !this.summary.after.gaps &&
      this.count === this.chosen.length
    );
  }
  save(book) {
    if (!this.current(book)) throw stale();
    if (!this.ready)
      throw new Error(
        "Check the sizes and choose a plan for each group before updating Belongings.",
      );
    const expected = this.summary.after;
    const next = E.update(book, (copy) => {
      for (const item of copy.items) {
        if (this.#answers.has(item.id)) item.disposition = this.#answers.get(item.id);
      }
    });
    const actual = K.inventory(next);
    if (
      actual.lowCuFt !== expected.low ||
      actual.highCuFt !== expected.high ||
      actual.total !== expected.count ||
      next.items.length !== book.items.length ||
      next.items.some(
        (item, i) =>
          item.id !== book.items[i].id ||
          item.disposition !== (this.#answers.get(item.id) ?? book.items[i].disposition),
      )
    )
      throw stale();
    this.#source = null;
    this.#original = null;
    return next;
  }
}
