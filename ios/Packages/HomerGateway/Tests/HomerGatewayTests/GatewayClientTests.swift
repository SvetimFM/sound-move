import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

import HomerContracts
import HomerData
import HomerDomain
@testable import HomerGateway

/// A minimal, real, decodable JPEG - `PreparedInventoryInput` (fix round 1 item 5) can only be
/// produced by `InventoryImagePrep.prepareInput`, which actually decodes its input, so these
/// tests can no longer hand-roll an `InventoryFromCaptureInput` with an arbitrary base64 placeholder.
private func makeTinyJPEGData(width: Int = 4, height: Int = 4) -> Data {
    let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue,
    )!
    context.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let image = context.makeImage()!

    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    CGImageDestinationFinalize(destination)
    return data as Data
}

private let baseURL = URL(string: "https://gateway.test")!
private let validInput = ClassERedaction.redact(DocumentText(text: "Smith Movers LLC\nTotal: $2,450.00", pageCount: 1))

private func makeClient(devToken: String? = "a-dev-token-that-is-long-enough-1234") -> GatewayClient {
    GatewayClient(
        configuration: GatewayClientConfiguration(baseURL: baseURL, devToken: devToken),
        session: StubURLProtocol.makeSession(),
    )
}

private func jsonData(_ object: [String: Any]) -> Data {
    try! JSONSerialization.data(withJSONObject: object)
}

/// Serialized: `StubURLProtocol.handler` is a shared global (see its own doc comment), so these
/// tests must not run concurrently with each other.
@Suite(.serialized)
struct GatewayClientTests {
    init() {
        StubURLProtocol.handler = nil
        StubURLProtocol.lastRequest = nil
        StubURLProtocol.simulatedError = nil
    }

    // MARK: - Request shape

    @Test func classifyDocumentPostsToTheRightPathWithTheBearerTokenAndJsonBody() async throws {
        StubURLProtocol.handler = { _ in
            .init(statusCode: 200, body: jsonData([
                "output": ["kind": "quote", "confidence": 0.93],
                "verification": ["spans": [], "arithmetic": [], "dates": []],
                "attempts": [],
            ]))
        }
        _ = try await makeClient().classifyDocument(validInput)

        let request = try #require(StubURLProtocol.lastRequest)
        #expect(request.url?.path == "/v1/tasks/classify_document")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer a-dev-token-that-is-long-enough-1234")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
    }

    @Test func extractQuotePostsToItsOwnPath() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: Self.extractQuoteResponseJSON()) }
        _ = try await makeClient().extractQuote(validInput)
        #expect(StubURLProtocol.lastRequest?.url?.path == "/v1/tasks/extract_quote")
    }

    /// TestFlight brief: "with neither [App Attest nor a dev token], it returns a typed 'not
    /// authorized' error" - with no authenticator at all (this client's default) and no dev
    /// token, there is nothing to authorize the request with, so no request is ever sent.
    @Test func withNoDevTokenAndNoAuthenticatorItFailsLocallyWithoutEverSendingARequest() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 401, body: jsonData(["error": "no dev token configured"])) }
        do {
            _ = try await makeClient(devToken: nil).classifyDocument(validInput)
            Issue.record("expected classifyDocument to throw")
        } catch let error as GatewayError {
            guard case .notAuthorized = error else {
                Issue.record("expected .notAuthorized, got \(error)")
                return
            }
        }
        #expect(StubURLProtocol.lastRequest == nil)
    }

    // MARK: - Authorization (TestFlight brief / ADR-0008)

    private func challengeJSON() -> Data {
        jsonData(["challenge": "test-challenge", "expiresAt": "2026-01-01T00:05:00.000Z"])
    }

    private func credentialsJSON(accessToken: String, refreshCredential: String = "refresh-1") -> Data {
        jsonData(["accessToken": accessToken, "accessExpiresAt": "2026-01-01T00:30:00.000Z", "refreshCredential": refreshCredential])
    }

    /// "Uses the dev token only when App Attest is unsupported (the simulator) and a dev token
    /// is configured" - an authenticator whose App Attest is unsupported must never be asked for
    /// a token at all; the client falls straight through to the dev token.
    @Test func whenAppAttestIsUnsupportedItFallsBackToTheDevTokenWithoutEverCallingTheAuthenticator() async throws {
        let appAttest = FakeAppAttestProvider()
        appAttest.setSupported(false)
        let authenticator = GatewayAuthenticator(
            appAttest: appAttest, credentialStore: InMemoryGatewayCredentialStore(), baseURL: baseURL, session: StubURLProtocol.makeSession(),
        )
        StubURLProtocol.handler = { _ in
            .init(statusCode: 200, body: jsonData([
                "output": ["kind": "quote", "confidence": 0.93],
                "verification": ["spans": [], "arithmetic": [], "dates": []],
                "attempts": [],
            ]))
        }

        let client = GatewayClient(
            configuration: GatewayClientConfiguration(baseURL: baseURL, devToken: "a-dev-token-that-is-long-enough-1234"),
            session: StubURLProtocol.makeSession(), authenticator: authenticator,
        )
        _ = try await client.classifyDocument(validInput)

        #expect(StubURLProtocol.lastRequest?.value(forHTTPHeaderField: "Authorization") == "Bearer a-dev-token-that-is-long-enough-1234")
        #expect(appAttest.generateKeyCallCount == 0)
    }

    /// When App Attest *is* supported, the authenticator's access token is used instead of the
    /// dev token, even if one happens to be configured too.
    @Test func whenAppAttestIsSupportedItUsesTheAuthenticatorsAccessTokenInsteadOfTheDevToken() async throws {
        let script = AuthRouteScript()
        script.respond("/v1/auth/challenge", with: [.init(statusCode: 200, body: challengeJSON())])
        script.respond("/v1/auth/attest", with: [.init(statusCode: 200, body: credentialsJSON(accessToken: "attested-token"))])
        StubURLProtocol.handler = { request in
            if request.url?.path.hasPrefix("/v1/auth/") == true {
                return script.handler(request)
            }
            return .init(statusCode: 200, body: jsonData([
                "output": ["kind": "quote", "confidence": 0.93],
                "verification": ["spans": [], "arithmetic": [], "dates": []],
                "attempts": [],
            ]))
        }

        let authenticator = GatewayAuthenticator(
            appAttest: FakeAppAttestProvider(), credentialStore: InMemoryGatewayCredentialStore(), baseURL: baseURL,
            session: StubURLProtocol.makeSession(),
        )
        let client = GatewayClient(
            configuration: GatewayClientConfiguration(baseURL: baseURL, devToken: "a-dev-token-that-is-long-enough-1234"),
            session: StubURLProtocol.makeSession(), authenticator: authenticator,
        )
        _ = try await client.classifyDocument(validInput)

        #expect(StubURLProtocol.lastRequest?.value(forHTTPHeaderField: "Authorization") == "Bearer attested-token")
    }

    /// On a 401 from a task route, the client refreshes once (through the authenticator) and
    /// retries the same request once - succeeding on the retry rather than surfacing the 401.
    @Test func retriesOnceAfter401WithAFreshlyRefreshedAccessToken() async throws {
        let script = AuthRouteScript()
        script.respond("/v1/auth/challenge", with: [.init(statusCode: 200, body: challengeJSON())])
        script.respond("/v1/auth/attest", with: [.init(statusCode: 200, body: credentialsJSON(accessToken: "stale-token"))])
        script.respond("/v1/auth/refresh", with: [.init(statusCode: 200, body: credentialsJSON(accessToken: "fresh-token", refreshCredential: "refresh-2"))])

        var taskRouteCallCount = 0
        StubURLProtocol.handler = { request in
            if request.url?.path.hasPrefix("/v1/auth/") == true {
                return script.handler(request)
            }
            taskRouteCallCount += 1
            let token = request.value(forHTTPHeaderField: "Authorization")
            if token == "Bearer stale-token" {
                return .init(statusCode: 401, body: jsonData(["error": "invalid token"]))
            }
            return .init(statusCode: 200, body: jsonData([
                "output": ["kind": "quote", "confidence": 0.93],
                "verification": ["spans": [], "arithmetic": [], "dates": []],
                "attempts": [],
            ]))
        }

        let authenticator = GatewayAuthenticator(
            appAttest: FakeAppAttestProvider(), credentialStore: InMemoryGatewayCredentialStore(), baseURL: baseURL,
            session: StubURLProtocol.makeSession(),
        )
        let client = GatewayClient(
            configuration: GatewayClientConfiguration(baseURL: baseURL, devToken: nil),
            session: StubURLProtocol.makeSession(), authenticator: authenticator,
        )
        let response = try await client.classifyDocument(validInput)

        #expect(response.output.kind == .quote)
        #expect(taskRouteCallCount == 2) // the original 401 plus exactly one retry
        #expect(StubURLProtocol.lastRequest?.value(forHTTPHeaderField: "Authorization") == "Bearer fresh-token")
    }

    /// `resetCredentials()` - TestFlight brief, "Reset" - forwards to the authenticator, which
    /// deletes its stored credential.
    @Test func resetCredentialsForwardsToTheAuthenticator() async throws {
        let script = AuthRouteScript()
        script.respond("/v1/auth/challenge", with: [.init(statusCode: 200, body: challengeJSON())])
        script.respond("/v1/auth/attest", with: [.init(statusCode: 200, body: credentialsJSON(accessToken: "access-1"))])
        StubURLProtocol.handler = script.handler

        let credentialStore = InMemoryGatewayCredentialStore()
        let authenticator = GatewayAuthenticator(
            appAttest: FakeAppAttestProvider(), credentialStore: credentialStore, baseURL: baseURL, session: StubURLProtocol.makeSession(),
        )
        let client = GatewayClient(
            configuration: GatewayClientConfiguration(baseURL: baseURL, devToken: nil),
            session: StubURLProtocol.makeSession(), authenticator: authenticator,
        )

        _ = try await authenticator.validAccessToken()
        #expect(try credentialStore.load() != nil)

        await client.resetCredentials()
        #expect(try credentialStore.load() == nil)
    }

    // MARK: - Success

    @Test func classifyDocumentDecodesA200Response() async throws {
        StubURLProtocol.handler = { _ in
            .init(statusCode: 200, body: jsonData([
                "output": ["kind": "quote", "confidence": 0.93],
                "verification": ["spans": [], "arithmetic": [], "dates": []],
                "attempts": [[
                    "task": "classify_document", "taskVersion": "1", "adapter": "anthropic", "model": "claude-haiku-4-5",
                    "inputTokens": 900, "outputTokens": 40, "costMicroUsd": 1100, "latencyMs": 800, "outcome": "valid",
                ]],
            ]))
        }
        let response = try await makeClient().classifyDocument(validInput)
        #expect(response.output.kind == .quote)
        #expect(response.output.confidence == 0.93)
        #expect(response.attempts.count == 1)
    }

    @Test func extractQuoteDecodesA200Response() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: Self.extractQuoteResponseJSON()) }
        let response = try await makeClient().extractQuote(validInput)
        #expect(response.output.vendor.name?.value == "Smith Movers LLC")
        #expect(response.output.total?.value.amountCents == 245000)
    }

    // MARK: - Error taxonomy

    @Test func status401MapsToAuth() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 401, body: jsonData(["error": "invalid token"])) }
        await #expect(throws: GatewayError.auth(message: "invalid token")) {
            try await makeClient().classifyDocument(validInput)
        }
    }

    @Test func status400MapsToInvalidWithDetails() async throws {
        StubURLProtocol.handler = { _ in
            .init(statusCode: 400, body: jsonData([
                "error": "request body failed validation",
                "details": [["path": "/pageCount", "message": "must be >= 1"]],
            ]))
        }
        await #expect(throws: GatewayError.invalid(
            message: "request body failed validation",
            details: [GatewayError.ValidationDetail(path: "/pageCount", message: "must be >= 1")],
        )) {
            try await makeClient().classifyDocument(validInput)
        }
    }

    @Test func status413MapsToLimits() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 413, body: jsonData(["error": "request body exceeds the size limit"])) }
        await #expect(throws: GatewayError.limits(message: "request body exceeds the size limit")) {
            try await makeClient().classifyDocument(validInput)
        }
    }

    @Test func status429MapsToLimits() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 429, body: jsonData(["error": "rate limit exceeded"])) }
        await #expect(throws: GatewayError.limits(message: "rate limit exceeded")) {
            try await makeClient().classifyDocument(validInput)
        }
    }

    @Test func status503WithSpendCapMessageMapsToLimits() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 503, body: jsonData(["error": "daily spend cap reached for this gateway instance"])) }
        await #expect(throws: GatewayError.limits(message: "daily spend cap reached for this gateway instance")) {
            try await makeClient().classifyDocument(validInput)
        }
    }

    @Test func status503WithoutSpendCapMessageMapsToRetryableProvider() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 503, body: jsonData(["error": "the model provider call failed"])) }
        await #expect(throws: GatewayError.provider(message: "the model provider call failed", retryable: true)) {
            try await makeClient().classifyDocument(validInput)
        }
    }

    @Test func status502MapsToNonRetryableProvider() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 502, body: jsonData(["error": "extraction failed on every available model"])) }
        await #expect(throws: GatewayError.provider(message: "extraction failed on every available model", retryable: false)) {
            try await makeClient().classifyDocument(validInput)
        }
    }

    @Test func status500MapsToNonRetryableProvider() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 500, body: jsonData(["error": "internal error"])) }
        await #expect(throws: GatewayError.provider(message: "internal error", retryable: false)) {
            try await makeClient().classifyDocument(validInput)
        }
    }

    @Test func status504MapsToTimeout() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 504, body: jsonData(["error": "request timed out"])) }
        await #expect(throws: GatewayError.timeout) {
            try await makeClient().classifyDocument(validInput)
        }
    }

    // MARK: - Transport-level failures

    @Test func aUrlErrorCancelledMapsToCancelled() async throws {
        StubURLProtocol.simulatedError = URLError(.cancelled)
        await #expect(throws: GatewayError.cancelled) {
            try await makeClient().classifyDocument(validInput)
        }
    }

    @Test func aUrlErrorTimedOutMapsToTimeout() async throws {
        StubURLProtocol.simulatedError = URLError(.timedOut)
        await #expect(throws: GatewayError.timeout) {
            try await makeClient().classifyDocument(validInput)
        }
    }

    // MARK: - Fix round 1 item A3: GatewayClient only ever sees redacted text

    /// `classifyDocument`/`extractQuote` take `RedactedDocumentText`, which can only be produced
    /// by `ClassERedaction.redact(_:)` - this proves the request body actually sent over the
    /// wire is the redacted text, not whatever `DocumentText` the caller started with, closing
    /// the gap a plain-`DocumentText` parameter would have left (a caller could forget to
    /// redact; this signature makes that impossible to even attempt).
    @Test func theRequestBodyCarriesRedactedTextNotTheOriginal() async throws {
        StubURLProtocol.handler = { _ in
            .init(statusCode: 200, body: jsonData([
                "output": ["kind": "quote", "confidence": 0.93],
                "verification": ["spans": [], "arithmetic": [], "dates": []],
                "attempts": [],
            ]))
        }
        let withASecretCode = ClassERedaction.redact(DocumentText(text: "Gate code: 4521", pageCount: 1))
        _ = try await makeClient().classifyDocument(withASecretCode)

        // `URLSession` delivers the body to a `URLProtocol` as a stream, not `httpBody` directly.
        let stream = try #require(StubURLProtocol.lastRequest?.httpBodyStream)
        let body = Self.readAll(stream)
        let decoded = try JSONDecoder().decode(DocumentText.self, from: body)
        #expect(decoded.text == "Gate code: [REDACTED]")
        #expect(!decoded.text.contains("4521"))
    }

    @Test func inspectEncodedQuoteAndClassificationBytesAfterAMisplacedContact() async throws {
        let lines = [
            "Company: Harbor Moving", "Carrier: (206) 555‑0140", "Vendor: ٢٠٦٥٥٥٠١٤٠",
            "Pickup: 12 Sample Street", "Company: sample.example/path", "Vendor: office@example.org",
            "Intercom: 7 6 2 5", "Código de la puerta: #9136*", "Total: $1,893.01",
            "Pickup window: 2028-02-28 - 2028-02-29", "Permit: HG123456789012",
        ]
        let text = ClassERedaction.redact(.init(
            text: SpanNormalization.joinPages([lines.joined(separator: "\n")]), pageCount: 1))
        for quote in [true, false] {
            if quote {
                StubURLProtocol.handler = { _ in .init(statusCode: 200, body: Self.extractQuoteResponseJSON()) }
                _ = try await makeClient().extractQuote(text)
            } else {
                StubURLProtocol.handler = { _ in
                    .init(statusCode: 200, body: jsonData([
                        "output": ["kind": "quote", "confidence": 0.93],
                        "verification": ["spans": [], "arithmetic": [], "dates": []],
                        "attempts": [],
                    ]))
                }
                _ = try await makeClient().classifyDocument(text.minimizedForClassification())
            }
            let request = try #require(StubURLProtocol.lastRequest)
            let bytes = Self.readAll(try #require(request.httpBodyStream))
            let actual = try JSONDecoder().decode(DocumentText.self, from: bytes)
            #expect(actual.pageCount == 1)
            for clue in ["0140", "٥٥٥", "Sample Street", ".example", "@", "7 6 2 5", "9136"] {
                #expect(!actual.text.contains(clue))
                #expect(bytes.range(of: Data(clue.utf8)) == nil)
            }
            for row in [lines[0]] + Array(lines.suffix(3)) { #expect(actual.text.contains(row)) }
            #expect(actual.text.contains("[REDACTED]"))
        }
    }

    @Test func bookingEndpointOnlyReceivesSelectedLinesAndAnonymousPageBoundaries() async throws {
        let original = DocumentText(text: SpanNormalization.joinPages([
            "Moving Help booking\nGate code: 5248\nService address: 219 Main St\nCustomer: Test Renter\nPickup city: Bellevue",
            "Service: labor\n3 movers for 4 hours\nTotal: $190.20\nMobile: 206-555-0100\nCompany: ٢٠٦٥٥٥٠١٤٠\nVendor: (206) 555‑0140\nCompany: sample.example/path",
        ]), pageCount: 2)
        let filtered = try ReservationDocument(original)
        let selected = try filtered.selecting(Set(filtered.lines.filter {
            !$0.text.hasPrefix("Total") && !$0.text.hasPrefix("Pickup city")
        }.map(\.id)))
        let reply = try JSONEncoder().encode(selected.demoResponse())
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: reply) }
        let value = try await makeClient().extractRentalReservation(selected)
        let request = try #require(StubURLProtocol.lastRequest)
        #expect(request.url?.path == "/v1/tasks/extract_rental_reservation")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer a-dev-token-that-is-long-enough-1234")
        let body = Self.readAll(try #require(request.httpBodyStream))
        let document = try JSONDecoder().decode(DocumentText.self, from: body)
        #expect(document.text == SpanNormalization.joinPages(["Moving Help booking", "Service: labor\n3 movers for 4 hours"]))
        #expect(document.pageCount == 2)
        let tree = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(Set(tree.keys) == ["text", "pageCount"])
        let reading = try ReservationReading(pdf: original, sent: selected, response: value, runID: UUID())
        #expect(reading.terms.workers == 3)
        #expect(reading.terms.hours == 4)
        #expect(reading.terms.total?.amountCents == 19_020)
        #expect(reading.terms.fromCity == "Bellevue")
    }

    @Test func unprocessableBookingResponseIsRejectedBeforeReview() async throws {
        let filtered = try ReservationDocument(.init(text: SpanNormalization.joinPages(["Vendor: Sample"]), pageCount: 1))
        var payload = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(filtered.demoResponse())) as? [String: Any])
        payload["attempts"] = []
        let reply = try JSONSerialization.data(withJSONObject: payload)
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: reply) }
        await #expect(throws: ValidationError.self) { try await makeClient().extractRentalReservation(filtered) }
    }

    static func cameraFixture() -> Data { makeTinyJPEGData() }

    static func readAll(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        let bufferSize = 4096
        var buffer = [UInt8](repeating: 0, count: bufferSize)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: bufferSize)
            guard read > 0 else { break }
            data.append(buffer, count: read)
        }
        return data
    }

    @Test func anInvalidInputIsRejectedBeforeAnyRequestIsSent() async throws {
        StubURLProtocol.handler = { _ in Issue.record("should never reach the network"); return .init(statusCode: 200, body: Data()) }
        let tooManyPages = ClassERedaction.redact(DocumentText(text: "short", pageCount: -1))
        await #expect(throws: GatewayError.self) {
            try await makeClient().classifyDocument(tooManyPages)
        }
        #expect(StubURLProtocol.lastRequest == nil)
    }

    // MARK: - inventory_from_capture (docs/briefs/phase-1c-inventory-review.md)

    private static func inventoryInput() throws -> PreparedInventoryInput {
        try InventoryImagePrep.prepareInput(roomKind: .living, plaintextImages: [makeTinyJPEGData()], roomPlanSummary: nil)
    }

    @Test func inventoryFromCapturePostsToItsOwnPath() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: Self.inventoryFromCaptureResponseJSON()) }
        _ = try await makeClient().inventoryFromCapture(Self.inventoryInput())
        #expect(StubURLProtocol.lastRequest?.url?.path == "/v1/tasks/inventory_from_capture")
    }

    @Test func inventoryFromCaptureDecodesA200Response() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: Self.inventoryFromCaptureResponseJSON()) }
        let response = try await makeClient().inventoryFromCapture(Self.inventoryInput())
        #expect(response.output.items.count == 1)
        #expect(response.output.items[0].label == "Blue sofa")
    }

    @Test func anInventoryInputWithNoImagesIsRejectedBeforeAnyRequestIsSent() async throws {
        StubURLProtocol.handler = { _ in Issue.record("should never reach the network"); return .init(statusCode: 200, body: Data()) }
        let noImages = try InventoryImagePrep.prepareInput(roomKind: .living, plaintextImages: [], roomPlanSummary: nil)
        await #expect(throws: GatewayError.self) {
            try await makeClient().inventoryFromCapture(noImages)
        }
        #expect(StubURLProtocol.lastRequest == nil)
    }

    @Test func inventoryFromCaptureUsesItsOwnTimeoutBudget() {
        #expect(GatewayClient.inventoryFromCaptureTimeout == 125)
    }

    // MARK: - Fix round 1 item 5: GatewayClient only ever sees prepared images

    /// `inventoryFromCapture` takes `PreparedInventoryInput`, which can only be produced by
    /// `InventoryImagePrep.prepareInput` - this proves the request body actually sent over the
    /// wire carries the *prepared* image (downsampled to the schema's own max dimension), not
    /// whatever raw, oversized bytes a caller started with, closing the gap a plain
    /// `InventoryFromCaptureInput` parameter would have left (a caller could assemble one by hand
    /// from an un-prepared image; this signature makes that impossible to even attempt).
    @Test func theRequestBodyCarriesThePreparedImageNotTheRawOne() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: Self.inventoryFromCaptureResponseJSON()) }
        let rawOversizedImage = makeTinyJPEGData(width: 3000, height: 2000)
        let prepared = try InventoryImagePrep.prepareInput(roomKind: .living, plaintextImages: [rawOversizedImage], roomPlanSummary: nil)
        _ = try await makeClient().inventoryFromCapture(prepared)

        let stream = try #require(StubURLProtocol.lastRequest?.httpBodyStream)
        let body = Self.readAll(stream)
        let decoded = try JSONDecoder().decode(InventoryFromCaptureInput.self, from: body)
        let image = try #require(decoded.images.first)
        #expect(max(image.widthPx, image.heightPx) == InventoryImagePrep.maxDimensionPixels)
        #expect(max(image.widthPx, image.heightPx) < 3000)
        let imageBytes = try #require(Data(base64Encoded: image.data))
        #expect(CGImageSourceCreateWithData(imageBytes as CFData, nil) != nil)
    }

    // MARK: - packing_guidance (docs/briefs/core-2-3-packing.md Core 3)

    private static func packingGuidanceItem(photo: PackingGuidanceImage? = nil) -> PackingGuidanceItem {
        PackingGuidanceItem(
            label: "Framed mirror", category: .decor, quantity: 1, quantityIsEstimate: false, fragile: true, disassemblyNotes: nil,
            dimensionRange: nil, volume: nil, weight: nil, photo: photo,
        )
    }

    private static func packingGuidanceInput(plaintextPhoto: Data? = nil) throws -> PreparedPackingGuidanceInput {
        try PackingGuidanceImagePrep.prepareInput(
            item: packingGuidanceItem(), roomKind: .living, whoPacks: .household, moveDateWindow: nil,
            plaintextPhoto: plaintextPhoto,
        )
    }

    @Test func packingGuidancePostsToItsOwnPath() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: Self.packingGuidanceResponseJSON()) }
        _ = try await makeClient().packingGuidance(Self.packingGuidanceInput())
        #expect(StubURLProtocol.lastRequest?.url?.path == "/v1/tasks/packing_guidance")
    }

    @Test func packingGuidanceDecodesA200Response() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: Self.packingGuidanceResponseJSON()) }
        let response = try await makeClient().packingGuidance(Self.packingGuidanceInput())
        #expect(response.output.actions.count == 2)
    }

    @Test func packingGuidanceUsesItsOwnTimeoutBudget() {
        #expect(GatewayClient.packingGuidanceTimeout == 35)
    }

    /// Mirrors `theRequestBodyCarriesThePreparedImageNotTheRawOne` above: `packingGuidance` takes
    /// `PreparedPackingGuidanceInput`, which can only be produced by
    /// `PackingGuidanceImagePrep.prepareInput` - this proves the request body actually sent over
    /// the wire carries the *prepared* photo, not raw, oversized bytes.
    @Test func theRequestBodyCarriesThePreparedPhotoNotTheRawOne() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: Self.packingGuidanceResponseJSON()) }
        let rawOversizedPhoto = makeTinyJPEGData(width: 3000, height: 2000)
        let prepared = try Self.packingGuidanceInput(plaintextPhoto: rawOversizedPhoto)
        _ = try await makeClient().packingGuidance(prepared)

        let stream = try #require(StubURLProtocol.lastRequest?.httpBodyStream)
        let body = Self.readAll(stream)
        let decoded = try JSONDecoder().decode(PackingGuidanceInput.self, from: body)
        let photo = try #require(decoded.item.photo)
        #expect(max(photo.widthPx, photo.heightPx) == PackingGuidanceImagePrep.maxDimensionPixels)
        #expect(max(photo.widthPx, photo.heightPx) < 3000)
    }

    @Test func packingGuidanceWithNoPhotoSendsANullPhotoField() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: Self.packingGuidanceResponseJSON()) }
        _ = try await makeClient().packingGuidance(Self.packingGuidanceInput())

        let stream = try #require(StubURLProtocol.lastRequest?.httpBodyStream)
        let decoded = try JSONDecoder().decode(PackingGuidanceInput.self, from: Self.readAll(stream))
        #expect(decoded.item.photo == nil)
    }

    @Test func packingPhotoUsesTheSharedJpegBoundaryAndOneBoxScope() async throws {
        let household = UUID(), home = UUID(), roomID = UUID()
        let move = MoveProjection(id: UUID(), householdId: household, originHomeId: home, destinationHomeId: UUID(),
                                  dateWindow: nil, captureIntent: .haveInventory)
        let room = RoomProjection(id: roomID, householdId: household, homeId: home, name: "Sensitive room", kind: .kitchen)
        let box = BoxProjection(id: UUID(), householdId: household, homeId: home, roomId: roomID,
            number: 42, contentsSummary: "Sensitive box", fragile: true, captureIds: [], itemIds: [])
        let session = try BoxPackingSession(board: .init(move: move, rooms: [room], boxes: [box]), boxID: box.id)
        let frame = UUID()
        #expect(throws: BoxReviewError.response) { try PreparedBoxStep(session: session, frames: []) }
        #expect(throws: (any Error).self) { try PreparedBoxStep(session: session, frames: [(frame, Data())]) }
        #expect(StubURLProtocol.lastRequest == nil)
        let raw = makeTinyJPEGData() + Data("USER METADATA".utf8)
        let value = try PreparedBoxStep(session: session, frames: [(frame, raw)])
        let bytes = try JSONEncoder().encode(value.sampleResponse())
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: bytes) }
        let response = try await makeClient().boxContentsStep(value)
        #expect(response == value.sampleResponse())
        let sent = try #require(StubURLProtocol.lastRequest)
        #expect(sent.url?.path == "/v1/tasks/box_contents_step")
        #expect(sent.httpMethod == "POST")
        let body = Self.readAll(try #require(sent.httpBodyStream))
        let input = try JSONDecoder().decode(BoxContentsStepInput.self, from: body)
        #expect(input == value.value)
        #expect(input.boxNumber == 42)
        #expect(input.frames.map(\.index) == [0])
        let jpeg = try #require(Data(base64Encoded: input.frames[0].data))
        #expect(jpeg.range(of: Data("USER METADATA".utf8)) == nil)
        let json = String(decoding: body, as: UTF8.self)
        for secret in ["Sensitive", frame.uuidString, household.uuidString, roomID.uuidString, box.id.uuidString] {
            #expect(!json.contains(secret))
        }
    }

    @Test func packingPlanSendsOnlyThePreparedSnapshotAndUsesItsLongTimeout() async throws {
        let household = UUID(), home = UUID(), roomID = UUID()
        let move = MoveProjection(id: UUID(), householdId: household, originHomeId: home, destinationHomeId: UUID(),
                                  dateWindow: nil, captureIntent: .quickEstimate)
        let room = RoomProjection(id: roomID, householdId: household, homeId: home, name: "Secret name", kind: .kitchen)
        let item = ItemProjection(id: UUID(), householdId: household, homeId: home, roomId: roomID,
            label: "Plates", category: .other, quantity: 2, quantityIsEstimate: false,
            volumeRange: .init(lowCuFt: 1, highCuFt: 2, confidence: 0.7, method: "private method"),
            weightRange: .init(lowLb: 2, highLb: 5, confidence: 0.7, method: nil), dimensionRange: nil,
            fragile: true, disassemblyNotes: "Gate code 4567")
        let snapshot = try PackingRequest(MoveBoard(move: move, rooms: [room], items: [item]),role:.household)
        let expected = snapshot.demoResponse()
        let response = try JSONEncoder().encode(expected)
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: response) }
        let received = try await makeClient().planPacking(snapshot)
        #expect(received == expected)
        let request = try #require(StubURLProtocol.lastRequest)
        #expect(request.url?.path == "/v1/tasks/plan_packing")
        #expect(request.httpMethod == "POST")
        #expect(request.timeoutInterval == GatewayClient.planPackingTimeout)
        let data = Self.readAll(try #require(request.httpBodyStream))
        #expect(try JSONDecoder().decode(PlanPackingInput.self, from: data) == snapshot.value)
        #expect(snapshot.value.rooms[0].items[0].disassemblyNotes == nil)
        let text = String(decoding: data, as: UTF8.self)
        for secret in [room.name, item.id.uuidString, "private method", "Gate code 4567"] {
            #expect(!text.contains(secret))
        }
    }

    // MARK: - lookupFmcsa (docs/briefs/phase-1d-wiring.md deliverable 1)

    private static func vendorRegistrationJSON() -> Data {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { url.deleteLastPathComponent() }
        url.appendPathComponent("schemas/fixtures/VendorRegistration/carrier-active.json")
        guard let data = try? Data(contentsOf: url) else {
            Issue.record("missing fixture at \(url.path)")
            return Data("{}".utf8)
        }
        return data
    }

    @Test func lookupFmcsaPostsToItsOwnPathWithTheInputBody() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: Self.vendorRegistrationJSON()) }
        _ = try await makeClient().lookupFmcsa(FmcsaLookupInput(usdot: "44110", mcNumber: nil))

        let request = try #require(StubURLProtocol.lastRequest)
        #expect(request.url?.path == "/v1/lookups/fmcsa")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer a-dev-token-that-is-long-enough-1234")

        let stream = try #require(request.httpBodyStream)
        let decoded = try JSONDecoder().decode(FmcsaLookupInput.self, from: Self.readAll(stream))
        #expect(decoded == FmcsaLookupInput(usdot: "44110", mcNumber: nil))
    }

    /// The 200 case (exit criteria: "the FMCSA client against a stub (200, 404, 503)").
    @Test func lookupFmcsaDecodesA200ResponseAsAVendorRegistration() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: Self.vendorRegistrationJSON()) }
        let registration = try await makeClient().lookupFmcsa(FmcsaLookupInput(usdot: "44110", mcNumber: nil))
        #expect(registration.legalName == "GREYHOUND LINES INC")
        #expect(registration.operatingStatus == .active)
        #expect(registration.authorities.contains { $0.kind == .carrierCommon && $0.status == .active })
    }

    /// The 404 case: no FMCSA record for this identifier - mapped as a non-retryable provider
    /// failure (there is no registration to show, surfaced the same way as any other lookup
    /// failure, never as "unverified = bad" - the brief's own wording for the 503 case applies
    /// here too).
    @Test func lookupFmcsaStatus404MapsToANonRetryableProviderError() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 404, body: jsonData(["error": "carrier not found"])) }
        await #expect(throws: GatewayError.provider(message: "carrier not found", retryable: false)) {
            try await makeClient().lookupFmcsa(FmcsaLookupInput(usdot: "9999999", mcNumber: nil))
        }
    }

    /// The 503 "lookup unavailable" case (exit criteria): distinct from an ordinary retryable
    /// provider 503 - `services/gateway/src/fmcsa-route.ts` returns this exact message when no
    /// `FMCSA_WEB_KEY` is configured, which the app shows as "Couldn't check registration yet".
    @Test func lookupFmcsaStatus503WithLookupUnavailableMessageMapsToItsOwnDistinctCase() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 503, body: jsonData(["error": "lookup unavailable"])) }
        await #expect(throws: GatewayError.lookupUnavailable) {
            try await makeClient().lookupFmcsa(FmcsaLookupInput(usdot: "44110", mcNumber: nil))
        }
    }

    /// The other 503 shape from the same route (an upstream FMCSA failure) stays a retryable
    /// provider error, exactly like every other task route's own 503 handling - only the "lookup
    /// unavailable" message gets the distinct case above.
    @Test func lookupFmcsaStatus503WithAnUpstreamFailureMessageMapsToRetryableProvider() async throws {
        StubURLProtocol.handler = { _ in .init(statusCode: 503, body: jsonData(["error": "the FMCSA lookup failed"])) }
        await #expect(throws: GatewayError.provider(message: "the FMCSA lookup failed", retryable: true)) {
            try await makeClient().lookupFmcsa(FmcsaLookupInput(usdot: "44110", mcNumber: nil))
        }
    }

    @Test func lookupFmcsaUsesItsOwnShortTimeoutBudget() {
        #expect(GatewayClient.lookupFmcsaTimeout == 10)
    }

    // MARK: - fixtures

    /// `schemas/fixtures/ExtractQuoteResponse/binding-quote.json` read straight from its repo
    /// location (no SPM resource bundling set up for this package) - the same real, schema-valid
    /// gateway-response fixture `FakeGatewayClient` mirrors.
    private static func extractQuoteResponseJSON() -> Data {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { url.deleteLastPathComponent() }
        url.appendPathComponent("schemas/fixtures/ExtractQuoteResponse/binding-quote.json")
        guard let data = try? Data(contentsOf: url) else {
            Issue.record("missing fixture at \(url.path)")
            return Data("{}".utf8)
        }
        return data
    }

    /// `schemas/fixtures/InventoryFromCaptureResponse/living-room.json`, the same real,
    /// schema-valid fixture the eval corpus scores against.
    private static func inventoryFromCaptureResponseJSON() -> Data {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { url.deleteLastPathComponent() }
        url.appendPathComponent("schemas/fixtures/InventoryFromCaptureResponse/living-room.json")
        guard let data = try? Data(contentsOf: url) else {
            Issue.record("missing fixture at \(url.path)")
            return Data("{}".utf8)
        }
        return data
    }

    /// `schemas/fixtures/PackingGuidanceResponse/mirror.json`.
    private static func packingGuidanceResponseJSON() -> Data {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { url.deleteLastPathComponent() }
        url.appendPathComponent("schemas/fixtures/PackingGuidanceResponse/mirror.json")
        guard let data = try? Data(contentsOf: url) else {
            Issue.record("missing fixture at \(url.path)")
            return Data("{}".utf8)
        }
        return data
    }
}

extension GatewayClientTests {
    @Test func walkthroughPreservesEvidenceAndRequiresReviewOfFlaggedItems() async throws {
        let frameId = UUID()
        let room = WalkthroughSessionEngine.start(roomKind: .bedroom, roomLabel: "Door code 4521")
        let data = try InventoryImagePrep.prepareWalkthroughFrameBase64(plaintext: makeTinyJPEGData())
        let session = WalkthroughSessionEngine.addFrame(room, data: data, keyframeId: frameId)
        let begun = try #require(WalkthroughSessionEngine.beginStep(session, now: Date()))
        let action = WalkthroughProposeItemAction(
            type: "propose_item", ref: "chair-1", label: "Armchair", category: .furniture, quantity: 1,
            quantityIsEstimate: false, volume: .init(lowCuFt: 1, highCuFt: 4, confidence: 0.8, method: "estimate"),
            weight: .init(lowLb: 10, highLb: 20, confidence: 0.8, method: "estimate"), dimensionRange: nil,
            fragile: false, disassemblyNotes: nil, confidence: 0.95, basis: .seen, basisReason: nil, frameIndex: 0,
            boundingBox: nil, refines: nil
        )
        let reply = WalkthroughStepResponse(
            output: .init(actions: [.walkthroughNoteAction(.init(type: "note", text: "Check the lamp")),
                                    .walkthroughProposeItemAction(action)]),
            verification: .init(rejectedActions: [], flags: [
                .init(description: "Size", passed: false, reason: "Unusually small", actionIndices: [1])
            ]), attempts: []
        )
        let payload = try HomerJSON.encoder.encode(reply)
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: payload) }
        let result = try await makeClient().step(begun.request.input)
        let request = try #require(StubURLProtocol.lastRequest)
        #expect(request.url?.path == "/v1/tasks/walkthrough_step")
        #expect(request.value(forHTTPHeaderField: "Authorization")?.hasPrefix("Bearer ") == true)
        let sent = try WalkthroughBridge.request(begun.request.input)
        #expect(!sent.roomLabel.contains("4521"))
        #expect(sent.frames.first?.data == data)
        let updated = WalkthroughSessionEngine.applyStepResult(
            begun.session, output: result, keyframeIdsByFrameIndex: begun.request.keyframeIdsByFrameIndex
        )
        let proposal = WalkthroughSessionEngine.buildInventoryProposal(
            updated, householdId: UUID(), homeId: UUID(), roomId: UUID(), model: "walkthrough_step",
            runId: UUID(), createdAt: Date()
        )
        let item = try #require(proposal.candidates.first)
        #expect(item.pendingKeyframeId == frameId)
        #expect(item.implausibilityReason == "Unusually small")
        #expect(!InventoryReviewPolicy.isEligibleForConfirmAll(item))
        let invalid = try WalkthroughBridge.result(reply, frameCount: 0)
        #expect(invalid.actions.count == 1)
    }

    @Test func walkthroughRequiresFramesBeforeContactingGateway() async {
        let empty = WalkthroughStep.Input(
            roomKind: .bedroom, roomLabel: "Bedroom", stepIndex: 0, frames: [], knownItems: [],
            guidanceHistory: [], answers: [], notes: [], roomPlanSummary: nil
        )
        await #expect(throws: GatewayError.self) { try await makeClient().step(empty) }
        #expect(StubURLProtocol.lastRequest == nil)
    }
}

extension GatewayClientTests {
    @Test func followThroughSendsOnlyTheExplicitLinkedViewAndSafeShortAnswer() async throws {
        let data = try InventoryImagePrep.prepareWalkthroughFrameBase64(plaintext: makeTinyJPEGData())
        let history = WalkthroughStep.GuidanceRecord(id: "shelf", kind: .zoomIn, target: "Lower shelf", outcome: .done)
        func make(_ answer: String, linked: String = "shelf", ref: String = "question", index: Int = 0, repeatLink: Bool = false)
            -> WalkthroughStep.Input
        {
            .init(
                roomKind: .living, roomLabel: "Room", stepIndex: 7,
                frames: [
                    .init(index: index, data: data, respondingToGuidanceId: repeatLink ? linked : nil),
                    .init(index: 1, data: data, respondingToGuidanceId: linked),
                ], knownItems: [], guidanceHistory: [history],
                answers: [
                    .init(questionId: ref, question: "How many boxes?", answer: answer)
                ], notes: ["Check bottom shelf", "Call 206-555-0117", "3 4 5 6"], roomPlanSummary: nil)
        }
        for bad in [
            make("Five", linked: "Closed"), make("Five", repeatLink: true), make("Five", index: 1), make("Five", ref: "PIN-3411"),
            make("Clave 5 6 7 8"), make("me@example.invalid"), make("5\u{200b}5\u{200c}5\u{200d}5"),
        ] {
            await #expect(throws: GatewayError.self) { try await makeClient().step(bad) }
        }
        #expect(StubURLProtocol.lastRequest == nil)
        let response = WalkthroughStepResponse(
            output: .init(actions: []), verification: .init(rejectedActions: [], flags: []), attempts: [])
        let payload = try HomerJSON.encoder.encode(response)
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: payload) }
        let output = try await makeClient().step(make("Five"))
        #expect(output.receipt == nil)
        let bytes = Self.readAll(try #require(StubURLProtocol.lastRequest?.httpBodyStream))
        let request = try HomerJSON.decoder.decode(WalkthroughStepInput.self, from: bytes)
        try request.validate()
        #expect(request.frames.map(\.respondingToGuidanceId) == [nil, "shelf"])
        #expect(request.answers.map(\.answer) == ["Five"])
        #expect(request.notes == ["Check bottom shelf"])
    }

    @Test func bridgeIgnoresUnusableInstructionsAndKeepsSiblingWarningsAndLatestAttempt() throws {
        typealias Action = WalkthroughAction
        func guide(_ id: String, _ target: String, _ frame: Int?, _ rect: BoundingBox?) -> Action {
            .walkthroughGuideAction(
                .init(
                    type: "guide", id: id, kind: .pan, target: target,
                    reason: "I can see a corner.", frameIndex: frame, boundingBox: rect, priority: .normal))
        }
        func attempt(_ model: String) -> GatewayAttempt {
            .init(
                task: "walkthrough_step", taskVersion: "2", adapter: "fake", model: model, inputTokens: 1,
                outputTokens: 2, costMicroUsd: 0, latencyMs: 1, outcome: model == "first" ? .escalated : .valid)
        }
        let item = WalkthroughProposeItemAction(
            type: "propose_item", ref: "sofa", label: "Blue sofa", category: .furniture, quantity: 1,
            quantityIsEstimate: false,
            volume: .init(lowCuFt: 3, highCuFt: 10, confidence: 0.9, method: "estimate"),
            weight: .init(lowLb: 1, highLb: 2, confidence: 0.9, method: "estimate"),
            dimensionRange: nil, fragile: false, disassemblyNotes: nil, confidence: 0.95, basis: .seen,
            basisReason: nil, frameIndex: 0,
            boundingBox: nil, refines: nil)
        let corner = BoundingBox(x: 0.8, y: 0.8, width: 0.2, height: 0.2)
        let actions: [Action] = [
            guide("g1", "Show the documents", 0, nil), guide("g2", "Show the sofa", nil, corner),
            guide("g3", "Show the sofa", 0, .init(x: 0.9, y: 0.8, width: 0.2, height: 0.2)),
            guide("g4", "Show the sofa", 0, .init(x: 0.9, y: 0.8, width: 0, height: 0.2)),
            guide("g5", "Show the sofa", 2, nil), guide("g6", "Show the sofa", 0, corner),
            .walkthroughAskUserAction(
                .init(type: "ask_user", id: "q1", question: "¿Cuál es la contraseña?", options: [], aboutRef: nil)),
            .walkthroughProposeItemAction(item),
            .walkthroughAskUserAction(
                .init(
                    type: "ask_user", id: "q2", question: "What size?", options: ["Small", "ZIP 98101"], aboutRef: nil)),
        ]
        let response = WalkthroughStepResponse(
            output: .init(actions: actions),
            verification: .init(
                rejectedActions: [],
                flags: [
                    .init(description: "Weight", passed: false, reason: "Check the weight", actionIndices: [7])
                ]), attempts: [attempt("first"), attempt("second")])
        let run = UUID()
        let result = try WalkthroughBridge.result(response, frameCount: 1, runID: run)
        try #require(result.actions.count == 2)
        guard case .guide(let valid) = result.actions[0], case .proposeItem(let sofa) = result.actions[1] else {
            Issue.record("Expected the marked sofa and its proposal")
            return
        }
        #expect(valid.id == "g6" && valid.frameReference?.boundingBox == corner)
        #expect(sofa.reviewReason == "Check the weight")
        #expect(result.receipt?.model == "second")
        #expect(result.receipt?.taskVersion == "2")
        #expect(result.receipt?.runID == run)
        #expect(result.usage?.attempts == response.attempts)
    }
}

extension GatewayClientTests {
    @Test func noSuggestionIsDifferentFromNoUsableReply() throws {
        let empty = WalkthroughStepResponse(
            output: .init(actions: []), verification: .init(rejectedActions: [], flags: []), attempts: [])
        let observation = try WalkthroughBridge.result(empty, frameCount: 1)
        #expect(observation.actions.isEmpty)
        let rejected = WalkthroughStepResponse(
            output: .init(actions: []),
            verification: .init(
                rejectedActions: [
                    .init(description: "Missing frame", passed: false, reason: nil, actionIndices: [0])
                ], flags: []), attempts: [])
        let unsafe = WalkthroughStepResponse(
            output: .init(actions: [
                .walkthroughAskUserAction(
                    .init(type: "ask_user", id: "p", question: "Read the lockbox code", options: [], aboutRef: nil))
            ]), verification: .init(rejectedActions: [], flags: []), attempts: [])
        for invalid in [rejected, unsafe] {
            #expect(throws: GatewayError.self) { try WalkthroughBridge.result(invalid, frameCount: 1) }
        }
    }
}

extension GatewayClientTests {
    @Test func slashRichCameraBodyStaysWithinBudgetAndABiggerOneStaysLocal() async throws {
        func batch(_ size: Int) -> WalkthroughStep.Input {
            let frame = String(repeating: "/", count: size / 4)
            return .init(
                roomKind: .living, roomLabel: "Room", stepIndex: 1,
                frames: (0..<4).map { .init(index: $0, data: frame, respondingToGuidanceId: nil) },
                knownItems: [], guidanceHistory: [], answers: [], notes: [], roomPlanSummary: nil)
        }
        let limit = WalkthroughStep.maxEncodedFrameBytes
        #expect(throws: GatewayError.self) { try WalkthroughBridge.request(batch(limit + 4)) }
        #expect(StubURLProtocol.lastRequest == nil)
        let empty = WalkthroughStepResponse(
            output: .init(actions: []), verification: .init(rejectedActions: [], flags: []), attempts: [])
        let payload = try HomerJSON.encoder.encode(empty)
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: payload) }
        _ = try await makeClient().step(batch(limit))
        let bytes = Self.readAll(try #require(StubURLProtocol.lastRequest?.httpBodyStream))
        #expect(bytes.count > limit && bytes.count < 6 * 1024 * 1024)
    }
}
