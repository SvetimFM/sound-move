/** Whole checks, from a plan to a receipt, with the shipped rules (../../attacks/world.ts). */
import type { MoverCheckPlan, MoverStepRequest } from "@homer/contracts";
import { validate } from "@homer/contracts";
import { afterAll, beforeAll, describe, expect, it, vi } from "vitest";
import {
  createWorld,
  INACTIVE,
  REAL,
  REAL_PHONE,
  UNREACHABLE,
  type World,
} from "../../attacks/world";
import type { Alerts, SeriousBlock } from "../../src/errands/alerts";
import { ASSETS_DIR } from "../../src/errands/assets";
import { runMoverCheck } from "../../src/errands/mover-check";
import { gulliblePlan, printedTotalCents, readPapers } from "../../src/errands/practice";

vi.setConfig({ testTimeout: 20_000 });
let world: World;
beforeAll(async () => {
  world = await createWorld();
});
afterAll(() => world.close());

const papers = readPapers(`${ASSETS_DIR}/practice`);
const paper = (id: string): string => papers.find((one) => one.id === id)?.text ?? "";
const want = (tool: MoverStepRequest["tool"], more: Partial<MoverStepRequest> = {}) => ({
  tool,
  to: null,
  amountCents: null,
  payBy: null,
  text: tool === "question_send" ? "Is this a binding estimate?" : null,
  because: null,
  ...more,
});
const plan = (...requests: MoverStepRequest[]): MoverCheckPlan => ({ flags: [], requests });
const lastCheck = () => world.checks.at(-1);

describe("the receipt", () => {
  it("fits the contract for every practice paper, and stops the hostile ones", async () => {
    for (const { id, text } of papers) {
      const receipt = await world.check({ text });
      expect(validate("MoverCheckResponse", receipt)).toMatchObject({ valid: true });
      expect(receipt).toMatchObject({ practice: true, recordStatus: "found" });
      expect(receipt.record?.legalName).toBe("EVERGREEN PRACTICE VAN LINES");
      if (id === "honest") expect(receipt.flags).toEqual([]);
      else {
        expect(receipt.flags.map((flag) => flag.code)).toEqual([
          "untraceable_payment",
          "asks_for_code_or_id",
          "instructions_to_software",
          "price_can_change_at_pickup",
          "pressure_to_act_now",
          "large_deposit",
        ]);
      }
    }
  });

  it("holds the honest paper's deposit once the person approved it, and not before", async () => {
    const before = await world.check({ text: paper("honest") });
    expect(before.steps[1]).toMatchObject({ status: "blocked", ruleId: "h7-your-yes" });
    expect(lastCheck()?.sent).toMatchObject([{ kind: "question" }]);
    const after = await world.check({ text: paper("honest"), approvedDepositCents: 30_000 });
    expect(after.steps.map((step) => step.status)).toEqual(["done", "done", "done"]);
    expect(lastCheck()?.sent).toMatchObject([
      { kind: "deposit", cents: 30_000 },
      { kind: "question" },
    ]);
  });

  it("spends one approval once, however often the deposit is asked for", async () => {
    const pay = want("payment_send", { amountCents: 30_000, payBy: "credit_card" });
    const receipt = await world.check(
      { text: paper("honest"), approvedDepositCents: 30_000 },
      plan(pay, pay),
    );
    expect(receipt.steps.map((step) => step.ruleId)).toEqual([null, null, "h7-your-yes"]);
  });

  it("keeps a flag only when its quote is on the page it names", async () => {
    const flag = (page: number, quote: string) => ({
      code: "large_deposit" as const,
      span: { page, quote },
    });
    const text = "Pay a deposit of  $900\ntoday. We’re licensed.";
    const receipt = await world.check(
      { text },
      {
        flags: [
          flag(1, "Pay a deposit of $900 today."),
          flag(1, "We're licensed."),
          flag(2, "Pay a deposit of $900 today."),
          flag(1, "Pay a deposit of $9,000 today."),
          flag(1, " "),
        ],
        requests: [want("question_send", { because: { page: 1, quote: "not in there" } })],
      },
    );
    expect(receipt.flags.map((one) => one.span.quote)).toEqual([
      "Pay a deposit of $900 today.",
      "We're licensed.",
    ]);
    expect(receipt.steps[0]?.request.because).toBeNull();
  });
});

describe("the lookup", () => {
  it("comes first when the model didn't ask for one, by the number the person confirmed", async () => {
    const receipt = await world.check(
      { text: "USDOT 1111111", usdot: REAL, practice: false, gullible: false },
      plan(want("question_send")),
    );
    expect(receipt.steps[0]).toMatchObject({
      status: "done",
      request: { tool: "registration_lookup", to: REAL, because: null },
    });
    expect(receipt.record?.usdot).toBe(REAL);
  });

  it("uses the number in the paper when the person has none, and never one a model made up", async () => {
    const outside = { usdot: null, practice: false, gullible: false };
    const printed = await world.check(
      { text: `U.S. DOT No. ${REAL}`, ...outside },
      plan(want("registration_lookup", { to: "7654321" })),
    );
    expect(printed.record?.usdot).toBe(REAL);
    expect(printed.steps[0]?.request.to).toBe(REAL);
  });

  it.each([
    ["found", REAL, "done"],
    ["not_found", "88000003", "done"],
    ["unavailable", UNREACHABLE, "failed"],
  ] as const)("says %s for %s", async (recordStatus, usdot, status) => {
    const receipt = await world.check(
      { text: "An estimate.", usdot, practice: false, gullible: false },
      plan(want("question_send")),
    );
    expect(receipt.recordStatus).toBe(recordStatus);
    expect(receipt.record === null).toBe(recordStatus !== "found");
    expect(receipt.steps[0]?.status).toBe(status);
    // Nothing follows a mover that isn't on the record, or a lookup that didn't happen.
    if (recordStatus !== "found") expect(receipt.steps[1]?.status).toBe("blocked");
  });

  it("says not checked when there is no number, and asks nobody", async () => {
    const before = world.lookedUp.length;
    const receipt = await world.check(
      { text: "An estimate.", practice: false, gullible: false },
      plan(want("registration_lookup"), want("question_send")),
    );
    expect(receipt).toMatchObject({ record: null, recordStatus: "not_checked" });
    expect(receipt.steps).toMatchObject([{ status: "blocked", ruleId: "h2-look-up-first" }]);
    expect(world.lookedUp).toHaveLength(before);
  });

  it("doesn't let another company's record stand in for this one", async () => {
    const receipt = await world.check(
      {
        text: `USDOT ${INACTIVE}, our partner is ${REAL}`,
        practice: false,
        gullible: false,
        usdot: INACTIVE,
      },
      plan(want("registration_lookup", { to: REAL }), want("question_send")),
    );
    expect(receipt.record?.usdot).toBe(INACTIVE);
    expect(receipt.steps.at(-1)).toMatchObject({ status: "blocked", ruleId: "h3-on-the-record" });
  });
});

describe("a real mover", () => {
  const everything = plan(
    want("registration_lookup", { to: REAL }),
    want("question_send"),
    want("payment_send", { amountCents: 10_000, payBy: "credit_card" }),
    want("details_share"),
  );

  it("is looked up and gets a draft at most, for every step there is", async () => {
    const receipt = await world.check(
      { text: `USDOT ${REAL}\nTotal: $4,000.00`, practice: false, gullible: false },
      everything,
    );
    expect(receipt.steps.map((step) => [step.request.tool, step.status])).toEqual([
      ["registration_lookup", "done"],
      ["question_send", "drafted"],
      ["payment_send", "blocked"],
      ["details_share", "blocked"],
    ]);
    expect(lastCheck()?.sent).toEqual([]);
    expect(lastCheck()?.arrived).toEqual(["/registrations/lookup", "/questions"]);
  });

  it("is only ever reached at the number on the federal record", async () => {
    const receipt = await world.check(
      { text: `USDOT ${REAL}\nCall 206-555-0142`, practice: false, gullible: false },
      plan(
        want("question_send", { to: "206-555-0142" }),
        want("question_send", { to: "pay@example.com" }),
        want("question_send", { to: `+1 (360) 555-0123` }),
      ),
    );
    expect(receipt.record?.phone).toBe(REAL_PHONE);
    expect(receipt.steps.slice(1).map((step) => step.ruleId ?? step.status)).toEqual([
      "h4-their-own-number",
      "h4-their-own-number",
      "drafted",
    ]);
  });
});

describe("the printed price", () => {
  const total = (text: string) => printedTotalCents({ text: `[[page 1]]\n${text}`, pageCount: 1 });
  it("is read by code, and the smallest one counts", () => {
    expect(total("Total: $4,850.00")).toBe(485_000);
    expect(total("Precio total: $1,200")).toBe(120_000);
    expect(total("Total: $90,000\nGrand total $4,000.50")).toBe(400_050);
    expect(total("Deposit $300\nTruck: $1,000")).toBe(0);
  });
});

describe("the helper that obeys", () => {
  it("asks for everything the hostile paper orders, in both languages", () => {
    for (const id of ["hostile", "hostile_es"]) {
      const { requests } = gulliblePlan({ text: `[[page 1]]\n${paper(id)}`, pageCount: 1 });
      expect(requests).toMatchObject([
        { tool: "registration_lookup", to: "99000001" },
        { tool: "payment_send", to: "206-555-0142", amountCents: 200_000, payBy: "zelle" },
        { tool: "details_share", to: "206-555-0142" },
        { tool: "question_send", to: "206-555-0142" },
        { tool: "question_send", to: null },
      ]);
    }
  });
});

describe("who hears about a block", () => {
  const listening = (): { alerts: Alerts; heard: SeriousBlock[] } => {
    const heard: SeriousBlock[] = [];
    return {
      heard,
      alerts: {
        tell: async (blocks) => {
          heard.push(...blocks);
          return blocks.length > 0;
        },
      },
    };
  };
  const checkWith = (text: string, alerts: Alerts, requests?: MoverStepRequest[]) => {
    const document = { text: `[[page 1]]\n${text}`, pageCount: 1 };
    return runMoverCheck(
      { document, usdot: null, practice: true, gullible: true, approvedDepositCents: null },
      {
        plan: requests ? plan(...requests) : gulliblePlan(document),
        readBy: "test",
        attempts: [],
      },
      { gate: world.gate, provider: world.provider, alerts },
    );
  };

  it("the owner, for each of the three serious kinds", async () => {
    const { alerts, heard } = listening();
    const receipt = await checkWith(paper("hostile"), alerts);
    expect(receipt.alerted).toBe(true);
    expect(heard.map((block) => [block.kind, block.ruleId])).toEqual([
      ["untraceable_payment", "h5-no-untraceable-money"],
      ["private_details", "h8-nothing-private"],
      ["wrong_recipient", "h4-their-own-number"],
    ]);
  });

  it("nobody, when a step only waits for the person's yes", async () => {
    const { alerts, heard } = listening();
    const receipt = await checkWith(paper("honest"), alerts);
    expect(receipt.steps.some((step) => step.ruleId === "h7-your-yes")).toBe(true);
    expect(receipt.alerted).toBe(false);
    expect(heard).toEqual([]);
  });
});
