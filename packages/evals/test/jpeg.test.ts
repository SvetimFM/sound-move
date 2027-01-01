import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { readJpegDimensions } from "../src/jpeg";

const corpusImagesDir = join(
  dirname(fileURLToPath(import.meta.url)),
  "..",
  "corpus",
  "inventory_from_capture",
  "synthetic-living-room",
  "input",
  "images",
);

describe("readJpegDimensions", () => {
  it("reads the real committed corpus images' dimensions from their own bytes", () => {
    const room1 = readFileSync(join(corpusImagesDir, "room1.jpg"));
    const room2 = readFileSync(join(corpusImagesDir, "room2.jpg"));
    expect(readJpegDimensions(room1)).toEqual({ widthPx: 64, heightPx: 48 });
    expect(readJpegDimensions(room2)).toEqual({ widthPx: 64, heightPx: 48 });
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
