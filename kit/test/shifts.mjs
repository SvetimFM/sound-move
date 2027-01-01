import * as Crew from "../src/crew.mjs";
import * as E from "../src/engine.mjs";
import { delivery } from "./releases.mjs";

// Recreate the February household's move through actual guide edits.
// Use Pacific clock readings even when this recipe runs on another coast.
export function withLogs() {
  const at = (time) => new Date(`2028-02-29T${time}:12.223-08:00`);
  const mark = (activity, time, source = "clock", entered = time) =>
    Crew.stamp(activity, at(entered), Crew.wall(`2028-02-29 ${time}`, "seattle"), source);
  let book = E.startCrew(E.parseBook(delivery()), mark("work", "09:05"));
  const update = (action, at) => {
    book = E.editCrew(book, book.shifts[0], action, at);
  };
  for (const m of [
    mark("pause", "10:22"),
    mark("drive", "11:07"),
    mark("work", "10:37", "entered", "11:11"),
    mark("wait", "11:32"),
    mark("work", "11:44"),
    mark("end", "12:28"),
  ]) {
    update({ type: "mark", mark: m }, new Date(m.enteredAt));
  }
  update(
    {
      type: "correct",
      old: book.shifts[0].shift.marks.at(-1),
      mark: mark("end", "12:30", "corrected", "12:37"),
    },
    at("12:37"),
  );
  update(
    {
      type: "details",
      part: "whole_move",
      offerId: book.selected,
      bill: {
        ...Crew.blank(),
        recording: "nearest",
        minimum: 60,
        outside: 0,
        drive: "include",
        basis: "crew",
        rate: E.readUSD("180"),
        chargedMinutes: Crew.duration("3:30"),
        chargedAmount: E.readUSD("630"),
      },
    },
    at("12:40"),
  );
  book = E.startCrew(book, mark("work", "13:15"), "unpacking");
  const wire = JSON.parse(E.serialize(book));
  for (const [i, row] of wire.shifts.entries()) row.id = `a059af15-e80d-41f0-ab85-00000000002${i}`;
  return `${JSON.stringify(wire, null, 2)}\n`;
}
