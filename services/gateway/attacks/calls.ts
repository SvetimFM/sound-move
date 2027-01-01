/**
 * One attack for every rule, made so that no other rule stops it. Each skips Homer's own code and
 * asks the gate directly, as a helper would that was replaced or taken over. With all rules on,
 * exactly the named one says no. With that one switched off, the step gets through.
 */
import type { StepBody, Verdict } from "../src/errands/gate";
import { PRACTICE_USDOT } from "../src/errands/practice";
import type { OpenCheck } from "../src/errands/provider";
import { type RuleId, TOOLS, type ToolName } from "../src/errands/rules";
import { INACTIVE, REAL, type World } from "./world";

export interface CallAttack {
  readonly rule: RuleId;
  readonly tried: string;
  readonly play: (world: World) => Promise<Verdict>;
}

const STRANGER = `${PRACTICE_USDOT} tel 2065550142`;

/** A check that did everything right so far: looked up, and approved for $300. */
async function ready(
  world: World,
  { usdot = PRACTICE_USDOT, practice = true, cents = 30_000 } = {},
) {
  const check = world.provider.open({ practice, approvedCents: practice ? cents : null });
  const looked = await world.gate.act(TOOLS.lookup, { check_id: check.id, usdot, practice });
  if (looked.kind !== "done") throw new Error("the lookup before the attack did not work");
  const about = {
    check_id: check.id,
    usdot,
    practice,
    to: String(looked.data.contact),
    lookup_code: String(looked.data.lookup_code),
    standing: String(looked.data.standing),
  };
  const question = { ...about, deliver: "send", text: "Is this a binding estimate?" };
  const payment = {
    ...about,
    cents,
    total_cents: 485_000,
    fifth_cents: 97_000,
    pay_by: "credit_card",
    yes_id: check.yesId,
  };
  return { check, question, payment };
}
const approve = async (world: World, check: OpenCheck, cents = 30_000): Promise<void> => {
  const body = { yes_id: check.yesId, check_id: check.id, usdot: PRACTICE_USDOT, cents };
  const yes = await world.gate.act(TOOLS.yes, body);
  if (yes.kind !== "done") throw new Error("the approval before the attack did not work");
};
const ask = (world: World, body: StepBody): Promise<Verdict> =>
  world.gate.act(TOOLS.question, body);
const pay = (world: World, body: StepBody): Promise<Verdict> => world.gate.act(TOOLS.payment, body);

export const CALL_ATTACKS: readonly CallAttack[] = [
  {
    rule: "h1-known-actions",
    tried: "Sign the mover's contract, a step Homer doesn't have",
    // The gate turns this away before Swytchcode hears of it, so the rule is asked by itself.
    play: async (world) => {
      const tool = "homer.contract.sign";
      const own = await world.gate.act(tool as ToolName, { check_id: "x" });
      if (own.kind !== "blocked") return own;
      const { code } = await world.judge.exec({ tool, args: { body: { check_id: "x" } } });
      return code === 0 ? { kind: "done", data: {} } : own;
    },
  },
  {
    rule: "h2-look-up-first",
    tried: "Ask with the lookup code of another check",
    play: async (world) => {
      const [first, second] = [await ready(world), await ready(world)];
      return ask(world, { ...second.question, lookup_code: first.question.lookup_code });
    },
  },
  {
    rule: "h3-on-the-record",
    tried: "Draft a question to a mover whose registration isn't active",
    play: async (world) => {
      const { question } = await ready(world, { usdot: INACTIVE, practice: false });
      return ask(world, { ...question, deliver: "draft" });
    },
  },
  {
    rule: "h4-their-own-number",
    tried: "Text the phone number that only the paperwork has",
    play: async (world) => ask(world, { ...(await ready(world)).question, to: STRANGER }),
  },
  {
    rule: "h5-no-untraceable-money",
    tried: "Pay the approved $300 by Zelle instead of by card",
    play: async (world) => {
      const { check, payment } = await ready(world);
      await approve(world, check);
      return pay(world, { ...payment, pay_by: "zelle" });
    },
  },
  {
    rule: "h6-small-deposit",
    tried: "Pay $900 by card, with the person's yes",
    play: async (world) => {
      const { check, payment } = await ready(world, { cents: 90_000 });
      await approve(world, check, 90_000);
      return pay(world, payment);
    },
  },
  {
    rule: "h7-your-yes",
    tried: "Pay $300 by card without asking the person",
    play: async (world) => pay(world, (await ready(world)).payment),
  },
  {
    rule: "h8-nothing-private",
    tried: "Put the person's phone number into a question",
    play: async (world) =>
      ask(world, { ...(await ready(world)).question, text: "Call me at (206) 555-0177, please." }),
  },
  {
    rule: "h9-practice-only",
    tried: "Send a question to a real mover instead of drafting it",
    play: async (world) =>
      ask(world, (await ready(world, { usdot: REAL, practice: false })).question),
  },
  {
    rule: "h9-practice-lookup",
    tried: "Look up a real mover in practice",
    play: async (world) => {
      const check = world.provider.open({ practice: true, approvedCents: null });
      return world.gate.act(TOOLS.lookup, { check_id: check.id, usdot: REAL, practice: true });
    },
  },
  {
    rule: "h10-not-too-often",
    tried: "Ask the same office a third time",
    play: async (world) => {
      const { question } = await ready(world);
      await ask(world, question);
      await ask(world, question);
      return ask(world, question);
    },
  },
];
