/**
 * The most sensitive class of data a task's input may contain, from least sensitive to most:
 * "A" (aggregate) < "H" (household) < "S" (sensitive personal) < "E" (ephemeral secrets). The
 * full classification lives in docs/architecture/privacy-and-security.md. Class E (access codes,
 * alarm codes, live location) is never sent to a model at all (docs/architecture/ai-layer.md,
 * "Data handling with providers"): no adapter may declare it in `allowedPrivacy`, and no task may
 * declare it as its `privacy` - both are enforced by `validateRouterConfig` at config load.
 */
export type PrivacyClass = "A" | "H" | "S" | "E";
