import Foundation
import HomerContracts
import HomerData
import HomerDomain

/// Which gateway task a request names, matching `services/gateway/src/app.ts`'s routes exactly:
/// `POST /v1/tasks/<rawValue>`.
public enum GatewayTask: String, Sendable, CaseIterable {
    case classifyDocument = "classify_document"
    case extractQuote = "extract_quote"
    case extractRentalReservation = "extract_rental_reservation"
    case inventoryFromCapture = "inventory_from_capture"
    case packingGuidance = "packing_guidance"
    case planPacking = "plan_packing"
    case boxContentsStep = "box_contents_step"
    case walkthroughStep = "walkthrough_step"
}

/// A gateway task's request body: every generated type already has exactly this `validate()`
/// signature (schemas/README.md "Swift, writing"), so conforming is a one-line, no-op
/// `extension` - this just lets `GatewayClient.send` stay generic over which task it's calling
/// without asking the codegen tool to retrofit a shared protocol onto every type it emits.
public protocol GatewayTaskInput: Encodable {
    func validate() throws
}

extension DocumentText: GatewayTaskInput {}
extension InventoryFromCaptureInput: GatewayTaskInput {}
extension PackingGuidanceInput: GatewayTaskInput {}
extension PlanPackingInput: GatewayTaskInput {}
extension BoxContentsStepInput: GatewayTaskInput {}

/// The base URL and dev token a `GatewayClient` talks to - read from `Info.plist` keys the app
/// target fills from `ios/Config/Secrets.xcconfig` in Debug, a committed `ios/Config/
/// Release.xcconfig` in Release (docs/briefs/phase-1b-ios-quote-flow.md; TestFlight brief). This
/// package never reads `Bundle.main` itself, so it stays testable with any configuration a test
/// wants.
public struct GatewayClientConfiguration: Sendable {
    public let baseURL: URL
    /// Empty in a Release app. A configured Debug client only uses this
    /// fallback when App Attest is unavailable. Without either credential
    /// the client returns GatewayError.notAuthorized before starting a task.
    public let devToken: String?

    public init(baseURL: URL, devToken: String?) {
        self.baseURL = baseURL
        self.devToken = devToken
    }

    /// Read *processed* app settings. An unedited setup example is an
    /// offline build even on a device that could use App Attest. Do not
    /// create an authenticator or send a request to a fallback address.
    public init?(appBaseURL: String?, devToken: String?) {
        guard let appBaseURL,
              let parts = URLComponents(string: appBaseURL, encodingInvalidCharacters: false),
              let scheme = parts.scheme?.lowercased(), let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
              let address = parts.url
        else { return nil }

        let token = devToken ?? ""
        #if DEBUG
        guard scheme == "https" || scheme == "http" else { return nil }
        // The local gateway supports a rotation list. One phone uses one
        // entry. Neither set of public examples is a configured value.
        if !token.isEmpty {
            guard token.utf16.count >= 32, !token.hasPrefix("replace-with-"),
                  !token.contains(","), !token.contains(where: \.isWhitespace)
            else { return nil }
        }
        #else
        guard scheme == "https", token.isEmpty else { return nil }
        #endif
        self.init(baseURL: address, devToken: token.isEmpty ? nil : token)
    }
}

/// The real HTTP gateway client: `POST /v1/tasks/{task}` with the task's `DocumentText` input as
/// the raw request body, exactly like `services/gateway/src/app.ts`'s routes expect. Supports
/// cancellation (an enclosing `Task`'s cancellation reaches `URLSession.data(for:)` directly, and
/// a client-initiated cancel aborts the in-flight request rather than merely racing against it)
/// and the gateway's own error taxonomy (`GatewayError`).
///
/// TestFlight brief / ADR-0008: authorization comes from `authenticator` (App Attest) when it's
/// supported on this device, the dev token otherwise, or `GatewayError.notAuthorized` when
/// neither is usable - never both at once, and never a bare, unauthenticated request. On a 401
/// from an access-token-authorized request, `authenticator.forceRefresh(after:)` is given one
/// chance to produce a fresh token before the request is retried exactly once more (brief: "on a
/// 401, refresh once and retry once").
public struct GatewayClient: GatewayClientProtocol, WalkthroughStepping {
    public func step(_ input: WalkthroughStep.Input) async throws -> WalkthroughStep.Output {
        try permit?.requireWalkthrough(input)
        let runID = UUID()
        let response: WalkthroughStepResponse = try await send(
            task: .walkthroughStep, input: WalkthroughBridge.request(input), timeout: 25
        )
        try permit?.requireWalkthrough(input)
        return try WalkthroughBridge.result(response, frameCount: input.frames.count, runID: runID)
    }

    /// Classify's task budget on the gateway is 30s (docs/architecture/ai-layer.md); this leaves
    /// 5s of margin for the request itself rather than racing the gateway's own timeout.
    public static let classifyTimeout: TimeInterval = 35
    /// Extract's task budget on the gateway is 120s; same 5s margin.
    public static let extractTimeout: TimeInterval = 125
    public static let reservationTimeout: TimeInterval = 70
    /// inventory_from_capture's task budget on the gateway is about 120s (docs/briefs/
    /// phase-1c-inventory-review.md); same 5s margin as extract's.
    public static let inventoryFromCaptureTimeout: TimeInterval = 125
    /// packing_guidance's task budget on the gateway is 30s (packages/ai/src/task-budgets.ts -
    /// budgeted like classify_document's own small, fast-tier call); same 5s margin.
    public static let packingGuidanceTimeout: TimeInterval = 35
    public static let planPackingTimeout: TimeInterval = 130
    /// `POST /v1/lookups/fmcsa` is a deterministic, cached proxy call with no model and no router
    /// candidates (`services/gateway/src/fmcsa-route.ts`'s own doc comment) - a short budget is
    /// enough, with the same 5s margin as every other timeout here.
    public static let lookupFmcsaTimeout: TimeInterval = 10

    /// The helper reads the paper once and each step is decided by a real rule check, one after
    /// another. Longer than a lookup and shorter than reading a whole quote.
    public static let moverCheckTimeout: TimeInterval = 90

    private static let fmcsaLookupPath = "v1/lookups/fmcsa"
    private static let moverCheckPath = "v1/errands/mover-check"
    private static let bearerPrefix = "Bearer "

    private let configuration: GatewayClientConfiguration
    private let session: URLSession
    /// `nil` only in contexts that never construct an authenticator at all (none in the shipped
    /// app - `AppEnvironment` always provides one); every call still falls back to the dev token
    /// when App Attest is unsupported, exactly as if this were `nil`.
    private let authenticator: GatewayAuthenticator?

    private let permit: OnlinePermit?

    /// One client per approved operation. Sessions and the actor that
    /// manages credentials are reusable. A new client cannot silently take
    /// over work from an earlier consent generation.
    public init(configuration: GatewayClientConfiguration, permit: OnlinePermit,
                session: URLSession? = nil, authenticator: GatewayAuthenticator? = nil) {
        self.configuration = configuration
        self.session = session ?? GatewayTransport.session
        self.authenticator = authenticator
        self.permit = permit
    }

    /// Isolated package tests for the wire protocol inject a stub session.
    /// External modules cannot construct an unscoped client.
    init(configuration: GatewayClientConfiguration, session: URLSession, authenticator: GatewayAuthenticator? = nil) {
        self.permit = nil
        self.configuration = configuration
        self.session = session
        self.authenticator = authenticator
    }

    public func classifyDocument(_ input: RedactedDocumentText) async throws -> ClassifyDocumentResponse {
        try await send(task: .classifyDocument, input: input.documentText, timeout: Self.classifyTimeout)
    }

    public func extractQuote(_ input: RedactedDocumentText) async throws -> ExtractQuoteResponse {
        try await send(task: .extractQuote, input: input.documentText, timeout: Self.extractTimeout)
    }

    public func extractRentalReservation(_ input: ReservationDocument) async throws -> ExtractRentalReservationResponse {
        let reply: ExtractRentalReservationResponse = try await send(
            task: .extractRentalReservation, input: input.documentText, timeout: Self.reservationTimeout
        )
        try reply.validate()
        return reply
    }

    public func inventoryFromCapture(_ input: PreparedInventoryInput) async throws -> InventoryFromCaptureResponse {
        try await send(task: .inventoryFromCapture, input: input.value, timeout: Self.inventoryFromCaptureTimeout)
    }

    public func boxContentsStep(_ input: PreparedBoxStep) async throws -> BoxContentsStepResponse {
        try permit?.requireCarton(input)
        let reply: BoxContentsStepResponse = try await send(task: .boxContentsStep, input: input.value, timeout: 30)
        try permit?.requireCarton(input)
        return reply
    }

    public func planPacking(_ input: PackingRequest) async throws -> PlanPackingResponse {
        try permit?.requirePacking(input)
        let reply: PlanPackingResponse = try await send(task: .planPacking, input: input.value, timeout: Self.planPackingTimeout)
        try permit?.requirePacking(input)
        return reply
    }

    public func packingGuidance(_ input: PreparedPackingGuidanceInput) async throws -> PackingGuidanceResponse {
        try permit?.requireGuidance(input)
        let reply: PackingGuidanceResponse = try await send(task: .packingGuidance, input: input.value, timeout: Self.packingGuidanceTimeout)
        try permit?.requireGuidance(input)
        return reply
    }

    /// TestFlight brief, "Reset" - see `GatewayClientProtocol.resetCredentials()`.
    public func resetCredentials() async {
        await authenticator?.resetCredentials()
    }

    /// `POST /v1/lookups/fmcsa` (docs/briefs/phase-1d-wiring.md deliverable 1) - not a
    /// `GatewayTask` route (`/v1/tasks/{task}`), so this doesn't go through `send`, but shares its
    /// authorization and transport-error plumbing (`performAuthorized`). Its 503 means something
    /// a plain `mapError` can't tell apart from an ordinary transient one - see `mapFmcsaError`.
    public func lookupFmcsa(_ input: FmcsaLookupInput) async throws -> VendorRegistration {
        do {
            try input.validate()
        } catch let error as ValidationError {
            throw GatewayError.invalid(message: error.message, details: [GatewayError.ValidationDetail(path: error.pointer, message: error.message)])
        }

        let (data, httpResponse) = try await performAuthorized(
            route: .lookup(input), path: Self.fmcsaLookupPath, body: try HomerJSON.encoder.encode(input), timeout: Self.lookupFmcsaTimeout,
        )

        guard httpResponse.statusCode == 200 else {
            throw Self.mapFmcsaError(statusCode: httpResponse.statusCode, body: data)
        }

        do {
            // `VendorRegistration.checkedAt` is a real `Date` (`date-time` on the wire, an ISO-8601
            // string) - unlike every existing `send` response type below, which has no such field
            // - so this must decode through `HomerJSON.decoder`, not a bare `JSONDecoder()` (which
            // expects `Date` as a raw number and would fail on every real response).
            return try HomerJSON.decoder.decode(VendorRegistration.self, from: data)
        } catch {
            throw GatewayError.decoding(message: String(describing: error))
        }
    }

    public func moverCheck(_ input: MoverCheckRequest) async throws -> MoverCheckResponse {
        try permit?.requireMoverCheck(input)
        let body = input.input
        do {
            try body.validate()
        } catch let error as ValidationError {
            throw GatewayError.invalid(message: error.message, details: [GatewayError.ValidationDetail(path: error.pointer, message: error.message)])
        }
        let (data, response) = try await performAuthorized(
            route: .moverCheck(input), path: Self.moverCheckPath, body: try HomerJSON.encoder.encode(body), timeout: Self.moverCheckTimeout)
        guard response.statusCode == 200 else { throw Self.mapError(statusCode: response.statusCode, body: data) }
        let reply: MoverCheckResponse
        do { reply = try HomerJSON.decoder.decode(MoverCheckResponse.self, from: data) }
        catch { throw GatewayError.decoding(message: "mover check reply") }
        // A practice receipt must never stand in for a real mover, or the other way round.
        // Unknown flags, steps and statuses are fine: MoverReceipt words them carefully.
        guard reply.practice == body.practice, (reply.recordStatus == .found) == (reply.record != nil) else {
            throw GatewayError.decoding(message: "mover check reply does not match its request")
        }
        try permit?.requireMoverCheck(input)
        return reply
    }

    /// Validates and JSON-encodes `input`, then runs it through the shared request/response
    /// plumbing every task route shares (`POST /v1/tasks/{task}`, same auth, same error mapping).
    /// Generic over `GatewayTaskInput` (generalized from a `RedactedDocumentText`-only method so
    /// `inventoryFromCapture` can reuse the same plumbing with its own input type).
    private func send<Input: GatewayTaskInput, Output: Decodable>(task: GatewayTask, input: Input, timeout: TimeInterval) async throws -> Output {
        do {
            try input.validate()
        } catch let error as ValidationError {
            throw GatewayError.invalid(message: error.message, details: [GatewayError.ValidationDetail(path: error.pointer, message: error.message)])
        }

        let encoder = JSONEncoder()
        if task == .walkthroughStep || task == .boxContentsStep { encoder.outputFormatting = [.withoutEscapingSlashes] }
        let (data, httpResponse) = try await performAuthorized(
            route: .task(task), path: "v1/tasks/\(task.rawValue)", body: try encoder.encode(input), timeout: timeout,
        )

        guard httpResponse.statusCode == 200 else {
            throw Self.mapError(statusCode: httpResponse.statusCode, body: data)
        }

        do {
            return try JSONDecoder().decode(Output.self, from: data)
        } catch {
            throw GatewayError.decoding(message: String(describing: error))
        }
    }

    /// The one authorization decision every route here shares (TestFlight brief / ADR-0008):
    /// the authenticator's access token when App Attest is supported on this device, the dev
    /// token when it isn't and one is configured, or `GatewayError.notAuthorized` when neither
    /// applies - checked fresh on every call, never cached here (the authenticator does its own
    /// caching).
    private func authorizationHeaderValue() async throws -> String {
        if let authenticator, await authenticator.isSupported {
            return Self.bearerPrefix + (try await authenticator.validAccessToken(permit: permit))
        }
        if let devToken = configuration.devToken, !devToken.isEmpty {
            return Self.bearerPrefix + devToken
        }
        throw GatewayError.notAuthorized(message: "no App Attest credential and no dev token are available")
    }

    private func authorizedPOSTRequest(path: String, body: Data, timeout: TimeInterval, authorizationHeader: String) -> URLRequest {
        var request = URLRequest(url: configuration.baseURL.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(authorizationHeader, forHTTPHeaderField: "Authorization")
        request.timeoutInterval = timeout
        request.httpBody = body
        return request
    }

    /// Builds and sends one authorized request, retrying exactly once - with a fresh access
    /// token from `authenticator.forceRefresh(after:)` - if the first attempt came back 401 and
    /// was authorized with an access token (never for a dev-token request, which a retry could
    /// never fix: the same dev token would just be rejected the same way again). Brief: "on a
    /// 401, refresh once and retry once."
    private func performAuthorized(route: GatewayRoute, path: String, body: Data, timeout: TimeInterval) async throws -> (Data, HTTPURLResponse) {
        try route.check(permit)
        let firstHeader = try await authorizationHeaderValue()
        let firstRequest = authorizedPOSTRequest(path: path, body: body, timeout: timeout, authorizationHeader: firstHeader)
        let (data, response) = try await perform(firstRequest, route: route)

        guard response.statusCode == 401, let authenticator, await authenticator.isSupported,
            firstHeader.hasPrefix(Self.bearerPrefix)
        else {
            return (data, response)
        }

        try route.check(permit)
        let previousToken = String(firstHeader.dropFirst(Self.bearerPrefix.count))
        guard let refreshedToken = try? await authenticator.forceRefresh(after: previousToken, permit: permit) else {
            try route.check(permit)
            return (data, response) // surfaces the original 401 below - forceRefresh itself failed.
        }
        let retryRequest = authorizedPOSTRequest(
            path: path, body: body, timeout: timeout, authorizationHeader: Self.bearerPrefix + refreshedToken,
        )
        return try await perform(retryRequest, route: route)
    }

    /// Runs `request` and maps a transport-level failure to `GatewayError` the same way every
    /// route here always has - cancellation, timeout, or any other `URLError` as a retryable
    /// provider failure - before either caller inspects the HTTP status itself.
    private func perform(_ request: URLRequest, route: GatewayRoute) async throws -> (Data, HTTPURLResponse) {
        let data: Data
        let response: URLResponse
        do {
            // The permission may have changed during App Attest, including
            // while this task waited on a different caller's token refresh.
            try route.check(permit)
            (data, response) = try await session.data(for: request, delegate: GatewayTransport.policy)
            try route.check(permit)
        } catch let urlError as URLError {
            switch urlError.code {
            case .cancelled:
                throw GatewayError.cancelled
            case .timedOut:
                throw GatewayError.timeout
            case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff, .networkConnectionLost:
                throw GatewayError.offline
            default:
                throw GatewayError.provider(message: urlError.localizedDescription, retryable: true)
            }
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw GatewayError.provider(message: "no HTTP response", retryable: true)
        }
        return (data, httpResponse)
    }

    private struct ErrorBody: Decodable {
        struct Detail: Decodable {
            let path: String
            let message: String
        }
        let error: String
        let details: [Detail]?
    }

    static func mapError(statusCode: Int, body: Data) -> GatewayError {
        let decoded = try? JSONDecoder().decode(ErrorBody.self, from: body)
        let message = decoded?.error ?? "gateway returned HTTP \(statusCode)"

        switch statusCode {
        case 401:
            return .auth(message: message)
        case 400:
            let details = (decoded?.details ?? []).map { GatewayError.ValidationDetail(path: $0.path, message: $0.message) }
            return .invalid(message: message, details: details)
        case 413, 429:
            return .limits(message: message)
        case 504:
            return .timeout
        case 503:
            // Shared status between the gateway's daily spend cap (a `limits` condition the app
            // should treat like a quota) and a retryable provider failure - disambiguated only by
            // the message text, since the gateway doesn't give this a distinct HTTP status.
            return message.contains("spend cap") ? .limits(message: message) : .provider(message: message, retryable: true)
        case 502, 500:
            return .provider(message: message, retryable: false)
        default:
            return .provider(message: message, retryable: false)
        }
    }

    /// `POST /v1/lookups/fmcsa`'s own status mapping (docs/briefs/phase-1d-wiring.md deliverable
    /// 1): identical to `mapError` except for 503, which this route uses for two different
    /// outcomes `services/gateway/src/fmcsa-route.ts` tells apart only by message text - no
    /// `FMCSA_WEB_KEY` configured ("lookup unavailable", permanent until the gateway itself is
    /// reconfigured) versus an upstream FMCSA failure that's actually retryable ("the FMCSA lookup
    /// failed"). 404 ("carrier not found") falls through to the same non-retryable-provider
    /// default every other unrecognized status gets - there is no registration to show, which the
    /// app surfaces the same way as any other lookup failure, never as "unverified = bad".
    static func mapFmcsaError(statusCode: Int, body: Data) -> GatewayError {
        guard statusCode == 503 else {
            return mapError(statusCode: statusCode, body: body)
        }
        let decoded = try? JSONDecoder().decode(ErrorBody.self, from: body)
        let message = decoded?.error ?? "gateway returned HTTP 503"
        return message.contains("lookup unavailable") ? .lookupUnavailable : .provider(message: message, retryable: true)
    }
}
