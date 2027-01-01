// Keep the grammar deliberately small. A person can review the full list
// or put counts in a labeled table when the printed layout is ambiguous.
// Regenerate the two native readers with node kit/make-countlines.mjs.
export const cartons = [
  "box",
  "boxes",
  "carton",
  "cartons",
  "caja",
  "cajas",
  "caja de mudanza",
  "cajas de mudanza",
  "moving box",
  "moving boxes",
];
// Singulars and common plurals only. Synonyms, translations and modifiers
// don't establish that two objects or two rooms are the same.
export const pairs = [
  ["chair", "chairs"],
  ["seat", "seats"],
  ["stool", "stools"],
  ["armchair", "armchairs"],
  ["sofa", "sofas"],
  ["couch", "couches"],
  ["loveseat", "loveseats"],
  ["sectional", "sectionals"],
  ["ottoman", "ottomans"],
  ["table", "tables"],
  ["nightstand", "nightstands"],
  ["bed", "beds"],
  ["mattress", "mattresses"],
  ["frame", "frames"],
  ["spring", "springs"],
  ["headboard", "headboards"],
  ["dresser", "dressers"],
  ["cabinet", "cabinets"],
  ["wardrobe", "wardrobes"],
  ["bookcase", "bookcases"],
  ["bookshelf", "bookshelves"],
  ["shelf", "shelves"],
  ["desk", "desks"],
  ["lamp", "lamps"],
  ["mirror", "mirrors"],
  ["rug", "rugs"],
  ["piano", "pianos"],
  ["tv", "tvs"],
  ["television", "televisions"],
  ["monitor", "monitors"],
  ["screen", "screens"],
  ["bike", "bikes"],
  ["bicycle", "bicycles"],
  ["suitcase", "suitcases"],
  ["tote", "totes"],
  ["plant", "plants"],
  ["painting", "paintings"],
  ["picture", "pictures"],
  ["silla", "sillas"],
  ["sillón", "sillones"],
  ["sofá", "sofás"],
  ["mesa", "mesas"],
  ["mesita", "mesitas"],
  ["cama", "camas"],
  ["colchón", "colchones"],
  ["cómoda", "cómodas"],
  ["armario", "armarios"],
  ["estante", "estantes"],
  ["escritorio", "escritorios"],
  ["lámpara", "lámparas"],
  ["espejo", "espejos"],
  ["alfombra", "alfombras"],
  ["bicicleta", "bicicletas"],
  ["televisor", "televisores"],
  ["planta", "plantas"],
  ["cuadro", "cuadros"],
];
const qty = "(?:qty[.]?|quantity|count|cant[.]?|cantidad)";
const prefix = "([0-9]{1,6})";
const bare = cartons.join("|");
const doubtful = "(?:\\p{Sc}|\\p{Cf}|[=<>#@~?\\[\\]{}\\\\]|[\\u0335-\\u0338\\uFE00-\\uFE0F])";
const stop = [
  "not",
  "no",
  "none",
  "without",
  "except",
  "excluded?",
  "excludes",
  "exclusions?",
  "optional",
  "optional extras?",
  "est(?:imated)? qty",
  "approx(?:imate(?:ly)?)?",
  "about",
  "up to",
  "maximum",
  "minimum",
  "only",
  "additional",
  "extra",
  "cancel(?:l?ed)?",
  "deleted?",
  "remove[ds]?",
  "void",
  "revised",
  "replaces?",
  "new count",
  "changed?",
  "old count",
  "former(?:ly)?",
  "instead",
  "or",
  "plus",
  "pending",
  "tbd",
  "by owner",
  "pbo price",
  "charge[sd]?",
  "fee[s]?",
  "discount",
  "deposit",
  "prices?",
  "rates?",
  "amount",
  "per",
  "subtotal",
  "sub-total",
  "totals?",
  "miles?",
  "hours?",
  "minutes?",
  "labor",
  "handling",
  "tax",
  "stairs?",
  "flight[s]?",
  "packing service",
  "service[s]?",
  "weight",
  "volume",
  "cost",
  "usd",
  "dollars?",
  "lb[s]?",
  "pounds?",
  "cu ft",
  "ft3",
  "item numbers?",
  "piece numbers?",
  "was",
  "previous",
  "more",
  "less",
  "do not move",
  "non-moving",
  "stays?",
  "stay behind",
  "omit(?:ted)?",
  "crossed out",
  "declined",
  "struck",
  "strikethrough",
  "partial",
  "sample",
  "example",
  "supplies",
  "materials?",
  "rejected",
  "sin",
  "excepto",
  "excluid[oa]s?",
  "excluy[ea]n?",
  "exclusiones?",
  "opcional(?:es)?",
  "aprox(?:imadamente)?",
  "hasta",
  "adicional(?:es)?",
  "cancelad[ao]s?",
  "eliminad[oa]s?",
  "anulad[oa]s?",
  "revisad[ao]s?",
  "en vez de",
  "o",
  "m[aá]s",
  "menos",
  "por",
  "cargo[s]?",
  "tarifa[s]?",
  "costo",
  "precio[s]?",
  "importe",
  "totales?",
  "horas?",
  "minutos?",
  "impuesto[s]?",
  "escaleras?",
  "servicio[s]?",
  "peso",
  "volumen",
  "libras?",
  "d[oó]lares?",
  "queda[n]?",
  "parcial",
  "ejemplo",
  "materiales",
].join("|");
export const patterns = {
  invalid: doubtful,
  // A labeled carton group may contribute to a total only by hand.
  cartonPart: String.raw`^(?:(?:small|medium|large|book|wardrobe|dish|mixed|packed|kitchen) (?:box(?:es)?|cartons?)|(?:box(?:es)?|cartons?|cajas?)(?: *, *| *[-–] +| +\(| de | )(?!springs?\b|frames?\b).+)$`,
  // A dangerous header affects later lines until a fresh inventory header.
  hold: String.raw`(?:^|[^\p{L}])(?:exclusions?|excluded?|excludes|not (?:moving|included|covered|to move|part of|to ship|on (?:this )?(?:truck|load|move))|out of scope|leave behind|do not (?:move|load|ship)|stays? behind|(?:optional|extra|additional) (?:items|services|charges)|optional|void|changes?|deleted|removed|cancell?ed|declined|supplies|materials?|revisions?|partial inventory|estimate only|(?:item|piece|tag|line|lot|carton|box|seq(?:uence)?) *(?:id|number|no[.]?|[#])|(?:no[.]?|number|[#])[.,: -]*(?:item|piece|tag|description)|ref[.]? no|n[uú]mero de (?:art[ií]culo|pieza)|example|sample|discard|donations?|no (?:incluid[oa]s?|se (?:mueven?|incluyen?|transportan?)|transportar)|excluid[oa]s?|exclusiones?|excluye|opcional(?:es)?|cambios?|anulad[ao]s?|eliminad[oa]s?|inventario parcial|materiales|ejemplo)(?!\p{L})`,
  // A trailing exclusion may wrap onto a second line. A colon at
  // the very end starts a new section. Treat a page reference as text.
  backward:
    "^(?!.*[:：][ ,;]*$)(?:[^0-9]*$|[•,;*() /-]*(?:exclu|no[t ]|leave behind|do not|out of scope))",
  heading:
    "^(?:(?:pickup window|delivery window|deposit required|ventana de entrega):.*|(?:(?:shipment |itemized |household goods |mover.s |included )?inventory|included (?:items|goods)|items to move|inventario(?: de (?:bienes|mudanza))?|art[ií]culos incluidos)(?: [(:-].*)?:?)$",
  stop: String.raw`(?:^|[^\p{L}])(?:${stop})(?!\p{L})`,
  // Clocks, a room/column number, a second quantity, a count range, combined terms.
  compound: String.raw`(:|;|\||[&+]|[0-9] [0-9]| [0-9]+$| (?:with|and|con|y) +[0-9]|, *[0-9]+ +\p{L}|[0-9][.,/][0-9]|(?:^| )(?:${qty}|[x×] *[0-9]|[0-9]+ *[x×]|[0-9]+ +(?:to|a|-) +[0-9]|[0-9]+ +(?:pieces?|units?|pcs|uds|unidades|art[ií]culos?|piezas?))(?!\p{L}))`,
  name: String.raw`^\p{L}[\p{L}\p{M}\p{N} /,()'".’‑–-]*$`,
  // A label next to a detached count can contradict an earlier whole row.
  // These fragments never provide a quantity by themselves.
  countOnly: `^(?:(?:${qty}|[x×]) ?[:=]? ?)?[0-9]{1,9}(?: ?[x×])?$`,
  countLabel: `^(.{1,200}?)(?:,? (?:${qty}|[x×]))? ?[:：]?$`,
  start: `^${prefix}(?: ?(?:×|[xX](?= )) ?| [-–—] )(.+)$`,
  end: `^(.+?) (?:[xX×]) ?${prefix}$`,
  marked: `^${qty}[ :=]{1,4}${prefix}(?: [-–—])? (.+)$`,
  markedEnd: `^(.+?)[, ]{1,2}${qty}[ :=]{1,4}${prefix}$`,
  boxes: `^${prefix} ?(${bare})$`,
};
const test = Object.fromEntries(Object.entries(patterns).map(([k, v]) => [k, new RegExp(v, "iu")]));
const singular = new Map(pairs.map(([one, many]) => [many, one]));
export function compact(value) {
  return value
    .normalize("NFC")
    .replace(/[ \u00a0\t\u2007\u202f]+/gu, " ")
    .replace(/^ | $/gu, "");
}
export function key(value) {
  const parts = compact(value).toLowerCase().split(" ");
  const last = parts.at(-1);
  parts[parts.length - 1] = singular.get(last) ?? last;
  return parts.join(" ");
}
export function blocked(value) {
  return test.invalid.test(value) || test.stop.test(value) || test.compound.test(value);
}
export function qualifiesPrevious(text) {
  return test.hold.test(text) && test.backward.test(text);
}
export function changesSection(text, held) {
  if (test.hold.test(text)) return true;
  if (test.heading.test(text)) return false;
  return held;
}
export function labelOK(text) {
  return text.length > 0 && text.length <= 200 && test.name.test(text) && !blocked(text);
}
export function row(value) {
  if (value.length > 300 || test.invalid.test(value) || /[\n\r]/u.test(value)) return null;
  const text = compact(value);
  for (const field of ["start", "end", "marked", "markedEnd", "boxes"]) {
    const match = test[field].exec(text);
    if (!match) continue;
    const reversed = field === "end" || field === "markedEnd";
    const label = match[reversed ? 1 : 2],
      count = Number(match[reversed ? 2 : 1]);
    if (count > (cartons.includes(label.toLowerCase()) ? 100000 : 10000) || !labelOK(label))
      return null;
    return { count, label };
  }
  return null;
}
