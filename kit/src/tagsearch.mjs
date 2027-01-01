// Match household numbers as printed tags, or words on visible labels.
// Mover stickers use a separate exact lookup in both screens.
export function fold(text) {
  return text
    .trim()
    .toLowerCase()
    .normalize("NFD")
    .replace(/(\p{Script=Latin})\p{M}+/gu, "$1")
    .normalize("NFC")
    .replace(/\s+/gu, " ");
}

export function query(raw) {
  if (typeof raw !== "string" || raw.length > 120) return { invalid: true };
  const text = fold(raw);
  const exact = /^(?:(box|caja|item|articulo|pieza)\s*)?#?([0-9]+)$/u.exec(text);
  if (exact) {
    const number = Number(exact[2]);
    if (!Number.isSafeInteger(number) || number < 1 || number > 9999) return { invalid: true };
    const type = !exact[1] ? null : ["box", "caja"].includes(exact[1]) ? "box" : "item";
    return { number, type };
  }
  if (/^#|^(box|caja|item|articulo|pieza) *#/u.test(text)) return { invalid: true };
  return { words: text ? text.split(" ") : [] };
}

export function matches(row, request) {
  if (request.invalid) return false;
  if (request.number)
    return row.number === request.number && (!request.type || request.type === row.type);
  return request.words.every((word) => row.label.includes(word) || row.room.includes(word));
}
