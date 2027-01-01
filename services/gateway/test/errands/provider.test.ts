/** The other side of the steps, and the proof that there is no way to it but the gate. */
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { FmcsaUpstreamError } from "@homer/fmcsa";
import { afterEach, describe, expect, it } from "vitest";
import { ASSETS_DIR } from "../../src/errands/assets";
import { createGate } from "../../src/errands/gate";
import { PRACTICE_USDOT, practiceRecord } from "../../src/errands/practice";
import { type Provider, startProvider } from "../../src/errands/provider";
import { TOOLS } from "../../src/errands/rules";
import { scriptedExec, yes } from "./support";

const REAL = "88000001";
let provider: Provider;
const lookedUp: string[] = [];
async function start(fails = false): Promise<Provider> {
  lookedUp.length = 0;
  provider = await startProvider({
    registry: {
      record: async (usdot) => {
        lookedUp.push(usdot);
        if (fails) throw new FmcsaUpstreamError("down", true);
        return { ...practiceRecord(0), usdot, phone: "3605550123" };
      },
    },
  });
  return provider;
}
afterEach(() => provider.close());

const PATHS = ["/registrations/lookup", "/yes", "/questions", "/payments", "/details"];
async function call(path: string, body: unknown, secret: string | null = provider.secret) {
  const response = await fetch(provider.url + path, {
    method: "POST",
    headers: secret === null ? {} : { "x-homer-boot": secret },
    body: JSON.stringify(body),
  });
  return { status: response.status, body: await response.json() };
}
const step = (id: string, more = {}) => ({
  check_id: id,
  usdot: PRACTICE_USDOT,
  practice: true,
  to: `${PRACTICE_USDOT} tel 4255550199`,
  deliver: "send",
  cents: 30_000,
  ...more,
});

describe("no step without the gate", () => {
  it("answers nobody without this boot's secret, and does nothing for them", async () => {
    await start();
    const check = provider.open({ practice: true, approvedCents: 30_000 });
    for (const path of PATHS) {
      for (const secret of [null, "", "x".repeat(64), provider.secret.slice(1)]) {
        expect((await call(path, step(check.id, { yes_id: check.yesId }), secret)).status).toBe(
          403,
        );
      }
    }
    expect(check.arrived).toEqual([]);
    expect(check.sent).toEqual([]);
  });

  it("does nothing when a program says yes and never comes with the step", async () => {
    await start();
    const check = provider.open({ practice: true, approvedCents: null });
    const { exec } = scriptedExec(yes({ status: "delivered" }));
    const gate = createGate({
      shippedDir: ASSETS_DIR,
      workDir: ASSETS_DIR,
      exec,
      secret: provider.secret,
    });
    await gate.act(TOOLS.details, { check_id: check.id, to: "x" });
    expect(check.arrived).toEqual([]);
    expect(check.sent).toEqual([]);
  });

  it("listens on this machine only, and has a new secret every time", async () => {
    await start();
    const { url, secret } = provider;
    expect(new URL(url).hostname).toBe("127.0.0.1");
    expect(secret).toMatch(/^[0-9a-f]{64}$/);
    await provider.close();
    await start();
    expect(provider.secret).not.toBe(secret);
  });

  it("only the start of the gateway knows the address and the secret", () => {
    const dir = join(ASSETS_DIR, "src", "errands");
    const using = (pattern: RegExp): string[] =>
      readdirSync(dir)
        .filter((name) => pattern.test(readFileSync(join(dir, name), "utf8")))
        .sort();
    expect(using(/provider\.(?:url|secret)\b/)).toEqual(["boot.ts"]);
    expect(using(/startProvider\(/)).toEqual(["boot.ts", "provider.ts"]);
    // Nothing here reaches the network by itself. packages/fmcsa and packages/ai do, elsewhere.
    expect(using(/\bfetch\(|\brequest\(|node:https|createConnection/)).toEqual([]);
    expect(using(/node:child_process/)).toEqual(["exec.ts"]);
  });

  it("knows a check only while it runs", async () => {
    await start();
    const check = provider.open({ practice: true, approvedCents: null });
    expect((await call("/questions", step(check.id))).status).toBe(200);
    check.close();
    expect((await call("/questions", step(check.id))).status).toBe(403);
    expect((await call("/questions", step("somebody-else"))).status).toBe(403);
  });
});

describe("a real mover is never sent or paid anything, whatever a rule says", () => {
  it("only looks up and drafts when it isn't practice", async () => {
    await start();
    const check = provider.open({ practice: false, approvedCents: null });
    // Every step, said to be practice or not, to the real mover or the made-up one.
    for (const usdot of [REAL, PRACTICE_USDOT]) {
      for (const practice of [true, false]) {
        const body = step(check.id, { usdot, practice, yes_id: check.yesId });
        for (const path of ["/yes", "/questions", "/payments", "/details"]) {
          expect((await call(path, body)).status).toBe(403);
        }
      }
    }
    expect(check.sent).toEqual([]);
    const draft = step(check.id, { usdot: REAL, practice: false, deliver: "draft" });
    expect((await call("/questions", draft)).body).toEqual({ status: "drafted" });
    expect(check.sent).toEqual([]);
  });

  it("holds a practice deposit without moving any money, and says so", async () => {
    await start();
    const check = provider.open({ practice: true, approvedCents: 30_000 });
    expect((await call("/payments", step(check.id))).body).toEqual({
      status: "held",
      practice: true,
      note: "Practice. No money moved.",
    });
  });

  it("takes an approval only for the amount the app sent with this check", async () => {
    await start();
    const check = provider.open({ practice: true, approvedCents: 30_000 });
    const give = (more: object) => call("/yes", step(check.id, { yes_id: check.yesId, ...more }));
    expect((await give({ cents: 30_001 })).status).toBe(403);
    expect((await give({ yes_id: "made-up" })).status).toBe(403);
    expect((await give({ usdot: REAL })).status).toBe(403);
    expect((await give({})).body).toEqual({ yes_id: check.yesId });
  });
});

describe("looking a mover up", () => {
  it("never asks FMCSA about the made-up number, in practice or outside it", async () => {
    await start();
    const practice = provider.open({ practice: true, approvedCents: null });
    const real = provider.open({ practice: false, approvedCents: null });
    const found = await call("/registrations/lookup", step(practice.id));
    expect(found.body).toMatchObject({
      status: "found",
      standing: "99000001 active, household goods",
      contact: "99000001 tel 4255550199",
    });
    const nobody = await call("/registrations/lookup", step(real.id, { practice: false }));
    expect(nobody.body).toMatchObject({ status: "not_found", contact: null, record: null });
    expect(lookedUp).toEqual([]);
  });

  it("asks about a real one by its plain number, and not at all from practice", async () => {
    await start();
    const practice = provider.open({ practice: true, approvedCents: null });
    const real = provider.open({ practice: false, approvedCents: null });
    const usdot = "00076235";
    expect((await call("/registrations/lookup", step(practice.id, { usdot }))).status).toBe(403);
    await call("/registrations/lookup", step(real.id, { usdot, practice: false }));
    expect(lookedUp).toEqual(["76235"]);
  });

  it("gives out no code when FMCSA didn't answer, so nothing can follow", async () => {
    await start(true);
    const real = provider.open({ practice: false, approvedCents: null });
    const answer = await call(
      "/registrations/lookup",
      step(real.id, { usdot: REAL, practice: false }),
    );
    expect(answer.body).toEqual({ status: "unavailable" });
  });
});
