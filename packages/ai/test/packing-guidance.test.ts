import type {
  PackingGuidanceInput,
  PackingGuidanceItem,
  PackingGuidanceOutput,
} from "@homer/contracts";
import { validate } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import { packingGuidance } from "../src/tasks/packing-guidance";

function u16(n: number): Buffer {
  const buf = Buffer.alloc(2);
  buf.writeUInt16BE(n, 0);
  return buf;
}

function segment(marker: number, payload: Buffer): Buffer {
  return Buffer.concat([Buffer.from([0xff, marker]), u16(payload.length + 2), payload]);
}

/** A minimal, structurally valid JPEG at the given dimensions (mirrors packages/ai/test/
 * jpeg.test.ts's own builder and inventory-from-capture.test.ts's identical helper). */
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

function item(overrides: Partial<PackingGuidanceItem> = {}): PackingGuidanceItem {
  return {
    label: "Framed mirror",
    category: "decor",
    quantity: 1,
    quantityIsEstimate: false,
    fragile: true,
    disassemblyNotes: null,
    dimensionRange: { lowIn: 36, highIn: 48, confidence: 0.7, method: "measured" },
    volume: { lowCuFt: 2, highCuFt: 4, confidence: 0.6, method: "category_prior" },
    weight: { lowLb: 10, highLb: 25, confidence: 0.6, method: "category_prior" },
    photo: null,
    ...overrides,
  };
}

function input(overrides: Partial<PackingGuidanceInput> = {}): PackingGuidanceInput {
  return {
    item: item(),
    roomKind: "living",
    whoPacks: "household",
    moveDateWindow: { earliestOn: "2026-11-03", latestOn: "2026-11-05", flexibility: "flexible" },
    ...overrides,
  };
}

describe("packingGuidance", () => {
  it("declares its name, version, output schema and privacy class", () => {
    expect(packingGuidance.version).toBe("2");
    expect(packingGuidance.name).toBe("packing_guidance");
    expect(packingGuidance.outputSchema).toBe("PackingGuidanceOutput");
    expect(packingGuidance.privacy).toBe("S");
  });

  it("declares no buildReport/verifiedSpanRatioFloor - this task has no document spans to check", () => {
    expect(packingGuidance.buildReport).toBeUndefined();
    expect(packingGuidance.verifiedSpanRatioFloor).toBeUndefined();
  });

  describe("buildRequest", () => {
    it("puts instructions in `system`, not in the user prompt", () => {
      const request = packingGuidance.buildRequest(input());
      expect(request.system).toBeDefined();
      expect(request.system).toContain("self-packing guidance");
    });

    it("never gives legal or insurance advice, per the system prompt", () => {
      const request = packingGuidance.buildRequest(input());
      expect(request.system).toMatch(/never give legal or insurance advice/i);
    });

    it("includes the hazard reference list and common packing practice hints, each with a source", () => {
      const request = packingGuidance.buildRequest(input());
      expect(request.system).toMatch(/hazardous or non-allowable items/i);
      expect(request.system).toMatch(/\[source:/);
    });

    it("names the item's own facts in the prompt - label, category, quantity, fragile, dimensions", () => {
      const request = packingGuidance.buildRequest(input());
      expect(request.prompt).toContain("Framed mirror");
      expect(request.prompt).toContain("decor");
      expect(request.prompt).toContain("Fragile: yes");
      expect(request.prompt).toContain("36-48 in");
      expect(request.prompt).toContain("2-4 cu ft");
      expect(request.prompt).toContain("10-25 lb");
    });

    it("states when a fact is not recorded, rather than inventing one", () => {
      const sparse = input({
        item: item({ dimensionRange: null, volume: null, weight: null, disassemblyNotes: null }),
      });
      const request = packingGuidance.buildRequest(sparse);
      expect(request.prompt).toContain("Longest dimension: not recorded");
      expect(request.prompt).toContain("Volume: not recorded");
      expect(request.prompt).toContain("Weight: not recorded");
      expect(request.prompt).toContain("Disassembly notes: kept on device");
    });

    it("names the room kind, who packs, and the move date window", () => {
      const request = packingGuidance.buildRequest(input());
      expect(request.prompt).toContain("Room: living");
      expect(request.prompt).toContain("the household packs this themselves");
      expect(request.prompt).toContain("2026-11-03 to 2026-11-05");
    });

    it("states the move date window is not set yet, rather than inventing one", () => {
      const request = packingGuidance.buildRequest(input({ moveDateWindow: null }));
      expect(request.prompt).toContain("Pickup window: not shared");
    });

    it("steers toward warnings over techniques when the mover packs this item", () => {
      const request = packingGuidance.buildRequest(input({ whoPacks: "mover" }));
      expect(request.prompt).toContain("the moving company's crew packs this");
      expect(request.prompt).toMatch(/technique and material cards are rarely useful/i);
    });

    it("attaches the item's photo when present, and sends none when absent", () => {
      const withPhoto = packingGuidance.buildRequest(
        input({
          item: item({
            photo: {
              mediaType: "image_jpeg",
              data: buildTestJpeg(800, 600),
              widthPx: 800,
              heightPx: 600,
            },
          }),
        }),
      );
      expect(withPhoto.attachments).toHaveLength(1);
      expect(withPhoto.attachments?.[0]?.mediaType).toBe("image/jpeg");

      const withoutPhoto = packingGuidance.buildRequest(input());
      expect(withoutPhoto.attachments).toEqual([]);
    });

    it("throws when the photo is not a valid JPEG", () => {
      const badInput = input({
        item: item({
          photo: {
            mediaType: "image_jpeg",
            data: Buffer.from("not a jpeg", "utf8").toString("base64"),
            widthPx: 100,
            heightPx: 100,
          },
        }),
      });
      expect(() => packingGuidance.buildRequest(badInput)).toThrow(/not a JPEG/);
    });

    it("requests the PackingGuidanceOutput response schema and output token headroom", () => {
      const request = packingGuidance.buildRequest(input());
      expect(request.responseSchema?.title).toBe("PackingGuidanceOutput");
      expect(request.maxOutputTokens).toBeGreaterThan(0);
    });
  });

  describe("verify() - range-order structural checks (schema can't express low <= high across fields)", () => {
    it("finds no issues for a clean output", () => {
      const output: PackingGuidanceOutput = {
        actions: [
          {
            type: "materials",
            name: "Mirror box",
            quantity: { lowCount: 1, highCount: 1, confidence: 0.8, method: "model_estimate" },
            reason: "Keeps the glass flat.",
          },
          {
            type: "time_estimate",
            label: "Wrapping",
            minutes: { lowMin: 10, highMin: 20, confidence: 0.5, method: "model_estimate" },
          },
        ],
      };
      expect(packingGuidance.verify?.(output, input())).toEqual([]);
    });

    it("flags an inverted materials.quantity range", () => {
      const output: PackingGuidanceOutput = {
        actions: [
          {
            type: "materials",
            name: "Mirror box",
            quantity: { lowCount: 5, highCount: 2, confidence: null, method: null },
            reason: "x",
          },
        ],
      };
      const issues = packingGuidance.verify?.(output, input()) ?? [];
      expect(issues).toHaveLength(1);
      expect(issues[0]?.code).toBe("packing_guidance_range_order");
      expect(issues[0]?.message).toContain("card 1 quantity");
      expect(issues[0]?.message).not.toContain("Mirror box");
    });

    it("flags an inverted time_estimate.minutes range", () => {
      const output: PackingGuidanceOutput = {
        actions: [
          {
            type: "time_estimate",
            label: "Wrapping",
            minutes: { lowMin: 30, highMin: 10, confidence: null, method: null },
          },
        ],
      };
      const issues = packingGuidance.verify?.(output, input()) ?? [];
      expect(issues).toHaveLength(1);
      expect(issues[0]?.code).toBe("packing_guidance_range_order");
      expect(issues[0]?.message).toContain("card 1 minutes");
      expect(issues[0]?.message).not.toContain("Wrapping");
    });

    it("compacts multiple range-order problems into a single issue", () => {
      const output: PackingGuidanceOutput = {
        actions: [
          {
            type: "materials",
            name: "A",
            quantity: { lowCount: 5, highCount: 2, confidence: null, method: null },
            reason: "x",
          },
          {
            type: "time_estimate",
            label: "B",
            minutes: { lowMin: 30, highMin: 10, confidence: null, method: null },
          },
        ],
      };
      const issues = packingGuidance.verify?.(output, input()) ?? [];
      expect(issues).toHaveLength(1);
    });

    it("accepts clean technique, warning, open questions and note cards", () => {
      const output: PackingGuidanceOutput = {
        actions: [
          { type: "technique", steps: ["Wrap it."] },
          { type: "warning", text: "Keep it upright." },
          { type: "ask_user", id: "q1", question: "Pack separately?", options: [] },
          { type: "note", text: "Nothing unusual." },
        ],
      };
      expect(packingGuidance.verify?.(output, input())).toEqual([]);
    });
  });

  it("produces output that validates against its own declared output schema", () => {
    const output: PackingGuidanceOutput = { actions: [{ type: "note", text: "Nothing unusual." }] };
    expect(validate(packingGuidance.outputSchema, output).valid).toBe(true);
  });
});
