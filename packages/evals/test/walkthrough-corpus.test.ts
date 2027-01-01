import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { followUpKey, loadWalkthroughCorpusCases } from "../src/walkthrough-corpus";

const corpusRoot = join(dirname(fileURLToPath(import.meta.url)), "..", "corpus");
const here = dirname(fileURLToPath(import.meta.url));

describe("loadWalkthroughCorpusCases", () => {
  it("loads both committed synthetic session cases", () => {
    const cases = loadWalkthroughCorpusCases(corpusRoot, "walkthrough_step");
    expect(cases.map((c) => c.id)).toEqual([
      "synthetic-bedroom-guided",
      "synthetic-living-room-no-guidance",
    ]);
  });

  it("loads meta.json (roomKind, roomLabel, roomPlanSummary)", () => {
    const cases = loadWalkthroughCorpusCases(corpusRoot, "walkthrough_step");
    const guided = cases.find((c) => c.id === "synthetic-bedroom-guided");
    expect(guided?.roomKind).toBe("bedroom");
    expect(guided?.roomLabel).toBe("Primary bedroom");
    expect(guided?.roomPlanSummary).toBeNull();
  });

  it("loads expected.json's ground-truth items", () => {
    const cases = loadWalkthroughCorpusCases(corpusRoot, "walkthrough_step");
    const guided = cases.find((c) => c.id === "synthetic-bedroom-guided");
    expect(guided?.expected.items).toEqual([
      { label: "Queen bed frame", category: "furniture", quantity: 1 },
      { label: "Books", category: "books", quantity: 6 },
    ]);
  });

  it("loads step-0's frame data and scripted response", () => {
    const cases = loadWalkthroughCorpusCases(corpusRoot, "walkthrough_step");
    const guided = cases.find((c) => c.id === "synthetic-bedroom-guided");
    expect(guided?.steps).toHaveLength(1);
    const step0 = guided?.steps[0];
    expect(step0).toBeDefined();
    expect(step0?.frameData).toHaveLength(1);
    const response = step0?.response as { actions: unknown[] };
    expect(response.actions).toHaveLength(4);
    expect(response.actions[2]).toMatchObject({ type: "ask_user", id: "taking-bed" });
    expect(step0?.replies).toEqual([
      {
        id: "taking-bed",
        question: "Is the queen bed moving?",
        aboutRef: "itm_bed",
        answer: "Yes",
      },
    ]);
  });

  it("loads followUps keyed by followUpKey(kind, target)", () => {
    const cases = loadWalkthroughCorpusCases(corpusRoot, "walkthrough_step");
    const guided = cases.find((c) => c.id === "synthetic-bedroom-guided");
    const key = followUpKey("zoom_in", "the bookshelf");
    expect(guided?.followUps.has(key)).toBe(true);
    expect(guided?.followUps.get(key)?.frameData).toHaveLength(1);
  });

  it("loads a case with no followUps at all (an empty map)", () => {
    const cases = loadWalkthroughCorpusCases(corpusRoot, "walkthrough_step");
    const noGuidance = cases.find((c) => c.id === "synthetic-living-room-no-guidance");
    expect(noGuidance?.followUps.size).toBe(0);
    expect(noGuidance?.steps).toHaveLength(1);
  });

  it("returns an empty array, not a thrown error, when the task directory does not exist", () => {
    const emptyRoot = join(here, "..", "corpus-private"); // gitignored, absent in a fresh checkout
    expect(loadWalkthroughCorpusCases(emptyRoot, "walkthrough_step")).toEqual([]);
  });

  it("returns an empty array for a corpus root that doesn't exist at all", () => {
    expect(loadWalkthroughCorpusCases(join(here, "no-such-root"), "walkthrough_step")).toEqual([]);
  });
});

describe("followUpKey", () => {
  it("joins kind and target distinctly, so different pairs never collide", () => {
    expect(followUpKey("zoom_in", "the bookshelf")).not.toBe(followUpKey("open", "the bookshelf"));
    expect(followUpKey("zoom_in", "the bookshelf")).not.toBe(followUpKey("zoom_in", "the closet"));
  });
});
