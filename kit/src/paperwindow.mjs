import * as U from "./ui.mjs";

const { html } = U;

// Map pixels in the bounded original to an upright strip. Compute in the
// rotated coordinate system so the first and last rows are both reachable.
// The whole-page option always fits the width.
export function frame({ width, height }, turns, position, whole) {
  const within = (v, lo, hi) => Number.isInteger(v) && lo <= v && v <= hi;
  if (
    !within(width, 1, 1600) ||
    !within(height, 1, 1600) ||
    !within(turns, 0, 3) ||
    !within(position, 0, 100) ||
    typeof whole !== "boolean"
  )
    throw new RangeError("page");
  const w = turns % 2 ? height : width;
  const h = turns % 2 ? width : height;
  const span = whole
    ? h
    : Math.max(Math.ceil(h / 20), Math.min(Math.floor(h / 5), Math.floor(w / 6)));
  const top = Math.round(((h - span) * position) / 100);
  const transform = [
    [1, 0, 0, 1, 0, 0],
    [0, 1, -1, 0, height, 0],
    [-1, 0, 0, -1, width, height],
    [0, -1, 1, 0, 0, width],
  ][turns];
  transform[5] -= top;
  return { width: w, height: span, top, transform };
}

const english = {
  prompt:
    "Type what you see into the list below. This guide doesn’t read the photo or add items for you. Leave out names, addresses and codes.",
  privacy:
    "One JPEG or PNG, up to 20 MB and 24 megapixels. This guide keeps the photo in this tab. It clears when you fold this section, leave the editor, switch tabs or print.",
  choose: "Choose a photo",
  replace: "Change photo",
  stop: "Stop",
  remove: "Remove photo",
  loading: "Opening the photo on this device…",
  stopped: "Stopped. Your list is unchanged.",
  ready: "Photo ready. Type one item per line below, like 4 × Chair.",
  cleared: "Photo removed. Your list is unchanged.",
  unsupported:
    "This browser can’t show the photo. Keep typing below or use a browser that opens photos offline.",
  picture: "Couldn’t open this picture. Try a smaller still JPEG or PNG, or keep typing below.",
  rotate: "Turn right",
  all: "Whole page",
  strip: "Show strip",
  zoom: "Width",
  fit: "Fit",
  earlier: "Up",
  later: "Down",
  position: "Position",
  edit: "Type below",
  image: "Photo of your list",
  pan: "Scroll sideways to see the rest.",
  view: "Photo reference",
  direction: "Turned",
  degrees: "degrees clockwise",
};
const spanish = {
  prompt:
    "Escribe lo que ves en la lista de abajo. La guía no lee la foto ni añade artículos por ti. Omite nombres, direcciones y códigos.",
  privacy:
    "Una foto JPEG o PNG de hasta 20 MB y 24 megapíxeles. La foto se queda en esta pestaña. Se quita al cerrar esta sección, salir del editor, cambiar de pestaña o imprimir.",
  choose: "Elegir una foto",
  replace: "Cambiar foto",
  stop: "Detener",
  remove: "Quitar foto",
  loading: "Abriendo la foto en este dispositivo…",
  stopped: "Se canceló la foto. Tu lista sigue igual.",
  ready: "Foto lista. Escribe un artículo por línea, por ejemplo, 4 × Silla.",
  cleared: "Se quitó la foto. Tu lista sigue igual.",
  unsupported:
    "Este navegador no puede mostrar la foto. Escribe abajo o usa otro navegador que abra fotos sin conexión.",
  picture:
    "No se pudo abrir la foto. Prueba con una imagen fija JPEG o PNG más pequeña o sigue escribiendo abajo.",
  rotate: "Girar a la derecha",
  all: "Página completa",
  strip: "Ver franja",
  zoom: "Ancho",
  fit: "Ajustar",
  earlier: "Subir",
  later: "Bajar",
  position: "Posición",
  edit: "Escribir abajo",
  image: "Foto de tu lista",
  pan: "Desplázate de lado para ver el resto.",
  view: "Foto de referencia",
  direction: "Giro de",
  degrees: "grados a la derecha",
};

const englishOffer = {
  ...english,
  prompt:
    "Type only quantities included in this version of the offer. Skip row numbers, prices, exclusions and anything unclear. Leave out personal details. This guide can’t read the picture.",
  ready:
    "Photo ready. Type quantities below, like 4 × Dining chairs. Check the other pages for changes before you review.",
  image: "Photo of the mover’s list",
};
const spanishOffer = {
  ...spanish,
  prompt:
    "Escribe solo las cantidades incluidas en esta versión de la oferta. Omite números de fila, precios, exclusiones, datos personales y cifras dudosas. La guía no lee la foto.",
  ready:
    "Foto lista. Escribe las cantidades abajo, por ejemplo, 4 × Sillas. Antes de revisar la lista, busca cambios en las demás páginas.",
  image: "Foto de la lista de la empresa de mudanzas",
};

export function words(lang, offer = false) {
  if (offer) return lang === "es" ? spanishOffer : englishOffer;
  return lang === "es" ? spanish : english;
}
function button(id, label, kind = "link") {
  return html`<button type="button" class="${kind}" data-reference="${id}">${label}</button>`;
}

export function content(lang, offer = false) {
  const t = words(lang, offer);
  return html`<div class="paper-inner" lang="${lang}">
    <div id="paper-intro"><p>${t.prompt}</p><p class="caption">${t.privacy}</p></div>
    <div class="paper-row">
      ${button("choose", t.choose, "outline")}
      <button type="button" data-reference="stop" class="outline" hidden>${t.stop}</button>
      <button type="button" data-reference="remove" class="link" hidden>${t.remove}</button>
      <button type="button" data-reference="lang" class="link" lang="${lang === "es" ? "en" : "es"}">${lang === "es" ? "English" : "Español"}</button>
    </div>
    <input type="file" id="paper-source" accept="image/jpeg,image/png" hidden aria-label="${t.choose}">
    <p class="caption" role="status" aria-live="polite" aria-atomic="true" id="paper-status"></p>
    <div id="paper-tools" hidden>
      <div class="paper-row">${button("rotate", t.rotate)}${button("view", t.all)}${button("type", t.edit)}</div>
      <div id="paper-strip">
        <div class="paper-row">
          <div class="paper-zoom" role="group" aria-label="${t.zoom}">
            ${button("1", t.fit)}${button("2", "2×")}${button("3", "3×")}
          </div>
          <label for="paper-position">${t.position} <span id="paper-percent" aria-live="polite" aria-atomic="true">0%</span></label>
        </div>
        <div class="paper-adjust">
          ${button("up", t.earlier)}
          <input type="range" aria-label="${t.position}" id="paper-position" min="0" max="100" step="1" value="0">
          ${button("down", t.later)}
        </div>
        <p class="caption" id="paper-pan" hidden>${t.pan}</p>
      </div>
      <div id="paper-port" role="region" aria-label="${t.view}">
        <canvas id="paper-view" width="0" height="0" role="img" aria-label="${t.image}">${t.image}</canvas>
      </div>
    </div>
  </div>`;
}
export function entry(offer = false) {
  return html`<details id="paper-reference">
    <summary>Use a photo for reference · <span lang="es">Consultar una foto</span></summary>
    <div id="paper-surface">${content("en", offer)}</div>
  </details>`;
}
