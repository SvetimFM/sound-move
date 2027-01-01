import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { readJpegDimensions, sanitizeJpegForProvider } from "../src/jpeg";

const corpusImagesDir = join(
  dirname(fileURLToPath(import.meta.url)),
  "..",
  "..",
  "evals",
  "corpus",
  "inventory_from_capture",
  "synthetic-living-room",
  "input",
  "images",
);

function u16(n: number): Buffer {
  const buf = Buffer.alloc(2);
  buf.writeUInt16BE(n, 0);
  return buf;
}

/** One length-prefixed JPEG segment: marker byte, 2-byte length (payload + the length field
 * itself), then the payload. */
function segment(marker: number, payload: Buffer): Buffer {
  return Buffer.concat([Buffer.from([0xff, marker]), u16(payload.length + 2), payload]);
}

const JFIF_PAYLOAD = Buffer.concat([
  Buffer.from("JFIF\0", "ascii"),
  Buffer.from([0x01, 0x01]), // version 1.1
  Buffer.from([0x00]), // units: none
  u16(72), // Xdensity
  u16(72), // Ydensity
  Buffer.from([0x00, 0x00]), // no thumbnail
]);

function exifSegmentWithMarker(secretMarker: string): Buffer {
  return segment(
    0xe1,
    Buffer.concat([Buffer.from("Exif\0\0", "ascii"), Buffer.from(secretMarker, "utf8")]),
  );
}

/** Inserts `insert` at byte offset `at` in `data` - for building adversarial fill-byte/segment
 * placements on top of an otherwise well-formed JPEG (security review fix round 2, items 4/5). */
function insertAt(data: Buffer, at: number, insert: Buffer): Buffer {
  return Buffer.concat([data.subarray(0, at), insert, data.subarray(at)]);
}

/** The byte offset of the first `0xFF <marker>` pair at or after `from` - for locating a segment
 * built by `buildTestJpeg`/`segment` without hand-computing offsets. */
function findMarker(data: Buffer, marker: number, from = 2): number {
  for (let i = from; i + 1 < data.length; i += 1) {
    if (data[i] === 0xff && data[i + 1] === marker) return i;
  }
  return -1;
}

function xmpSegmentWithMarker(secretMarker: string): Buffer {
  return segment(
    0xe1,
    Buffer.concat([
      Buffer.from("http://ns.adobe.com/xap/1.0/\0", "ascii"),
      Buffer.from(secretMarker, "utf8"),
    ]),
  );
}

/** A minimal, structurally well-formed baseline JPEG: SOI, any `extraSegments` (APPn/COM/...),
 * an SOF0 frame header declaring `widthPx`/`heightPx`, one SOS segment, a few bytes of
 * (not actually decodable, but marker-safe) scan data, and EOI. Good enough for
 * `sanitizeJpegForProvider`/`readJpegDimensions`, which only walk markers - nothing in this
 * package actually decodes pixel data. */
function buildTestJpeg(
  widthPx: number,
  heightPx: number,
  options: { extraSegments?: Buffer[]; trailingGarbage?: Buffer } = {},
): Buffer {
  const soi = Buffer.from([0xff, 0xd8]);
  const sof = segment(
    0xc0,
    Buffer.concat([
      Buffer.from([0x08]), // 8-bit precision
      u16(heightPx),
      u16(widthPx),
      Buffer.from([0x01]), // 1 component (grayscale) - simplest valid baseline frame
      Buffer.from([0x01, 0x11, 0x00]), // component id, sampling factors, quant table id
    ]),
  );
  const sos = segment(0xda, Buffer.from([0x01, 0x01, 0x00, 0x00, 0x3f, 0x00]));
  const scanData = Buffer.from([0x00, 0x00, 0x00, 0x00]); // no 0xFF bytes - unambiguously "scan data"
  const eoi = Buffer.from([0xff, 0xd9]);
  return Buffer.concat([
    soi,
    ...(options.extraSegments ?? []),
    sof,
    sos,
    scanData,
    eoi,
    ...(options.trailingGarbage ? [options.trailingGarbage] : []),
  ]);
}

describe("readJpegDimensions", () => {
  it("reads the real committed corpus images' dimensions from their own bytes", () => {
    const room1 = readFileSync(join(corpusImagesDir, "room1.jpg"));
    const room2 = readFileSync(join(corpusImagesDir, "room2.jpg"));
    expect(readJpegDimensions(room1)).toEqual({ widthPx: 64, heightPx: 48 });
    expect(readJpegDimensions(room2)).toEqual({ widthPx: 64, heightPx: 48 });
  });

  it("reads a minimal constructed JPEG's declared dimensions", () => {
    expect(readJpegDimensions(buildTestJpeg(800, 600))).toEqual({ widthPx: 800, heightPx: 600 });
  });

  it("throws on data with no SOI marker", () => {
    expect(() => readJpegDimensions(Buffer.from([0x00, 0x01, 0x02, 0x03]))).toThrow(/SOI/);
  });

  it("throws on a truncated JPEG with no SOF marker before the data runs out", () => {
    expect(() => readJpegDimensions(Buffer.from([0xff, 0xd8, 0xff, 0xd9]))).toThrow(/SOF/);
  });

  it("throws on an empty buffer", () => {
    expect(() => readJpegDimensions(Buffer.alloc(0))).toThrow(/SOI/);
  });
});

// Security review M1: "metadata must never reach the provider" - sanitizeJpegForProvider strips
// everything except what's needed to decode the image, plus APP0/APP14.
describe("sanitizeJpegForProvider", () => {
  it("returns the real dimensions read from the frame header", () => {
    const result = sanitizeJpegForProvider(buildTestJpeg(800, 600));
    expect(result.widthPx).toBe(800);
    expect(result.heightPx).toBe(600);
  });

  it("strips an APP1 segment carrying EXIF GPS data - no APP1 marker or GPS bytes survive", () => {
    const gpsMarker = "SECRET-GPS-37.7749,-122.4194";
    const jpeg = buildTestJpeg(64, 48, { extraSegments: [exifSegmentWithMarker(gpsMarker)] });
    const result = sanitizeJpegForProvider(jpeg);

    expect(result.data.toString("latin1")).not.toContain(gpsMarker);
    expect(result.data.toString("latin1")).not.toContain("Exif");
    // No APP1 marker (0xFF 0xE1) anywhere in the sanitized bytes.
    expect(hasMarker(result.data, 0xe1)).toBe(false);
  });

  it("strips an APP1 segment carrying XMP metadata - no XMP bytes survive", () => {
    const xmpMarker = "SECRET-XMP-xap-metadata";
    const jpeg = buildTestJpeg(64, 48, { extraSegments: [xmpSegmentWithMarker(xmpMarker)] });
    const result = sanitizeJpegForProvider(jpeg);

    expect(result.data.toString("latin1")).not.toContain(xmpMarker);
    expect(result.data.toString("latin1")).not.toContain("ns.adobe.com");
    expect(hasMarker(result.data, 0xe1)).toBe(false);
  });

  it("strips both EXIF GPS and XMP together, while keeping APP0 (JFIF)", () => {
    const gpsMarker = "SECRET-GPS-37.7749,-122.4194";
    const xmpMarker = "SECRET-XMP-xap-metadata";
    const jpeg = buildTestJpeg(64, 48, {
      extraSegments: [
        segment(0xe0, JFIF_PAYLOAD),
        exifSegmentWithMarker(gpsMarker),
        xmpSegmentWithMarker(xmpMarker),
      ],
    });
    const result = sanitizeJpegForProvider(jpeg);
    const text = result.data.toString("latin1");

    expect(text).not.toContain(gpsMarker);
    expect(text).not.toContain(xmpMarker);
    expect(hasMarker(result.data, 0xe1)).toBe(false);
    // APP0/JFIF is on the explicit keep-list.
    expect(text).toContain("JFIF");
    expect(hasMarker(result.data, 0xe0)).toBe(true);
  });

  it("drops a COM (comment) segment", () => {
    const commentMarker = "SECRET-COMMENT-TEXT";
    const jpeg = buildTestJpeg(64, 48, {
      extraSegments: [segment(0xfe, Buffer.from(commentMarker, "utf8"))],
    });
    const result = sanitizeJpegForProvider(jpeg);
    expect(result.data.toString("latin1")).not.toContain(commentMarker);
    expect(hasMarker(result.data, 0xfe)).toBe(false);
  });

  it("truncates anything appended after the EOI marker", () => {
    const trailingSecret = Buffer.from("SECRET-DATA-AFTER-EOI", "utf8");
    const jpeg = buildTestJpeg(64, 48, { trailingGarbage: trailingSecret });
    const result = sanitizeJpegForProvider(jpeg);
    expect(result.data.toString("latin1")).not.toContain("SECRET-DATA-AFTER-EOI");
    // The sanitized buffer ends exactly at EOI (0xFF 0xD9), nothing after it.
    expect(result.data.subarray(result.data.length - 2)).toEqual(Buffer.from([0xff, 0xd9]));
  });

  it("rejects non-JPEG input (e.g. a PNG) outright", () => {
    const pngLikeBytes = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
    expect(() => sanitizeJpegForProvider(pngLikeBytes)).toThrow(/not a JPEG/);
  });

  it("rejects a JPEG with no SOF frame header at all", () => {
    const soiAndEoiOnly = Buffer.from([0xff, 0xd8, 0xff, 0xd9]);
    expect(() => sanitizeJpegForProvider(soiAndEoiOnly)).toThrow(/not a JPEG/);
  });

  it("rejects a JPEG with no EOI marker (truncated mid-scan)", () => {
    const withoutEoi = buildTestJpeg(64, 48).subarray(0, -2);
    expect(() => sanitizeJpegForProvider(withoutEoi)).toThrow(/not a JPEG/);
  });

  it("keeps the real committed corpus images decodable-shaped after sanitizing", () => {
    const room1 = readFileSync(join(corpusImagesDir, "room1.jpg"));
    const result = sanitizeJpegForProvider(room1);
    expect(result.widthPx).toBe(64);
    expect(result.heightPx).toBe(48);
    expect(result.data.subarray(0, 2)).toEqual(Buffer.from([0xff, 0xd8]));
    expect(result.data.subarray(-2)).toEqual(Buffer.from([0xff, 0xd9]));
  });
});

// Security review fix round 2, item 4: JPEG allows an arbitrary run of 0xFF fill bytes before any
// marker code (ITU-T T.81 B.1.1.5) - 16307a5's version of this walker only ever looked at the
// byte immediately after the *first* 0xFF, so "0xFF 0xFF <marker>" desynced every offset after it.
describe("sanitizeJpegForProvider - legal fill bytes (security review fix round 2, item 4)", () => {
  it("accepts a fill byte before an APP1 segment and still strips the metadata it hides", () => {
    const gpsMarker = "SECRET-GPS-37.7749,-122.4194";
    const jpeg = buildTestJpeg(64, 48, { extraSegments: [exifSegmentWithMarker(gpsMarker)] });
    const withFill = insertAt(jpeg, 2, Buffer.from([0xff])); // right before the APP1's own FF E1

    const result = sanitizeJpegForProvider(withFill);

    expect(result.widthPx).toBe(64);
    expect(result.heightPx).toBe(48);
    expect(result.data.toString("latin1")).not.toContain(gpsMarker);
    expect(hasMarker(result.data, 0xe1)).toBe(false);
  });

  it("accepts a fill byte before a DQT segment and keeps it on the kept list", () => {
    const dqt = segment(0xdb, Buffer.from([0x00, 0x10, 0x11, 0x12]));
    const jpeg = buildTestJpeg(64, 48, { extraSegments: [dqt] });
    const withFill = insertAt(jpeg, 2, Buffer.from([0xff])); // right before the DQT's own FF DB

    const result = sanitizeJpegForProvider(withFill);

    expect(result.widthPx).toBe(64);
    expect(hasMarker(result.data, 0xdb)).toBe(true);
  });

  it("accepts a fill byte before the SOS segment", () => {
    const jpeg = buildTestJpeg(64, 48);
    const sosOffset = findMarker(jpeg, 0xda);
    const withFill = insertAt(jpeg, sosOffset, Buffer.from([0xff]));

    const result = sanitizeJpegForProvider(withFill);

    expect(result.widthPx).toBe(64);
    expect(hasMarker(result.data, 0xda)).toBe(true);
  });

  it("accepts a fill byte before the final EOI marker and decodes it", () => {
    const jpeg = buildTestJpeg(64, 48);
    const eoiOffset = findMarker(jpeg, 0xd9);
    const withFill = insertAt(jpeg, eoiOffset, Buffer.from([0xff]));

    const result = sanitizeJpegForProvider(withFill);

    expect(result.widthPx).toBe(64);
    expect(result.heightPx).toBe(48);
    // The fill byte plus EOI survive as the semantically-identical 3-byte "FF FF D9" - a real
    // decoder treats a trailing fill byte right before EOI exactly like no fill byte at all.
    expect(result.data.subarray(-3)).toEqual(Buffer.from([0xff, 0xff, 0xd9]));
  });

  it("treats a fill byte before EOI as fill while still truncating anything appended after EOI", () => {
    const trailingSecret = Buffer.from("SECRET-DATA-AFTER-EOI", "utf8");
    const jpeg = buildTestJpeg(64, 48, { trailingGarbage: trailingSecret });
    const eoiOffset = findMarker(jpeg, 0xd9);
    const withFill = insertAt(jpeg, eoiOffset, Buffer.from([0xff]));

    const result = sanitizeJpegForProvider(withFill);

    expect(result.data.toString("latin1")).not.toContain("SECRET-DATA-AFTER-EOI");
    expect(result.data.subarray(-3)).toEqual(Buffer.from([0xff, 0xff, 0xd9]));
  });
});

// Security review fix round 2, item 4: a segment's 2-byte length field is inclusive of itself, so
// a declared length under 2 is never valid. 16307a5 let this desync `segmentEnd` backwards,
// dropping the length field's own bytes from the walk and letting the attacker's very next bytes
// be reinterpreted as a fresh, kept segment.
describe("sanitizeJpegForProvider - invalid segment length (security review fix round 2, item 4)", () => {
  it("rejects a zero-length APP1 segment", () => {
    const zeroLenApp1 = Buffer.from([0xff, 0xe1, 0x00, 0x00]);
    const jpeg = buildTestJpeg(64, 48, { extraSegments: [zeroLenApp1] });
    expect(() => sanitizeJpegForProvider(jpeg)).toThrow(/length field under 2 bytes/);
  });

  it("rejects a zero-length APP1 rather than letting its own trailing bytes smuggle a fake, kept DHT segment past sanitization", () => {
    const secretMarker = "ZEROLEN-GPS-SECRET";
    const fakeDht = Buffer.concat([
      Buffer.from([0xff, 0xc4, 0x00, 0x16]),
      Buffer.from(secretMarker, "utf8"),
    ]);
    const zeroLenApp1 = Buffer.from([0xff, 0xe1, 0x00, 0x00]);
    const jpeg = buildTestJpeg(64, 48, { extraSegments: [zeroLenApp1, fakeDht] });

    expect(() => sanitizeJpegForProvider(jpeg)).toThrow(/length field under 2 bytes/);
  });
});

// Security review fix round 2, item 5: structural validity beyond "parses without crashing" -
// exactly one SOF before the first SOS, at least one SOS, and a bound on how many non-scan
// segments one image may contain at all.
describe("sanitizeJpegForProvider - structural validity (security review fix round 2, item 5)", () => {
  it("rejects a second SOF segment appearing before the first SOS", () => {
    const jpeg = buildTestJpeg(64, 48);
    const sof = segment(
      0xc0,
      Buffer.concat([
        Buffer.from([0x08]),
        Buffer.from([0x1f, 0x40]), // height 8000
        Buffer.from([0x1f, 0x40]), // width 8000
        Buffer.from([0x01, 0x01, 0x11, 0x00]),
      ]),
    );
    const sosOffset = findMarker(jpeg, 0xda);
    const withSecondSof = insertAt(jpeg, sosOffset, sof);

    expect(() => sanitizeJpegForProvider(withSecondSof)).toThrow(/more than one SOF/);
  });

  it("rejects a SOF segment appearing after the first SOS", () => {
    const soi = Buffer.from([0xff, 0xd8]);
    const sos = segment(0xda, Buffer.from([0x01, 0x01, 0x00, 0x00, 0x3f, 0x00]));
    const scanData = Buffer.from([0x00, 0x00, 0x00, 0x00]);
    const sof = segment(
      0xc0,
      Buffer.concat([
        Buffer.from([0x08]),
        Buffer.from([0x00, 0x30]),
        Buffer.from([0x00, 0x40]),
        Buffer.from([0x01, 0x01, 0x11, 0x00]),
      ]),
    );
    const eoi = Buffer.from([0xff, 0xd9]);
    const sosBeforeSof = Buffer.concat([soi, sos, scanData, sof, eoi]);

    expect(() => sanitizeJpegForProvider(sosBeforeSof)).toThrow(
      /SOF segment found after the first SOS/,
    );
  });

  it("rejects a JPEG with a SOF but no SOS segment at all", () => {
    const soi = Buffer.from([0xff, 0xd8]);
    const sof = segment(
      0xc0,
      Buffer.concat([
        Buffer.from([0x08]),
        Buffer.from([0x00, 0x30]),
        Buffer.from([0x00, 0x40]),
        Buffer.from([0x01, 0x01, 0x11, 0x00]),
      ]),
    );
    const eoi = Buffer.from([0xff, 0xd9]);
    const noScanAtAll = Buffer.concat([soi, sof, eoi]);

    expect(() => sanitizeJpegForProvider(noScanAtAll)).toThrow(/no SOS/);
  });

  it("rejects more than 256 non-scan segments (amplification)", () => {
    const tinySegments = Array.from({ length: 257 }, () => segment(0xfe, Buffer.from([0x00])));
    const jpeg = buildTestJpeg(64, 48, { extraSegments: tinySegments });

    expect(() => sanitizeJpegForProvider(jpeg)).toThrow(/too many non-scan segments/);
  });

  it("still accepts a real-world segment count comfortably under the 256 cap", () => {
    const fewSegments = Array.from({ length: 10 }, () => segment(0xfe, Buffer.from([0x00])));
    const jpeg = buildTestJpeg(64, 48, { extraSegments: fewSegments });

    const result = sanitizeJpegForProvider(jpeg);
    expect(result.widthPx).toBe(64);
  });
});

/** Whether `data` contains the two-byte sequence `0xFF <marker>` anywhere (a crude but sufficient
 * "is this marker present at all" check for these small test buffers). */
function hasMarker(data: Buffer, marker: number): boolean {
  for (let i = 0; i + 1 < data.length; i += 1) {
    if (data[i] === 0xff && data[i + 1] === marker) return true;
  }
  return false;
}
