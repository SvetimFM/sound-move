// A file picker can return a file with no MIME type or a misleading one.
// Check the selected bytes and the decoded geometry. Never mount the source
// in a document, construct a URL for it or retain the file in a room draft.
export const maxBytes = 20_000_000;
const maxSide = 8192;
const maxPixels = 24_000_000;
const previewSide = 1600;

const invalid = () => {
  throw new Error("picture");
};
function bounds(width, height) {
  if (
    ![width, height].every((n) => Number.isInteger(n) && n >= 32 && n <= maxSide) ||
    width * height > maxPixels
  )
    invalid();
  return { width, height };
}

function png(bytes, view) {
  if (![137, 80, 78, 71, 13, 10, 26, 10].every((v, i) => bytes[i] === v)) invalid();
  let size;
  let data = false;
  for (let pos = 8, chunks = 0; pos + 12 <= bytes.length && chunks < 8192; chunks++) {
    const length = view.getUint32(pos);
    const kind = view.getUint32(pos + 4);
    const next = pos + 12 + length;
    if (next > bytes.length) invalid();
    if (kind === 0x49484452) {
      // IHDR
      if (pos !== 8 || length !== 13) invalid();
      size = bounds(view.getUint32(pos + 8), view.getUint32(pos + 12));
    } else if (!size || kind === 0x6163544c || kind === 0x6663544c || kind === 0x66644154) {
      invalid(); // animated or no header
    } else if (kind === 0x49444154 && length > 0) data = true;
    else if (kind === 0x49454e44) {
      if (data && length === 0 && next === bytes.length) return size;
      invalid();
    }
    pos = next;
  }
  invalid();
}
function jpeg(bytes, view) {
  if (bytes[0] !== 0xff || bytes[1] !== 0xd8 || bytes.at(-2) !== 0xff || bytes.at(-1) !== 0xd9)
    invalid();
  let size;
  for (let pos = 2, segments = 0; pos + 4 <= bytes.length && segments < 2048; segments++) {
    if (bytes[pos++] !== 0xff) invalid();
    while (bytes[pos] === 0xff) pos++;
    if (pos + 3 > bytes.length) invalid();
    const marker = bytes[pos++];
    if (marker === 0 || marker === 1 || (marker >= 0xd0 && marker <= 0xd9)) invalid();
    const length = view.getUint16(pos);
    if (length < 2 || pos + length > bytes.length - 2) invalid();
    if (marker === 0xda) {
      // Start of scan. Let the browser decode the compressed data.
      if (!size || length < 6 || pos + length >= bytes.length - 2) invalid();
      return size;
    }
    if (marker >= 0xc0 && marker <= 0xcf && ![0xc4, 0xc8, 0xcc].includes(marker)) {
      if (size || ![0xc0, 0xc1, 0xc2].includes(marker) || length < 11 || bytes[pos + 2] !== 8)
        invalid();
      size = bounds(view.getUint16(pos + 5), view.getUint16(pos + 3));
    }
    pos += length;
  }
  invalid();
}
export function inspect(bytes, type) {
  if (!(bytes instanceof Uint8Array) || bytes.length < 32 || bytes.length > maxBytes) invalid();
  const mime = bytes[0] === 0xff ? "image/jpeg" : "image/png";
  if (type && type !== mime) invalid();
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const size = mime === "image/jpeg" ? jpeg(bytes, view) : png(bytes, view);
  return { mime, ...size };
}

export function displaySize(image, header) {
  const { width, height } = bounds(image.width, image.height);
  // EXIF orientation may swap the two sides.
  if (
    !(
      (width === header.width && height === header.height) ||
      (width === header.height && height === header.width)
    )
  )
    invalid();
  const scale = Math.min(1, previewSide / Math.max(width, height));
  return {
    width: Math.max(1, Math.round(width * scale)),
    height: Math.max(1, Math.round(height * scale)),
  };
}

export class Reader {
  #token = null;
  cancel() {
    this.#token = null;
  }
  get busy() {
    return this.#token !== null;
  }
  async read(file, draw, decode = globalThis.createImageBitmap?.bind(globalThis)) {
    const token = {};
    this.#token = token;
    let bitmap;
    try {
      if (!decode) return "unsupported";
      if (!Number.isSafeInteger(file?.size) || file.size < 32 || file.size > maxBytes) invalid();
      const bytes = new Uint8Array(await file.slice(0, maxBytes + 1).arrayBuffer());
      if (token !== this.#token) return null;
      if (bytes.length !== file.size) invalid();
      const header = inspect(bytes, file.type);
      bitmap = await decode(new Blob([bytes], { type: header.mime }));
      if (token !== this.#token) return null;
      draw(bitmap, displaySize(bitmap, header));
      return "ready";
    } catch {
      return token === this.#token ? "picture" : null;
    } finally {
      if (token === this.#token) this.#token = null;
      bitmap?.close();
    }
  }
}
