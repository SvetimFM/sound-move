import * as E from "./engine.mjs";
import * as X from "./planning.mjs";
import * as U from "./ui.mjs";

const { html, input, button, check } = U;
export function parse(text, quantity) {
  if (typeof text !== "string" || new TextEncoder().encode(text).length > 12500)
    throw new Error("Use a shorter list of sticker numbers.");
  const seen = new Set();
  for (const part of text.split(/,|\r?\n/)) {
    if (/^ *$/.test(part)) continue;
    const code = X.code(part);
    if (seen.has(code))
      throw new Error("The same sticker is listed twice. Check the printed numbers.");
    seen.add(code);
    if (seen.size > quantity)
      throw new Error("Use at most one sticker per piece. Check the group count.");
  }
  if (!seen.size) throw new Error("Add a sticker number or choose to remove this assignment.");
  return [...seen];
}

// Lookup is deliberately exact and read-only. A tag is a clue to identity.
// The person at the truck must separately check custody, count and condition.
export function find(b, text) {
  const code = X.code(text);
  const row = b.planning?.stickers.find((s) => s.codes.includes(code));
  if (!row)
    throw new Error(
      "No exact match. Check the prefix and leading zeros. Use Stickers on the right piece to add a number.",
    );
  return row.subjectId;
}
export function lookup() {
  return html`<form id="find-sticker" autocomplete="off">
 <div class="sticker-search">
 <label class="field"><span>Find a mover sticker</span>
 <input name="code" required type="text" autocapitalize="characters" spellcheck="false" placeholder="B-003" aria-describedby="sticker-hint"></label>
 <button type="submit" class="outline small">Find</button>
 </div><small id="sticker-hint">Include the prefix and any zeros. Finding a number leaves the truck record unchanged.</small>
 <p class="error" role="alert" hidden tabindex="-1"></p></form>`;
}
export function labels(b, id) {
  const item = E.byId(b.items, id);
  if (item?.disposition !== "move") throw new Error("Choose a piece on the truck list.");
  const old = X.stickers(b, id),
    qty = X.amount(b, id);
  const action = old.length ? "Update stickers" : "Add stickers";
  return {
    title: `${action} · ${E.tag(item)}`,
    label: action,
    body: html`<h3>${item.label}${qty > 1 ? ` × ${qty}` : null}</h3>
 <p>Match the mover’s printed stickers to this line. Leave out QR links, phone numbers, lock combinations and other codes.</p>
 ${input("codes", qty > 1 ? `Sticker numbers · up to ${qty}` : "Sticker number", old.join(", "), { type: qty > 1 ? "area" : "text", max: 12501, placeholder: qty > 1 ? "B-003, B-004" : "B-003", hint: "Use one to six digits, with an optional short prefix. Keep leading zeros. Separate numbers with commas or new lines." })}
 ${old.length ? U.warning("This list replaces the earlier stickers. Keep only the numbers still on these pieces. Older saved copies stay unchanged.") : null}
 ${check("confirmed", "I checked the physical stickers. These are the only numbers to keep on this line.", false)}
 <p class="caption">This won’t mark anything loaded, delivered or damaged.</p>
 ${old.length ? button("eraseStickers", "Remove all stickers from this line", "link concern", "bin", id) : null}`,
    apply(n, fd) {
      const codes = parse(fd.get("codes"), qty);
      if (!fd.has("confirmed")) throw new Error("Check the printed stickers before keeping them.");
      if (old.length === codes.length && old.every((c) => codes.includes(c)))
        throw new Error("These numbers are already on this line.");
      const plan = X.use(n);
      const assigned = new Set(codes);
      for (const other of plan.stickers)
        if (other.subjectId !== id && other.codes.some((c) => assigned.has(c))) {
          const earlier = E.byId(n.items, other.subjectId);
          throw new Error(
            `A number is already assigned to ${E.tag(earlier)}. Check both pieces and correct the earlier entry first.`,
          );
        }
      plan.stickers = plan.stickers.filter((s) => s.subjectId !== id);
      plan.stickers.push(E.make({ subjectId: id, codes }));
      return {
        anchor: `piece-${id}`,
        message: "Sticker list saved. Pickup and delivery are unchanged.",
      };
    },
  };
}
export function erase(b, id) {
  const old = X.stickers(b, id);
  if (!old.length) throw new Error("This sticker list was already removed.");
  const item = E.byId(b.items, id);
  return {
    title: "Remove these stickers?",
    label: "Remove stickers",
    danger: true,
    body: html`<h3>${item.label} · ${E.tag(item)}</h3>
 <p>${old.join(", ")}</p>
 <p>This clears all saved sticker numbers for this line, including any in the earlier list. The piece, truck records and existing downloads stay unchanged.</p>`,
    apply(n) {
      n.planning.stickers = n.planning.stickers.filter((s) => s.subjectId !== id);
      return { anchor: `piece-${id}`, message: "Sticker list removed." };
    },
  };
}
export function badges(codes) {
  if (!codes.length) return null;
  const first = codes.slice(0, 4).join(", ");
  return html`<small>Stickers · ${first}${codes.length > 4 ? ` and ${codes.length - 4} more` : null}</small>`;
}
