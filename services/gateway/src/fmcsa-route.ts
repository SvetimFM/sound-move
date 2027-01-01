/**
 * POST /v1/lookups/fmcsa - mover federal-registration lookup (docs/briefs/
 * phase-1d-fmcsa-lookup.md). Deterministic: no model, no router candidates, no spend cap - a
 * thin, cached proxy onto FMCSA's QCMobile API or its open data (@homer/fmcsa). Mounted by createApp (./app.ts)
 * behind the same dev-token auth and per-token rate limiter as the AI task routes, but otherwise
 * independent of handleTask's attempt-log/cost-accounting machinery in app.ts, none of which
 * applies to a task-free route.
 */
import { randomUUID } from "node:crypto";
import type { FmcsaLookupInput } from "@homer/contracts";
import { validateFirstError } from "@homer/contracts";
import type { RegistrationSource } from "@homer/fmcsa";
import { FmcsaNotFoundError, FmcsaUpstreamError } from "@homer/fmcsa";
import type { Context } from "hono";
import type { LogFields, Logger } from "./logger";

export const FMCSA_LOOKUP_PATH = "/v1/lookups/fmcsa";

const MAX_AJV_ERROR_DETAILS = 10;

/** The one cross-field rule the schema itself can't express (schemas/README.md rule 10
 * disallows oneOf/not for this - see FmcsaLookupInput.schema.json's own description). Mirrors
 * app.ts's validateDocumentTextInput/validateInventoryInput pattern: Ajv checks structure, a
 * small hand-written function checks the one business rule Ajv can't. */
function validateExactlyOneIdentifier(input: FmcsaLookupInput): string | null {
  const hasUsdot = input.usdot !== null;
  const hasMcNumber = input.mcNumber !== null;
  if (hasUsdot === hasMcNumber) {
    return 'exactly one of "usdot" or "mcNumber" must be set';
  }
  return null;
}

export interface FmcsaRouteDeps {
  /** QCMobile when FMCSA_WEB_KEY is set, and FMCSA's open data, which needs no key, when it isn't
   * (./index.ts). Null means nobody gave the app a source - the route then always returns 503,
   * without ever constructing a request or touching `logger` beyond the one "lookup_unavailable"
   * line. */
  readonly client: RegistrationSource | null;
  readonly logger: Logger;
}

/** Builds the metadata-only log line this route ever writes: outcome, latency, and (on success
 * only) which field(s) the upstream shape was unrecognized for - exactly like every other route's
 * rejection/success lines (./logger.ts's own doc comment - "no field that could ever hold
 * document text or any other request content"). There is no identifier field to put a
 * usdot/mcNumber/dotNumber in even if someone tried, and `unrecognizedShapeFields` is never the
 * upstream value itself (lead principle, fix round 1) - LogFields has no field for either. */
function logResult(
  logger: Logger,
  requestId: string,
  outcome: LogFields["outcome"],
  latencyMs: number,
  unrecognizedShapeFields?: readonly string[],
): void {
  logger.log({
    requestId,
    task: "fmcsa_lookup",
    adapter: null,
    model: null,
    inputTokens: 0,
    outputTokens: 0,
    costMicroUsd: 0,
    latencyMs,
    outcome,
    ...(unrecognizedShapeFields && unrecognizedShapeFields.length > 0
      ? { fmcsaUnrecognizedShapeFields: unrecognizedShapeFields }
      : {}),
  });
}

export async function handleFmcsaLookup(c: Context, deps: FmcsaRouteDeps): Promise<Response> {
  const requestId = randomUUID();
  c.header("X-Request-Id", requestId);

  if (!deps.client) {
    logResult(deps.logger, requestId, "lookup_unavailable", 0);
    return c.json({ error: "lookup unavailable" }, 503);
  }

  const rawText = await c.req.text();

  let parsed: unknown;
  try {
    parsed = JSON.parse(rawText);
  } catch {
    logResult(deps.logger, requestId, "validation_error", 0);
    return c.json({ error: "request body is not valid JSON" }, 400);
  }

  const validation = validateFirstError<FmcsaLookupInput>("FmcsaLookupInput", parsed);
  if (!validation.valid) {
    logResult(deps.logger, requestId, "validation_error", 0);
    return c.json(
      {
        error: "request body failed validation",
        details: (validation.errors ?? []).slice(0, MAX_AJV_ERROR_DETAILS).map((e) => ({
          path: e.instancePath,
          message: e.message,
        })),
      },
      400,
    );
  }
  const input = validation.data;

  const inputError = validateExactlyOneIdentifier(input);
  if (inputError) {
    logResult(deps.logger, requestId, "validation_error", 0);
    return c.json({ error: inputError }, 400);
  }

  const startedAt = Date.now();
  try {
    let unrecognizedShapeFields: readonly string[] = [];
    const registration = await deps.client.lookup(input, c.req.raw.signal, (fields) => {
      unrecognizedShapeFields = fields;
    });
    logResult(deps.logger, requestId, "success", Date.now() - startedAt, unrecognizedShapeFields);
    return c.json(registration);
  } catch (error) {
    const latencyMs = Date.now() - startedAt;
    if (error instanceof FmcsaNotFoundError) {
      logResult(deps.logger, requestId, "not_found", latencyMs);
      return c.json({ error: "carrier not found" }, 404);
    }
    if (error instanceof FmcsaUpstreamError) {
      logResult(deps.logger, requestId, "provider_error", latencyMs);
      return c.json({ error: "the FMCSA lookup failed" }, error.retryable ? 503 : 502);
    }
    // Security review M5-equivalent: an unanticipated error is never echoed back or logged
    // beyond metadata - mirrors app.ts's own onError handler.
    logResult(deps.logger, requestId, "internal_error", latencyMs);
    return c.json({ error: "internal error" }, 500);
  }
}
