import * as Lists from "./lists.mjs";
import * as PickRoom from "./pickroom.mjs";
import * as PickWords from "./pickwords.mjs";
import * as Roster from "./roster.mjs";

const fail = (code) => {
  throw new Lists.ListError(code);
};
export const practiceNames = Object.freeze(["chair", "table", "carton"]);
export const limit = 60;

export function position(event, rect) {
  const { left, top, width, height } = rect;
  const x = (event.clientX - left) / width;
  const y = (event.clientY - top) / height;
  if (
    ![x, y, width, height].every(Number.isFinite) ||
    width < 28 ||
    height < 28 ||
    x < 0 ||
    y < 0 ||
    x > 1 ||
    y > 1
  )
    fail("outside");
  return { x, y, width, height };
}

export function validateRoom(d) {
  Lists.validate({
    line: 1,
    room: d.room,
    label: "Chair",
    quantity: 1,
    type: "item",
    fragile: false,
    disposition: "move",
  });
}

// Changes to any count, room, custom line or earlier list invalidate a review.
// The editable picture and its source never enter a PickRoom draft.
function stamp(d) {
  return JSON.stringify([d.kind, d.lang, d.room, d.counts, d.custom, d.boxNote, d.previous]);
}

export class Tally {
  #marks = [];
  #next = 1;
  #checked = null;
  #ended = false;
  #practice;
  #draft;
  #initial;
  constructor(d, practice) {
    if (typeof practice !== "boolean") fail("stale");
    this.#practice = practice;
    this.#draft = d;
    this.#initial = stamp(d);
  }
  get practice() {
    return this.#practice;
  }
  get marks() {
    return this.#marks.slice();
  }
  get checked() {
    return this.#checked;
  }
  #editing() {
    if (this.#ended || this.#checked) fail("stale");
  }
  add(id, location = null) {
    this.#editing();
    if (
      typeof id !== "string" ||
      !Object.hasOwn(PickWords.names, id) ||
      (this.#practice && !practiceNames.includes(id))
    )
      fail("stale");
    if (this.#marks.length >= limit || this.#next > 999) fail("limit");
    let point = null;
    if (location) {
      const { x, y, width, height } = location;
      if (
        ![x, y, width, height].every(Number.isFinite) ||
        width < 28 ||
        height < 28 ||
        x < 0 ||
        y < 0 ||
        x > 1 ||
        y > 1
      )
        fail("outside");
      for (const m of this.#marks) {
        if (m.point && Math.hypot((x - m.point.x) * width, (y - m.point.y) * height) < 28)
          fail("near");
      }
      point = Object.freeze({ x, y });
    }
    const mark = Object.freeze({ number: this.#next++, id, point });
    this.#marks.push(mark);
    return mark;
  }
  remove(number) {
    this.#editing();
    const index = this.#marks.findIndex((m) => m.number === number);
    if (index < 0) fail("stale");
    return this.#marks.splice(index, 1)[0];
  }
  undo() {
    return this.remove(this.#marks.at(-1)?.number);
  }
  #fresh(b, d) {
    if (
      d !== this.#draft ||
      this.#initial !== stamp(d) ||
      d.basis !== Roster.basis(b) ||
      b.stage === "closed"
    )
      fail("stale");
  }
  #propose(d) {
    const candidate = this.#practice
      ? { ...d, counts: {}, custom: [], previous: null, boxNote: "" }
      : { ...d, counts: { ...d.counts } };
    for (const mark of this.#marks) PickRoom.adjust(candidate, mark.id, 1);
    const t = PickRoom.totals(candidate);
    if (!t) fail("quantity");
    if (t.lines + (candidate.previous?.rows.length ?? 0) > Lists.maxRows) fail("rows");
    return candidate;
  }
  review(b, d) {
    this.#editing();
    this.#fresh(b, d);
    if (!this.#marks.length) fail("empty");
    const candidate = this.#propose(d);
    const rows = [...new Set(this.#marks.map((m) => m.id))].map((id) => {
      const proposed = candidate.counts[id];
      const note = id === "carton" ? candidate.boxNote.trim() : "";
      const before = this.#practice ? 0 : Number(d.counts[id]?.count ?? 0);
      const after = Number(proposed.count);
      return Object.freeze({
        id,
        label: proposed.label,
        note,
        before,
        plus: after - before,
        after,
      });
    });
    this.#checked = Object.freeze(rows);
    return this.#checked;
  }
  back() {
    if (!this.#checked || this.#ended) fail("stale");
    this.#checked = null;
  }
  // A receipt belongs to a single review, even when a person goes back
  // and ends up picking the very same pieces again.
  confirm(b, d, receipt) {
    if (this.#practice || this.#ended || !receipt || this.#checked !== receipt) fail("stale");
    this.#fresh(b, d);
    const updated = this.#propose(d);
    const added = this.#marks.length;
    this.end();
    d.counts = updated.counts;
    return added;
  }
  end() {
    this.#ended = true;
    this.#draft = null;
    this.#initial = "";
    this.#marks = [];
    this.#checked = null;
  }
}
