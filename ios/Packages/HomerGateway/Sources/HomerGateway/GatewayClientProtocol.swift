import HomerContracts
import HomerData
import HomerDomain

/// What feature code calls to run a gateway task - never a model, never a provider SDK
/// (docs/architecture/ai-layer.md rule 1, CLAUDE.md invariant 4). `GatewayClient` is the real
/// HTTP implementation; `FakeGatewayClient` serves canned responses for simulator runs with no
/// key (`--homer-fake-gateway`, DEBUG only).
///
/// `classifyDocument`/`extractQuote` take `RedactedDocumentText`, not a plain `DocumentText`
/// (fix round 1 item A3): the only way to produce one is `ClassERedaction.redact(_:)`, so a
/// caller physically cannot reach this protocol without having redacted first - the old version
/// took `DocumentText` directly, which relied on every call site remembering to redact as a
/// matter of convention. `inventoryFromCapture` takes the mirror-image wrapper for a different
/// risk (fix round 1 item 5): `PreparedInventoryInput`, producible only by `InventoryImagePrep.
/// prepareInput`, so its images can never skip the resize/orientation-bake/compress step by being
/// assembled from a raw `InventoryFromCaptureInput` instead.
/// `packingGuidance` (docs/briefs/core-2-3-packing.md Core 3) takes `PreparedPackingGuidanceInput`,
/// the mirror-image wrapper of `PreparedInventoryInput` for the same reason: its optional photo
/// can only come from `PackingGuidanceImagePrep.prepareInput`, never a hand-assembled
/// `PackingGuidanceInput` that skipped the resize/orientation-bake/compress step.
/// `lookupFmcsa` (docs/briefs/phase-1d-wiring.md deliverable 1) takes a plain `FmcsaLookupInput`,
/// not a type-safe wrapper like the task methods above - unlike a document or a batch of images,
/// there is no redaction/preparation step it could skip: it is already just two nullable digit
/// strings. Callers build it with exactly one of `usdot`/`mcNumber` set (`QuoteAnalysisWiring.
/// fmcsaLookupInput`'s only constructor shape) - the schema itself can't express that cross-field
/// rule (its own doc comment: "schemas/README.md rule 10 disallows oneOf/not for this"), so unlike
/// every other field constraint, `validate()` does not check it; the gateway route re-validates it
/// server-side regardless (`services/gateway/src/fmcsa-route.ts`).
public protocol GatewayClientProtocol: Sendable {
    func classifyDocument(_ input: RedactedDocumentText) async throws -> ClassifyDocumentResponse
    func extractQuote(_ input: RedactedDocumentText) async throws -> ExtractQuoteResponse
    /// Only the selected booking lines. Never accepts raw PDF text or a full quote.
    func extractRentalReservation(_ input: ReservationDocument) async throws -> ExtractRentalReservationResponse
    func inventoryFromCapture(_ input: PreparedInventoryInput) async throws -> InventoryFromCaptureResponse
    func packingGuidance(_ input: PreparedPackingGuidanceInput) async throws -> PackingGuidanceResponse
    func boxContentsStep(_ input: PreparedBoxStep) async throws -> BoxContentsStepResponse
    func planPacking(_ input: PackingRequest) async throws -> PlanPackingResponse
    func lookupFmcsa(_ input: FmcsaLookupInput) async throws -> VendorRegistration
    /// `POST /v1/errands/mover-check`. Takes a whole reviewed request, which can only hold
    /// redacted text, so no caller can send the paperwork as it was printed.
    func moverCheck(_ input: MoverCheckRequest) async throws -> MoverCheckResponse

    /// TestFlight brief, "Reset": "deleting all data also deletes the gateway credentials from
    /// the Keychain, so the next call attests a fresh key." Whatever future flow physically
    /// deletes the household's data (ADR-0006/0007's privacy deletion) must call this too - a
    /// no-op for `FakeGatewayClient` (DEBUG-only, has no credentials of its own).
    func resetCredentials() async
}
