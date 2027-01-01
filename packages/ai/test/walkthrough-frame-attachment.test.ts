import { describe, expect, it } from "vitest";
import { MAX_IMAGE_EDGE_PX } from "../src/image-attachment";
import { toWalkthroughFrameAttachment } from "../src/walkthrough-frame-attachment";

function u16(n: number): Buffer {
  const buf = Buffer.alloc(2);
  buf.writeUInt16BE(n, 0);
  return buf;
}

function segment(marker: number, payload: Buffer): Buffer {
  return Buffer.concat([Buffer.from([0xff, marker]), u16(payload.length + 2), payload]);
}

/** Mirrors image-attachment.test.ts's own builder. */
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

describe("toWalkthroughFrameAttachment", () => {
  it("returns an image/jpeg attachment for a valid JPEG", () => {
    const jpeg = buildTestJpeg(800, 600);
    const attachment = toWalkthroughFrameAttachment({ data: base64Of(jpeg) });
    expect(attachment.mediaType).toBe("image/jpeg");
    expect(Buffer.from(attachment.data, "base64").subarray(0, 2)).toEqual(
      Buffer.from([0xff, 0xd8]),
    );
  });

  it("strips EXIF metadata from the attachment it builds", () => {
    const gpsMarker = "SECRET-GPS-COORDINATES";
    const exifSegment = segment(
      0xe1,
      Buffer.concat([Buffer.from("Exif\0\0", "ascii"), Buffer.from(gpsMarker, "utf8")]),
    );
    const jpeg = buildTestJpeg(64, 48, [exifSegment]);
    const attachment = toWalkthroughFrameAttachment({ data: base64Of(jpeg) });
    expect(Buffer.from(attachment.data, "base64").toString("latin1")).not.toContain(gpsMarker);
  });

  it("rejects non-JPEG data", () => {
    const notAJpeg = Buffer.from("this is not a jpeg at all", "utf8");
    expect(() => toWalkthroughFrameAttachment({ data: base64Of(notAJpeg) })).toThrow(/not a JPEG/);
  });

  it("rejects invalid base64", () => {
    expect(() => toWalkthroughFrameAttachment({ data: "not-base64!!!" })).toThrow();
  });

  it(`rejects a frame whose real dimensions exceed Homer's ${MAX_IMAGE_EDGE_PX}px cap`, () => {
    const oversized = MAX_IMAGE_EDGE_PX + 100;
    const jpeg = buildTestJpeg(oversized, 100);
    expect(() => toWalkthroughFrameAttachment({ data: base64Of(jpeg) })).toThrow(/1568px cap/);
  });

  it("accepts a frame exactly at the 1568px cap", () => {
    const jpeg = buildTestJpeg(MAX_IMAGE_EDGE_PX, 100);
    expect(() => toWalkthroughFrameAttachment({ data: base64Of(jpeg) })).not.toThrow();
  });
});
