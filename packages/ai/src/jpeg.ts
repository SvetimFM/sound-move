/**
 * JPEG byte-level handling, shared by the gateway and evals (security review M1: "move the JPEG
 * marker walker from packages/evals/src/jpeg.ts into packages/ai"). Two things live here:
 *
 *  - `readJpegDimensions`: reads a baseline/progressive JPEG's pixel dimensions straight from its
 *    own bytes, by scanning markers for a Start-Of-Frame (SOF0-SOF15, excluding the
 *    reserved/non-SOF codes in that range) segment. Originally written for packages/evals/src/
 *    corpus.ts (filling InventoryFromCaptureImage.widthPx/heightPx from the corpus's own
 *    committed .jpg files, rather than hand-maintaining those numbers separately from the image
 *    bytes they describe) - also now used to read an uploaded image's *real* dimensions for the
 *    gateway's own check (security review L1: the declared widthPx/heightPx must match what the
 *    frame header actually says).
 *  - `sanitizeJpegForProvider`: validates that bytes are a genuinely well-formed JPEG and strips
 *    every segment not needed to decode it, so metadata (EXIF GPS, XMP, any other APPn or COM
 *    segment, and anything appended after the end-of-image marker) never reaches a model provider
 *    (security review M1). Used by `toImageAttachment` (./image-attachment.ts).
 *
 * No dependency: this is a few dozen bytes of a well-documented, stable binary format, not worth
 * a package for.
 */

const SOI = 0xd8;
const EOI = 0xd9;
const DHT = 0xc4;
const DQT = 0xdb;
const DRI = 0xdd;
const SOS = 0xda;
const APP0 = 0xe0;
const APP14 = 0xee;
// Markers in the SOF range with no frame-size payload - must not be misread as a SOF segment.
const NOT_SOF = new Set([0xc4, 0xc8, 0xcc]); // DHT, reserved (JPG), DAC

function isStandaloneMarker(marker: number): boolean {
  // RSTn (0xd0-0xd7), SOI, EOI (0xd9), TEM (0x01) carry no length/payload at all.
  return (
    (marker >= 0xd0 && marker <= 0xd7) || marker === 0xd8 || marker === 0xd9 || marker === 0x01
  );
}

function isSofMarker(marker: number): boolean {
  return marker >= 0xc0 && marker <= 0xcf && !NOT_SOF.has(marker);
}

/** `offset` must point at a 0xFF byte. JPEG allows any number of 0xFF fill bytes to precede the
 * real marker code that follows (ITU-T T.81 B.1.1.5) - security review fix round 2, item 4.
 * Returns the offset of the *last* 0xFF in that run, so `data[returned + 1]` is always the real
 * marker byte; a run of exactly one 0xFF (the common case) returns `offset` unchanged. Without
 * this, "0xFF 0xFF <marker>" desyncs every offset after it by one byte - the second 0xFF gets
 * misread as the marker code, and the real marker's own length field gets misread as a length,
 * which can hide a kept segment entirely or let unrelated bytes be copied into the output. */
function skipFillBytes(data: Buffer, offset: number): number {
  let end = offset;
  while (end + 1 < data.length && data[end + 1] === 0xff) end += 1;
  return end;
}

// Security review fix round 2, item 5: a legitimate JPEG has a handful of non-scan segments
// (SOF, a few DHT/DQT, maybe one DRI, a little metadata). This bounds the parsing work
// `sanitizeJpegForProvider` ever does regardless of how an attacker shapes the input - sanitize.
// mts's "K" amplification case strings together roughly a million 4-byte segments inside a 4 MB
// image specifically to force many cheap-but-nonzero per-segment allocations.
const MAX_NON_SCAN_SEGMENTS = 256;

/** SOF*, DHT, DQT, DRI, APP0 (JFIF) and APP14 (Adobe) - every length-prefixed segment kept
 * verbatim by `sanitizeJpegForProvider` (security review M1's keep-list). SOS and EOI are handled
 * separately (scan data has no ordinary length-prefixed shape; EOI ends the whole walk). */
function isKeptSegmentMarker(marker: number): boolean {
  return isSofMarker(marker) || marker === DHT || marker === DQT || marker === DRI;
}

export interface JpegDimensions {
  readonly widthPx: number;
  readonly heightPx: number;
}

/** Throws if `data` is not a JPEG, or no SOF segment is found before the bytes run out. */
export function readJpegDimensions(data: Buffer): JpegDimensions {
  if (data.length < 4 || data[0] !== 0xff || data[1] !== SOI) {
    throw new Error("readJpegDimensions: not a JPEG (missing SOI marker)");
  }

  let offset = 2;
  while (offset + 1 < data.length) {
    if (data[offset] !== 0xff) {
      offset += 1;
      continue;
    }
    // Security review fix round 2, item 4: skip a run of fill bytes before reading the marker.
    offset = skipFillBytes(data, offset);
    const marker = data[offset + 1];
    if (marker === undefined) break;
    if (marker === 0x00) {
      // "FF 00" is byte-stuffing's escape sequence inside scan data; it should never appear at
      // the top level, but if it does it carries no length field - skip it rather than reading
      // the next two (real) bytes as a bogus length (security review fix round 2, item 4).
      offset += 2;
      continue;
    }
    if (isStandaloneMarker(marker)) {
      offset += 2;
      continue;
    }
    if (offset + 3 >= data.length) break;
    const length = data.readUInt16BE(offset + 2);
    if (length < 2) {
      throw new Error("readJpegDimensions: invalid segment (length field under 2 bytes)");
    }
    const isSof = isSofMarker(marker);
    if (isSof) {
      // Payload: 1 byte precision, 2 bytes height (BE), 2 bytes width (BE), ...
      const heightOffset = offset + 2 + 2 + 1;
      if (heightOffset + 4 > data.length) break;
      return {
        heightPx: data.readUInt16BE(heightOffset),
        widthPx: data.readUInt16BE(heightOffset + 2),
      };
    }
    offset += 2 + length;
  }
  throw new Error("readJpegDimensions: no SOF marker found before the data ran out");
}

export interface SanitizedJpeg extends JpegDimensions {
  /** The input, with every segment not needed to decode it removed (security review M1) and
   * anything after the end-of-image marker truncated. */
  readonly data: Buffer;
}

/** Finds the end of the entropy-coded scan data that follows one SOS segment's own header: the
 * next byte pair that is a real marker, skipping "0xFF 0x00" byte-stuffing and RSTn (restart)
 * markers, both of which are part of the scan data itself, not a new top-level segment. Returns
 * an offset one past the last scan-data byte (i.e. pointing at the 0xFF of the next real
 * marker, or at `data.length` if the data runs out first). */
function findScanDataEnd(data: Buffer, scanStart: number): number {
  let offset = scanStart;
  while (offset + 1 < data.length) {
    if (data[offset] === 0xff) {
      // Security review fix round 2, item 4: a run of one or more 0xFF fill bytes (legal here
      // too - fill bytes carry no meaning anywhere) can precede whatever follows: byte-stuffing
      // (0x00), a restart marker, or a real marker. Skip the whole run before deciding which,
      // rather than only ever looking at the byte immediately after the *first* 0xFF - otherwise
      // "0xFF 0xFF <marker>" right at a scan's end (e.g. fill bytes just before EOI) is read as
      // scan data continuing past an ambiguous 0xFF, instead of the real marker it actually is.
      const markerOffset = skipFillBytes(data, offset);
      const next = data[markerOffset + 1];
      if (next === 0x00 || (next !== undefined && next >= 0xd0 && next <= 0xd7)) {
        // A stuffed byte or a restart marker (preceded by any amount of fill) - still scan data.
        offset = markerOffset + 2;
        continue;
      }
      return markerOffset;
    }
    offset += 1;
  }
  return data.length;
}

/**
 * Validates that `data` is a well-formed JPEG - a start-of-image marker, at least one frame
 * header (SOF segment), and an end-of-image marker - and returns a copy containing only what's
 * needed to decode it: SOF*, DHT, DQT, DRI, SOS plus its scan data, and EOI, plus APP0 (JFIF) and
 * APP14 (Adobe). Every other APPn segment (including APP1, where EXIF location data and XMP
 * metadata live), COM, and anything appended after EOI are dropped (security review M1: "metadata
 * must never reach the provider"). Throws a plain `Error` on anything that isn't a valid JPEG,
 * including non-JPEG input entirely - callers map that to their own error handling (the gateway
 * to a 400: `services/gateway/src/app.ts`'s `validateInventoryInput`, via `toImageAttachment`).
 */
export function sanitizeJpegForProvider(data: Buffer): SanitizedJpeg {
  if (data.length < 4 || data[0] !== 0xff || data[1] !== SOI) {
    throw new Error("sanitizeJpegForProvider: not a JPEG (missing SOI marker)");
  }

  const kept: Buffer[] = [Buffer.from([0xff, SOI])];
  let offset = 2;
  let dimensions: JpegDimensions | null = null;
  let sawEoi = false;
  let sawSos = false;
  // Security review fix round 2, item 5: every non-scan (not-SOS) length-prefixed segment counts
  // against this - see `MAX_NON_SCAN_SEGMENTS`'s module note.
  let nonScanSegmentCount = 0;

  while (offset + 1 < data.length) {
    if (data[offset] !== 0xff) {
      offset += 1;
      continue;
    }
    // Security review fix round 2, item 4: skip a run of fill bytes before reading the marker.
    offset = skipFillBytes(data, offset);
    const marker = data[offset + 1];
    if (marker === undefined) break;

    if (marker === EOI) {
      kept.push(Buffer.from([0xff, EOI]));
      sawEoi = true;
      break; // truncate anything after EOI
    }
    if (marker === 0x00) {
      // "FF 00" is byte-stuffing's escape sequence inside scan data; it should never appear at
      // the top level, but if it does it carries no length field - skip it rather than reading
      // the next two (real) bytes as a bogus length (security review fix round 2, item 4).
      offset += 2;
      continue;
    }
    if (isStandaloneMarker(marker)) {
      // SOI is already consumed; RSTn/TEM should never appear outside scan data (which
      // `findScanDataEnd` already consumes) - drop defensively rather than copy.
      offset += 2;
      continue;
    }
    if (offset + 3 >= data.length) break; // truncated; falls through to the validity check below
    const length = data.readUInt16BE(offset + 2);
    if (length < 2) {
      // The 2-byte length field is inclusive of itself, so under 2 is never valid. Without this
      // check a zero/one-byte "length" makes `segmentEnd` land at or before the length field's
      // own end, which both desyncs every later offset and - sanitize.mts's "E"/"E2" cases - can
      // let the attacker's own next bytes be reinterpreted as a fresh, kept segment (security
      // review fix round 2, item 4).
      throw new Error("sanitizeJpegForProvider: invalid segment (length field under 2 bytes)");
    }
    const segmentEnd = offset + 2 + length;
    if (segmentEnd > data.length) break; // truncated segment

    if (marker === SOS) {
      sawSos = true;
      const scanEnd = findScanDataEnd(data, segmentEnd);
      kept.push(data.subarray(offset, scanEnd));
      offset = scanEnd;
      continue;
    }

    // Security review fix round 2, item 5: every segment from here on is a non-scan, length-
    // prefixed segment - bound how many of these one image may contain before doing any more
    // work on it.
    nonScanSegmentCount += 1;
    if (nonScanSegmentCount > MAX_NON_SCAN_SEGMENTS) {
      throw new Error(
        `sanitizeJpegForProvider: too many non-scan segments (over ${MAX_NON_SCAN_SEGMENTS})`,
      );
    }

    if (isSofMarker(marker)) {
      // Security review fix round 2, item 5: exactly one SOF, and only before the first SOS.
      if (sawSos) {
        throw new Error("sanitizeJpegForProvider: SOF segment found after the first SOS");
      }
      if (dimensions) {
        throw new Error("sanitizeJpegForProvider: more than one SOF segment found");
      }
      const heightOffset = offset + 2 + 2 + 1;
      if (heightOffset + 4 <= data.length) {
        dimensions = {
          heightPx: data.readUInt16BE(heightOffset),
          widthPx: data.readUInt16BE(heightOffset + 2),
        };
      }
    }
    if (isKeptSegmentMarker(marker) || marker === APP0 || marker === APP14) {
      kept.push(data.subarray(offset, segmentEnd));
    }
    offset = segmentEnd;
  }

  if (!dimensions) {
    throw new Error("sanitizeJpegForProvider: not a JPEG (no SOF frame header found)");
  }
  if (!sawSos) {
    throw new Error("sanitizeJpegForProvider: not a JPEG (no SOS - scan - segment found)");
  }
  if (!sawEoi) {
    throw new Error("sanitizeJpegForProvider: not a JPEG (no EOI marker found)");
  }

  return { data: Buffer.concat(kept), widthPx: dimensions.widthPx, heightPx: dimensions.heightPx };
}
