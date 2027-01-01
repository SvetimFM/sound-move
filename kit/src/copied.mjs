import * as I from "./codes.mjs";
import * as Cnt from "./countlines.mjs";
import * as Lists from "./lists.mjs";
import * as U from "./ui.mjs";

const { html, input, button, check, pair, group } = U;
const problems = {
  empty: [
    "Paste item names into List or spreadsheet first.",
    "Pega los nombres en List or spreadsheet primero.",
  ],
  size: [
    "Check up to 12 lines at a time, with one short item per line.",
    "Revisa hasta 12 líneas a la vez. Escribe un solo artículo por línea.",
  ],
  format: [
    "For a spreadsheet or a carton, use Review list. Use this check for loose items in one room.",
    "Para una tabla o una caja, usa Review list. Esta opción es para objetos sueltos de una habitación.",
  ],
  private: [
    "Remove contact details, addresses, codes and instructions before continuing.",
    "Quita los datos de contacto, direcciones, códigos e instrucciones antes de continuar.",
  ],
  item: [
    "Keep one item name in words. Remove headings, prices and extra columns. Use Review list for sizes or model numbers.",
    "Deja solo un nombre en palabras. Quita encabezados, precios y columnas adicionales. Para medidas o números de modelo usa Review list.",
  ],
  room: [
    "Enter one room name with up to 60 characters. Leave out private details.",
    "Escribe una habitación de hasta 60 caracteres, sin datos personales.",
  ],
  count: [
    "Check the original. Enter a whole count from 1 to 500, or skip this line.",
    "Consulta el original. Escribe una cantidad entera de 1 a 500 u omite esta línea.",
  ],
  none: [
    "Keep at least one item or go back to your text.",
    "Conserva al menos un artículo o vuelve al texto.",
  ],
  changed: [
    "The list changed. Return to the editor and check again.",
    "La lista cambió. Vuelve al editor y revisa de nuevo.",
  ],
};
function fail(lang, code, line = 0, field = "") {
  const start = line ? `${lang === "es" ? "Línea" : "Line"} ${line}. ` : "";
  const error = new Error(start + problems[code][lang === "es" ? 1 : 0]);
  error.line = line;
  error.field = field;
  error.copyLanguage = lang;
  throw error;
}

export function entry() {
  return html`<details class="list-guide"><summary>Copied from a photo? · <span lang="es">¿Texto de una foto?</span></summary>
  <p>In Photos on a supported iPhone, iPad or Mac, use Live Text to select just the item lines. Copy and paste them above. You can also type them. Your clipboard may be shared with nearby devices.</p>
  <p>Check up to 12 lines of loose pieces from one room. Keep one name per line, like <strong>2 Chairs</strong> or <strong>Mirror</strong>. Leave out private details. Check the quantity on paper. A number may just mark the row.</p>
  ${button("checkCopied", "Check copied lines", "outline", null, "en")}
  <div lang="es"><p>En Fotos de un iPhone, iPad o Mac compatible, usa Texto en vivo para seleccionar solo los artículos. Copia el texto y pégalo arriba. También puedes escribirlo. El portapapeles puede compartirse con dispositivos cercanos.</p>
  <p>Revisa hasta 12 líneas de objetos sueltos de una habitación. Escribe un nombre por línea, como <strong>2 Sillas</strong> o <strong>Espejo</strong>. Omite datos privados. Confirma la cantidad en el papel. El número puede indicar la fila.</p>
  ${button("checkCopied", "Revisar líneas", "outline", null, "es")}</div></details>`;
}

// This optional path accepts only short one-column names. Never infer a
// quantity, even after a clear multiplier. The first number can be a row ID.
const prefix = /^[0-9]{1,3}(?: *× *| *[xX] +| +)/u;
const forbidden = new RegExp(Lists.forbidden, "u");
const sensitive = new RegExp(I.cameraPrivate, "iu");
const contact = new RegExp(I.walkContact, "iu");
const cartonPart = new RegExp(Cnt.patterns.cartonPart, "iu");
const privateWords =
  /(?:^|[^\p{L}])(?:access|entry|gate|password|phone|address|street|road|ave|blvd|suite|zip|postcode|payment|paid|pay|deposit|balance|bank|cash|account|card|name|contact|alarm|call|customer|signature|invoice|quote|contacto|nombre|direccion|telefono|calle|avenida|acceso|pago|deposito|banco|alarma|cuenta|cliente|factura|firma|cotizacion|tarjeta)(?!\p{L})/iu;
const heading =
  /^(?:row|item|items|number|inventory|list|estimate|price|quantity|description|room|articulo|articulos|fila|numero|inventario|lista|presupuesto|precio|cantidad|descripcion|habitacion|row id|suma|requested|kitchen|bedroom|living room|bathroom|cocina|sala|dormitorio|bano)$/iu;
const folded = (s) => s.normalize("NFD").replace(/\p{M}/gu, "");
function checkText(text, lang, line, field) {
  if (
    forbidden.test(text) ||
    !I.publicField(text) ||
    I.redact(text) !== text ||
    sensitive.test(text) ||
    contact.test(text) ||
    privateWords.test(folded(text))
  )
    fail(lang, "private", line, field);
}
function name(raw, lang, line, field) {
  if (raw.length > 160) fail(lang, "size", line, field);
  checkText(raw, lang, line, field);
  const text = Cnt.compact(raw);
  const bare = text.replace(prefix, "");
  if (Cnt.cartons.includes(bare.toLowerCase()) || cartonPart.test(bare))
    fail(lang, "format", line, field);
  if (
    text.length > 120 ||
    text.normalize("NFKC") !== text ||
    !/^\p{L}[\p{L}\p{M} '’-]*[\p{L}\p{M}]$/u.test(text) ||
    /(?:^| )x(?: |$)/i.test(text) ||
    heading.test(folded(text)) ||
    !Cnt.labelOK(text) ||
    text.split(" ").length > 10
  )
    fail(lang, "item", line, field);
  return text;
}
function sourceRows(lines, lang) {
  if (lines.length > 4096) fail(lang, "size");
  const raw = lines.replace(/^\uFEFF/, "").split(/\r\n?|\n/);
  const rows = [];
  for (const [index, value] of raw.entries()) {
    const line = index + 1;
    if (value.length > 160) fail(lang, "size", line);
    if (!value.trim() && !forbidden.test(value)) continue;
    if (rows.length === 12) fail(lang, "size", line);
    checkText(value, lang, line);
    const original = Cnt.compact(value);
    const label = original.replace(prefix, "");
    rows.push({ line, original, label: name(label, lang, line) });
  }
  if (!rows.length) fail(lang, "empty", 1);
  const joined = lines.replace(/\s+/gu, " ");
  if (I.redact(joined) !== joined) fail(lang, "private");
  return rows;
}

function location(raw, lang) {
  if (raw.length > 120) fail(lang, "room", 0, "room");
  checkText(raw, lang, 0, "room");
  try {
    return Lists.validate({
      room: raw,
      line: 1,
      label: "Chair",
      quantity: 1,
      disposition: "move",
      type: "item",
      fragile: false,
    }).room;
  } catch {
    fail(lang, "room", 0, "room");
  }
}

export function review(source, lang, matchesMove) {
  if (!["en", "es"].includes(lang)) fail("en", "changed");
  if (source.type !== "item" || !["note", "auto"].includes(source.format)) fail(lang, "format");
  const rows = sourceRows(source.lines, lang);
  const room = source.room ? location(source.room, lang) : "";
  const es = lang === "es";
  return {
    title: es ? "Revisa el texto copiado" : "Check copied lines",
    label: es ? "Revisar lista en inglés" : "Review list",
    roster: "copied",
    entered: true,
    copied: { matchesMove, source, rows, lang },
    body: html`<p>${
      es
        ? "Compara cada línea con el original. Corrige el nombre y escribe cuántos objetos hay, incluso si es uno. Si no lo sabes, omite la línea."
        : "Compare each line with the original. Correct the name and enter how many, even for one. Skip any line you can’t confirm."
    }</p>
    <p class="caption">${
      es
        ? "El número al inicio puede ser el de la fila. Solo se usarán las cantidades que escribas. Aún no se ha agregado nada."
        : "A leading number might just mark the row. Only the counts you type will be used. Nothing has been added."
    }</p>
    ${input("room", es ? "Habitación" : "Room", room, { max: 60, privateText: true })}
    ${rows.map(({ line, original, label }) =>
      group(
        `${es ? "Línea" : "Line"} ${line} · ${original}`,
        html`${pair(
          input(`name${line}`, es ? "Artículo" : "Item", label, { max: 120, privateText: true }),
          input(`pieces${line}`, es ? "Cantidad" : "Quantity", "", { max: 4, mode: "numeric" }),
        )}
          ${check(`skip${line}`, es ? "Omitir esta línea" : "Skip this line", false)}`,
      ),
    )}
      <p class="caption">${
        es
          ? "La siguiente pantalla muestra solo las líneas que conserves. Confirma los nombres repetidos antes de agregar algo."
          : "Only kept lines go to the next screen. Check repeated names there before adding anything."
      }</p>`,
  };
}

// Rebuild the ordinary note from the reviewed fields only. The source,
// skipped rows and any guesses made by the text reader stay out of it.
export function checked(step, fd, move) {
  const { matchesMove, rows, lang } = step;
  if (!matchesMove(move)) fail(lang, "changed");
  const room = location(String(fd.get("room") ?? ""), lang);
  const lines = [];
  for (const { line } of rows) {
    if (fd.has(`skip${line}`)) continue;
    const field = `name${line}`;
    const label = name(String(fd.get(field) ?? ""), lang, line, field);
    const key = `pieces${line}`;
    const qty = String(fd.get(key) ?? "").trim();
    if (!/^[1-9][0-9]{0,2}$/.test(qty) || Number(qty) > 500) fail(lang, "count", line, key);
    lines.push(`${qty} × ${label}`);
  }
  if (!lines.length) fail(lang, "none");
  return { lines: lines.join("\n"), room, format: "note", type: "item" };
}
