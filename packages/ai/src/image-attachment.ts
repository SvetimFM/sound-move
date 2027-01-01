/**
 * Builds the `ImageAttachment` actually sent to a model provider from one
 * `InventoryFromCaptureImage` (security review M1 and L1). Used by both the gateway
 * (services/gateway/src/app.ts's `validateInventoryInput`, so a bad image is rejected with 400
 * before any provider call or spend-cap reservation) and the inventory_from_capture task itself
 * (packages/ai/src/tasks/inventory-from-capture.ts's `buildRequest`, so the guarantee holds
 * regardless of caller - defense in depth, the same pattern anthropic-adapter.ts's own
 * MAX_IMAGE_ATTACHMENTS/MAX_IMAGE_BASE64_CHARS re-check uses) - and transitively by evals, since
 * `runInventoryFromCaptureEval` runs the same task through the same `buildRequest`.
 */
import type { InventoryFromCaptureImage } from "@homer/contracts";
import { sanitizeJpegForProvider } from "./jpeg";
import type { ImageAttachment } from "./types";

/** Homer's own cap on an image's long edge (schemas/ai/InventoryFromCaptureImage.schema.json) -
 * not necessarily anything the provider itself enforces; chosen so a photo costs a bounded
 * number of vision tokens. Security review L1: enforced here against the image's *real*
 * dimensions (read from its own frame header), not just trusted from the caller's declared
 * widthPx/heightPx. */
export const MAX_IMAGE_EDGE_PX = 1568;

/**
 * Decodes `image.data`, validates it is a genuinely well-formed JPEG, strips every segment not
 * needed to decode it (security review M1 - EXIF GPS, XMP, any other APPn/COM segment, and
 * anything appended after the end-of-image marker must never reach the provider), and checks that
 * its real pixel dimensions - read from its own frame header, never just trusted from the
 * caller's claims - are within Homer's 1568px cap and match the declared `widthPx`/`heightPx`
 * exactly (security review L1). Throws a plain `Error` otherwise; callers map that to their own
 * error handling (the gateway to a 400).
 */
export function toImageAttachment(
  image: Pick<InventoryFromCaptureImage, "data" | "widthPx" | "heightPx">,
): ImageAttachment {
  let decoded: Buffer;
  try {
    decoded = Buffer.from(image.data, "base64");
  } catch {
    throw new Error("image data is not valid base64");
  }

  const sanitized = sanitizeJpegForProvider(decoded);

  if (sanitized.widthPx > MAX_IMAGE_EDGE_PX || sanitized.heightPx > MAX_IMAGE_EDGE_PX) {
    throw new Error(
      `image is ${sanitized.widthPx}x${sanitized.heightPx}px, over Homer's ${MAX_IMAGE_EDGE_PX}px cap on the long edge`,
    );
  }
  if (sanitized.widthPx !== image.widthPx || sanitized.heightPx !== image.heightPx) {
    throw new Error(
      `image's real dimensions (${sanitized.widthPx}x${sanitized.heightPx}) do not match its declared widthPx/heightPx (${image.widthPx}x${image.heightPx})`,
    );
  }

  return { mediaType: "image/jpeg", data: sanitized.data.toString("base64") };
}
