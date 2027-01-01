// Count the actual first fragment, including actions in disclosures.
// Run from the repository root using node kit/test/measure-pieces.mjs.

import { view } from "../src/pages.mjs";
import { content } from "../src/ui.mjs";
import { inventory, mixed, stats } from "./piece-lists.mjs";

console.log("lines\trooms\tscreen\tbytes\tcontrols\trendered");
function measure(book, kind) {
  for (const screen of ["items", "truck"]) {
    const first = content(view(book, screen, "pickup", true));
    const { bytes, elements, lines } = stats(first);
    console.log([book.items.length, kind, screen, bytes, elements, lines].join("\t"));
  }
}
for (const size of [247, 1000]) {
  for (const rooms of [1, 8, size]) measure(inventory(size, rooms), rooms);
}
measure(mixed(), "mixed");
