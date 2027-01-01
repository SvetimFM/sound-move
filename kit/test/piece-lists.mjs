import * as E from "../src/engine.mjs";
import * as P from "../src/pages.mjs";
import * as Pages from "../src/piecepages.mjs";
import * as X from "../src/planning.mjs";
import * as U from "../src/ui.mjs";

export function inventory(length, rooms = 8, kind = "item") {
  const b = E.blank();
  for (let number = 1; number <= length; number++) {
    b.items.push(
      E.make({
        number,
        label: `Archive ${number}`,
        room: `Room ${(number % rooms) + 1}`,
        type: kind,
        disposition: "move",
        fragile: false,
        packed: false,
      }),
    );
  }
  return E.validate(b);
}

export function mixed() {
  const b = inventory(247);
  const row = (n) => b.items[n - 1];
  row(7).type = "box";
  row(7).label = "Café mugs";
  row(17).label = "Kitchen chairs";
  row(173).label = "Lamp";
  X.use(b).stickers.push(E.make({ subjectId: row(173).id, codes: ["007"] }));
  X.use(b).groups.push({ itemId: row(17).id, quantity: 6 });
  row(247).label = "Leaking battery";
  return E.validate(b);
}
export function stats(text) {
  return {
    bytes: Buffer.byteLength(text),
    elements: (text.match(/<(?:button|input|select|textarea|summary|a)\b/g) ?? []).length,
    lines: (text.match(/\bdata-find-id="/g) ?? []).length,
  };
}
export function ids(text) {
  return Array.from(text.matchAll(/data-find-id="([^"]+)"/g), (m) => m[1]);
}
export function traverse(book, tab, mode = "pickup", back = false) {
  const list = P.pieceList(book, tab, mode);
  const pages = [];
  for (let start = 0; start < list.rows.length; start += Pages.limit) {
    const chunk = Pages.locate(list.rows, start);
    pages.push(U.content(Pages.body(chunk, list.render)));
  }
  if (back) pages.reverse();
  return pages;
}
