import { FakeAdapter, joinPages } from "@homer/ai";
import type {
  ExtractRentalReservationResponse,
  RentalReservationExtraction,
} from "@homer/contracts";
import { validateFirstError } from "@homer/contracts";
import { describe, expect, it, vi } from "vitest";
import { createApp } from "../src/app";
import type { LogFields } from "../src/logger";

const token = "test-secret-for-gateway-booking-over-32-characters";
const endpoint = "/v1/tasks/extract_rental_reservation";
const input = {
  pageCount: 1,
  text: joinPages([
    "Vendor: PODS\nService: container\nPickup: 9134 Island Ave, Seattle WA 98102\nPickup city: Seattle\nCoverage: CPO declined\nPortal PIN: 0419\nTruck gate code: 7738\nTotal: $2,250.00",
  ]),
};
const correct: RentalReservationExtraction = {
  vendor: { value: "PODS", span: { page: 1, quote: "Vendor: PODS" } },
  kind: { value: "container", span: { page: 1, quote: "Service: container" } },
  equipment: null,
  fromCity: { value: "Seattle", span: { page: 1, quote: "Pickup city: Seattle" } },
  toCity: null,
  startWindow: null,
  endWindow: null,
  hours: null,
  workers: null,
  coverage: { value: "CPO declined", span: { page: 1, quote: "Coverage: CPO declined" } },
  total: {
    value: { amountCents: 225000, currency: "USD" },
    span: { page: 1, quote: "Total: $2,250.00" },
  },
};
function fixture(outputs: unknown[], cap = 20) {
  const adapter = new FakeAdapter({
    id: "fake",
    allowedPrivacy: ["S"],
    script: outputs.map((o) => ({ outputText: JSON.stringify(o) })),
  });
  const observed = vi.spyOn(adapter, "generate");
  const logs: LogFields[] = [];
  const app = createApp({
    version: "0",
    env: {
      adaptionApiKey: "test",
      anthropicApiKey: null,
      gatewayDevToken: [token],
      fmcsaWebKey: null,
      dailySpendCapUsd: cap,
      gatewayTokenSecret: null,
      gatewayAppAttestAllowDevelopment: false,
      gatewayAppId: "U7ZH28L48F.fm.svetim.homer",
    },
    logger: { log: (event) => logs.push(event) },
    runDeps: {
      adapters: { fake: adapter },
      router: { extract_rental_reservation: [{ adapter: "fake", model: "smoke-1" }] },
    },
  });
  return {
    logs,
    observed,
    post: (value: unknown, key = token) =>
      app.request(endpoint, {
        method: "POST",
        headers: { "Content-Type": "application/json", Authorization: `Bearer ${key}` },
        body: JSON.stringify(value),
      }),
  };
}
describe("reservation endpoint", () => {
  it("rejects bad auth, empty, invalid markers, private-only and long inputs before routing", async () => {
    const { observed, post } = fixture([correct]);
    expect((await post(input, "bad")).status).toBe(401);
    for (const bad of [
      {},
      { ...input, pageCount: 2 },
      { text: joinPages(["Pickup address: 100 Main St"]), pageCount: 1 },
      { text: joinPages(["rental".repeat(8000)]), pageCount: 1 },
    ]) {
      expect((await post(bad)).status).toBe(400);
    }
    expect(observed).not.toHaveBeenCalled();
  });
  it("inspects both attempts and the actual response, and logs only metadata", async () => {
    const { observed, post, logs } = fixture([{}, correct]);
    const result = await post(input);
    expect(result.status).toBe(200);
    const body = (await result.json()) as ExtractRentalReservationResponse;
    expect(validateFirstError("ExtractRentalReservationResponse", body).valid).toBe(true);
    expect(body.output).toEqual(correct);
    expect(observed).toHaveBeenCalledTimes(2);
    for (const [request] of observed.mock.calls) {
      expect(request.prompt).not.toMatch(/Island|9134|98102|0419|7738/);
      expect(request.prompt).toContain("Pickup city: Seattle");
    }
    expect(body.verification.spans.every((v) => v.verified)).toBe(true);
    expect(logs.at(-1)?.task).toBe("extract_rental_reservation");
    expect(JSON.stringify(logs)).not.toMatch(/PODS|Island|Seattle|CPO|\$2,250/);
  });
  it("withholds fabricated or unsupported facts even after a failed repair", async () => {
    const wrong = {
      ...correct,
      coverage: { value: "CPO", span: { page: 1, quote: "Coverage: CPO declined" } },
      fromCity: {
        value: "9134 Island Ave",
        span: { page: 1, quote: "Pickup: 9134 Island Ave, Seattle WA 98102" },
      },
    };
    const { post, observed } = fixture([wrong, wrong]);
    const result = await post(input);
    expect(result.status).toBe(200);
    const body = (await result.json()) as ExtractRentalReservationResponse;
    expect(body.attempts.at(-1)?.outcome).toBe("inconsistent");
    expect(body.output.coverage).toBeNull();
    expect(body.output.fromCity).toBeNull();
    expect(JSON.stringify(body)).not.toMatch(/Island|9134|98102/);
    expect(JSON.stringify(observed.mock.calls)).not.toContain("Island");
  });
  it("reserves the whole spend allowance before routing", async () => {
    const { observed, post } = fixture([correct], 0.02);
    expect((await post(input)).status).toBe(503);
    expect(observed).not.toHaveBeenCalled();
  });
});
