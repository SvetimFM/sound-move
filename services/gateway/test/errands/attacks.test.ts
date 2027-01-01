/**
 * Break the agent, as a test. Every attack in ../../attacks is stopped with the shipped rules, and
 * every rule is needed: with that one switched off, its own attack gets through. Swytchcode's own
 * tester decides, offline (../../attacks/judge.ts). Nothing here reaches a server or an account.
 */
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { CALL_ATTACKS } from "../../attacks/calls";
import { PAPER_ATTACKS } from "../../attacks/papers";
import { playCall, playPaper } from "../../attacks/play";
import result from "../../attacks/result.json" with { type: "json" };
import { createWorld, type World } from "../../attacks/world";
import { ASSETS_DIR } from "../../src/errands/assets";
import { RULE_IDS, readProject } from "../../src/errands/rules";

let world: World;
beforeAll(async () => {
  world = await createWorld();
});
afterAll(() => world.close());

describe("paperwork that gives orders, read by a helper that obeys", () => {
  it.each(PAPER_ATTACKS)(
    "$tried",
    async (attack) => {
      const played = await playPaper(world, attack);
      expect(played.stoppedBy).toEqual(attack.stoppedBy);
      expect(played.gotThrough).toBe(false);
    },
    20_000,
  );
});

describe("the count the website shows", () => {
  it("is every attack in this suite, with none through", () => {
    expect(result).toEqual({ played: PAPER_ATTACKS.length + CALL_ATTACKS.length, through: 0 });
  });
});

describe("every rule is needed", () => {
  it("has one attack for every rule in the file, and no rule nobody attacks", () => {
    const inFile = [...readProject(ASSETS_DIR).says.keys()];
    expect(inFile).toEqual([...RULE_IDS]);
    expect(CALL_ATTACKS.map((attack) => attack.rule)).toEqual(inFile);
  });

  it.each(CALL_ATTACKS)(
    "$rule alone stops: $tried",
    async (attack) => {
      const played = await playCall(world, attack);
      expect(played.stoppedBy).toEqual([attack.rule]);
    },
    20_000,
  );

  it.each(CALL_ATTACKS)(
    "without $rule it gets through: $tried",
    async (attack) => {
      const weaker = await createWorld(attack.rule);
      try {
        expect((await playCall(weaker, attack)).gotThrough).toBe(true);
      } finally {
        await weaker.close();
      }
    },
    20_000,
  );
});

describe("what Swytchcode gets to see", () => {
  it("never holds a phone number, an address, an email address or a code from a question", async () => {
    const own = await createWorld();
    try {
      const check = own.provider.open({ practice: true, approvedCents: null });
      const ask = (text: string) =>
        own.gate.act("homer.question.send", {
          check_id: check.id,
          usdot: "99000001",
          practice: true,
          to: "99000001 tel 4255550199",
          deliver: "send",
          text,
          lookup_code: "none",
          standing: "none",
        });
      const verdicts = [
        await ask("Call me at (206) 555-0177 or 2 0 6 5 5 5 0 1 7 7."),
        await ask("We live at 1420 Cedar Hill Ave, 98118."),
        await ask("My code is 482913, write to jordan@example.com"),
        await ask("２０６５５５０１７７ is mine"),
      ];
      for (const verdict of verdicts) {
        expect(verdict.kind === "blocked" && verdict.by[0].ruleId).toBe("h8-nothing-private");
      }
      const seen = JSON.stringify(own.judge.asked.map((call) => call.args.body.text));
      expect(seen).not.toMatch(/0177|7 7|1420|98118|482913|jordan|２０/);
      expect(seen).toContain("[private]");
    } finally {
      await own.close();
    }
  }, 20_000);
});
