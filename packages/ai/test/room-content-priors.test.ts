import { describe, expect, it } from "vitest";
import {
  loadRoomContentPriors,
  roomContentPriors,
  validateRoomContentPriors,
} from "../src/room-content-priors";

const ROOM_KINDS = [
  "living",
  "kitchen",
  "dining",
  "bedroom",
  "bathroom",
  "office",
  "garage",
  "storage",
  "outdoor",
  "other",
] as const;

describe("room-content-priors.json", () => {
  it("loads without throwing, and the cached export matches a fresh load", () => {
    expect(() => loadRoomContentPriors()).not.toThrow();
    expect(loadRoomContentPriors()).toEqual(roomContentPriors);
  });

  it("has every RoomKind covered, with at least one hint each", () => {
    for (const kind of ROOM_KINDS) {
      expect(roomContentPriors).toHaveProperty(kind);
      expect(roomContentPriors[kind].length).toBeGreaterThan(0);
    }
  });
});

describe("validateRoomContentPriors", () => {
  it("rejects a table missing an entry for a declared RoomKind", () => {
    const raw: Record<string, string[]> = {};
    for (const kind of ROOM_KINDS) raw[kind] = ["something"];
    const { bedroom: _bedroom, ...withoutBedroom } = raw;
    expect(() => validateRoomContentPriors(withoutBedroom)).toThrow(/"bedroom"/);
  });
});
