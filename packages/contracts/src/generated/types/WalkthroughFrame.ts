// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughFrame.schema.json

import type { WalkthroughFrameMediaType } from "./WalkthroughFrameMediaType";

/** One video keyframe sent to the walkthrough_step task, from the app's own on-device sampling (a scene change or a hold-still, never raw video - video itself is never stored or sent). The app has already downsampled it so the long edge is at most 1568px and converted it to JPEG, the same preparation InventoryFromCaptureImage describes (the provider's vision input does not take HEIC). The gateway re-checks the image's real dimensions against its own frame header and strips metadata before any model call, exactly as it does for inventory_from_capture. */
export interface WalkthroughFrame {
  /** This frame's 0-based position among the frames sent in this step, 0-3. A WalkthroughAction's `frameIndex` refers back to this number. */
  index: number;
  /** The frame's encoding. Always "image_jpeg" in this phase. */
  mediaType: WalkthroughFrameMediaType;
  /** The frame's bytes, base64-encoded, with no "data:" URL prefix. Same limits as InventoryFromCaptureImage.data. */
  data: string;
  /** The id of the WalkthroughGuidanceRecord this frame follows up on, when the user acted on a guidance prompt (for example zoomed in after a "zoom in on the bookshelf" prompt). Null when this frame is ordinary continued coverage, not a response to a specific prompt. */
  respondingToGuidanceId: string | null;
}
