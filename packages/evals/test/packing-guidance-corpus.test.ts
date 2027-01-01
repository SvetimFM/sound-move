import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { packingGuidance } from "@homer/ai";
import type { PackingGuidanceOutput } from "@homer/contracts";
import { validate } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import { loadPackingGuidanceCorpusCases } from "../src/corpus";
import type { PackingGuidanceExpected } from "../src/packing-guidance-scorers";
import { scorePackingGuidance } from "../src/packing-guidance-scorers";

const corpusRoot = join(dirname(fileURLToPath(import.meta.url)), "..", "corpus");
const here = dirname(fileURLToPath(import.meta.url));

describe("loadPackingGuidanceCorpusCases", () => {
  it("loads all eight committed synthetic cases, sorted by id", () => {
    const cases = loadPackingGuidanceCorpusCases<PackingGuidanceExpected>(
      corpusRoot,
      "packing_guidance",
    );
    expect(cases.map((c) => c.id)).toEqual([
      "bookshelf-disassembly",
      "dishes",
      "estimated-bowls",
      "lamp",
      "mirror",
      "missing-size",
      "plants",
      "tv",
    ]);
  });

  it("loads the full PackingGuidanceInput from input/input.json", () => {
    const cases = loadPackingGuidanceCorpusCases<PackingGuidanceExpected>(
      corpusRoot,
      "packing_guidance",
    );
    const tv = cases.find((c) => c.id === "tv");
    expect(tv?.input.item.label).toBe("55-inch flat-screen TV");
    expect(tv?.input.item.category).toBe("electronics");
    expect(tv?.input.whoPacks).toBe("mover");
    expect(tv?.input.roomKind).toBe("living");
  });

  it("loads each case's rubric from expected.json", () => {
    const cases = loadPackingGuidanceCorpusCases<PackingGuidanceExpected>(
      corpusRoot,
      "packing_guidance",
    );
    const plants = cases.find((c) => c.id === "plants");
    expect(plants?.expected).toEqual({
      requiredWarningKeywords: ["plant"],
      hazardExpected: true,
      disassemblyExpected: false,
    });
    const bookshelf = cases.find((c) => c.id === "bookshelf-disassembly");
    expect(bookshelf?.expected.disassemblyExpected).toBe(true);
  });

  it("returns an empty array, not a thrown error, when the task directory does not exist", () => {
    const emptyRoot = join(here, "..", "corpus-private"); // gitignored, absent in a fresh checkout
    expect(loadPackingGuidanceCorpusCases(emptyRoot, "packing_guidance")).toEqual([]);
  });

  it("returns an empty array for a corpus root that doesn't exist at all", () => {
    expect(loadPackingGuidanceCorpusCases(join(here, "no-such-root"), "packing_guidance")).toEqual(
      [],
    );
  });
});

it("checks each written answer against its own rubric before any retry can consume the next case", () => {
  for (const { id, input, expected } of loadPackingGuidanceCorpusCases<PackingGuidanceExpected>(
    corpusRoot,
    "packing_guidance",
  )) {
    const script = readFileSync(join(corpusRoot, "packing_guidance", id, "script.json"), "utf8");
    const result = validate<PackingGuidanceOutput>("PackingGuidanceOutput", JSON.parse(script));
    expect(result.valid, id).toBe(true);
    if (!result.valid) throw new Error(id);
    expect(packingGuidance.verify?.(result.data, input), id).toEqual([]);
    const scores = scorePackingGuidance(result.data, expected);
    for (const [metric, value] of Object.entries(scores)) expect(value, `${id} ${metric}`).toBe(1);
    expect(input.item.disassemblyNotes).toBeNull();
    expect(input.item.photo).toBeNull();
  }
});
