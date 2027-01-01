// GENERATED FILE - do not edit.
// Source: schemas/ai/InventoryFromCaptureImage.schema.json

/** The image's encoding. Always "image_jpeg" in this phase: the app converts any HEIC source before sending, since the provider's vision input does not accept HEIC. */
export type InventoryFromCaptureImageMediaType = "image_jpeg";

export const InventoryFromCaptureImageMediaTypeValues = ["image_jpeg"] as const;
