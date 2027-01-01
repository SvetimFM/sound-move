import { readFileSync } from "node:fs";
import { afterEach, describe, expect, it, vi } from "vitest";
import { EnvError, loadEnv } from "../src/env";

const LONG_TOKEN_A = "a".repeat(32);
const LONG_TOKEN_B = "b".repeat(40);
const LONG_SECRET_A = "s".repeat(32);
const LONG_SECRET_B = "t".repeat(40);

const validSource = {
  ADAPTION_API_KEY: "fake-adaption-key",
  GATEWAY_DEV_TOKEN: LONG_TOKEN_A,
};

describe("loadEnv", () => {
  describe("public setup examples", () => {
    function example(path: string, name: string): string {
      const data = readFileSync(new URL(path, import.meta.url), "utf8");
      const entry = data.split(/\r?\n/).find((line) => line.split("=")[0]?.trim() === name);
      const value = entry?.slice(entry.indexOf("=") + 1).trim();
      if (!value?.startsWith("replace-with-")) throw new Error(`Missing example for ${name}`);
      return value;
    }

    const root = "../../../.env.example";
    const samples = [
      example("../../../ios/Config/Secrets.example.xcconfig", "HOMER_GATEWAY_DEV_TOKEN"),
      example(root, "GATEWAY_DEV_TOKEN"),
      example(root, "GATEWAY_TOKEN_SECRET"),
    ];

    it("refuses the iPhone and server examples in any development token slot", () => {
      for (const sample of samples) {
        for (const list of [
          sample,
          ` ${sample} , ${LONG_TOKEN_B}`,
          `${LONG_TOKEN_B}, ${sample} `,
        ]) {
          expect(() => loadEnv({ ...validSource, GATEWAY_DEV_TOKEN: list })).toThrow(/placeholder/);
        }
      }
    });

    it("also refuses public examples as a gateway secret without reporting values", () => {
      for (const sample of samples) {
        for (const list of [
          sample,
          ` ${sample} , ${LONG_SECRET_B}`,
          `${LONG_SECRET_B}, ${sample} `,
        ]) {
          const read = () => loadEnv({ ...validSource, GATEWAY_TOKEN_SECRET: list });
          expect(read).toThrow(/placeholder/);
          expect(read).not.toThrow(sample);
          expect(read).not.toThrow(LONG_SECRET_B);
        }
      }
    });

    it("refuses the model key example before starting the gateway", () => {
      const sample = example(root, "ADAPTION_API_KEY");
      for (const name of ["ADAPTION_API_KEY", "ANTHROPIC_API_KEY"]) {
        const read = () => loadEnv({ ...validSource, [name]: `  ${sample}  ` });
        expect(read).toThrow(new RegExp(`${name}.*placeholder`));
        expect(read).not.toThrow(sample);
      }
    });

    it("leaves the optional public lookup off for example values", () => {
      for (const sample of samples) {
        expect(loadEnv({ ...validSource, FMCSA_WEB_KEY: `  ${sample}  ` }).fmcsaWebKey).toBeNull();
      }
    });
  });

  it("parses a complete environment", () => {
    expect(loadEnv(validSource)).toEqual({
      adaptionApiKey: validSource.ADAPTION_API_KEY,
      anthropicApiKey: null,
      gatewayDevToken: [LONG_TOKEN_A],
      fmcsaWebKey: null,
      dailySpendCapUsd: 25,
      gatewayTokenSecret: null,
      gatewayAppAttestAllowDevelopment: false,
      gatewayAppId: "U7ZH28L48F.fm.svetim.homer",
      errands: {
        token: null,
        program: null,
        mail: null,
        tryOrigins: [],
        tryDailyBudgetUsd: 2,
      },
    });
  });

  describe("model provider keys: one of the two", () => {
    const { ADAPTION_API_KEY: _omit, ...neither } = validSource;

    it.each([neither, { ...validSource, ADAPTION_API_KEY: "   " }])(
      "refuses to start with no usable key",
      (source) => {
        expect(() => loadEnv(source)).toThrow(EnvError);
        expect(() => loadEnv(source)).toThrow(/ADAPTION_API_KEY/);
      },
    );

    it("starts with Anthropic's key alone, and with both", () => {
      const only = loadEnv({ ...neither, ANTHROPIC_API_KEY: " fake-anthropic-key " });
      expect(only.adaptionApiKey).toBeNull();
      expect(only.anthropicApiKey).toBe("fake-anthropic-key");
      const both = loadEnv({ ...validSource, ANTHROPIC_API_KEY: "fake-anthropic-key" });
      expect(both.adaptionApiKey).toBe("fake-adaption-key");
      expect(both.anthropicApiKey).toBe("fake-anthropic-key");
    });

    it.each(["ADAPTION_API_KEY", "ANTHROPIC_API_KEY"])(
      "refuses a %s that couldn't be a header, without repeating it",
      (name) => {
        for (const value of ["two words", "line\nbreak", "smart\u2019quote"]) {
          const read = () => loadEnv({ ...validSource, [name]: value });
          expect(read).toThrow(new RegExp(name));
          expect(read).not.toThrow(value);
        }
      },
    );
  });

  describe("GATEWAY_DAILY_SPEND_CAP_USD (security review M2 remainder - spend cap)", () => {
    it("defaults to 25 when unset", () => {
      expect(loadEnv(validSource).dailySpendCapUsd).toBe(25);
    });

    it("defaults to 25 when set but blank", () => {
      expect(loadEnv({ ...validSource, GATEWAY_DAILY_SPEND_CAP_USD: "  " }).dailySpendCapUsd).toBe(
        25,
      );
    });

    it("honors an explicit override", () => {
      expect(loadEnv({ ...validSource, GATEWAY_DAILY_SPEND_CAP_USD: "50" }).dailySpendCapUsd).toBe(
        50,
      );
    });

    it("rejects a non-numeric value", () => {
      const env = { ...validSource, GATEWAY_DAILY_SPEND_CAP_USD: "not-a-number" };
      expect(() => loadEnv(env)).toThrow(EnvError);
      expect(() => loadEnv(env)).toThrow(/GATEWAY_DAILY_SPEND_CAP_USD/);
    });

    it("rejects zero and negative values", () => {
      expect(() => loadEnv({ ...validSource, GATEWAY_DAILY_SPEND_CAP_USD: "0" })).toThrow(EnvError);
      expect(() => loadEnv({ ...validSource, GATEWAY_DAILY_SPEND_CAP_USD: "-5" })).toThrow(
        EnvError,
      );
    });
  });

  describe("ANTHROPIC_CUSTOM_HEADERS (security review N4)", () => {
    it("refuses to start when ANTHROPIC_CUSTOM_HEADERS is set", () => {
      const env = { ...validSource, ANTHROPIC_CUSTOM_HEADERS: "X-Foo: bar" };
      expect(() => loadEnv(env)).toThrow(EnvError);
      expect(() => loadEnv(env)).toThrow(/ANTHROPIC_CUSTOM_HEADERS/);
    });

    it("starts normally when ANTHROPIC_CUSTOM_HEADERS is unset", () => {
      expect(() => loadEnv(validSource)).not.toThrow();
    });

    it("starts normally when ANTHROPIC_CUSTOM_HEADERS is set but blank", () => {
      expect(() => loadEnv({ ...validSource, ANTHROPIC_CUSTOM_HEADERS: "   " })).not.toThrow();
    });
  });

  describe("GATEWAY_DEV_TOKEN (security review L1: optional)", () => {
    it("is null, not an error, when GATEWAY_DEV_TOKEN is unset", () => {
      const { GATEWAY_DEV_TOKEN: _omit, ...rest } = validSource;
      expect(loadEnv(rest).gatewayDevToken).toBeNull();
    });

    it("is null when GATEWAY_DEV_TOKEN is set but blank", () => {
      expect(loadEnv({ ...validSource, GATEWAY_DEV_TOKEN: "   " }).gatewayDevToken).toBeNull();
    });

    it("parses a single token", () => {
      expect(loadEnv(validSource).gatewayDevToken).toEqual([LONG_TOKEN_A]);
    });

    it("parses a comma-separated list, trimming whitespace around each entry (rotation)", () => {
      const env = { ...validSource, GATEWAY_DEV_TOKEN: ` ${LONG_TOKEN_A} , ${LONG_TOKEN_B} ` };
      expect(loadEnv(env).gatewayDevToken).toEqual([LONG_TOKEN_A, LONG_TOKEN_B]);
    });

    it("rejects a token shorter than 32 characters", () => {
      const env = { ...validSource, GATEWAY_DEV_TOKEN: "too-short" };
      expect(() => loadEnv(env)).toThrow(EnvError);
      expect(() => loadEnv(env)).toThrow(/too short/);
    });

    it("rejects the .env.example placeholder value", () => {
      const env = { ...validSource, GATEWAY_DEV_TOKEN: "replace-with-a-long-random-dev-token" };
      expect(() => loadEnv(env)).toThrow(/placeholder/);
    });

    it("rejects one short entry even when another entry in the same list is valid", () => {
      const env = { ...validSource, GATEWAY_DEV_TOKEN: `${LONG_TOKEN_A},short` };
      expect(() => loadEnv(env)).toThrow(/too short/);
    });

    it("rejects an empty entry from a stray comma", () => {
      const env = { ...validSource, GATEWAY_DEV_TOKEN: `${LONG_TOKEN_A},` };
      expect(() => loadEnv(env)).toThrow(/empty entry/);
    });
  });

  describe("FMCSA_WEB_KEY (docs/briefs/phase-1d-fmcsa-lookup.md: optional)", () => {
    it("is null, not an error, when FMCSA_WEB_KEY is unset", () => {
      expect(loadEnv(validSource).fmcsaWebKey).toBeNull();
    });

    it("is null when FMCSA_WEB_KEY is set but blank", () => {
      expect(loadEnv({ ...validSource, FMCSA_WEB_KEY: "   " }).fmcsaWebKey).toBeNull();
    });

    it("trims and keeps a configured key", () => {
      expect(loadEnv({ ...validSource, FMCSA_WEB_KEY: "  my-fmcsa-key  " }).fmcsaWebKey).toBe(
        "my-fmcsa-key",
      );
    });

    it("never fails loadEnv on its own - no format/length constraint, unlike GATEWAY_DEV_TOKEN", () => {
      expect(() => loadEnv({ ...validSource, FMCSA_WEB_KEY: "x" })).not.toThrow();
    });

    it("fix round 1, item 8 (L5): treats the former .env.example placeholder value as unset", () => {
      const env = { ...validSource, FMCSA_WEB_KEY: "replace-with-an-fmcsa-qcmobile-web-key" };
      expect(loadEnv(env).fmcsaWebKey).toBeNull();
    });

    it("fix round 1, item 8 (L5): treats the placeholder as unset even with surrounding whitespace", () => {
      const env = { ...validSource, FMCSA_WEB_KEY: "  replace-with-an-fmcsa-qcmobile-web-key  " };
      expect(loadEnv(env).fmcsaWebKey).toBeNull();
    });
  });

  describe("NODE_DEBUG (security review L4, fix round 1)", () => {
    it.each([
      "http",
      "HTTP",
      "undici",
      "UNDICI",
      "fetch",
      "FETCH",
      "http,other-namespace",
      "*",
      "u*",
      "f*",
      "*ci",
      "cluster",
    ])("refuses to start when NODE_DEBUG is %j", (value) => {
      const env = { ...validSource, NODE_DEBUG: value };
      expect(() => loadEnv(env)).toThrow(EnvError);
      expect(() => loadEnv(env)).toThrow(/NODE_DEBUG/);
    });

    it("starts normally when NODE_DEBUG is unset", () => {
      expect(() => loadEnv(validSource)).not.toThrow();
    });

    it("starts normally when NODE_DEBUG is empty", () => {
      expect(() => loadEnv({ ...validSource, NODE_DEBUG: "  " })).not.toThrow();
    });
  });

  describe("GATEWAY_TOKEN_SECRET (TestFlight brief / ADR-0008)", () => {
    it("is null, not an error, when unset outside production", () => {
      expect(loadEnv(validSource).gatewayTokenSecret).toBeNull();
    });

    it("is null when set but blank", () => {
      expect(
        loadEnv({ ...validSource, GATEWAY_TOKEN_SECRET: "   " }).gatewayTokenSecret,
      ).toBeNull();
    });

    it("parses a single secret", () => {
      expect(
        loadEnv({ ...validSource, GATEWAY_TOKEN_SECRET: LONG_SECRET_A }).gatewayTokenSecret,
      ).toEqual([LONG_SECRET_A]);
    });

    it("parses a comma-separated list, trimming whitespace around each entry (rotation)", () => {
      const env = { ...validSource, GATEWAY_TOKEN_SECRET: ` ${LONG_SECRET_A} , ${LONG_SECRET_B} ` };
      expect(loadEnv(env).gatewayTokenSecret).toEqual([LONG_SECRET_A, LONG_SECRET_B]);
    });

    it("rejects a secret shorter than 32 characters", () => {
      const env = { ...validSource, GATEWAY_TOKEN_SECRET: "too-short" };
      expect(() => loadEnv(env)).toThrow(EnvError);
      expect(() => loadEnv(env)).toThrow(/too short/);
    });

    it("rejects the .env.example placeholder value", () => {
      const env = {
        ...validSource,
        GATEWAY_TOKEN_SECRET: "replace-with-a-long-random-token-secret-at-least-32-characters",
      };
      expect(() => loadEnv(env)).toThrow(/placeholder/);
    });

    it("rejects an empty entry from a stray comma", () => {
      const env = { ...validSource, GATEWAY_TOKEN_SECRET: `${LONG_SECRET_A},` };
      expect(() => loadEnv(env)).toThrow(/empty entry/);
    });

    // Exit criterion: "the production refusal to start without the secret". `GATEWAY_DEV_TOKEN`
    // is omitted in these three (security review M2, above, refuses production with a dev token
    // set regardless of the secret - these test GATEWAY_TOKEN_SECRET's own requirement in
    // isolation).
    it("refuses to start with NODE_ENV=production and no GATEWAY_TOKEN_SECRET", () => {
      const { GATEWAY_DEV_TOKEN: _omit, ...rest } = validSource;
      const env = { ...rest, NODE_ENV: "production" };
      expect(() => loadEnv(env)).toThrow(EnvError);
      expect(() => loadEnv(env)).toThrow(/GATEWAY_TOKEN_SECRET/);
    });

    it("refuses to start with NODE_ENV=production and a blank GATEWAY_TOKEN_SECRET", () => {
      const { GATEWAY_DEV_TOKEN: _omit, ...rest } = validSource;
      const env = { ...rest, NODE_ENV: "production", GATEWAY_TOKEN_SECRET: "   " };
      expect(() => loadEnv(env)).toThrow(EnvError);
    });

    it("starts with NODE_ENV=production when GATEWAY_TOKEN_SECRET is set", () => {
      const { GATEWAY_DEV_TOKEN: _omit, ...rest } = validSource;
      const env = { ...rest, NODE_ENV: "production", GATEWAY_TOKEN_SECRET: LONG_SECRET_A };
      expect(() => loadEnv(env)).not.toThrow();
    });

    it("starts outside production with no GATEWAY_TOKEN_SECRET", () => {
      expect(() => loadEnv({ ...validSource, NODE_ENV: "development" })).not.toThrow();
    });
  });

  describe("GATEWAY_APP_ATTEST_ALLOW_DEVELOPMENT", () => {
    it("defaults to false when unset", () => {
      expect(loadEnv(validSource).gatewayAppAttestAllowDevelopment).toBe(false);
    });

    it.each(["1", "true", "TRUE", " true "])("is true for %j", (value) => {
      expect(
        loadEnv({ ...validSource, GATEWAY_APP_ATTEST_ALLOW_DEVELOPMENT: value })
          .gatewayAppAttestAllowDevelopment,
      ).toBe(true);
    });

    it.each(["0", "false", "", "no"])("is false for %j", (value) => {
      expect(
        loadEnv({ ...validSource, GATEWAY_APP_ATTEST_ALLOW_DEVELOPMENT: value })
          .gatewayAppAttestAllowDevelopment,
      ).toBe(false);
    });
  });

  describe("GATEWAY_DEV_TOKEN refused in production (security review M2)", () => {
    it("refuses to start with NODE_ENV=production and GATEWAY_DEV_TOKEN set", () => {
      const env = { ...validSource, NODE_ENV: "production", GATEWAY_TOKEN_SECRET: LONG_SECRET_A };
      expect(() => loadEnv(env)).toThrow(EnvError);
      expect(() => loadEnv(env)).toThrow(/GATEWAY_DEV_TOKEN/);
    });

    it("starts with NODE_ENV=production and GATEWAY_DEV_TOKEN set when GATEWAY_ALLOW_DEV_TOKEN_IN_PRODUCTION=1", () => {
      const env = {
        ...validSource,
        NODE_ENV: "production",
        GATEWAY_TOKEN_SECRET: LONG_SECRET_A,
        GATEWAY_ALLOW_DEV_TOKEN_IN_PRODUCTION: "1",
      };
      expect(() => loadEnv(env)).not.toThrow();
    });

    describe("boot log when the override is active (security review R2 informational)", () => {
      afterEach(() => {
        vi.restoreAllMocks();
      });

      it("logs one metadata-only startup line", () => {
        const warn = vi.spyOn(console, "warn").mockImplementation(() => {});
        const env = {
          ...validSource,
          NODE_ENV: "production",
          GATEWAY_TOKEN_SECRET: LONG_SECRET_A,
          GATEWAY_ALLOW_DEV_TOKEN_IN_PRODUCTION: "1",
        };
        loadEnv(env);
        expect(warn).toHaveBeenCalledTimes(1);
        const [message] = warn.mock.calls[0] as [string];
        expect(message).toMatch(/GATEWAY_ALLOW_DEV_TOKEN_IN_PRODUCTION/);
        // Metadata only - never the dev token's own value.
        expect(message).not.toContain(LONG_TOKEN_A);
      });

      it("does not log when the override is not active", () => {
        const warn = vi.spyOn(console, "warn").mockImplementation(() => {});
        loadEnv(validSource);
        expect(warn).not.toHaveBeenCalled();
      });
    });

    it("does not accept the override when it isn't exactly 1/true", () => {
      const env = {
        ...validSource,
        NODE_ENV: "production",
        GATEWAY_TOKEN_SECRET: LONG_SECRET_A,
        GATEWAY_ALLOW_DEV_TOKEN_IN_PRODUCTION: "yes",
      };
      expect(() => loadEnv(env)).toThrow(/GATEWAY_DEV_TOKEN/);
    });

    it("is unaffected outside production", () => {
      const env = { ...validSource, NODE_ENV: "development" };
      expect(() => loadEnv(env)).not.toThrow();
    });

    it("is unaffected when GATEWAY_DEV_TOKEN is unset, even in production", () => {
      const { GATEWAY_DEV_TOKEN: _omit, ...rest } = validSource;
      const env = { ...rest, NODE_ENV: "production", GATEWAY_TOKEN_SECRET: LONG_SECRET_A };
      expect(() => loadEnv(env)).not.toThrow();
    });
  });

  describe("GATEWAY_TOKEN_SECRET must not equal GATEWAY_DEV_TOKEN (security review L3)", () => {
    it("refuses to start when a token secret entry equals a dev token entry", () => {
      const env = { ...validSource, GATEWAY_TOKEN_SECRET: LONG_TOKEN_A };
      expect(() => loadEnv(env)).toThrow(EnvError);
      expect(() => loadEnv(env)).toThrow(/must not equal/);
    });

    it("refuses to start when any entry in either rotation list collides, not just the first", () => {
      const env = {
        ...validSource,
        GATEWAY_DEV_TOKEN: `${LONG_TOKEN_A},${LONG_TOKEN_B}`,
        GATEWAY_TOKEN_SECRET: `${LONG_SECRET_A},${LONG_TOKEN_B}`,
      };
      expect(() => loadEnv(env)).toThrow(/must not equal/);
    });

    it("starts normally when the two are distinct", () => {
      const env = { ...validSource, GATEWAY_TOKEN_SECRET: LONG_SECRET_A };
      expect(() => loadEnv(env)).not.toThrow();
    });

    it("is unaffected when GATEWAY_TOKEN_SECRET is unset", () => {
      expect(() => loadEnv(validSource)).not.toThrow();
    });
  });

  describe("GATEWAY_APP_ID", () => {
    it("defaults to U7ZH28L48F.fm.svetim.homer when unset", () => {
      expect(loadEnv(validSource).gatewayAppId).toBe("U7ZH28L48F.fm.svetim.homer");
    });

    it("defaults when set but blank", () => {
      expect(loadEnv({ ...validSource, GATEWAY_APP_ID: "  " }).gatewayAppId).toBe(
        "U7ZH28L48F.fm.svetim.homer",
      );
    });

    it("honors an explicit override, trimmed", () => {
      expect(
        loadEnv({ ...validSource, GATEWAY_APP_ID: " TEAMID.com.example.app " }).gatewayAppId,
      ).toBe("TEAMID.com.example.app");
    });
  });
});
