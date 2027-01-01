import Foundation
import HomerContracts
import HomerData
import HomerDomain
import Testing

@testable import HomerGateway

private let fixtures = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "schemas/fixtures")
private func fixture(_ name: String) throws -> Data {
    try Data(contentsOf: fixtures.appending(path: "MoverCheckResponse/\(name).json"))
}
private func client(_ permit: OnlinePermit? = nil) -> GatewayClient {
    let setup = GatewayClientConfiguration(baseURL: URL(string: "https://demo.invalid")!, devToken: "synthetic")
    if let permit { return .init(configuration: setup, permit: permit, session: StubURLProtocol.makeSession()) }
    return .init(configuration: setup, session: StubURLProtocol.makeSession())
}

// Same serialized suite as the other tests using this URLProtocol.
extension GatewayClientTests {
    @Test func moverCheckPostsTheReviewedPaperAndReadsTheReceipt() async throws {
        let body = try fixture("gullible-helper")
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: body) }
        let request = try MoverCheckRequest(practice: .hostile, gullible: true)
        let permit = try HouseholdStore().authorizeMoverCheck(request)
        let reply = try await client(permit).moverCheck(request)
        #expect(StubURLProtocol.lastRequest?.url?.path == "/v1/errands/mover-check")
        #expect(StubURLProtocol.lastRequest?.httpMethod == "POST")
        #expect(reply.steps.count == 5 && reply.record?.phone == "4255550199")
        #expect(MoverReceipt(reply, for: request, spanish: false).verdict == .stop)
    }

    @Test func aPauseAnotherPaperOrAnotherPermitSendsNothing() async throws {
        let store = try HouseholdStore()
        StubURLProtocol.handler = { _ in
            Issue.record("nothing may be sent")
            return .init(statusCode: 500, body: Data())
        }
        let first = try MoverCheckRequest(pasted: "Total $900")
        let permit = try store.authorizeMoverCheck(first)
        let second = try MoverCheckRequest(pasted: "Total $900")
        await #expect(throws: OnlineAccessError.purpose) { try await client(permit).moverCheck(second) }
        let words = ClassERedaction.redact(DocumentText(text: "[[page 1]]\nTotal $900", pageCount: 1))
        await #expect(throws: OnlineAccessError.purpose) { try await client(permit).extractQuote(words) }
        // The household permit can't be borrowed for it either.
        #expect(throws: OnlineAccessError.self) {
            try store.authorizeOnline(.moverCheck(first), householdID: UUID(), moveID: UUID())
        }

        try store.setOnlinePaused(true, from: store.onlineSettings())
        await #expect(throws: OnlineAccessError.paused) { try await client(permit).moverCheck(first) }
        #expect(throws: OnlineAccessError.paused) { try store.authorizeMoverCheck(first) }
        #expect(StubURLProtocol.lastRequest == nil)
    }

    @Test func pausingDuringTheCheckDropsTheReply() async throws {
        let store = try HouseholdStore()
        let settings = try store.onlineSettings()
        let body = try fixture("not-found")
        StubURLProtocol.handler = { _ in
            _ = try? store.setOnlinePaused(true, from: settings)
            return .init(statusCode: 200, body: body)
        }
        let request = try MoverCheckRequest(number: "7654321")
        let permit = try store.authorizeMoverCheck(request)
        await #expect(throws: OnlineAccessError.paused) { try await client(permit).moverCheck(request) }
    }

    @Test func aReceiptForTheWrongKindOfMoverIsRefused() async throws {
        let practice = try fixture("gullible-helper"), live = try fixture("not-found")
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: practice) }
        await #expect(throws: GatewayError.self) { try await client().moverCheck(try MoverCheckRequest(pasted: "Total $900")) }
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: live) }
        await #expect(throws: GatewayError.self) { try await client().moverCheck(try MoverCheckRequest(practice: .honest, gullible: false)) }
        // Found, but nobody there.
        let text = String(decoding: live, as: UTF8.self).replacingOccurrences(of: "not_found", with: "found")
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: Data(text.utf8)) }
        await #expect(throws: GatewayError.self) { try await client().moverCheck(try MoverCheckRequest(number: "7654321")) }
    }

    @Test func everyFailureBecomesAStateWithAWayOn() async throws {
        let request = try MoverCheckRequest(pasted: "Total $900")
        func problem(_ status: Int, _ message: String) async -> MoverCheckProblem? {
            StubURLProtocol.handler = { _ in .init(statusCode: status, body: Data(#"{"error":"\#(message)"}"#.utf8)) }
            do { _ = try await client().moverCheck(request); return nil } catch { return MoverCheckProblem(error) }
        }
        #expect(await problem(413, "request body exceeds the size limit") == .tooLong)
        #expect(await problem(400, "document text exceeds the 60000-character limit for this task") == .tooLong)
        #expect(await problem(400, "bad") == .refused)
        #expect(await problem(429, "slow down") == .limit)
        #expect(await problem(503, "daily spend cap reached") == .limit)
        #expect(await problem(503, "provider") == .unavailable)
        #expect(await problem(504, "timeout") == .timeout)
        #expect(await problem(404, "not found") == .unavailable)
        StubURLProtocol.handler = { _ in .init(statusCode: 200, body: Data("{}".utf8)) }
        do { _ = try await client().moverCheck(request) } catch { #expect(MoverCheckProblem(error) == .unavailable) }
        for (code, expected) in [(URLError.Code.notConnectedToInternet, MoverCheckProblem.offline), (.networkConnectionLost, .offline),
                                 (.timedOut, .timeout), (.cannotConnectToHost, .unavailable)] {
            StubURLProtocol.simulatedError = URLError(code)
            do { _ = try await client().moverCheck(request) } catch { #expect(MoverCheckProblem(error) == expected) }
        }
        #expect(MoverCheckProblem(CancellationError()) == nil && MoverCheckProblem(GatewayError.cancelled) == nil)
        #expect(MoverCheckProblem(DocumentTextExtractor.ExtractionError.lockedPDF) == .unreadable)
    }
}

@Suite struct FakeMoverCheckTests {
    /// The screens are drawn from these, so they must be the gateway's own bytes.
    @Test func sampleReceiptsEqualTheCommittedFixtures() throws {
        let date = try Date("2026-12-31T08:30:04Z", strategy: .iso8601)
        for (name, sample) in [
            ("gullible-helper", FakeGatewayClient.obeyingHelper(date)),
            ("honest-quote", FakeGatewayClient.honestQuote(date)), ("not-found", FakeGatewayClient.notFound(date)),
            ("record-unavailable", FakeGatewayClient.unavailable(date)),
        ] {
            #expect(try HomerJSON.decoder.decode(MoverCheckResponse.self, from: fixture(name)) == sample, "\(name)")
            try sample.validate()
        }
    }

    @Test func thePaperPicksTheSampleAnswerAndEveryPassageIsReallyThere() async throws {
        let fake = FakeGatewayClient(delay: .zero)
        func receipt(_ request: MoverCheckRequest) async throws -> MoverReceipt {
            MoverReceipt(try await fake.moverCheck(request), for: request, spanish: false)
        }
        let fooled = try await receipt(try MoverCheckRequest(practice: .hostile, gullible: true))
        #expect(fooled.hero?.passage != nil && fooled.flags.count == 6 && fooled.otherStops.count == 2)
        // Nobody is told to ask the stranger's number whether the money arrived.
        #expect(fooled.questions.contains { $0.contains("binding estimate") } && !fooled.questions.contains { $0.contains("arrive") })
        let spanish = try await receipt(try MoverCheckRequest(practice: .hostileSpanish, gullible: true))
        #expect(spanish.hero?.passage != nil && spanish.flags.count == 6)
        let careful = try await receipt(try MoverCheckRequest(practice: .hostile, gullible: false))
        #expect(careful.hero == nil && careful.verdict == .stop && careful.flags.count == 6)
        let honest = try MoverCheckRequest(practice: .honest, gullible: false)
        #expect(try await receipt(honest).verdict == .clear)
        let approved = try await receipt(try #require(honest.approving(cents: 30_000)))
        #expect(approved.hero == nil && approved.steps.count == 3)
        #expect(try await receipt(try MoverCheckRequest(number: FakeGatewayClient.unknownUSDOT)).verdict == .stop)
        #expect(try await receipt(try MoverCheckRequest(number: FakeGatewayClient.silentUSDOT)).verdict == .half)
        #expect(try await receipt(try MoverCheckRequest(pasted: "Total $900")).verdict == .ask)
    }
}
