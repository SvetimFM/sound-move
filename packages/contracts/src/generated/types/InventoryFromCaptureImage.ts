// GENERATED FILE - do not edit.
// Source: schemas/ai/InventoryFromCaptureImage.schema.json

import type { InventoryFromCaptureImageMediaType } from "./InventoryFromCaptureImageMediaType";

/** One room photo sent to the inventory_from_capture task. The app has already downsampled it so the long edge is at most 1568px (Homer's own cap, not necessarily the provider's own resize threshold - sending anything larger only costs more tokens with no quality benefit) and converted it to JPEG (the provider's vision input does not take HEIC). The gateway re-checks the image's real dimensions against its own frame header, not just this declared widthPx/heightPx. */
export interface InventoryFromCaptureImage {
  /** This image's 0-based position among the images sent in this request. A candidate item's `seenInImageIndex` refers back to this number, so it must match the image's actual position in `InventoryFromCaptureInput.images`. */
  index: number;
  /** The image's encoding. Always "image_jpeg" in this phase: the app converts any HEIC source before sending, since the provider's vision input does not accept HEIC. */
  mediaType: InventoryFromCaptureImageMediaType;
  /** The image bytes, base64-encoded, with no "data:" URL prefix. */
  data: string;
  /** The image's width in pixels, after downsampling to at most 1568px on the long edge. */
  widthPx: number;
  /** The image's height in pixels, after downsampling to at most 1568px on the long edge. */
  heightPx: number;
}
