// All interpolated text and attributes pass through one escaping boundary. Only literals
// assembled by html`…` (or arrays of those fragments) are added as markup.
class Fragment {
  constructor(markup) {
    this.markup = markup;
  }
}
const escapes = { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" };
function escapeMarkup(value) {
  if (value === null || value === undefined || value === false) return "";
  if (value instanceof Fragment) return value.markup;
  if (Array.isArray(value)) return value.map(escapeMarkup).join("");
  if (!["string", "number", "boolean"].includes(typeof value))
    throw new TypeError("Expected text or a trusted fragment");
  return String(value).replace(/[&<>"']/g, (c) => escapes[c]);
}
export function html(strings, ...values) {
  if (!Object.isFrozen(strings) || !strings.raw) throw new TypeError("Expected a literal template");
  return new Fragment(strings.reduce((s, value, i) => s + value + escapeMarkup(values[i]), ""));
}
export function content(view) {
  if (!(view instanceof Fragment)) throw new TypeError("Expected a view");
  return view.markup;
}
export function mount(element, view) {
  element.innerHTML = content(view);
}
