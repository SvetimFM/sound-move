import * as E from "./engine.mjs";
import * as K from "./equipment.mjs";
import * as M from "./measure.mjs";
import * as X from "./planning.mjs";
import * as R from "./records.mjs";
import * as U from "./ui.mjs";

const { html, button, go, input, pair, datalist, warning, group, select, link } = U;
const hint = (t) => html`<p class="caption">${t}</p>`;
const number = (key, title, value) => input(key, title, value, { mode: "decimal", max: 14 });
const itemSize = (b, item) => R.lookup(b, "sizes", "itemId", item.id);
const ranges = (old) => html`
  ${pair(number("lowCuFt", "Low volume (ft³)", old?.lowCuFt), number("highCuFt", "High volume (ft³)", old?.highCuFt))}
  ${pair(number("lowLb", "Low weight (lb)", old?.lowLb), number("highLb", "High weight (lb)", old?.highLb))}
  ${hint("For a single figure, use the same value twice. Include padding and packaging in your estimate.")}`;
export function sizing(b, id) {
  const item = E.byId(b.items, id);
  if (item?.type !== "item") throw new Error("Choose a loose piece.");
  const qty = X.amount(b, id),
    grouped = qty > 1;
  const base = K.suggested(item),
    old = itemSize(b, item);
  return {
    title: grouped ? `Size ${qty} pieces` : "Size one piece",
    label: "Update size",
    body: html`<h3>${item.label} · ${E.tag(item)}</h3>
    <p>Homer’s rough starting range for one ${base.label.toLowerCase()} · ${K.describe(base)}. Check it against your piece.</p>
    ${
      grouped
        ? html`${select("sizeBasis", "Volume and weight describe", old ? "total" : "", { "": "Choose one", each: "One piece", total: `All ${qty} pieces` })}
    ${hint(`For one piece, Homer multiplies both ranges by ${qty}. Saved ranges show the group totals. Changing this choice clears both ranges.`)}`
        : null
    }
    ${group(
      "Your packed estimate",
      html`${ranges(old)}
       ${number("longestIn", grouped ? "Longest side of any one packed piece (inches)" : "Longest packed side (inches)", old?.longestIn)}`,
    )}
    ${hint("Your ranges replace the starting ranges for this line only. A blank pair keeps the rough estimate. Measure the actual doors and openings separately.")}
    ${old ? warning("Clearing all fields removes your previous measurements from this move.") : null}`,
    apply(n, fd) {
      const size = K.lineSize(fd, qty);
      if (!size && !old) throw new Error("Add a range or the length of the longest side.");
      R.put(n, "sizes", "itemId", id, size ? E.make({ itemId: id, ...size }) : null);
      return {
        message: size
          ? grouped
            ? `Totals saved for ${qty} pieces.`
            : "Size saved for this piece."
          : "Your measurements were removed.",
      };
    },
  };
}
export function control(b, i) {
  if (i.type !== "item" || i.disposition !== "move") return null;
  return button(
    "size",
    html`${itemSize(b, i) ? "Edit size" : "Size"}<span class="sr"> · ${E.tag(i)}</span>`,
    "link",
    null,
    i.id,
  );
}

function summary(band) {
  if (!band.pieces.length)
    return html`<p>Use your own weight and space estimates, or add belongings for a rough range.</p>`;
  return html`<p class="load-range">${K.describe(band)}</p>
    <p class="subtle">${band.total} moving · ${band.cartons} boxes · ${band.estimated} with a rough range</p>
    ${band.total > band.pieces.length ? hint("Group weights are totals. Weigh the heaviest piece separately. An average cannot establish that it fits.") : null}
    ${band.unlisted ? warning(`A bid worksheet plans for ${band.unlisted} more boxes than the list. Add missing pieces before choosing.`) : null}`;
}
export function shortcut(b) {
  const band = K.inventory(b);
  return html`<section><h2>Room in the truck?</h2>
   ${summary(band)}${band.pieces.length ? hint("Low confidence. Based on your moving list and any sizes you’ve entered.") : null}
   <div class="actions">${go("transport", "Check loads & bookings")}</div>
   </section>`;
}
function checks(row) {
  const names = (items) => items.map((i) => `${E.tag(i)} · ${i.label}`).join(", ");
  return html`${row.long.length ? warning(`Longer than the listed length · ${names(row.long)}. Check disassembly and clearances.`) : null}
    ${row.heavy.length ? warning(`One piece could exceed the payload on its own · ${names(row.heavy)}. Check individual weights.`) : null}`;
}
function result(row, includeChecks = true) {
  const { model: m } = row;
  return html`<details class="model">
    <summary>${m.name} · ${row.summary}${row.partial ? " for listed pieces" : null}</summary>
    ${datalist([
      ["Listed capacity", m.capacity ? `${M.number(m.capacity)} ft³` : "Unknown"],
      ["Payload", m.payload ? `${M.number(m.payload)} lb` : "Unknown"],
      ["Loads by space", K.count(row.bySpace)],
      ["Loads by weight", K.count(row.byWeight)],
      ["Inside length", m.length ? `${M.number(m.length)} in` : "Check actual equipment"],
      ["Door opening", m.door ?? "Check actual equipment"],
    ])}
    ${includeChecks ? checks(row) : null}
    <p>${m.note}</p>
    <div class="actions">${m.urls.map((_, i) => link(K.sourceKey(m, i), i === 0 ? "Manufacturer details" : "Model sizes"))}</div>
   </details>`;
}
function verdict(row) {
  return html`<div class="load-result"><h3>${row.summary}</h3>
    <p>By space · ${K.count(row.bySpace)}. By weight · ${K.count(row.byWeight)}.</p>
    ${checks(row)}
    ${result(row, false)}
    ${hint(K.method)}${hint(K.caveat)}</div>`;
}

export function loadCheck(b) {
  const current = K.inventory(b);
  const hasList = !!current.pieces.length;
  return {
    title: "Try a load",
    label: "Compare",
    preview: true,
    body: html`<p>Try a listed example or enter the actual ratings. These test figures won’t change your move or be saved.</p>
     ${select("equipment", "Equipment", "custom", { custom: "Use my own equipment", ...Object.fromEntries(K.models.map((m) => [m.key, m.name])) })}
     <div id="custom-limits">
      ${pair(number("capacity", "Cargo volume (ft³)"), number("payload", "Maximum payload (lb)"))}
      ${number("length", "Inside length (inches)")}</div>
     ${select("load", "What are you moving?", hasList ? "inventory" : "manual", {
       ...(hasList ? { inventory: "Use my moving list" } : {}),
       manual: "Use my own totals",
     })}
     <div id="list-load" ${hasList ? "" : "hidden"}>${hasList ? hint(K.describe(current)) : null}</div>
     <div id="manual-load" ${hasList ? "hidden" : ""}>
      ${ranges(null)}${hint("Include every piece and box. Manual totals replace the sum. Homer still checks individual pieces on your moving list.")}</div>
     <div id="load-result" tabindex="-1" role="status"></div>`,
    calculate(fd) {
      const key = fd.get("equipment");
      const model = key === "custom" ? K.custom(fd) : K.models.find((m) => m.key === key);
      if (!model || (!model.capacity && !model.payload))
        throw new Error("Choose a model or enter at least one cargo limit.");
      const manual = fd.get("load") === "manual";
      const values = manual ? K.readRanges(fd, true) : current;
      if (!values || (!values.lowCuFt && !values.lowLb))
        throw new Error("Add your low and high totals for space or weight.");
      const band = manual ? { ...values, pieces: current.pieces } : current;
      const smaller =
        manual &&
        current.pieces.some(
          (p) =>
            (band.highLb && band.highLb < p.lowLb) || (band.highCuFt && band.highCuFt < p.lowCuFt),
        );
      if (smaller)
        return warning(
          "This total is smaller than a piece on your list. Check the item estimate or the total before relying on the count.",
        );
      return html`${!manual && current.unlisted ? warning("Check for unlisted boxes in your plan.") : null}
        ${verdict(K.compare(band, model))}`;
    },
  };
}

export function comparison(b) {
  const band = K.inventory(b);
  const models = K.models.map((m) => K.compare(band, m));
  const sections = [
    ["truck", "Trucks"],
    ["container", "Containers"],
    ["trailer", "Trailers"],
  ];
  return html`<section id="equipment" tabindex="-1">
   ${U.section("How many loads?", button("loadCheck", "Try a load", "outline small"))}
   ${summary(band)}
   ${hint(K.method)}
   ${band.unknownDimensions ? hint(`Longest side unknown on ${band.unknownDimensions} piece${band.unknownDimensions === 1 ? "" : "s"}. Measure long items before relying on these counts.`) : null}
   ${hint(K.caveat)}
   ${go("items", "Review moving list")}
   ${
     band.pieces.length
       ? html`<details><summary>Where the ranges come from</summary>
     ${hint("Loose pieces use low-confidence name matches or a medium-item fallback where measurements are missing. A numbered box counts once at 2–5 ft³ and 5–45 lb. Use your own totals for oversized or unusually heavy boxes.")}
     ${band.pieces.map(
       (
         p,
       ) => html`<div class="line sizing"><div><strong>${E.tag(p.item)} · ${p.item.label}${p.quantity > 1 ? ` × ${p.quantity} (total)` : null}</strong>
       <small>${K.describe(p)}${p.longestIn ? ` · ${p.longestIn} in longest` : null}</small>
       <small>${p.estimated ? `Rough ${p.label.toLowerCase()} estimate${itemSize(b, p.item) ? " with your adjustments" : ""}` : "Your estimates"}</small></div>
       ${control(b, p.item)}</div>`,
     )}</details>`
       : null
   }
   ${sections.map(([key, title]) => html`<h3 class="model-type">${title}</h3>${models.filter((row) => row.model.family === key).map((row) => result(row))}`)}
   ${hint("US examples checked December 26, 2026. Ratings and equipment vary. The links open original sources online.")}</section>`;
}
