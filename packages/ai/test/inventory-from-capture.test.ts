import type {
  InventoryCandidateItem,
  InventoryCandidates,
  InventoryFromCaptureImage,
  InventoryFromCaptureInput,
} from "@homer/contracts";
import { validate } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import { inventoryFromCapture } from "../src/tasks/inventory-from-capture";

function u16(n: number): Buffer {
  const buf = Buffer.alloc(2);
  buf.writeUInt16BE(n, 0);
  return buf;
}

function segment(marker: number, payload: Buffer): Buffer {
  return Buffer.concat([Buffer.from([0xff, marker]), u16(payload.length + 2), payload]);
}

/** A minimal, structurally valid JPEG at the given dimensions (mirrors packages/ai/test/
 * jpeg.test.ts's own builder) - `buildRequest` now runs every image through the real
 * `toImageAttachment` (security review M1/L1), which requires genuinely valid JPEG bytes. */
function buildTestJpeg(widthPx: number, heightPx: number): string {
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
  return Buffer.concat([soi, sof, sos, scanData, eoi]).toString("base64");
}

function image(overrides: Partial<InventoryFromCaptureImage> = {}): InventoryFromCaptureImage {
  return {
    index: 0,
    mediaType: "image_jpeg",
    data: buildTestJpeg(1568, 1176),
    widthPx: 1568,
    heightPx: 1176,
    ...overrides,
  };
}

const roomPlanSummary: NonNullable<InventoryFromCaptureInput["roomPlanSummary"]> = {
  dimensions: { widthFt: 12, lengthFt: 10, wallHeightFt: 8 },
  surfaces: [
    { kind: "window", widthFt: 3, heightFt: 4 },
    { kind: "window", widthFt: 3, heightFt: 4 },
    { kind: "door", widthFt: 3, heightFt: 6.8 },
  ],
  objects: [{ category: "sofa", widthFt: 7.2, lengthFt: 3.1, heightFt: 2.8, confidence: "high" }],
};

const input: InventoryFromCaptureInput = {
  roomKind: "living",
  images: [
    image({ index: 0 }),
    image({ index: 1, data: buildTestJpeg(800, 600), widthPx: 800, heightPx: 600 }),
  ],
  roomPlanSummary,
};

function item(overrides: Partial<InventoryCandidateItem> = {}): InventoryCandidateItem {
  return {
    label: "Blue sofa",
    category: "furniture",
    quantity: 1,
    quantityIsEstimate: false,
    volume: { lowCuFt: 30, highCuFt: 45, confidence: 0.6, method: "category_prior" },
    weight: { lowLb: 100, highLb: 180, confidence: 0.6, method: "category_prior" },
    dimensionRange: { lowIn: 78, highIn: 84, confidence: 0.5, method: "category_prior" },
    seenInImageIndex: 0,
    boundingBox: { x: 0.1, y: 0.4, width: 0.6, height: 0.4 },
    fragile: false,
    disassemblyNotes: null,
    confidence: 0.8,
    ...overrides,
  };
}

describe("inventoryFromCapture", () => {
  it("declares its name, version, output schema and privacy class", () => {
    expect(inventoryFromCapture.name).toBe("inventory_from_capture");
    expect(inventoryFromCapture.version).toBe("2");
    expect(inventoryFromCapture.outputSchema).toBe("InventoryCandidates");
    expect(inventoryFromCapture.privacy).toBe("S");
  });

  it("declares no buildReport/verifiedSpanRatioFloor - this task has no document spans to check", () => {
    expect(inventoryFromCapture.buildReport).toBeUndefined();
    expect(inventoryFromCapture.verifiedSpanRatioFloor).toBeUndefined();
  });

  describe("buildRequest", () => {
    it("maps every input image to a sanitized image/jpeg attachment, in order", () => {
      const request = inventoryFromCapture.buildRequest(input);
      expect(request.attachments).toHaveLength(2);
      for (const attachment of request.attachments ?? []) {
        expect(attachment.mediaType).toBe("image/jpeg");
        const decoded = Buffer.from(attachment.data, "base64");
        expect(decoded.subarray(0, 2)).toEqual(Buffer.from([0xff, 0xd8]));
        expect(decoded.subarray(-2)).toEqual(Buffer.from([0xff, 0xd9]));
      }
    });

    it("throws when an image is not a valid JPEG (security review M1)", () => {
      const badInput: InventoryFromCaptureInput = {
        ...input,
        images: [image({ data: Buffer.from("not a jpeg", "utf8").toString("base64") })],
      };
      expect(() => inventoryFromCapture.buildRequest(badInput)).toThrow(/not a JPEG/);
    });

    it("puts instructions in `system`, not in the user prompt", () => {
      const request = inventoryFromCapture.buildRequest(input);
      expect(request.system).toBeDefined();
      expect(request.system).toContain("identifying candidate household inventory items");
    });

    // Security review L3: "add a system-prompt line: never transcribe visible codes, passwords,
    // names, addresses or phone numbers".
    it("instructs the model not to transcribe codes, passwords, names, addresses or phone numbers", () => {
      const request = inventoryFromCapture.buildRequest(input);
      expect(request.system).toMatch(/codes/i);
      expect(request.system).toMatch(/passwords/i);
      expect(request.system).toMatch(/addresses/i);
      expect(request.system).toMatch(/phone numbers/i);
    });

    it("names the room kind, image count and index range in the prompt", () => {
      const request = inventoryFromCapture.buildRequest(input);
      expect(request.prompt).toContain("Room kind: living");
      expect(request.prompt).toContain("Photos: 2");
      expect(request.prompt).toContain("indexed 0-1");
    });

    it("renders the RoomPlan summary's dimensions, surfaces and measured objects when present", () => {
      const request = inventoryFromCapture.buildRequest(input);
      expect(request.prompt).toContain("Floor section bounds: 12ft x 10ft");
      expect(request.prompt).toContain("Tallest recorded wall: 8ft");
      expect(request.prompt).not.toMatch(/ceiling height [0-9]/i);
      expect(request.prompt).toContain("width x depth x height");
      expect(request.prompt).toContain("2 window(s)");
      expect(request.prompt).toContain("1 door(s)");
      expect(request.prompt).toContain(
        "sofa: 7.2ft x 3.1ft x 2.8ft (high confidence in object type)",
      );
    });

    it("reports only recorded, usable bounds on a partial or legacy scan", () => {
      for (const dimensions of [null, { widthFt: 0, lengthFt: 10, wallHeightFt: 0 }]) {
        const request = inventoryFromCapture.buildRequest({
          ...input,
          roomPlanSummary: { ...roomPlanSummary, dimensions },
        });
        expect(request.prompt).not.toContain("Floor section bounds");
        expect(request.prompt).not.toContain("Tallest recorded wall");
        expect(request.prompt).toContain("1 door(s)");
        expect(request.prompt).toContain("sofa: 7.2ft");
      }
    });

    it("tells the model to skip objects RoomPlan already measured", () => {
      const request = inventoryFromCapture.buildRequest(input);
      expect(request.prompt).toMatch(/already measured/i);
      expect(request.prompt).toMatch(/do not report them again/i);
    });

    it("omits the RoomPlan scan section when the summary is null", () => {
      const withoutSummary = inventoryFromCapture.buildRequest({ ...input, roomPlanSummary: null });
      expect(withoutSummary.prompt).not.toContain("On-device RoomPlan scan");
    });

    it("requests the InventoryCandidates response schema and output token headroom", () => {
      const request = inventoryFromCapture.buildRequest(input);
      expect(request.responseSchema?.title).toBe("InventoryCandidates");
      expect(request.maxOutputTokens).toBeGreaterThan(0);
    });
  });

  describe("verify() - structural issues escalate on any occurrence, compacted into one issue", () => {
    it("finds no issues for a clean, plausible output", () => {
      const output: InventoryCandidates = { items: [item()], roomNotes: null };
      expect(inventoryFromCapture.verify?.(output, input)).toEqual([]);
    });

    it("flags an inverted range as inventory_structural_issue, as a single compacted issue", () => {
      const output: InventoryCandidates = {
        items: [
          item({ volume: { lowCuFt: 80, highCuFt: 30, confidence: null, method: null } }),
          item({ weight: { lowLb: 200, highLb: 100, confidence: null, method: null } }),
        ],
        roomNotes: null,
      };
      const issues = inventoryFromCapture.verify?.(output, input) ?? [];
      expect(issues.filter((i) => i.code === "inventory_structural_issue")).toHaveLength(1);
    });

    it("flags an out-of-range image index as a structural issue", () => {
      const output: InventoryCandidates = {
        items: [item({ seenInImageIndex: 9 })], // valid per schema (0-9), but input only has 2 images
        roomNotes: null,
      };
      const issues = inventoryFromCapture.verify?.(output, input) ?? [];
      expect(issues.some((i) => i.code === "inventory_structural_issue")).toBe(true);
    });

    it("flags a quantity under 1 as a structural issue", () => {
      const output: InventoryCandidates = { items: [item({ quantity: 0 })], roomNotes: null };
      const issues = inventoryFromCapture.verify?.(output, input) ?? [];
      expect(issues.some((i) => i.code === "inventory_structural_issue")).toBe(true);
    });
  });

  describe("verify() - plausibility escalates only above the 30% failure-rate threshold", () => {
    const implausible = item({
      volume: { lowCuFt: 1, highCuFt: 2, confidence: null, method: null },
      weight: { lowLb: 2, highLb: 4, confidence: null, method: null },
    });

    it("does not escalate when only 1 of 4 items (25%) fails plausibility", () => {
      const output: InventoryCandidates = {
        items: [implausible, item(), item(), item()],
        roomNotes: null,
      };
      const issues = inventoryFromCapture.verify?.(output, input) ?? [];
      expect(issues.some((i) => i.code === "inventory_plausibility_rate")).toBe(false);
    });

    it("escalates when 2 of 4 items (50%) fail plausibility", () => {
      const output: InventoryCandidates = {
        items: [implausible, implausible, item(), item()],
        roomNotes: null,
      };
      const issues = inventoryFromCapture.verify?.(output, input) ?? [];
      expect(issues.some((i) => i.code === "inventory_plausibility_rate")).toBe(true);
    });

    it("never divides by zero for an empty items array", () => {
      const output: InventoryCandidates = { items: [], roomNotes: null };
      expect(inventoryFromCapture.verify?.(output, input)).toEqual([]);
    });
  });

  it("verify() never escalates on a likely-duplicate pair - that is informational only", () => {
    const output: InventoryCandidates = {
      items: [
        item({ label: "Blue sofa", seenInImageIndex: 0 }),
        item({ label: "Sofa", seenInImageIndex: 1 }),
      ],
      roomNotes: null,
    };
    const issues = inventoryFromCapture.verify?.(output, input) ?? [];
    expect(issues).toEqual([]);
  });

  it("produces output that validates against its own declared output schema", () => {
    const output: InventoryCandidates = { items: [item()], roomNotes: "a bit cluttered" };
    expect(validate(inventoryFromCapture.outputSchema, output).valid).toBe(true);
  });
});
