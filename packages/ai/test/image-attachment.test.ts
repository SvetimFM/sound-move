import { describe, expect, it } from "vitest";
import { MAX_IMAGE_EDGE_PX, toImageAttachment } from "../src/image-attachment";

function u16(n: number): Buffer {
  const buf = Buffer.alloc(2);
  buf.writeUInt16BE(n, 0);
  return buf;
}

function segment(marker: number, payload: Buffer): Buffer {
  return Buffer.concat([Buffer.from([0xff, marker]), u16(payload.length + 2), payload]);
}

/** Mirrors jpeg.test.ts's own builder (packages/ai/test/jpeg.test.ts) - kept local rather than
 * shared, matching this repo's existing per-file test fixture convention. */
function buildTestJpeg(widthPx: number, heightPx: number, extraSegments: Buffer[] = []): Buffer {
  const soi = Buffer.from([0xff, 0xd8]);
  const sof = segment(
    0xc0,
    Buffer.concat([
      Buffer.from([0x08]),
      u16(heightPx),
      u16(widthPx),
      Buffer.from([0x01]),
      Buffer.from([0x01, 0x11, 0x00]),
    ]),
  );
  const sos = segment(0xda, Buffer.from([0x01, 0x01, 0x00, 0x00, 0x3f, 0x00]));
  const scanData = Buffer.from([0x00, 0x00, 0x00, 0x00]);
  const eoi = Buffer.from([0xff, 0xd9]);
  return Buffer.concat([soi, ...extraSegments, sof, sos, scanData, eoi]);
}

function base64Of(buffer: Buffer): string {
  return buffer.toString("base64");
}

describe("toImageAttachment", () => {
  it("returns an image/jpeg attachment for a valid JPEG whose declared dimensions match the real ones", () => {
    const jpeg = buildTestJpeg(800, 600);
    const attachment = toImageAttachment({ data: base64Of(jpeg), widthPx: 800, heightPx: 600 });
    expect(attachment.mediaType).toBe("image/jpeg");
    expect(Buffer.from(attachment.data, "base64").subarray(0, 2)).toEqual(
      Buffer.from([0xff, 0xd8]),
    );
  });

  // Security review M1: EXIF/GPS metadata must never reach the provider, end to end through this
  // function (packages/ai/test/jpeg.test.ts tests the underlying sanitizer directly and in more
  // detail - this just confirms the wrapper doesn't skip the sanitizing step).
  it("strips EXIF metadata from the attachment it builds", () => {
    const gpsMarker = "SECRET-GPS-COORDINATES";
    const exifSegment = segment(
      0xe1,
      Buffer.concat([Buffer.from("Exif\0\0", "ascii"), Buffer.from(gpsMarker, "utf8")]),
    );
    const jpeg = buildTestJpeg(64, 48, [exifSegment]);
    const attachment = toImageAttachment({ data: base64Of(jpeg), widthPx: 64, heightPx: 48 });
    expect(Buffer.from(attachment.data, "base64").toString("latin1")).not.toContain(gpsMarker);
  });

  it("rejects non-JPEG data", () => {
    const notAJpeg = Buffer.from("this is not a jpeg at all", "utf8");
    expect(() =>
      toImageAttachment({ data: base64Of(notAJpeg), widthPx: 100, heightPx: 100 }),
    ).toThrow(/not a JPEG/);
  });

  it("rejects an image whose real dimensions don't match the declared widthPx/heightPx", () => {
    const jpeg = buildTestJpeg(800, 600);
    expect(() => toImageAttachment({ data: base64Of(jpeg), widthPx: 640, heightPx: 480 })).toThrow(
      /do not match/,
    );
  });

  it(`rejects an image whose real dimensions exceed Homer's ${MAX_IMAGE_EDGE_PX}px cap, even when the declared values lie`, () => {
    const oversized = MAX_IMAGE_EDGE_PX + 100;
    const jpeg = buildTestJpeg(oversized, 100);
    expect(() =>
      toImageAttachment({ data: base64Of(jpeg), widthPx: oversized, heightPx: 100 }),
    ).toThrow(/1568px cap/);
  });

  it("accepts an image exactly at the 1568px cap", () => {
    const jpeg = buildTestJpeg(MAX_IMAGE_EDGE_PX, 100);
    expect(() =>
      toImageAttachment({ data: base64Of(jpeg), widthPx: MAX_IMAGE_EDGE_PX, heightPx: 100 }),
    ).not.toThrow();
  });
});
