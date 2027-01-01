// One set of bounded patterns for Safari, TypeScript and Foundation ICU.
// After edits run node kit/make-codes.mjs. The shared fixtures exercise all
// three implementations, including benign prices, QR codes and registrations.
const join = (words) => `(?:${words.join("|")})`;
const locations = join([
  "gate",
  "door",
  "lock[ -]?box",
  "alarm",
  "garage",
  "key[ -]?pad",
  "entry",
  "access",
  "buzz(?:er)?",
  "intercom",
  "call[ -]?box",
  "key[ -]?(?:box|safe)",
  "gatehouse",
  "puerta",
  "port[oó]n",
  "garaje",
  "cochera",
  "acceso",
  "entrada",
  "alarma",
  "interfono",
  "portero",
  "teclado",
  "caja de llaves",
  "cerradura",
]);
const codes = `(?:codes?|p[.]?i[.]?ns?|c[oó]digos?|claves?)`;
const secrets = `(?:pass[ -]?codes?|combos?|p[.]?i[.]?ns?|access[ -]?pins?|c[oó]digo de seguridad|clave de seguridad|contrase[nñ]a|one[ -]time codes?|verification codes?)`;
const boundary = "(?<![A-Za-z0-9_])";
const end = "(?![A-Za-z0-9_])";
const space = String.raw`\s{1,8}`;
const words = String.raw`(?:${space}[\p{L}\p{M}_]{1,24})`;
// Location first ("front gate", "gatecode", "entry access PIN") or
// reversed ("code to the gate", "código de la puerta"). Avoid interpreting
// a bare promo code, postal code or QR code as a building credential.
const label = `(?:${locations}(?:(?:${words}{0,2}${space}|[-_]?)${codes})?|${codes}${words}{0,4}?${space}${locations}|${secrets})`;
// Require a digit in each token. A continuous code stays whole. A split
// keypad sequence (including spaces inside a PIN) is also a single value.
// No nested greedy quantifiers over the same alphabet. Keep comma separators.
export const token = String.raw`[\p{L}#*\p{Pd}]{0,32}\p{Nd}[\p{L}\p{M}\p{Nd}#*\p{Pd}]*(?:[ \t]{1,8}\p{Nd}[\p{Nd}#*\p{Pd}]*){0,15}`;
const separator = String.raw`(?:\s{0,8}[,;/]\s{0,8}|\s{1,8}(?:or|and|o|y)\s{1,8})`;
const list = `${token}(?:${separator}${token})*`;
// Stop at prices, sentence ends and existing redactions. Each pattern
// captures a prefix and a value. Values are masked individually.
export const labeled = String.raw`${boundary}(${label}${end}(?:[^.$\[]|\[(?!REDACTED\])){0,40}?)(${list})`;
export const before = `${boundary}((?:enter|dial|use|press|teclea|ingresa|marca|usa)${space})(${token})(?=${space}(?:at|for|on|to|en|para)${words}{0,4}?${space}${locations}${end})`;
export const hidden = String.raw`[\p{Cf}\uFE00-\uFE0F]`;
const unprintable = new RegExp(hidden, "gu");
const values = new RegExp(token, "giu");
const rules = [before, labeled].map((s) => new RegExp(s, "giu"));
export function redact(text) {
  const normalized = text.normalize("NFKC").replace(unprintable, "");
  let clean = normalized;
  for (const rule of rules) {
    clean = clean.replace(
      rule,
      (_whole, prefix, part) => prefix + part.replace(values, "[REDACTED]"),
    );
  }
  // Never normalize a person's spelling, identifiers or typography merely
  // because they used a different script or compatibility form.
  return clean === normalized ? text : clean;
}

// These tests apply only to fields for public company identity and city
// names. A household's street address has its own private native field.
// A WA permit can have a long, explicitly prefixed digit sequence.
export const permit = "^T?HG[ -]?[0-9]{3,12}$";
// On a PDF line, tabs, legal markup and backslashes can be part of the
// layout. Test public fields more strictly than ordinary document text.
export const contactLine = String.raw`[\p{Cf}@]|(?:\b(?:https?|mailto|tel|sms|facetime|ftp)\s*:)|(?:\b(?:call|text|contact|phone)\s*[:+])|(?:\p{L}|\p{Nd})[.][a-z]{2,}(?![a-z])|(?:\p{Nd}[\p{Pd}.#*()\p{Zs}]{0,6}){10}|\b(?:phone|mobile|contact|telephone|tel|fax|email|password|passcode|pin|call me|text me|www)\b\s*(?::|[+#(]?\s*\p{Nd}|[.])|(?<!\p{Nd})\p{Nd}{3}[\p{Pd}.]\p{Nd}{4}(?!\p{Nd})|\b\p{Nd}{1,7}\s+[^,\n]{0,72}\b(?:street|st|avenue|ave|lane|ln|road|rd|drive|dr|blvd|boulevard|way|suite|apt|unit|place|pl)\b`;
export const contact = String.raw`[\p{Cc}<>\\]|//|${contactLine}`;
// Ignore complete ISO civil dates and explicitly prefixed WA permit numbers
// when searching for a telephone. Never change the actual source or span.
export const documentExceptions = String.raw`\b(?:[0-9]{4}-[01][0-9]-[0-3][0-9]|T?HG[ -]?[0-9]{3,12})\b`;
export const placeName = String.raw`^\p{L}[\p{L}\p{M} .’'-]{0,79}$`;
export const excludedCity = String.raw`(?:^|[^a-z])(?:street|avenue|ave|lane|ln|drive|dr|boulevard|blvd|road|rd|suite|apt|apartment|unit|address|building|highway|hwy|floor|email|phone|www|contact|password|pin|passcode|buzzer|keypad|lockbox|intercom|postal|mailbox|calle|apartamento|avenida)(?![a-z])|\p{L}\.[a-z]{2,}|^(?:unknown|tbd|none|pending|not stated)$|^(?!federal way$).+\sway[.]?$|\s(?:st|ct|pl|pkwy|cir|court|circle|parkway)[.]?(?:\s+(?:n|s|e|w|ne|nw|se|sw))?$`;
// A room note goes in the household copy. Do not accept common address,
// key or contact labels here, even if the value is worded or very short.
// Keep the lookarounds consistent between JavaScript and Foundation ICU.
export const walkContact = String.raw`(?<![\p{L}\p{M}])(?:c[oó]digo|clave|pin|password|passcode|code|contrase[nñ]a|access number|keypad|intercom|lockbox|buzzer|buz[oó]n|portero|address|direcci[oó]n|correo|tel[eé]fono|celular|llamar|email|contact|tel|phone|postal|zip)(?![\p{L}\p{M}])|(?<![\p{L}\p{M}])(?:apartment|apt|apto|apartamento|dpto|depto|piso|unit|suite|door|puerta)\s*[.#: -]*\p{Nd}|#\s*\p{Nd}|\p{Nd}\s+[^,]{0,68}?(?<!\p{L})(?:place|circle|ct|court|pkwy|parkway|plaza|calle|v[ií]a|avenida|paseo|camino|carrera|ave|av)(?!\p{L})|(?<!\p{L})(?:calle|avenida|paseo|camino|carrera|carr|av)[ .][^,]{0,68}?\p{Nd}`;
const longPermit = new RegExp(permit, "iu");
const privateContact = new RegExp(contact, "iu");
const locality = new RegExp(placeName, "u");
const street = new RegExp(excludedCity, "iu");
export function publicField(value, registration = false) {
  if (value === null) return true;
  const s = value.normalize("NFKC");
  return (registration && longPermit.test(s)) || !privateContact.test(s);
}
export function city(value) {
  if (typeof value !== "string" || value.length > 240) return false;
  const s = value.normalize("NFKC");
  return locality.test(s) && !street.test(s) && !/[\r\n]/u.test(s);
}

// Shared between the on-device camera and the stateless recognition
// service. Applied to questions, answer choices and camera instructions.
export const cameraPrivate = String.raw`(?<![\p{L}\p{M}])(?:p[ .-]*i[ .-]*ns?|c[ .-]*o[ .-]*d[ .-]*es?|pass(?:words?|codes?|phrases?)|keypads?|bar[ -]?codes?|qr[ -]?codes?|lock[ -]?boxes|lock[ -]?box|key[ -]?safe|combinations?|keys?|wi[ -]?fi|mail|emails?|letters?|documents?|paperwork|passports?|ids?|identification|licen[sc]es?|screens?|bills?|bank[ -]?statements?|che(?:cks?|ques?)book|credit[ -]?cards?|debit[ -]?cards?|social[ -]?security|addresses?|address|phone[ -]?number|coordinates?|live location|c[oó]digos?|claves?|contrase[nñ]as?|llaves?|teclados?|pantallas?|documentos?|pasaportes?|credenciales|identificaci[oó]n|correo|cartas?|tarjetas?|direcci[oó]n|ubicaci[oó]n|caja fuerte)(?![\p{L}\p{M}])|(?<!\p{L})(?:open|unlock|show|the|your)\s+(?:the\s+|your\s+)?safe(?!\p{L})`;
export const cameraIdentifier = String.raw`^[\p{L}\p{Nd}][\p{L}\p{M}\p{Nd}_.:-]{0,63}$`;
export const cameraDigits = String.raw`(?:\p{Nd}[\p{Pd}.#*()\p{Zs}]{0,6}){4}`;
