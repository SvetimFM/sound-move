// GENERATED FILE - do not edit.
// Source: schemas/ai/PackingGuidanceImage.schema.json

import type { PackingGuidanceImageMediaType } from "./PackingGuidanceImageMediaType";

/** An optional photo of the item sent to the packing_guidance task, prepared the same way inventory_from_capture's photos are: downsampled so the long edge is at most 1568px, converted to JPEG, and stripped of metadata. The gateway re-checks the image's real dimensions against its own frame header, not just this declared widthPx/heightPx. */
export interface PackingGuidanceImage {
  /** The image's encoding. Always "image_jpeg": the app converts any HEIC source before sending, since the provider's vision input does not accept HEIC. */
  mediaType: PackingGuidanceImageMediaType;
  /** The image bytes, base64-encoded, with no "data:" URL prefix. */
  data: string;
  /** The image's width in pixels, after downsampling to at most 1568px on the long edge. */
  widthPx: number;
  /** The image's height in pixels, after downsampling to at most 1568px on the long edge. */
  heightPx: number;
}
