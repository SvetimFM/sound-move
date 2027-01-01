// GENERATED FILE - do not edit.
// Source: schemas/events/CaptureAdded.schema.json

import type { CaptureAddedMediaType } from "./CaptureAddedMediaType";
import type { CaptureAddedSource } from "./CaptureAddedSource";
import type { CustodyPoint } from "./CustodyPoint";

/** A photo was captured for a room - downsampled, stripped of location metadata, hashed for evidence and encrypted on device - or a room was scanned with RoomPlan, whose structured summary is hashed and encrypted the same way. Captures get their own stream, keyed by captureId, so one capture can be deleted (ADR-0007) without touching any other event. */
export interface CaptureAdded {
  /** Discriminator; always "capture.added". */
  type: "capture.added";
  /** The id of the capture that was added, and of its own event stream. */
  captureId: string;
  /** The home the captured room belongs to. */
  homeId: string;
  /** The room this capture was taken in. */
  roomId: string;
  /** The move this capture was taken for, when it was taken during a move's walkthrough. Null for a capture taken outside any move (for example later, as House Genie). */
  moveId: string | null;
  /** The encoding of the stored plaintext content, before encryption. HEIC is preferred for a photo; JPEG is the fallback on a device or simulator without HEIC encoding. roomplan_summary is a JSON-encoded RoomPlanSummary, from an on-device RoomPlan scan, not an image at all. */
  mediaType: CaptureAddedMediaType;
  /** The stored image's width in pixels, after downsampling to at most 2048px on the long edge. Null for a roomplan_summary capture, which has no pixels. */
  widthPx: number | null;
  /** The stored image's height in pixels, after downsampling to at most 2048px on the long edge. Null for a roomplan_summary capture, which has no pixels. */
  heightPx: number | null;
  /** The size in bytes of the stored plaintext content (the image, or the JSON-encoded RoomPlanSummary), before encryption. */
  byteCount: number;
  /** The SHA-256 hash, as 64 lowercase hex characters, of the stored plaintext bytes - taken before encryption, so it verifies what the photo or scan actually shows regardless of which device holds the key. */
  sha256: string;
  /** When the photo or scan was taken, from the device's own clock (can be earlier than this event's recordedAt for an offline capture). */
  takenAt: string;
  /** Where in the move this capture was taken. */
  custodyPoint: CustodyPoint;
  /** Whether this capture came from the in-app camera, was imported from the photo library, or is an on-device RoomPlan scan. The simulator has no camera and no LiDAR, so its captures are always photo_library. */
  source: CaptureAddedSource;
}
