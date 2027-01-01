/**
 * Typed errors FmcsaClient.lookup raises (docs/briefs/phase-1d-fmcsa-lookup.md). Mirrors
 * packages/ai/src/errors.ts's AdapterError shape on purpose - the gateway route
 * (services/gateway/src/fmcsa-route.ts) maps these the same way app.ts already maps
 * AdapterError: a typed "not found" gets its own status, and everything else branches on a
 * `retryable` flag rather than on which upstream failure mode produced it.
 *
 * Neither error's message ever includes the configured web key or the caller's own identifier
 * (docs/briefs/phase-1d-fmcsa-lookup.md: "The key is a secret: never logged and never in
 * errors") - client.ts only ever builds these messages from fixed strings and HTTP status codes.
 */

/** FMCSA has no carrier matching the given USDOT or MC number (an upstream 404). The gateway
 * route maps this to its own 404 with a typed body. */
export class FmcsaNotFoundError extends Error {
  constructor() {
    super("no FMCSA carrier found for the given identifier");
    this.name = "FmcsaNotFoundError";
  }
}

/**
 * A call to the FMCSA QCMobile API did not succeed - anything other than a clean 404: an
 * invalid/rejected web key, a 5xx, a timeout, a network failure, or a response shape FmcsaClient
 * can't make sense of. `retryable` is true for a transient condition (timeout, network failure,
 * 5xx - FmcsaClient has already retried once internally before raising this) and false for one
 * retrying would not fix (an invalid web key, an unexpected non-404 4xx, an unparseable
 * response). The gateway route maps `retryable` to 503 vs 502, exactly as packages/ai's
 * AdapterError.retryable maps to 503 vs 502 for a model provider call.
 */
export class FmcsaUpstreamError extends Error {
  readonly retryable: boolean;

  constructor(message: string, retryable: boolean) {
    super(message);
    this.name = "FmcsaUpstreamError";
    this.retryable = retryable;
  }
}
