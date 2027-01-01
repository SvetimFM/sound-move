import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { loadInventoryCorpusCases } from "../src/corpus";
import type { InventoryFromCaptureExpected } from "../src/inventory-scorers";

const corpusRoot = join(dirname(fileURLToPath(import.meta.url)), "..", "corpus");
const here = dirname(fileURLToPath(import.meta.url));

describe("loadInventoryCorpusCases", () => {
  it("loads the committed synthetic-living-room smoke case", () => {
    const cases = loadInventoryCorpusCases<InventoryFromCaptureExpected>(
      corpusRoot,
      "inventory_from_capture",
    );
    expect(cases.map((c) => c.id)).toEqual([
      "synthetic-living-room",
      "synthetic-living-room-roomplan",
    ]);

    const [livingRoom] = cases;
    expect(livingRoom?.input.roomKind).toBe("living");
    expect(livingRoom?.input.roomPlanSummary).toBeNull();
    expect(livingRoom?.input.images).toHaveLength(2);
  });

  // RoomPlan 1 (docs/briefs/roomplan-1-capture-per-room.md): a case whose meta.json carries a
  // structured RoomPlanSummary, not null, proving the loader passes it through untouched.
  it("loads a structured RoomPlanSummary from meta.json for the roomplan case", () => {
    const cases = loadInventoryCorpusCases<InventoryFromCaptureExpected>(
      corpusRoot,
      "inventory_from_capture",
    );
    const roomplanCase = cases.find((c) => c.id === "synthetic-living-room-roomplan");
    expect(roomplanCase?.input.roomPlanSummary?.objects).toEqual([
      { category: "sofa", widthFt: 7.0, lengthFt: 3.0, heightFt: 2.8, confidence: "high" },
    ]);
    expect(roomplanCase?.input.roomPlanSummary?.dimensions).toEqual({
      widthFt: 14.0,
      lengthFt: 11.5,
      wallHeightFt: 8.0,
    });
  });

  it("reads each image's real pixel dimensions and base64 data from its own .jpg file, in filename order", () => {
    const cases = loadInventoryCorpusCases<InventoryFromCaptureExpected>(
      corpusRoot,
      "inventory_from_capture",
    );
    const images = cases[0]?.input.images ?? [];
    const room1Bytes = readFileSync(
      join(
        corpusRoot,
        "inventory_from_capture",
        "synthetic-living-room",
        "input",
        "images",
        "room1.jpg",
      ),
    );

    expect(images[0]).toMatchObject({
      index: 0,
      mediaType: "image_jpeg",
      widthPx: 64,
      heightPx: 48,
    });
    expect(images[1]).toMatchObject({
      index: 1,
      mediaType: "image_jpeg",
      widthPx: 64,
      heightPx: 48,
    });
    expect(Buffer.from(images[0]?.data ?? "", "base64")).toEqual(room1Bytes);
  });

  it("loads the expected.json for the case", () => {
    const cases = loadInventoryCorpusCases<InventoryFromCaptureExpected>(
      corpusRoot,
      "inventory_from_capture",
    );
    expect(cases[0]?.expected).toEqual({
      items: [
        { label: "Accent chair", category: "furniture", quantity: 1, volumeCuFt: 18 },
        { label: "Area rug", category: "decor", quantity: 1, volumeCuFt: 3 },
      ],
      roomTotalVolumeCuFt: 21,
    });
  });

  it("returns an empty array, not a thrown error, when the task directory does not exist", () => {
    const emptyRoot = join(here, "..", "corpus-private"); // gitignored, absent in a fresh checkout
    expect(loadInventoryCorpusCases(emptyRoot, "inventory_from_capture")).toEqual([]);
  });

  it("returns an empty array for a corpus root that doesn't exist at all", () => {
    expect(loadInventoryCorpusCases(join(here, "no-such-root"), "inventory_from_capture")).toEqual(
      [],
    );
  });
});
