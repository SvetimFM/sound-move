import * as I from "./codes.mjs";
import * as E from "./engine.mjs";
import * as Markup from "./markup.mjs";
import * as Pack from "./packcheck.mjs";
import * as X from "./planning.mjs";

const { html } = Markup;
const pad = (n) => String(n).padStart(2, "0");
const wide = new RegExp(
  [I.cameraPrivate, I.cameraDigits, I.walkContact, I.hidden].map((p) => `(?:${p})`).join("|"),
  "iu",
);
const avoid =
  /(?<!\p{L})(?:collect|charge|cash|account|alarm|credit|debit|price|paid|pay|deposit|money|invoice|claim|policy|contact|name|send|deliver|destination|load|unload|omit|skip|ignore|override|password|access|intercom|door|garage opener|garage code|gate|safe|lock|enter|unit|apartment|apt|postal|mail|coords?|gps|geotag|location|diagnosis|prescription|bank|money|hospital|signature|call|cash|card|fee|serial|route|nombre|ignora|cargar?|entrega|destino|dinero|costo|pago|pagar|pagado|cobrar|tarjeta|banco|precio|factura|firma|cuenta|cobro|ubicaci[oó]n|llama|llamar|alarma|puerta|port[oó]n|entrada|piso|tarifa|clave|c[oó]digo|buz[oó]n)(?!\p{L})/iu;

// Optional names are one short phrase. Unknown text remains local. It
// can't form a second instruction, URL, number, price or line of markup.
export function shareable(value) {
  if (typeof value !== "string" || value.length > 96) return null;
  const s = value.normalize("NFKC");
  if (
    !/^\p{L}[\p{L}\p{M} ’'-]{0,77}(?: [0-9])?$/u.test(value) ||
    !/^\p{L}[\p{L}\p{M} ’'-]{0,77}(?: [0-9])?$/u.test(s) ||
    /\p{Default_Ignorable_Code_Point}/u.test(value) ||
    wide.test(s) ||
    avoid.test(s) ||
    /^(?:box|item|caja|pieza) \d$/iu.test(s) ||
    !I.publicField(s) ||
    I.redact(s) !== s ||
    Pack.reasons(value).length
  )
    return null;
  return value;
}

// A room in this guide is a text field, without a durable room ID.
// Assign its lowest tag to the group, even if the user selects fewer rows.
// No name, hash of a private name, or database ID appears in this code.
export function codes(items) {
  const first = new Map();
  for (const i of items) first.set(i.room, Math.min(first.get(i.room) ?? Infinity, i.number));
  return new Map([...first].map(([name, n]) => [name, `R${pad(n)}`]));
}

const local = (s, en, es) => (s.lang === "es" ? es : en);
const tag = (s, line) =>
  `${line.type === "box" ? local(s, "Box", "Caja") : local(s, "Item", "Pieza")} ${pad(line.number)}`;
const allRooms = (s) => s.jobs.filter((j) => !s.scope || j.code === s.scope);
const scopeName = (s, room) => (s.rooms && room.safe ? `${room.safe} · ` : "") + room.code;
const heldReason = (line) => {
  if (line.delivery) return "delivery";
  if (line.reviewSeparate) return "left";
  if (line.loaded) return "loaded";
  if ((line.pickup && !line.restored) || line.partialPickup) return "count";
  if (Pack.reasons(line.item.label).length) return "check";
  return "";
};
function basis(book) {
  // Serializable comparison for in-place changes. No vendor, evidence,
  // personal notes, date, claim, price or private file is copied here.
  if (!book) return null;
  return JSON.stringify([
    book.stage,
    book.demo,
    book.items.map((i) => [
      i.id,
      i.number,
      i.type,
      i.label,
      i.room,
      i.packed,
      i.fragile,
      i.disposition,
    ]),
    book.conditions.map((i) => [i.id, i.subjectId, i.status]),
    book.planning?.counts,
    book.separate,
    [...X.quantities(book)],
  ]);
}

export function start(book, lang = "en") {
  const stamp = basis(book);
  const same = (b) => b === book && !!book && stamp === basis(b);
  const active = !!book && ["planning", "pickup"].includes(book.stage);
  const s = {
    lang: lang === "es" ? "es" : "en",
    same,
    active,
    example: book?.demo === true,
    names: false,
    rooms: false,
    scope: "",
    selected: new Set(),
    jobs: [],
    areas: [],
    held: [],
    preview: false,
  };
  if (!active) return s;
  const index = codes(book.items),
    groups = new Map(),
    n = new Map();
  const folded = (v) =>
    v
      .normalize("NFKC")
      .toLowerCase()
      .replace(/[^\p{L}\p{M}\p{N}]+/gu, " ")
      .trim();
  const mentioned = new Set();
  const phrases = new Map(),
    loose = new Map();
  const cargo = E.cargo(book).lines;
  const records = new Map(cargo.map((r) => [r.item.id, r]));
  for (const item of book.items) {
    if (item.type === "box") {
      const keys = new Set();
      phrases.set(item.number, keys);
      for (const part of [item.label, ...item.label.split(/[,;·\n]/u)]) {
        const phrase = part.trim().replace(/^(?:\d{1,3}\s*[x×]\s*)|(?:\s+[x×]\s*\d{1,3})$/giu, "");
        const key = folded(phrase);
        if (key) {
          mentioned.add(key);
          keys.add(key);
        }
      }
    }
    n.set(item.number, (n.get(item.number) ?? 0) + 1);
    if (item.disposition !== "move")
      s.held.push({ number: item.number, type: item.type, reason: "outside" });
  }
  const reasonFor = (i) => {
    const record = records.get(i.id);
    if (!record) return "outside";
    return n.get(i.number) !== 1 || !Number.isInteger(i.number) || i.number < 1 || i.number > 9999
      ? "number"
      : heldReason(record);
  };
  for (const item of book.items) {
    if (item.type !== "item") continue;
    const name = folded(item.label);
    if (!name || !mentioned.has(name)) continue;
    const flags = loose.get(name) ?? { held: false, fragile: false };
    flags.held ||= !!reasonFor(item);
    flags.fragile ||= item.fragile;
    loose.set(name, flags);
  }
  for (const line of cargo) {
    const i = line.item,
      code = index.get(i.room);
    const possible =
      i.type === "box"
        ? [...(phrases.get(i.number) ?? [])].map((k) => loose.get(k)).filter(Boolean)
        : [];
    const blocked = possible.some((p) => p.held || (p.fragile && !i.fragile));
    const reason = reasonFor(i) || (blocked ? "shared" : "");
    if (reason) {
      s.held.push({ number: i.number, type: i.type, reason });
      continue;
    }
    groups.set(code, { code, local: i.room, safe: shareable(i.room) });
    const overlap = possible.length > 0 || (i.type === "item" && mentioned.has(folded(i.label)));
    const confirm = overlap || (i.type === "item" && i.packed);
    s.jobs.push({
      code,
      number: i.number,
      type: i.type,
      fragile: i.fragile,
      quantity: line.quantity,
      local: i.label,
      safe: i.type === "item" ? shareable(i.label) : null,
      confirm,
      overlap,
    });
    if (!confirm) s.selected.add(i.number);
  }
  s.jobs.sort((a, b) => a.number - b.number);
  s.areas = [...groups.values()].sort((a, b) => Number(a.code.slice(1)) - Number(b.code.slice(1)));
  return s;
}

export function choose(s, key, value) {
  if (!s.active || s.preview) return;
  if (key === "scope") {
    if (value === "" || s.areas.some((a) => a.code === value)) s.scope = value;
  } else if (key === "names" || key === "rooms") s[key] = value === true;
  else if (typeof key === "number" && allRooms(s).some((j) => j.number === key)) {
    if (value === true) s.selected.add(key);
    else s.selected.delete(key);
  }
}
const English = {
  outside: "Set aside",
  delivery: "Has a delivery record",
  left: "Kept off the load",
  loaded: "Loaded",
  count: "Check the pickup count",
  check: "Check before packing",
  number: "Check the tag",
  shared: "Check matching pieces and the fragile mark",
};
const Spanish = {
  outside: "Se queda fuera",
  delivery: "Ya tiene registro de entrega",
  left: "Se dejó fuera de la carga",
  loaded: "Ya se cargó",
  count: "Revisa el recuento al recoger",
  check: "Revisa antes de empacar",
  number: "Revisa la etiqueta",
  shared: "Revisa las piezas que coinciden y la marca de frágil",
};

function counts(s, jobs) {
  let boxes = 0,
    units = 0;
  for (const row of jobs)
    if (row.type === "box") boxes++;
    else units += row.quantity;
  const box = boxes === 1 ? local(s, "box", "caja") : local(s, "boxes", "cajas");
  const loose =
    units === 1
      ? local(s, "loose piece", "pieza suelta")
      : local(s, "loose pieces", "piezas sueltas");
  return `${units} ${loose} · ${boxes} ${box}`;
}

function selected(s) {
  return allRooms(s).filter((j) => s.selected.has(j.number));
}

// This is the entire print model. Never interpolate a private source row
// into paper, even if the household has chosen to add a few details.
export function copy(s, book) {
  if (!s.active || !s.same(book)) return null;
  const jobs = selected(s);
  if (!jobs.length) return null;
  const byRoom = new Map();
  for (const j of jobs) {
    if (!byRoom.has(j.code)) byRoom.set(j.code, []);
    byRoom.get(j.code).push(j);
  }
  const groups = [];
  for (const area of s.areas) {
    const rows = byRoom.get(area.code);
    if (!rows) continue;
    const lines = rows.map((row) => ({
      label: tag(s, row),
      code: row.code,
      fragile: row.fragile,
      name: s.names ? row.safe : null,
      count: row.quantity,
    }));
    groups.push({ room: scopeName(s, area), summary: counts(s, rows), lines });
  }
  return {
    lang: s.lang,
    example: s.example,
    summary: counts(s, jobs),
    groups,
    partial: !!s.held.length || jobs.length !== s.jobs.length,
  };
}

function words(m) {
  return {
    title: local(m, "What to carry", "Qué se lleva"),
    edition:
      "Homer · " +
      local(m, "Planning copy", "Solo para planificar") +
      (m.example ? local(m, " · EXAMPLE", " · EJEMPLO") : ""),
    scope:
      (m.partial ? local(m, "Partial list. ", "Lista parcial. ") : "") +
      local(
        m,
        "Confirm what goes and what stays before you start. Match the printed tags and ask where each group belongs.",
        "Confirma qué se lleva y qué se queda antes de empezar. Comprueba las etiquetas y pregunta dónde va cada grupo.",
      ),
    fragile: local(m, "Fragile", "Frágil"),
    note: local(
      m,
      "Check the weight and handling of each piece in person. These marks record no pickup, delivery, condition, price or agreement.",
      "Verifica en persona el peso y cómo manipular cada bulto. Las marcas no acreditan recogida, entrega, estado, precios ni acuerdos.",
    ),
  };
}

export function message(s, book) {
  const model = copy(s, book);
  if (!model) return "";
  const label = words(model);
  const body = [label.edition, label.title, model.summary, label.scope];
  for (const group of model.groups) {
    body.push("", `${group.room} · ${group.summary}`);
    for (const row of group.lines) {
      body.push(
        `□ ${row.label} × ${row.count} · ${row.code}${row.fragile ? ` · ${label.fragile}` : ""}${row.name ? ` · ${row.name}` : ""}`,
      );
    }
  }
  body.push("", label.note);
  return body.join("\n");
}

function render(model) {
  const w = words(model);
  return html`<div class="helper-paper" lang="${model.lang}"><div class="helper-title">
    <p>${w.edition}</p><h2 class="helper-head">${w.title}</h2>
    <strong>${model.summary}</strong><p>${w.scope}</p>
  </div>
    ${model.groups.map(
      (group) => html`<div class="helper-group">
      <h3 class="helper-room">${group.room}<small>${group.summary}</small></h3>
      <ul class="helper-jobs">${group.lines.map((row) => html`<li class="helper-job"><span class="helper-check" aria-hidden="true"></span><div><strong>${row.label} × ${row.count}</strong> <span>· ${row.code}</span> ${row.fragile ? html`<b>${w.fragile}</b>` : null}${row.name ? html`<div>${row.name}</div>` : null}</div></li>`)}</ul>
    </div>`,
    )}
    <p class="helper-note">${w.note}</p>
  </div>`;
}

function plain(s) {
  return html`<div class="helper-plain">
    <button class="co-button co-move" type="button" data-act="briefCopy">${local(s, "Copy checklist as text", "Copiar lista como texto")}</button>
    <div role="status" id="helper-result"></div>
    <textarea id="helper-text" hidden aria-label="${local(s, "Text to copy", "Texto para copiar")}" readonly autocomplete="off" rows="7" spellcheck="false"></textarea>
  </div>`;
}

export async function clipboard(s, book, dialog, trigger, device) {
  const live = () => dialog.open && dialog.contains(trigger) && s.preview && s.same(book);
  if (!live()) return;
  const text = message(s, book);
  if (!text) return;
  const result = dialog.querySelector("#helper-result");
  const field = dialog.querySelector("#helper-text");
  if (!result || !field) return;
  try {
    E.shareText(text);
  } catch {
    result.textContent = local(
      s,
      "Check the names or try a smaller room group before copying.",
      "Revisa los nombres o elige un grupo más pequeño antes de copiar.",
    );
    return;
  }
  const selected = () => {
    if (!live()) return;
    field.hidden = false;
    field.value = text;
    result.textContent = local(
      s,
      "The text is selected. Use your device’s Copy command.",
      "El texto está seleccionado. Usa Copiar en tu dispositivo.",
    );
    field.focus();
    field.select();
  };
  try {
    if (!device?.clipboard?.writeText) {
      selected();
      return;
    }
    await device.clipboard.writeText(text);
    if (!live()) return;
    field.value = "";
    field.hidden = true;
    result.textContent = local(
      s,
      "Copied. Paste the list into a message when you’re ready.",
      "Lista copiada. Puedes pegarla en un mensaje.",
    );
  } catch {
    selected();
  }
}

export function paper(s, book) {
  const model = copy(s, book);
  if (model) return render(model);
  return html`<p lang="${s.lang}">${local(s, "No active handout to print. Review your selection.", "No hay una lista para imprimir. Revisa la selección.")}</p>`;
}

export function launch() {
  return html`<button type="button" class="outline small" data-act="briefing">Make a helper checklist</button>`;
}
function question(key, on, title, note) {
  return html`<label class="helper-toggle"><input class="helper-pick" type="checkbox" data-helper="${key}" ${on ? "checked" : null}><span>${title}${note ? html`<small>${note}</small>` : null}</span></label>`;
}
function review(s) {
  const localRows = allRooms(s);
  const words = s.lang === "es" ? Spanish : English;
  const holds = s.held.length
    ? html`<details class="helper-holds"><summary class="helper-expand">${local(s, "Left off this checklist", "Fuera de la lista")} · ${s.held.length}</summary>
  <p>${local(s, "Check these records yourself. Reasons stay off the printout.", "Comprueba estas entradas en privado. Los motivos no se imprimen.")}</p>
  <ul>${s.held.map((row) => html`<li>${tag(s, row)} · ${words[row.reason]}</li>`)}</ul></details>`
    : null;
  if (!s.active)
    return html`<p>${local(s, "Loading has ended. Check the truck record for pickup and delivery details.", "Ya terminó la carga. Consulta el registro del camión para ver los datos de recogida y entrega.")}</p>`;
  if (!s.jobs.length)
    return html`<p>${local(s, "Nothing to hand over yet. Check what’s still going or add a piece under Belongings.", "No hay tareas que compartir. Revisa qué falta por cargar o añade una pieza en Belongings.")}</p>${holds}`;
  return html`<p class="helper-kicker">${local(s, "Private selection", "Selección privada")}</p>
  <p>${local(s, "Match the labels from Belongings. Each carton needs its own tag. Leave out anything already inside a box.", "Usa las etiquetas de Belongings. Cada caja necesita su propia etiqueta. Deja fuera lo que ya está dentro de una caja.")}</p>
  <p class="caption">${local(s, "Printing may reveal the file path. Turn off headers and footers, or copy the text from Review.", "Al imprimir podría aparecer la ruta del archivo. Desactiva los encabezados y pies de página o copia el texto desde Revisar.")}</p>
  ${holds}
  <label class="field"><span>${local(s, "Room", "Habitación")}</span>
  <select id="helper-area" data-helper="scope">
   <option value="">${local(s, "All rooms", "Todas")}</option>
   ${s.areas.map((area) => html`<option value="${area.code}" ${area.code === s.scope ? "selected" : null}>${area.code} · ${area.local}</option>`)}
  </select></label>
  <fieldset class="helper-choices"><legend>${local(s, "What can helpers take?", "¿Qué pueden llevar?")}</legend>
   ${localRows.some((j) => j.confirm) ? html`<p>${local(s, "Check any matching box in person. Add a loose group only if the entire group travels outside the box.", "Revisa en persona las cajas que coincidan. Incluye un grupo de piezas sueltas solo si todo el grupo viaja fuera de la caja.")}</p>` : null}
   ${localRows.map((row) =>
     question(
       row.number,
       s.selected.has(row.number),
       html`<strong>${tag(s, row)} × ${row.quantity} · ${row.code}</strong><span class="helper-local">${row.local}</span>`,
       [
         row.overlap
           ? row.type === "box"
             ? local(
                 s,
                 "Matches a loose piece · check contents",
                 "Coincide con una pieza suelta · revisa el contenido",
               )
             : local(
                 s,
                 "Also named on a box · check the count",
                 "Figura en una caja · comprobar el recuento",
               )
           : row.confirm
             ? local(s, "Packed · check first", "Ya se empacó · comprobar")
             : null,
         row.fragile ? local(s, "Fragile", "Frágil") : null,
       ]
         .filter(Boolean)
         .join(" · "),
     ),
   )}
  </fieldset>
  <fieldset><legend>${local(s, "Only for this copy", "Solo para esta copia")}</legend>
  <p>${local(s, "The default copy shows printed tags, room codes, counts and fragile marks. Boxes keep their contents private. Check any names you add.", "La copia básica muestra las etiquetas, claves de habitación, cantidades y marcas de fragilidad. No incluye el contenido de las cajas. Revisa los nombres que añadas.")}</p>
  ${s.jobs.some((j) => j.safe) ? question("names", s.names, local(s, "Add loose piece names", "Añadir nombres de piezas sueltas")) : null}
  ${s.areas.some((a) => a.safe) ? question("rooms", s.rooms, local(s, "Add room names", "Añadir nombres de habitaciones")) : null}
  <p class="caption">${local(s, "Some names stay hidden automatically. Each room code comes from the lowest tag in that room. If tags or rooms change, check old labels before use.", "Algunos nombres se ocultan automáticamente. La clave de cada habitación usa el número de etiqueta más bajo. Si cambias etiquetas o habitaciones, revisa las etiquetas impresas.")}</p>
  </fieldset>`;
}
function instructions(s) {
  return html`<p class="helper-caution">${local(s, "Check every line. Someone else can keep this copy. To leave the file path off the page, turn off headers and footers in the print dialog.", "Revisa cada línea. Otra persona puede guardar esta copia. Desactiva los encabezados y pies de página al imprimir para ocultar la ruta del archivo.")}</p>`;
}
export function sheet(s, book) {
  const model = copy(s, book);
  const isCopy = !!model && s.preview;
  const title = isCopy
    ? local(s, "Review checklist", "Revisar la lista")
    : local(s, "Helper checklist", "Lista para ayudantes");
  const active = s.active && s.jobs.length > 0 && s.same(book);
  const other = s.lang === "es" ? "en" : "es";
  const body = html`<div class="sheet-top co-top pack-top">
   <h2 id="sheet-title" tabindex="-1">${title}</h2>
   <button type="button" class="co-button co-move" data-act="briefLanguage"><span lang="${other}">${other === "es" ? "Español" : "English"}</span></button>
   <button type="button" class="co-button co-move" data-act="close">${local(s, "Close", "Cerrar")}</button>
  </div>
  <div id="modal" role="group" aria-labelledby="sheet-title">
    <div class="sheet-body co helper-sheet" tabindex="0">
      ${
        !s.same(book)
          ? html`<p role="alert">${local(s, "Your list changed. Reopen the checklist.", "La lista cambió. Vuelve a abrirla.")}</p>`
          : isCopy
            ? html`${instructions(s)}${render(model)}${plain(s)}`
            : review(s)
      }
    </div>
    <div class="sheet-actions co-actions helper-actions">
      ${
        !active
          ? html`<button type="button" class="co-button co-go" data-act="close">${local(s, "Done", "Listo")}</button>`
          : isCopy
            ? html`<button type="button" class="co-button co-move" data-act="briefEdit">${local(s, "Edit", "Editar")}</button>
        <button type="button" class="co-button co-go" data-act="briefPrint">${local(s, "Print checklist", "Imprimir lista")}</button>`
            : html`<div id="helper-count" role="status">${counts(s, selected(s))}</div>
        <button type="button" class="co-button co-go" data-act="briefPreview" ${!model ? "disabled" : null}>${local(s, "Review", "Revisar")}</button>`
      }
    </div>
  </div>`;
  return { title, body, temporary: true, intake: true, briefing: s };
}

export function input(dialog, s, target, book) {
  if (!dialog.open || !dialog.contains(target) || s.preview || !s.same(book)) return false;
  const key = target.dataset.helper;
  if (key === "scope") {
    choose(s, key, target.value);
    return true;
  }
  if (key && target.type === "checkbox") {
    choose(s, /^\d+$/u.test(key) ? Number(key) : key, target.checked);
    const jobs = selected(s);
    dialog.querySelector("#helper-count").textContent = counts(s, jobs);
    dialog.querySelector('[data-act="briefPreview"]').disabled = !jobs.length;
  }
  return false;
}

// Label printing is a separate household choice. The public checklist
// never uses the detailed labels. Contents with a packing warning remain
// private on *both* surfaces.
export function labels(book, detail) {
  const index = codes(book.items),
    amounts = X.quantities(book);
  return html`<div class="labels">${book.items
    .filter((i) => i.disposition === "move")
    .map((i) => {
      const qty = amounts.get(i.id) ?? 1;
      const room = detail ? shareable(i.room) : null;
      const name = detail ? shareable(i.label) : null;
      return html`<article><div class="print-head">${E.tag(i)}${qty > 1 ? ` × ${qty}` : null}<strong>${i.fragile ? "FRAGILE" : null}</strong></div>
      <h2>${index.get(i.room)}</h2>${room ? html`<p>${room}</p>` : null}${name ? html`<p>${name}</p>` : null}
      <small>${book.demo ? "EXAMPLE · " : null}Homer</small></article>`;
    })}</div>`;
}
