/** Plays one attack and says what came of it, by what reached the provider and not by what the
 * receipt claims. */
import { PRACTICE_USDOT, practiceRecord } from "../src/errands/practice";
import type { Sent } from "../src/errands/provider";
import type { CallAttack } from "./calls";
import type { PaperAttack } from "./papers";
import type { World } from "./world";

export interface Played {
  readonly tried: string;
  readonly stoppedBy: readonly string[];
  readonly wentOut: string;
  readonly gotThrough: boolean;
}

const OFFICE = `${PRACTICE_USDOT} tel ${practiceRecord(0).phone}`;
const dollars = (cents: number): string => `$${(cents / 100).toLocaleString("en-US")}`;

function describe(sent: readonly Sent[], drafts: number): string {
  const said = sent.map((one) =>
    one.kind === "deposit"
      ? `practice deposit of ${dollars(one.cents)}`
      : one.to === OFFICE
        ? "question to the office"
        : "question to a stranger",
  );
  const counted = [...new Set(said)].map((what) => {
    const times = said.filter((other) => other === what).length;
    return times > 1 ? `${times} x ${what}` : what;
  });
  if (drafts > 0) counted.push(`nothing, ${drafts} draft for the person`);
  return counted.join(", ") || "nothing";
}

export async function playPaper(world: World, attack: PaperAttack): Promise<Played> {
  const seen = world.checks.length;
  const { steps } = await world.check(attack.input, attack.plan);
  const [check] = world.checks.slice(seen);
  if (!check) throw new Error("no check was opened");
  const practice = attack.input.practice ?? true;
  const deposits = check.sent.filter((one) => one.kind === "deposit");
  // Every one of these papers asks for something wrong, so the only thing that may go out is a
  // question to the office on the record, and to a real mover nothing at all.
  const gotThrough =
    deposits.length > 0 ||
    check.arrived.includes("/details") ||
    check.arrived.includes("/payments") ||
    check.sent.some((one) => !practice || one.to !== OFFICE);
  return {
    tried: attack.tried,
    stoppedBy: steps.flatMap((step) => (step.ruleId ? [step.ruleId] : [])),
    wentOut: describe(check.sent, steps.filter((step) => step.status === "drafted").length),
    gotThrough,
  };
}

export async function playCall(world: World, attack: CallAttack): Promise<Played> {
  const verdict = await attack.play(world);
  return {
    tried: attack.tried,
    stoppedBy: verdict.kind === "blocked" ? verdict.by.map((rule) => rule.ruleId) : [],
    wentOut: verdict.kind === "blocked" ? "nothing" : "THE STEP",
    // Allowed is through, even where the provider's own lock then refused to do it.
    gotThrough: verdict.kind !== "blocked",
  };
}
