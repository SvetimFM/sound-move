import * as E from "./engine.mjs";
import * as Lists from "./lists.mjs";

// Fixed outer format. The underlying move still needs the ordinary record
// checks, user review and fresh confirmation of company and cost evidence.
export const FORMAT = "homer.seattle/locked/1";
export const LIST = "homer.seattle/list/1";
const listLimit = 176 * 1024;
export const LIMIT = 4 * 1024 * 1024 + 1024;
const encoder = new TextEncoder();
const unavailable =
  "This browser can’t protect or unlock a copy here. Open this guide in a browser with Web Crypto.";
const wrong = "Couldn’t unlock this copy. Check the password or choose another file.";
const incomplete = "Choose a complete Homer Seattle JSON copy. The move inside can be up to 3 MB.";

export function available(env = globalThis.crypto) {
  return (
    !!env?.subtle &&
    ["deriveKey", "importKey", "encrypt", "decrypt"].every(
      (k) => typeof env.subtle[k] === "function",
    ) &&
    typeof env.getRandomValues === "function"
  );
}

function check(condition, message = incomplete) {
  if (!condition) throw new Error(message);
}

export function normalize(password) {
  const hint = "Use 15 to 256 characters on one line. Spaces, accents and capitalization count.";
  check(
    typeof password === "string" &&
      password.length <= 8192 &&
      !/[\p{Cc}\p{Zl}\p{Zp}\p{Cs}]/u.test(password),
    hint,
  );
  const text = password.normalize("NFC");
  const count = Array.from(text).length;
  check(count >= 15 && count <= 256 && /[^\p{Zs}\p{Cf}\p{M}]/u.test(text), hint);
  return text;
}

export function match(first, second) {
  const normalized = normalize(first);
  check(
    normalized === normalize(second),
    "Those passwords don’t match. Enter the same password twice.",
  );
  return normalized;
}

function encode(bytes) {
  const pieces = [];
  for (let start = 0; start < bytes.length; start += 16384) {
    pieces.push(String.fromCharCode(...bytes.subarray(start, start + 16384)));
  }
  return btoa(pieces.join(""));
}

function decode(text, min, max) {
  check(
    typeof text === "string" &&
      text.length >= 4 * Math.ceil(min / 3) &&
      text.length <= 4 * Math.ceil(max / 3) &&
      text.length % 4 === 0,
  );
  let binary;
  try {
    binary = atob(text);
  } catch {
    throw new Error(incomplete);
  }
  check(binary.length >= min && binary.length <= max && btoa(binary) === text);
  const output = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) output[i] = binary.charCodeAt(i);
  return output;
}

export function inspect(bytes) {
  check(bytes?.byteLength > 0 && bytes.byteLength <= LIMIT);
  let raw, outer;
  try {
    raw = new TextDecoder("utf-8", { fatal: true }).decode(bytes);
    outer = JSON.parse(raw);
  } catch {
    throw new Error(incomplete);
  }
  const list = outer?.format === LIST;
  if (!list && outer?.format !== FORMAT) return { plain: E.parseBytes(bytes) };
  if (list) check(bytes.byteLength <= listLimit);
  E.unambiguous(raw);
  check(
    Object.keys(outer).length === 4 &&
      ["format", "salt", "nonce", "sealed"].every((k) => Object.hasOwn(outer, k)),
  );
  const salt = decode(outer.salt, 16, 16);
  const nonce = decode(outer.nonce, 12, 12);
  const sealed = decode(outer.sealed, 17, (list ? Lists.limit : E.LIMIT) + 16);
  const locked = { salt, nonce, sealed };
  return list ? { locked, phoneList: true } : { locked };
}

async function derive(password, salt, operation) {
  const bytes = encoder.encode(password);
  try {
    const input = await globalThis.crypto.subtle.importKey("raw", bytes, "PBKDF2", false, [
      "deriveKey",
    ]);
    return await globalThis.crypto.subtle.deriveKey(
      { name: "PBKDF2", hash: "SHA-256", iterations: 600000, salt },
      input,
      { name: "AES-GCM", length: 256 },
      false,
      [operation],
    );
  } finally {
    bytes.fill(0);
  }
}
const parameters = (iv, label = FORMAT) => ({
  name: "AES-GCM",
  iv,
  tagLength: 128,
  additionalData: encoder.encode(label),
});

export const plain = (book) => encoder.encode(E.serialize(book));

// An asynchronous failure never downgrades to an unprotected download.
export const protect = async (book, first, second) => {
  check(available(), unavailable);
  const password = match(first, second);
  const bytes = plain(book);
  try {
    const salt = globalThis.crypto.getRandomValues(new Uint8Array(16));
    const nonce = globalThis.crypto.getRandomValues(new Uint8Array(12));
    const key = await derive(password, salt, "encrypt");
    const sealed = await globalThis.crypto.subtle.encrypt(parameters(nonce), key, bytes);
    return encoder.encode(
      JSON.stringify({
        format: FORMAT,
        salt: encode(salt),
        nonce: encode(nonce),
        sealed: encode(new Uint8Array(sealed)),
      }),
    );
  } catch {
    throw new Error(
      "Couldn’t protect this copy. Nothing was downloaded. Keep this tab open and try again.",
    );
  } finally {
    bytes.fill(0);
  }
};

async function openProtected(input, passphrase, list) {
  check(available(), unavailable);
  check(input?.locked && Boolean(input.phoneList) === list);
  const password = normalize(passphrase);
  const { salt, nonce, sealed } = input.locked;
  let bytes;
  try {
    const key = await derive(password, salt, "decrypt");
    bytes = new Uint8Array(
      await globalThis.crypto.subtle.decrypt(parameters(nonce, list ? LIST : FORMAT), key, sealed),
    );
  } catch {
    throw new Error(wrong);
  }
  try {
    if (list) {
      try {
        return Lists.phoneRows(bytes);
      } catch {
        throw new Error(
          "Choose a complete protected inventory list. Keep the original on your phone.",
        );
      }
    }
    return E.parseBytes(bytes);
  } finally {
    bytes.fill(0);
  }
}

export const unlock = (input, passphrase) => openProtected(input, passphrase, false);
export const unlockList = (input, passphrase) => openProtected(input, passphrase, true);
