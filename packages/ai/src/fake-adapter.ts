import type { PrivacyClass } from "./privacy";
import type { ModelAdapter, ModelRequest, ModelResponse } from "./types";

export interface ScriptedResponse {
  readonly outputText: string;
  readonly inputTokens?: number;
  readonly outputTokens?: number;
  readonly costMicroUsd?: number;
  readonly latencyMs?: number;
}

/**
 * A deterministic, scripted ModelAdapter for tests: no network, no real provider, no API key.
 * Each call to `generate` consumes the next response in `script`, in order, and throws once the
 * script runs out (a test asking for more calls than it scripted is a bug in the test).
 */
export class FakeAdapter implements ModelAdapter {
  readonly id: string;
  readonly allowedPrivacy: readonly PrivacyClass[];
  private readonly script: readonly ScriptedResponse[];
  private callCount = 0;

  constructor(options: {
    id: string;
    allowedPrivacy: readonly PrivacyClass[];
    script: readonly ScriptedResponse[];
  }) {
    this.id = options.id;
    this.allowedPrivacy = options.allowedPrivacy;
    this.script = options.script;
  }

  /** How many times generate() has been called, so tests can assert a repair call happened. */
  get calls(): number {
    return this.callCount;
  }

  async generate(_request: ModelRequest & { model: string }): Promise<ModelResponse> {
    const next = this.script[this.callCount];
    if (!next) {
      throw new Error(
        `FakeAdapter "${this.id}" has no scripted response left for call #${this.callCount + 1}`,
      );
    }
    this.callCount += 1;
    return {
      outputText: next.outputText,
      inputTokens: next.inputTokens ?? 10,
      outputTokens: next.outputTokens ?? 10,
      costMicroUsd: next.costMicroUsd ?? 100,
      latencyMs: next.latencyMs ?? 5,
    };
  }
}
