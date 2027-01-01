import * as E from "../src/engine.mjs";
import * as X from "../src/planning.mjs";
import * as R from "../src/records.mjs";

export function addLine(b, number, label, room, range, quantity = 1, extra = {}) {
  const row = E.make({
    number,
    type: "item",
    label,
    room,
    disposition: "move",
    fragile: false,
    packed: false,
    ...extra,
  });
  b.items.push(row);
  if (range)
    R.use(b).sizes.push(
      E.make({
        itemId: row.id,
        lowCuFt: range[0],
        highCuFt: range[1],
        lowLb: 20,
        highLb: 90,
        longestIn: null,
      }),
    );
  if (quantity > 1) X.use(b).groups.push({ itemId: row.id, quantity });
  return row;
}

export function studio(b = E.blank()) {
  b.demo = true;
  addLine(b, 1, "Sectional sofa", "Den", [95, 125]);
  addLine(b, 2, "Shelf", "Garage", [38, 50]);
  addLine(b, 3, "Guest mattress", "Bedroom", [48, 60]);
  addLine(b, 4, "Tools", "Garage", [110, 130], 12, { fragile: true });
  return E.validate(b);
}
