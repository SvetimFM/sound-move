import { createCipheriv, pbkdf2Sync } from "node:crypto";
import { readFileSync } from "node:fs";

// Synthetic, reproducible interop fixture only. Never accepts a user's file,
// never linked into the app. Real exports use fresh system randomness.
const format = "homer.seattle/locked/1";
const message = JSON.stringify(
  JSON.parse(
    readFileSync(new URL("../schemas/vectors/seattle-release.json", import.meta.url), "utf8"),
  ),
);
const salt = Buffer.from("000102030405060708090a0b0c0d0e0f", "hex");
const nonce = Buffer.from("404142434445464748494a4b", "hex");
const passphrase = "Practice only 🌲 · Mudanza del café";
const key = pbkdf2Sync(passphrase, salt, 600000, 32, "sha256");
const cipher = createCipheriv("aes-256-gcm", key, nonce);
cipher.setAAD(Buffer.from(format));
const sealed = Buffer.concat([cipher.update(message, "utf8"), cipher.final(), cipher.getAuthTag()]);
key.fill(0);
const b64 = (b) => b.toString("base64");
process.stdout.write(
  `${JSON.stringify({ format, salt: b64(salt), nonce: b64(nonce), sealed: b64(sealed) }, null, 2)}\n`,
);
