// Synthetic reminders for scripts/check-calendar.py. No local or real move as input.
import { readFileSync } from "node:fs";
import * as E from "../kit/src/engine.mjs";

const cases = JSON.parse(
  readFileSync(new URL("../schemas/vectors/calendar-ranges.json", import.meta.url), "utf8"),
);
const b = E.blank();
for (const { first, last } of cases) {
  b.bookings.push(
    E.make({
      kind: "reminder",
      label: "Fictional room, 桌子\nATTENDEE: example",
      startOn: first,
      endOn: last,
      supersedesId: null,
    }),
  );
}
process.stdout.write(E.calendar(E.validate(b), new Date(1_800_000_000_000)));
