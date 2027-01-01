// A private, provisional calendar reading. Keep this grammar and its
// Swift version in sync with node kit/make-daychange.mjs.
export const vocabulary = {
  days: "sunday monday tuesday wednesday thursday friday saturday",
  dias: "domingo lunes martes miércoles jueves viernes sábado",
  months: "january february march april may june july august september october november december",
  meses: "enero febrero marzo abril mayo junio julio agosto septiembre octubre noviembre diciembre",
  enLine:
    "^(?:(?:(?:we (?:need to |would like to )?|can we |please )?(shift|move|change|reschedule) (?:your |the )?)|(?:your |the )?(?:(?:proposed|requested|new|updated|revised|rescheduled) )?)(pick[ -]?up|delivery|drop[ -]?off)(?: (?:window|date))?(?: *[:–-] *| (?:is now |is |to |will be |has moved to |on )?)(.+)$",
  esLine:
    "^¿?(?:(?:(?:necesitamos|queremos|podemos|hay que) )?(cambiar|mover|pasar|reprogramar|cambiamos|movemos|pasamos|reprogramamos) )?(?:la )?(?:nueva )?(?:fecha de )?(recogida|recolecci[oó]n|entrega)(?: *[:–-] *| (?:(cambia|pasa|se cambia|se mueve|se reprograma|cambi[oó]) |(?:es |ahora es |ser[aá] |queda |para )?)?)(?:para )?(?:el )?(.+)$",
  enDay: "^(?:([a-z]{3,9})\\.?[,]? )?([a-z]{3,9})\\.? ([0-9]{1,2})(?:,? ([0-9]{4}))?$",
  esDay:
    "^(?:([a-záéíóú]{3,9})\\.?[,]? )?([0-9]{1,2}) (?:de )?([a-z]{3,10})\\.?(?:,? (?:de )?([0-9]{4}))?$",
  change: "^(?:from |del? )(.+?) (?:to|al?) (.+)$",
  instead: "^(.+?) (?:instead of|en lugar de) (.+)$",
  service: "\\b(pick[ -]?up|delivery|drop[ -]?off|recogida|recolecci[oó]n|entrega)\\b",
};
const v = vocabulary;
const days = v.days.split(" "),
  dias = v.dias.split(" "),
  months = v.months.split(" "),
  meses = v.meses.split(" ");
const weekday = (date) => new Date(`${date}T12:00:00Z`).getUTCDay();
const full = (word) => word[0].toUpperCase() + word.slice(1);
const pad = (n) => String(n).padStart(2, "0");
function index(words, token, abbreviations = false) {
  return words.findIndex((w) => w === token || (abbreviations && w.slice(0, 3) === token));
}
function dayIndex(token, short = false) {
  const found = index(days, token, short);
  if (found !== -1) return found;
  const translated = token
    ?.replace("miercoles", "miércoles")
    .replace("sabado", "sábado")
    .replace(/^mie$/, "mié")
    .replace(/^sab$/, "sáb");
  return index(dias, translated, short);
}
function date(raw, current, valid) {
  let value = raw;
  const slash = /^([0-9]{1,2})\/([0-9]{1,2})\/([0-9]{4})$/.exec(raw);
  if (slash && Number(slash[2]) > 12) value = `${slash[3]}-${pad(slash[1])}-${pad(slash[2])}`;
  if (valid(value)) return { day: value, inferred: false };
  const en = new RegExp(v.enDay).exec(value),
    es = new RegExp(v.esDay).exec(value);
  if (!en && !es) return null;
  const match = en ?? es;
  const month = en ? index(months, en[2], true) : index(meses, es[3], true);
  const dow = match[1] ? dayIndex(match[1], true) : null;
  if (month < 0 || dow === -1) return null;
  const number = pad(en ? en[3] : es[2]);
  const year = match[4];
  if (!year && !current) return null;
  const origin = Number(current?.slice(0, 4));
  const years = year ? [Number(year)] : [origin - 1, origin, origin + 1];
  const possible = years
    .map((y) => `${y}-${pad(month + 1)}-${number}`)
    .filter(
      (day) =>
        valid(day) &&
        (dow === null || weekday(day) === dow) &&
        (year || Math.abs(Date.parse(day) - Date.parse(current)) <= 60 * 86400000),
    );
  if (possible.length !== 1) return null;
  return { day: possible[0], inferred: !year };
}

function fail() {
  throw new Error(
    "Use one pickup or delivery change per line. Check ranges, uncertain dates and other details with the sender. You can enter the day yourself.",
  );
}
function original() {
  throw new Error(
    "The earlier day differs from your exact plan or is still open. Confirm your original date first.",
  );
}
function request(input, line, prior, valid, shift) {
  const raw = input.normalize("NFC").toLowerCase().replace(/ +/g, " ");
  const en = new RegExp(v.enLine).exec(raw),
    es = new RegExp(v.esLine).exec(raw);
  if (!en && !es) fail();
  const match = en ?? es;
  const kind = /^(?:p|rec)/.test(match[2]) ? "pickup" : "delivery";
  const current = prior[kind] ?? null;
  const expression = (en ? en[3] : es[4]).replace(/[.?]$/, "");
  let value = expression,
    inferred = false;
  const change = new RegExp(v.change).exec(expression),
    instead = new RegExp(v.instead).exec(expression);
  if (change || instead) {
    if (change && !match[1] && !es?.[3]) fail(); // could be a service window
    if (!current) original();
    const before = change ? change[1] : instead[2];
    value = change ? change[2] : instead[1];
    const from = dayIndex(before),
      to = dayIndex(value);
    if (from !== -1 || to !== -1) {
      if (from < 0 || to < 0 || from === to) fail();
      if (weekday(current) !== from) original();
      const offset = (to - from + 7) % 7;
      const choices = [shift(current, offset - 7), shift(current, offset)].filter(valid);
      return { kind, current, line, choices, requested: full(days[to]), inferred: false };
    }
    const previous = date(before, current, valid);
    if (!previous || previous.day !== current) original();
    inferred = previous.inferred;
  }
  const day = date(value, current, valid);
  if (!day) fail();
  return {
    kind,
    current,
    line,
    choices: [day.day],
    requested: null,
    inferred: inferred || day.inferred,
  };
}

export function read(text, prior, { valid, shift, check }) {
  if (
    typeof text !== "string" ||
    text.length > 1024 ||
    /[\p{Cc}\p{Cf}\p{Zl}\p{Zp}\p{Cs}]/u.test(text.replace(/[\r\n]/g, ""))
  )
    fail();
  const rows = text.split(/\r\n?|\n/);
  if (rows.length > 10) fail();
  const found = [];
  for (const [i, row] of rows.entries()) {
    const input = row.trim();
    if (!input) continue;
    check(input, 240);
    const item = request(input, i + 1, prior, valid, shift);
    if (found.some((x) => x.kind === item.kind)) fail();
    found.push(item);
  }
  if (!found.length) fail();
  return found;
}
