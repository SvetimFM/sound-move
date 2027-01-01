/** Builds a genuine App Attest assertion (base64 CBOR) signed by `privateKey` - test support
 * only, shared by `src/auth/assertion.test.ts` (unit) and `src/auth/routes.test.ts`
 * (integration, through `POST /v1/auth/refresh`). */
import { createHash, type KeyObject, sign as signWithKey } from "node:crypto";
import {
  buildAssertionAuthData,
  buildAssertionCbor,
  buildSampleExtensionsCbor,
} from "./cbor-encode";

export function buildAssertionBase64(options: {
  readonly privateKey: KeyObject;
  readonly challenge: string;
  readonly appId: string;
  readonly counter: number;
  readonly rpIdHashOverride?: Buffer;
  readonly corruptSignature?: boolean;
  /** Appends a CBOR extensions map after the fixed 37-byte authenticatorData prefix, with the ED
   * flag set (security review H1: "assertion authenticatorData may carry extensions"). */
  readonly withExtensions?: boolean;
  /** Security review R2-L4: a custom extensions CBOR buffer, in place of
   * `buildSampleExtensionsCbor()`'s fixed one-entry map - lets a test exercise a richer
   * extensions shape (more entries than the outer document's own tight CBOR limits allow) while
   * still producing a genuinely signed assertion. Also sets the ED flag; takes priority over
   * `withExtensions` when both are given. */
  readonly extensionsOverride?: Buffer;
}): string {
  const rpIdHash =
    options.rpIdHashOverride ??
    createHash("sha256").update(Buffer.from(options.appId, "utf8")).digest();
  const extensions =
    options.extensionsOverride ??
    (options.withExtensions ? buildSampleExtensionsCbor() : undefined);
  const authenticatorData = buildAssertionAuthData({
    rpIdHash,
    counter: options.counter,
    ...(extensions !== undefined ? { extensions } : {}),
  });
  const clientDataHash = createHash("sha256")
    .update(Buffer.from(options.challenge, "utf8"))
    .digest();
  const nonce = createHash("sha256")
    .update(Buffer.concat([authenticatorData, clientDataHash]))
    .digest();
  let signature = signWithKey("sha256", nonce, options.privateKey);
  if (options.corruptSignature) {
    const lastIndex = signature.length - 1;
    signature = Buffer.concat([
      signature.subarray(0, lastIndex),
      Buffer.from([(signature[lastIndex] as number) ^ 0x01]),
    ]);
  }
  return buildAssertionCbor(signature, authenticatorData).toString("base64");
}
