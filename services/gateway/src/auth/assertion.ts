/**
 * Verifies an App Attest *assertion* - what `POST /v1/auth/refresh` checks instead of a fresh
 * attestation (ADR-0008: "the app sends it with an App Attest assertion over a fresh challenge").
 * Unlike an attestation, there is no certificate chain here: the assertion is signed directly by
 * the already-attested key, whose public key the caller already has from the refresh credential.
 */
import { createHash, createPublicKey, verify as verifyEcdsa } from "node:crypto";
import {
  CborError,
  type CborLimits,
  decodeCborDocument,
  expectBytes,
  expectMap,
  skipCborItem,
} from "./cbor";

export type AssertionRejectionReason =
  | "malformed"
  | "signature_invalid"
  | "app_id_invalid"
  | "counter_invalid";

export class AssertionError extends Error {
  readonly reason: AssertionRejectionReason;
  constructor(reason: AssertionRejectionReason, message: string) {
    super(message);
    this.name = "AssertionError";
    this.reason = reason;
  }
}

export interface VerifyAssertionOptions {
  /** `AuthRefreshRequest.assertion` - base64 CBOR `{ signature, authenticatorData }`. */
  readonly assertionBase64: string;
  /** The exact challenge string this assertion was computed over - already verified fresh and
   * unreplayed by the caller (`./challenge.ts`). */
  readonly challenge: string;
  readonly appId: string;
  /** The SubjectPublicKeyInfo DER this credential was attested with (carried in the refresh
   * credential, never re-derived here). */
  readonly publicKeySpkiDer: Buffer;
  /** The counter value last recorded for this credential - the new one must be strictly
   * greater. */
  readonly previousCounter: number;
}

export interface AssertionResult {
  /** authenticatorData's counter - the caller stores this as the credential's new
   * `previousCounter` for the next refresh. */
  readonly counter: number;
}

// An assertion's outer CBOR is tiny (a DER ECDSA signature, well under 150 bytes, plus 37+ bytes
// of authenticatorData) - these limits are generous for genuine input while still bounding a
// hostile one far below anything that could stress this process. Used only for the outer
// `{ signature, authenticatorData }` document - the extensions map nested *inside*
// authenticatorData gets its own, larger limits below (security review R2-L4).
const CBOR_LIMITS: CborLimits = {
  maxDepth: 4,
  maxStringBytes: 512,
  maxContainerItems: 4,
  maxTotalItems: 16,
};
// Security review R2-L4: the extensions map, when present, lives inside authenticatorData -
// bytes the ECDSA signature check below covers, so (unlike the outer CBOR, which is attacker-
// controlled before that signature is ever checked) tightness here buys nothing. Reusing the
// outer document's tight `CBOR_LIMITS` for this walk means a future iOS sending a richer
// extensions map (more than 4 entries, or any nesting) than the fixed shape this gateway has
// seen so far would fail every refresh as malformed - an H1-style outage that fails closed only
// by accident. Matches `../auth/app-attest.ts`'s own attestation `CBOR_LIMITS`, which walks the
// same kind of signature-covered extensions map for the (also generous) reason given there.
const EXTENSIONS_CBOR_LIMITS: CborLimits = {
  maxDepth: 8,
  maxStringBytes: 512,
  maxContainerItems: 16,
  maxTotalItems: 512,
};

/** An assertion's authenticatorData always starts with rpIdHash(32) + flags(1) + counter(4) = 37
 * bytes - unlike an attestation's, it never carries attestedCredentialData (the AT flag is never
 * set). Security review H1: Apple's doc now also says to verify `validationCategory` and
 * `bundleVersion` "within the extensions CBOR dictionary in the authenticator data" for
 * assertions, so genuine authenticatorData may carry a CBOR extensions map after these 37 bytes
 * when the ED flag (bit 7) is set - this used to require exactly 37 bytes, which would reject
 * every refresh an app version sending those extensions ever made. */
const ASSERTION_AUTH_DATA_LENGTH = 37;
/** authData flags byte: bit 7 - "extension data included" (same bit `./app-attest.ts` checks). */
const ASSERTION_AUTH_DATA_FLAG_EXTENSION_DATA = 0x80;

/**
 * Verifies one App Attest assertion end to end (ADR-0008's own checklist): decodes CBOR,
 * computes `nonce := SHA256(authenticatorData ‖ SHA256(challenge))`, verifies the ECDSA P-256
 * signature over `nonce` with `publicKeySpkiDer`, checks `rpIdHash`, and requires the counter to
 * have strictly increased. Every failure throws `AssertionError` with a reason naming exactly
 * which check failed; there is no path that returns a partial result.
 */
export function verifyAssertion(options: VerifyAssertionOptions): AssertionResult {
  let signature: Buffer;
  let authenticatorData: Buffer;
  try {
    const assertionDer = Buffer.from(options.assertionBase64, "base64");
    const document = decodeCborDocument(assertionDer, CBOR_LIMITS);
    const map = expectMap(document, "$");
    signature = expectBytes(map.signature, "signature");
    authenticatorData = expectBytes(map.authenticatorData, "authenticatorData");
  } catch (error) {
    if (error instanceof CborError) {
      throw new AssertionError("malformed", `assertion CBOR is malformed: ${error.message}`);
    }
    throw new AssertionError(
      "malformed",
      `assertion object is malformed: ${(error as Error).message}`,
    );
  }

  if (authenticatorData.length < ASSERTION_AUTH_DATA_LENGTH) {
    throw new AssertionError(
      "malformed",
      `authenticatorData is ${authenticatorData.length} bytes, expected at least ${ASSERTION_AUTH_DATA_LENGTH}`,
    );
  }
  const rpIdHash = authenticatorData.subarray(0, 32);
  const flags = authenticatorData[32] as number;
  const counter = authenticatorData.readUInt32BE(33);

  // Security review H1: walk past an optional extensions map (CBOR, bounded) when the ED flag
  // says one is present; reject anything left over either way - still fail-closed, just over
  // the documented shape rather than a fixed length that only happened to match a fixture built
  // with the same mistake.
  let trailingOffset = ASSERTION_AUTH_DATA_LENGTH;
  if ((flags & ASSERTION_AUTH_DATA_FLAG_EXTENSION_DATA) !== 0) {
    try {
      // Security review R2-L4: attestation-sized limits, not the outer document's tight ones -
      // see `EXTENSIONS_CBOR_LIMITS`'s own doc comment.
      trailingOffset += skipCborItem(
        authenticatorData.subarray(trailingOffset),
        EXTENSIONS_CBOR_LIMITS,
      );
    } catch (error) {
      if (error instanceof CborError) {
        throw new AssertionError(
          "malformed",
          `authenticatorData's extensions are malformed: ${error.message}`,
        );
      }
      throw error;
    }
  }
  if (trailingOffset !== authenticatorData.length) {
    throw new AssertionError(
      "malformed",
      `authenticatorData has ${authenticatorData.length - trailingOffset} trailing byte(s) after its fixed fields/extensions`,
    );
  }

  const clientDataHash = createHash("sha256")
    .update(Buffer.from(options.challenge, "utf8"))
    .digest();
  const nonce = createHash("sha256")
    .update(Buffer.concat([authenticatorData, clientDataHash]))
    .digest();

  let signatureValid: boolean;
  try {
    const publicKey = createPublicKey({
      key: options.publicKeySpkiDer,
      format: "der",
      type: "spki",
    });
    // Security review (informational): pin the key type and curve explicitly, and pass
    // `dsaEncoding: "der"` explicitly (it's `verify`'s own default for an EC key, but naming it
    // means a future Node default change can't silently switch the signature encoding this
    // checks against) - SECURITY_BAR 5, "signature and certificate checks use the platform APIs
    // with explicit algorithms." The key comes from a MACed refresh credential, not directly
    // from untrusted input, so this was never exploitable; it's still worth being explicit about
    // what "the stored public key" is allowed to be.
    if (
      publicKey.asymmetricKeyType !== "ec" ||
      publicKey.asymmetricKeyDetails?.namedCurve !== "prime256v1"
    ) {
      signatureValid = false;
    } else {
      signatureValid = verifyEcdsa(
        "sha256",
        nonce,
        { key: publicKey, dsaEncoding: "der" },
        signature,
      );
    }
  } catch {
    // An unparseable public key or signature is "not valid", not a crash (SECURITY_BAR 6).
    signatureValid = false;
  }
  if (!signatureValid) {
    throw new AssertionError(
      "signature_invalid",
      "assertion signature does not verify against the stored public key",
    );
  }

  const expectedRpIdHash = createHash("sha256").update(Buffer.from(options.appId, "utf8")).digest();
  if (!rpIdHash.equals(expectedRpIdHash)) {
    throw new AssertionError(
      "app_id_invalid",
      "authenticatorData rpIdHash does not equal SHA256(appId)",
    );
  }

  if (counter <= options.previousCounter) {
    throw new AssertionError(
      "counter_invalid",
      `authenticatorData counter ${counter} is not greater than the stored counter ${options.previousCounter}`,
    );
  }

  return { counter };
}
