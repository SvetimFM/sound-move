import { createCipheriv, pbkdf2Sync } from "node:crypto";
import { readFileSync } from "node:fs";

// Constant inputs for this one fictional vector only. This command never
// opens a resident's file. Each real save uses fresh system randomness.
const format = "homer.seattle/list/1";
const message = readFileSync(new URL("../schemas/vectors/phone-list.csv", import.meta.url));
const salt = Buffer.from("31415926535897932384626433832795", "hex");
const nonce = Buffer.from("7172737475767778797a7b7c", "hex");
const password = "Práctica · six chairs & café";
const key = pbkdf2Sync(password, salt, 600000, 32, "sha256");
const cipher = createCipheriv("aes-256-gcm", key, nonce);
cipher.setAAD(Buffer.from(format));
const sealed = Buffer.concat([cipher.update(message), cipher.final(), cipher.getAuthTag()]);
key.fill(0);
const b64 = (input) => input.toString("base64");
process.stdout.write(
  `${JSON.stringify({ format, salt: b64(salt), nonce: b64(nonce), sealed: b64(sealed) }, null, 2)}\n`,
);
