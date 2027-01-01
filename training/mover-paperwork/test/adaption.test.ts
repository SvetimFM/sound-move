import { chmodSync, mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { type Account, bill, call, LIMITS, mayCost, spent } from "../src/adaption";

const KEY = "made-up-key-0123456789";
function account(mode = 0o600): Account {
  const folder = mkdtempSync(join(tmpdir(), "adaption-"));
  const keyFile = join(folder, "key");
  writeFileSync(keyFile, `${KEY}\n`);
  chmodSync(keyFile, mode);
  return { keyFile, folder };
}

describe("money", () => {
  it("is refused over the cap, under the floor, or when nobody knows the price", () => {
    expect(() => mayCost(5, { balance: 900, spent: 0 })).not.toThrow();
    expect(() => mayCost(5, { balance: 900, spent: LIMITS.spend - 4 })).toThrow(/of 200/);
    expect(() => mayCost(5, { balance: LIMITS.floor + 4, spent: 0 })).toThrow(/under 600/);
    expect(() => mayCost(Number.NaN, { balance: 900, spent: 0 })).toThrow(/Nobody knows/);
  });
  it("is added up from the ledger", () => {
    const mine = account();
    expect(spent(mine)).toBe(0);
    bill(mine, { what: "a", credits: 5, id: "1" });
    bill(mine, { what: "b", credits: 1.5, id: "2" });
    expect(spent(mine)).toBe(6.5);
  });
});

describe("the key", () => {
  it("never shows up in an error, from the service or from the network", async () => {
    const refused = async () => new Response(`bad key ${KEY}`, { status: 401 });
    const broken = async () => {
      throw new Error(`can't reach it with ${KEY}`);
    };
    for (const send of [refused, broken] as (typeof fetch)[]) {
      const said = await call(account(), "GET", "/x", { send }).then(
        () => "",
        (error: Error) => error.message,
      );
      expect(said).toContain("[key]");
      expect(said).not.toContain(KEY);
    }
  });
  it("isn't read from a file that others can read", async () => {
    await expect(call(account(0o644), "GET", "/x")).rejects.toThrow(/Others can read/);
  });
});
