/**
 * Builds the `ImageAttachment` actually sent to a model provider from one `WalkthroughFrame`,
 * the same role `toImageAttachment` (./image-attachment.ts) plays for inventory_from_capture's
 * images. Used by both the gateway (services/gateway/src/app.ts's `validateWalkthroughInput`, so
 * a bad frame is rejected with 400 before any provider call or spend-cap reservation) and the
 * walkthrough_step task itself (tasks/walkthrough-step.ts's `buildRequest`) - defense in depth,
 * the same pattern `toImageAttachment` uses.
 *
 * Unlike InventoryFromCaptureImage, WalkthroughFrame carries no declared `widthPx`/`heightPx`
 * (the step contract in docs/briefs/core-1-guided-walkthrough.md lists only `index`, `mediaType`,
 * `data` and `respondingToGuidanceId`) - there is nothing to cross-check a real decoded dimension
 * against. The real-dimension guarantee that matters (at most `MAX_IMAGE_EDGE_PX` on the long
 * edge, metadata stripped, a genuinely well-formed JPEG) still holds; only the "declared value
 * matches reality" cross-check `toImageAttachment` also performs has no equivalent here, because
 * the contract has no declared value to check against.
 */
import type { WalkthroughFrame } from "@homer/contracts";
import { MAX_IMAGE_EDGE_PX } from "./image-attachment";
import { sanitizeJpegForProvider } from "./jpeg";
import type { ImageAttachment } from "./types";

/**
 * Decodes `frame.data`, validates it is a genuinely well-formed JPEG, strips every segment not
 * needed to decode it (EXIF GPS, XMP, any other APPn/COM segment, and anything appended after the
 * end-of-image marker), and checks that its real pixel dimensions - read from its own frame
 * header - are within Homer's `MAX_IMAGE_EDGE_PX` cap. Throws a plain `Error` otherwise; callers
 * map that to their own error handling (the gateway to a 400).
 */
export function toWalkthroughFrameAttachment(
  frame: Pick<WalkthroughFrame, "data">,
): ImageAttachment {
  let decoded: Buffer;
  try {
    decoded = Buffer.from(frame.data, "base64");
  } catch {
    throw new Error("frame data is not valid base64");
  }

  const sanitized = sanitizeJpegForProvider(decoded);

  if (sanitized.widthPx > MAX_IMAGE_EDGE_PX || sanitized.heightPx > MAX_IMAGE_EDGE_PX) {
    throw new Error(
      `frame is ${sanitized.widthPx}x${sanitized.heightPx}px, over Homer's ${MAX_IMAGE_EDGE_PX}px cap on the long edge`,
    );
  }

  return { mediaType: "image/jpeg", data: sanitized.data.toString("base64") };
}
