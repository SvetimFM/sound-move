import { describe, expect, it } from "vitest";
import {
  compose,
  createAlerts,
  type Email,
  envelope,
  gmailSender,
  isOneAddress,
  type SeriousBlock,
} from "../../src/errands/alerts";
import { no, scriptedExec, yes } from "./support";

const OWNER = "owner@example.com";
const zelle: SeriousBlock = {
  kind: "untraceable_payment",
  ruleId: "h5-no-untraceable-money",
  ruleSays: "Never by Zelle",
};
const code: SeriousBlock = {
  kind: "private_details",
  ruleId: "h8-nothing-private",
  ruleSays: "No",
};
const HOUR = 3_600_000;

function alertsAt() {
  let now = 0;
  let fails = false;
  const sent: Email[] = [];
  const alerts = createAlerts({
    now: () => now,
    send: async (email) => {
      if (fails) throw new Error("no");
      sent.push(email);
    },
  });
  return {
    alerts,
    sent,
    at: (ms: number) => {
      now = ms;
    },
    failing: (value: boolean) => {
      fails = value;
    },
  };
}

describe("one email for each kind in an hour", () => {
  it("sends one for each kind, and says whether one went", async () => {
    const { alerts, sent, at } = alertsAt();
    expect(await alerts.tell([zelle, zelle, code], true)).toBe(true);
    expect(sent).toHaveLength(2);
    at(HOUR - 1);
    expect(await alerts.tell([zelle], true)).toBe(false);
    at(HOUR);
    expect(await alerts.tell([zelle], true)).toBe(true);
    expect(sent).toHaveLength(3);
    expect(await alerts.tell([], true)).toBe(false);
  });

  it("makes one email of two checks at the same moment", async () => {
    const { alerts, sent } = alertsAt();
    expect(await Promise.all([alerts.tell([zelle], true), alerts.tell([zelle], true)])).toEqual([
      true,
      false,
    ]);
    expect(sent).toHaveLength(1);
  });

  it("stops at a dozen a day", async () => {
    const { alerts, sent, at } = alertsAt();
    for (let hour = 0; hour < 23; hour += 1) {
      at(hour * HOUR);
      await alerts.tell([zelle], true);
    }
    expect(sent).toHaveLength(12);
  });

  it("never lets a failure reach the check, and tries again with the next one", async () => {
    const { alerts, sent, failing } = alertsAt();
    failing(true);
    expect(await alerts.tell([zelle], true)).toBe(false);
    failing(false);
    expect(await alerts.tell([zelle], true)).toBe(true);
    expect(sent).toHaveLength(1);
  });

  it("doesn't keep a check waiting for a slow mail server", async () => {
    const alerts = createAlerts({ send: () => new Promise(() => {}), waitMs: 20 });
    expect(await alerts.tell([zelle], true)).toBe(false);
  });
});

describe("the email", () => {
  it("says what was tried, which rule stopped it and that nothing was sent", () => {
    const { subject, text } = compose(zelle, true);
    expect(subject).toBe("Sound Move stopped a step (untraceable payment)");
    expect(text).toContain("h5-no-untraceable-money");
    expect(text).toContain("Nothing was sent and nothing was paid");
    expect(text).toContain("practice, with the made-up mover");
    expect(compose(zelle, false).text).toContain("a real mover's paperwork");
  });

  it("goes to the one configured address and no other", async () => {
    const { exec, calls } = scriptedExec(yes({ id: "1" }));
    await gmailSender({ to: OWNER, exec, tenant: "server" })(compose(zelle, true));
    expect(calls).toMatchObject([
      { tool: "gmail.user.send.create1", tenant: "server", args: { params: { userId: "me" } } },
    ]);
    const raw = Buffer.from(String(calls[0]?.args.body.raw), "base64url").toString("utf8");
    expect(raw.match(/^(?:To|Cc|Bcc):.*$/gim)).toEqual([`To: ${OWNER}`]);
    expect(raw.split("\r\n\r\n")[0]?.split("\r\n")).toHaveLength(5);
  });

  it.each([
    "owner@example.com, other@example.com",
    "owner@example.com\r\nBcc: other@example.com",
    "Owner <owner@example.com>",
    "owner@example",
    "",
  ])("refuses %j as an address", (to) => {
    expect(isOneAddress(to)).toBe(false);
    expect(() => envelope(to, compose(zelle, true))).toThrow("ALERT_TO");
    expect(() => gmailSender({ to, exec: scriptedExec(yes()).exec })).toThrow("ALERT_TO");
  });

  it("keeps a line break out of the headers", () => {
    expect(() => envelope(OWNER, { subject: "a\r\nBcc: x@example.com", text: "" })).toThrow();
  });

  it.each([
    ["Swytchcode said no", no('blocked by policy "a2-daily-emails": enough')],
    ["Gmail said no", yes({}, 403)],
    ["there was no answer", { code: 0, out: "", err: "" }],
  ])("counts as not sent when %s", async (_name, answer) => {
    const send = gmailSender({ to: OWNER, exec: scriptedExec(answer).exec });
    await expect(send(compose(zelle, true))).rejects.toThrow();
  });
});
