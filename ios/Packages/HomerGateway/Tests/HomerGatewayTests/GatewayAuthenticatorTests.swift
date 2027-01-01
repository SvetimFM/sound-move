import DeviceCheck
import Foundation
import Testing
@testable import HomerGateway

/// A test-controlled clock, advanced explicitly rather than reading the real wall clock -
/// `GatewayAuthenticator`'s access-token-expiry and backoff logic both depend on it.
private final class MutableClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    init(_ date: Date) {
        current = date
    }

    func now() -> Date {
        lock.withLock { current }
    }

    func advance(by interval: TimeInterval) {
        lock.withLock { current = current.addingTimeInterval(interval) }
    }
}

private let baseURL = URL(string: "https://gateway.test")!

private func jsonData(_ object: [String: Any]) -> Data {
    try! JSONSerialization.data(withJSONObject: object)
}

private func challengeResponse(_ challenge: String = "test-challenge") -> Data {
    jsonData(["challenge": challenge, "expiresAt": "2026-01-01T00:05:00.000Z"])
}

private func credentialsResponse(accessToken: String, refreshCredential: String, accessExpiresAt: String) -> Data {
    jsonData(["accessToken": accessToken, "accessExpiresAt": accessExpiresAt, "refreshCredential": refreshCredential])
}

/// Counts calls to each `/v1/auth/*` path and serves a per-path, mutable script - every
/// `GatewayAuthenticatorTests`/`GatewayClientTests` case installs its own instance as
/// `StubURLProtocol.handler`. Not file-private: shared across both test files in this target.
final class AuthRouteScript: @unchecked Sendable {
    private let lock = NSLock()
    private var responsesByPath: [String: [StubURLProtocol.StubResponse]] = [:]
    private var callCountByPath: [String: Int] = [:]

    func respond(_ path: String, with responses: [StubURLProtocol.StubResponse]) {
        lock.withLock { responsesByPath[path] = responses }
    }

    func callCount(_ path: String) -> Int {
        lock.withLock { callCountByPath[path, default: 0] }
    }

    func handler(_ request: URLRequest) -> StubURLProtocol.StubResponse {
        let path = request.url?.path ?? ""
        return lock.withLock {
            let index = callCountByPath[path, default: 0]
            callCountByPath[path] = index + 1
            let scripted = responsesByPath[path] ?? []
            if scripted.isEmpty {
                return .init(statusCode: 500, body: jsonData(["error": "unscripted path \(path)"]))
            }
            return scripted[min(index, scripted.count - 1)]
        }
    }
}

/// `GatewayAuthenticator`'s own tests, added as an extension of `GatewayClientTests` (not a
/// separate `@Suite`) deliberately: both share the same global `StubURLProtocol.handler`
/// (`StubURLProtocol`'s own doc comment), and Swift Testing runs different suites in parallel by
/// default - only tests within the *same* suite are serialized against each other by
/// `GatewayClientTests`'s own `.serialized` trait and `init()` reset. A separate `@Suite(.serialized)`
/// here would still race against `GatewayClientTests` itself.
extension GatewayClientTests {
    private func makeAuthenticator(
        appAttest: FakeAppAttestProvider = FakeAppAttestProvider(),
        credentialStore: InMemoryGatewayCredentialStore = InMemoryGatewayCredentialStore(),
        clock: MutableClock = MutableClock(Date(timeIntervalSince1970: 1_700_000_000)),
    ) -> GatewayAuthenticator {
        GatewayAuthenticator(
            appAttest: appAttest, credentialStore: credentialStore, baseURL: baseURL,
            session: StubURLProtocol.makeSession(), clock: clock.now,
        )
    }

    // MARK: - first-run attestation

    @Test func firstRunWithNoStoredCredentialAttestsFresh() async throws {
        let script = AuthRouteScript()
        script.respond("/v1/auth/challenge", with: [.init(statusCode: 200, body: challengeResponse())])
        script.respond(
            "/v1/auth/attest",
            with: [
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-1", refreshCredential: "refresh-1", accessExpiresAt: "2026-01-01T00:30:00.000Z"),
                )
            ],
        )
        StubURLProtocol.handler = script.handler

        let appAttest = FakeAppAttestProvider()
        let credentialStore = InMemoryGatewayCredentialStore()
        let authenticator = makeAuthenticator(appAttest: appAttest, credentialStore: credentialStore)

        let token = try await authenticator.validAccessToken()
        #expect(token == "access-1")
        #expect(appAttest.generateKeyCallCount == 1)
        #expect(appAttest.attestKeyCallCount == 1)
        #expect(appAttest.generateAssertionCallCount == 0)
        #expect(script.callCount("/v1/auth/attest") == 1)
        #expect(try credentialStore.load() == GatewayCredential(keyId: "fake-key-id", refreshCredential: "refresh-1"))
    }

    // MARK: - token reuse

    @Test func aStillValidCachedTokenIsReusedWithNoNewNetworkCall() async throws {
        let script = AuthRouteScript()
        script.respond("/v1/auth/challenge", with: [.init(statusCode: 200, body: challengeResponse())])
        script.respond(
            "/v1/auth/attest",
            with: [
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-1", refreshCredential: "refresh-1", accessExpiresAt: "2026-01-01T00:30:00.000Z"),
                )
            ],
        )
        StubURLProtocol.handler = script.handler
        let authenticator = makeAuthenticator()

        let first = try await authenticator.validAccessToken()
        let second = try await authenticator.validAccessToken()
        #expect(first == "access-1")
        #expect(second == "access-1")
        #expect(script.callCount("/v1/auth/attest") == 1)
        #expect(script.callCount("/v1/auth/challenge") == 1)
    }

    // MARK: - refresh on expiry

    @Test func refreshesUsingTheStoredCredentialOnceTheCachedTokenHasExpired() async throws {
        let script = AuthRouteScript()
        script.respond(
            "/v1/auth/challenge",
            with: [.init(statusCode: 200, body: challengeResponse("challenge-1")), .init(statusCode: 200, body: challengeResponse("challenge-2"))],
        )
        script.respond(
            "/v1/auth/attest",
            with: [
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-1", refreshCredential: "refresh-1", accessExpiresAt: "2026-01-01T00:00:10.000Z"),
                )
            ],
        )
        script.respond(
            "/v1/auth/refresh",
            with: [
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-2", refreshCredential: "refresh-2", accessExpiresAt: "2026-01-01T01:00:00.000Z"),
                )
            ],
        )
        StubURLProtocol.handler = script.handler

        let clock = MutableClock(Date(timeIntervalSince1970: 1_767_225_600)) // 2026-01-01T00:00:00Z
        let authenticator = makeAuthenticator(clock: clock)

        let first = try await authenticator.validAccessToken()
        #expect(first == "access-1")

        clock.advance(by: 20) // past access-1's 00:00:10Z expiry
        let second = try await authenticator.validAccessToken()
        #expect(second == "access-2")
        #expect(script.callCount("/v1/auth/attest") == 1)
        #expect(script.callCount("/v1/auth/refresh") == 1)
    }

    // MARK: - refresh on 401 (forceRefresh)

    @Test func forceRefreshDiscardsTheInvalidatedTokenAndObtainsAFreshOne() async throws {
        let script = AuthRouteScript()
        script.respond("/v1/auth/challenge", with: [.init(statusCode: 200, body: challengeResponse())])
        script.respond(
            "/v1/auth/attest",
            with: [
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-1", refreshCredential: "refresh-1", accessExpiresAt: "2026-01-01T00:30:00.000Z"),
                )
            ],
        )
        script.respond(
            "/v1/auth/refresh",
            with: [
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-2", refreshCredential: "refresh-2", accessExpiresAt: "2026-01-01T01:00:00.000Z"),
                )
            ],
        )
        StubURLProtocol.handler = script.handler
        let authenticator = makeAuthenticator()

        let first = try await authenticator.validAccessToken()
        #expect(first == "access-1")

        let refreshed = try await authenticator.forceRefresh(after: first)
        #expect(refreshed == "access-2")
        #expect(script.callCount("/v1/auth/refresh") == 1)

        // The cached token is now access-2 - a later validAccessToken() reuses it with no
        // further network call.
        let third = try await authenticator.validAccessToken()
        #expect(third == "access-2")
        #expect(script.callCount("/v1/auth/refresh") == 1)
        #expect(script.callCount("/v1/auth/attest") == 1)
    }

    // MARK: - re-attestation after an invalid key

    @Test func discardsTheStoredCredentialAndAttestsFreshWhenGenerateAssertionThrowsInvalidKey() async throws {
        let script = AuthRouteScript()
        script.respond(
            "/v1/auth/challenge",
            with: [.init(statusCode: 200, body: challengeResponse())],
        )
        script.respond(
            "/v1/auth/attest",
            with: [
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-new", refreshCredential: "refresh-new", accessExpiresAt: "2026-01-01T00:30:00.000Z"),
                )
            ],
        )
        StubURLProtocol.handler = script.handler

        let appAttest = FakeAppAttestProvider()
        appAttest.generateAssertionResult = .failure(DCError(.invalidKey))
        let credentialStore = InMemoryGatewayCredentialStore(initial: GatewayCredential(keyId: "stale-key", refreshCredential: "stale-refresh"))
        let authenticator = makeAuthenticator(appAttest: appAttest, credentialStore: credentialStore)

        let token = try await authenticator.validAccessToken()
        #expect(token == "access-new")
        #expect(appAttest.generateAssertionCallCount == 1)
        #expect(appAttest.generateKeyCallCount == 1) // fresh attestation happened
        #expect(try credentialStore.load() == GatewayCredential(keyId: "fake-key-id", refreshCredential: "refresh-new"))
    }

    @Test func discardsTheStoredCredentialAndAttestsFreshWhenRefreshIsRejectedAsInvalid() async throws {
        let script = AuthRouteScript()
        script.respond("/v1/auth/challenge", with: [.init(statusCode: 200, body: challengeResponse())])
        script.respond(
            "/v1/auth/refresh",
            with: [.init(statusCode: 401, body: jsonData(["error": "refresh credential is invalid", "code": "credential_invalid"]))],
        )
        script.respond(
            "/v1/auth/attest",
            with: [
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-new", refreshCredential: "refresh-new", accessExpiresAt: "2026-01-01T00:30:00.000Z"),
                )
            ],
        )
        StubURLProtocol.handler = script.handler

        let credentialStore = InMemoryGatewayCredentialStore(initial: GatewayCredential(keyId: "stale-key", refreshCredential: "stale-refresh"))
        let authenticator = makeAuthenticator(credentialStore: credentialStore)

        let token = try await authenticator.validAccessToken()
        #expect(token == "access-new")
        #expect(script.callCount("/v1/auth/refresh") == 1)
        #expect(script.callCount("/v1/auth/attest") == 1)
        #expect(try credentialStore.load() == GatewayCredential(keyId: "fake-key-id", refreshCredential: "refresh-new"))
    }

    // MARK: - serverUnavailable gets a bounded backoff

    @Test func serverUnavailableBacksOffRatherThanRetryingImmediately() async throws {
        let script = AuthRouteScript()
        script.respond("/v1/auth/challenge", with: [.init(statusCode: 503, body: jsonData(["error": "unavailable"]))])
        StubURLProtocol.handler = script.handler

        let clock = MutableClock(Date(timeIntervalSince1970: 1_700_000_000))
        let authenticator = makeAuthenticator(clock: clock)

        await #expect(throws: GatewayError.self) { try await authenticator.validAccessToken() }
        let challengeCallsAfterFirstFailure = script.callCount("/v1/auth/challenge")

        // A second call immediately after must not retry the network at all (bounded backoff).
        await #expect(throws: GatewayError.self) { try await authenticator.validAccessToken() }
        #expect(script.callCount("/v1/auth/challenge") == challengeCallsAfterFirstFailure)

        // Once the backoff window has passed, a call tries the network again.
        clock.advance(by: 31)
        await #expect(throws: GatewayError.self) { try await authenticator.validAccessToken() }
        #expect(script.callCount("/v1/auth/challenge") == challengeCallsAfterFirstFailure + 1)
    }

    // MARK: - single-flight under concurrency

    @Test func concurrentCallersShareOneAttestationAttempt() async throws {
        let script = AuthRouteScript()
        script.respond("/v1/auth/challenge", with: [.init(statusCode: 200, body: challengeResponse())])
        script.respond(
            "/v1/auth/attest",
            with: [
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-1", refreshCredential: "refresh-1", accessExpiresAt: "2026-01-01T00:30:00.000Z"),
                )
            ],
        )
        StubURLProtocol.handler = script.handler

        let appAttest = FakeAppAttestProvider()
        let authenticator = makeAuthenticator(appAttest: appAttest)

        let tokens = try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<10 {
                group.addTask { try await authenticator.validAccessToken() }
            }
            var results: [String] = []
            for try await token in group { results.append(token) }
            return results
        }

        #expect(tokens.count == 10)
        #expect(Set(tokens) == ["access-1"])
        #expect(appAttest.generateKeyCallCount == 1)
        #expect(appAttest.attestKeyCallCount == 1)
        #expect(script.callCount("/v1/auth/attest") == 1)
    }

    // MARK: - credential deletion on reset

    @Test func resetCredentialsDeletesFromTheStoreAndClearsTheCache() async throws {
        let script = AuthRouteScript()
        script.respond("/v1/auth/challenge", with: [.init(statusCode: 200, body: challengeResponse())])
        script.respond(
            "/v1/auth/attest",
            with: [
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-1", refreshCredential: "refresh-1", accessExpiresAt: "2026-01-01T00:30:00.000Z"),
                ),
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-2", refreshCredential: "refresh-2", accessExpiresAt: "2026-01-01T00:30:00.000Z"),
                ),
            ],
        )
        StubURLProtocol.handler = script.handler

        let appAttest = FakeAppAttestProvider()
        let credentialStore = InMemoryGatewayCredentialStore()
        let authenticator = makeAuthenticator(appAttest: appAttest, credentialStore: credentialStore)

        _ = try await authenticator.validAccessToken()
        #expect(try credentialStore.load() != nil)

        await authenticator.resetCredentials()
        #expect(try credentialStore.load() == nil)
        #expect(credentialStore.deleteCallCount >= 1)

        // The next call attests a fresh key (TestFlight brief, "Reset") - a cached token from
        // before the reset is never returned.
        let token = try await authenticator.validAccessToken()
        #expect(token == "access-2")
        #expect(appAttest.generateKeyCallCount == 2)
        #expect(appAttest.attestKeyCallCount == 2)
    }

    // MARK: - correctness review finding 1: challenge errors retry once, key/credential errors don't

    @Test func aChallengeInvalidRejectionOnAttestRetriesOnceWithAFreshChallengeAndSucceeds() async throws {
        let script = AuthRouteScript()
        script.respond(
            "/v1/auth/challenge",
            with: [.init(statusCode: 200, body: challengeResponse("challenge-1")), .init(statusCode: 200, body: challengeResponse("challenge-2"))],
        )
        script.respond(
            "/v1/auth/attest",
            with: [
                .init(statusCode: 401, body: jsonData(["error": "challenge is invalid or expired", "code": "challenge_invalid"])),
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-1", refreshCredential: "refresh-1", accessExpiresAt: "2026-01-01T00:30:00.000Z"),
                ),
            ],
        )
        StubURLProtocol.handler = script.handler

        let appAttest = FakeAppAttestProvider()
        let authenticator = makeAuthenticator(appAttest: appAttest)

        let token = try await authenticator.validAccessToken()
        #expect(token == "access-1")
        #expect(script.callCount("/v1/auth/attest") == 2)
        #expect(script.callCount("/v1/auth/challenge") == 2)
        // Unlike refresh's retry, attest's retry can never reuse the same key: attestKey has
        // already succeeded once for it, and Apple does not allow attesting an already-attested
        // key again (the existing attestation is irreversibly bound to the stale challenge).
        #expect(appAttest.generateKeyCallCount == 2)
        #expect(appAttest.attestKeyCallCount == 2)
    }

    @Test func aChallengeReplayedRejectionOnRefreshRetriesOnceWithAFreshChallengeAndSucceeds() async throws {
        let script = AuthRouteScript()
        script.respond(
            "/v1/auth/challenge",
            with: [
                .init(statusCode: 200, body: challengeResponse("attest-challenge")),
                .init(statusCode: 200, body: challengeResponse("refresh-challenge-1")),
                .init(statusCode: 200, body: challengeResponse("refresh-challenge-2")),
            ],
        )
        script.respond(
            "/v1/auth/attest",
            with: [
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-1", refreshCredential: "refresh-1", accessExpiresAt: "2026-01-01T00:00:10.000Z"),
                )
            ],
        )
        script.respond(
            "/v1/auth/refresh",
            with: [
                .init(statusCode: 401, body: jsonData(["error": "challenge has already been used", "code": "challenge_replayed"])),
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-2", refreshCredential: "refresh-2", accessExpiresAt: "2026-01-01T01:00:00.000Z"),
                ),
            ],
        )
        StubURLProtocol.handler = script.handler

        let appAttest = FakeAppAttestProvider()
        let clock = MutableClock(Date(timeIntervalSince1970: 1_767_225_600)) // 2026-01-01T00:00:00Z
        let authenticator = makeAuthenticator(appAttest: appAttest, clock: clock)

        let first = try await authenticator.validAccessToken()
        #expect(first == "access-1")

        clock.advance(by: 20) // past access-1's 00:00:10Z expiry
        let second = try await authenticator.validAccessToken()
        #expect(second == "access-2")
        #expect(script.callCount("/v1/auth/refresh") == 2)
        #expect(appAttest.generateAssertionCallCount == 2) // recomputed over each challenge
        // The stored credential was never discarded for a challenge-only rejection.
        #expect(appAttest.generateKeyCallCount == 1)
    }

    // MARK: - correctness review finding 2: a 429 surfaces as .limits, never flattened to .auth

    @Test func aRateLimitedAttestSurfacesAsLimitsNotAuth() async throws {
        let script = AuthRouteScript()
        script.respond("/v1/auth/challenge", with: [.init(statusCode: 200, body: challengeResponse())])
        script.respond("/v1/auth/attest", with: [.init(statusCode: 429, body: jsonData(["error": "rate limit exceeded"]))])
        StubURLProtocol.handler = script.handler
        let authenticator = makeAuthenticator()

        do {
            _ = try await authenticator.validAccessToken()
            Issue.record("expected validAccessToken to throw")
        } catch let error as GatewayError {
            guard case .limits = error else {
                Issue.record("expected .limits, got \(error)")
                return
            }
        }
    }

    @Test func aRateLimitedRefreshSurfacesAsLimitsNotAuth() async throws {
        let script = AuthRouteScript()
        script.respond("/v1/auth/challenge", with: [.init(statusCode: 200, body: challengeResponse())])
        script.respond(
            "/v1/auth/attest",
            with: [
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-1", refreshCredential: "refresh-1", accessExpiresAt: "2026-01-01T00:00:10.000Z"),
                )
            ],
        )
        script.respond("/v1/auth/refresh", with: [.init(statusCode: 429, body: jsonData(["error": "rate limit exceeded"]))])
        StubURLProtocol.handler = script.handler

        let clock = MutableClock(Date(timeIntervalSince1970: 1_767_225_600))
        let authenticator = makeAuthenticator(clock: clock)
        _ = try await authenticator.validAccessToken()
        clock.advance(by: 20)

        do {
            _ = try await authenticator.validAccessToken()
            Issue.record("expected validAccessToken to throw")
        } catch let error as GatewayError {
            guard case .limits = error else {
                Issue.record("expected .limits, got \(error)")
                return
            }
        }
    }

    // MARK: - security review L4: backoff after any rejection, and the same key after serverUnavailable

    @Test func aPersistentAttestationRejectionBacksOffRatherThanReattestingImmediately() async throws {
        let script = AuthRouteScript()
        script.respond("/v1/auth/challenge", with: [.init(statusCode: 200, body: challengeResponse())])
        script.respond(
            "/v1/auth/attest",
            with: [.init(statusCode: 401, body: jsonData(["error": "attestation is invalid", "code": "attestation_invalid"]))],
        )
        StubURLProtocol.handler = script.handler

        let clock = MutableClock(Date(timeIntervalSince1970: 1_700_000_000))
        let authenticator = makeAuthenticator(clock: clock)

        await #expect(throws: GatewayError.self) { try await authenticator.validAccessToken() }
        let attestCallsAfterFirstRejection = script.callCount("/v1/auth/attest")
        #expect(attestCallsAfterFirstRejection == 1)

        // Immediately again - must not hit the network at all (bounded backoff).
        await #expect(throws: GatewayError.self) { try await authenticator.validAccessToken() }
        #expect(script.callCount("/v1/auth/attest") == attestCallsAfterFirstRejection)

        // Once the backoff window has passed, a call tries the network again.
        clock.advance(by: 31)
        await #expect(throws: GatewayError.self) { try await authenticator.validAccessToken() }
        #expect(script.callCount("/v1/auth/attest") == attestCallsAfterFirstRejection + 1)
    }

    @Test func serverUnavailableFromAttestKeyRetriesWithTheSameGeneratedKeyNextTime() async throws {
        let script = AuthRouteScript()
        script.respond("/v1/auth/challenge", with: [.init(statusCode: 200, body: challengeResponse())])
        StubURLProtocol.handler = script.handler

        let appAttest = FakeAppAttestProvider()
        appAttest.attestKeyResult = .failure(DCError(.serverUnavailable))
        let clock = MutableClock(Date(timeIntervalSince1970: 1_700_000_000))
        let authenticator = makeAuthenticator(appAttest: appAttest, clock: clock)

        await #expect(throws: GatewayError.self) { try await authenticator.validAccessToken() }
        #expect(appAttest.generateKeyCallCount == 1)
        #expect(appAttest.attestKeyCallCount == 1)

        clock.advance(by: 31) // past the backoff window
        appAttest.attestKeyResult = .success(Data("fake-attestation".utf8))
        script.respond(
            "/v1/auth/attest",
            with: [
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-1", refreshCredential: "refresh-1", accessExpiresAt: "2026-01-01T00:30:00.000Z"),
                )
            ],
        )
        let token = try await authenticator.validAccessToken()
        #expect(token == "access-1")
        // Still just 1 - security review L4: Apple recommends retrying attestKey with the same
        // key after serverUnavailable, not generating (and burning) a brand-new one.
        #expect(appAttest.generateKeyCallCount == 1)
        #expect(appAttest.attestKeyCallCount == 2)
    }

    @Test func anExplicitInvalidKeyFromAttestKeyDoesNotKeepTheRejectedKeyForTheNextAttempt() async throws {
        let script = AuthRouteScript()
        script.respond("/v1/auth/challenge", with: [.init(statusCode: 200, body: challengeResponse())])
        StubURLProtocol.handler = script.handler

        let appAttest = FakeAppAttestProvider()
        appAttest.attestKeyResult = .failure(DCError(.invalidKey))
        let clock = MutableClock(Date(timeIntervalSince1970: 1_700_000_000))
        let authenticator = makeAuthenticator(appAttest: appAttest, clock: clock)

        await #expect(throws: GatewayError.self) { try await authenticator.validAccessToken() }
        #expect(appAttest.generateKeyCallCount == 1)

        clock.advance(by: 31)
        appAttest.attestKeyResult = .success(Data("fake-attestation".utf8))
        script.respond(
            "/v1/auth/attest",
            with: [
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-1", refreshCredential: "refresh-1", accessExpiresAt: "2026-01-01T00:30:00.000Z"),
                )
            ],
        )
        let token = try await authenticator.validAccessToken()
        #expect(token == "access-1")
        // A real DCError.invalidKey (unlike serverUnavailable) means the key itself is no
        // good - a fresh one is generated, not the rejected one.
        #expect(appAttest.generateKeyCallCount == 2)
        #expect(appAttest.attestKeyCallCount == 2)
    }

    // MARK: - security review R2-L1: a key is kept only after exactly DCError.serverUnavailable

    @Test func anUnanticipatedAttestKeyFailureDoesNotKeepTheRejectedKeyForTheNextAttempt() async throws {
        let script = AuthRouteScript()
        script.respond("/v1/auth/challenge", with: [.init(statusCode: 200, body: challengeResponse())])
        StubURLProtocol.handler = script.handler

        let appAttest = FakeAppAttestProvider()
        // Before this fix, `mapAppAttestError` mapped every DCError code other than `.invalidKey`
        // - including this one - to `.serverUnavailable`, which wrongly kept `pendingAttestKeyId`
        // for the next attempt. Apple's own guidance: retry the same key only after
        // `DCError.serverUnavailable`; discard it for any other error.
        appAttest.attestKeyResult = .failure(DCError(.unknownSystemFailure))
        let clock = MutableClock(Date(timeIntervalSince1970: 1_700_000_000))
        let authenticator = makeAuthenticator(appAttest: appAttest, clock: clock)

        await #expect(throws: GatewayError.self) { try await authenticator.validAccessToken() }
        #expect(appAttest.generateKeyCallCount == 1)

        clock.advance(by: 31) // past the backoff window
        appAttest.attestKeyResult = .success(Data("fake-attestation".utf8))
        script.respond(
            "/v1/auth/attest",
            with: [
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-1", refreshCredential: "refresh-1", accessExpiresAt: "2026-01-01T00:30:00.000Z"),
                )
            ],
        )
        let token = try await authenticator.validAccessToken()
        #expect(token == "access-1")
        // Before the fix this would still be 1: the rejected key would have been kept and
        // retried rather than discarded.
        #expect(appAttest.generateKeyCallCount == 2)
        #expect(appAttest.attestKeyCallCount == 2)
    }

    // MARK: - PR #28 review: a transient assertion failure keeps the refresh credential

    @Test func aTransientAssertionFailureKeepsTheStoredCredentialAndBacksOffInsteadOfReattesting() async throws {
        let script = AuthRouteScript()
        script.respond(
            "/v1/auth/challenge",
            with: [.init(statusCode: 200, body: challengeResponse("challenge-1")), .init(statusCode: 200, body: challengeResponse("challenge-2"))],
        )
        script.respond(
            "/v1/auth/attest",
            with: [
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-1", refreshCredential: "refresh-1", accessExpiresAt: "2026-01-01T00:00:10.000Z"),
                )
            ],
        )
        script.respond(
            "/v1/auth/refresh",
            with: [
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-2", refreshCredential: "refresh-2", accessExpiresAt: "2026-01-01T01:00:00.000Z"),
                )
            ],
        )
        StubURLProtocol.handler = script.handler

        let appAttest = FakeAppAttestProvider()
        let credentialStore = InMemoryGatewayCredentialStore()
        let clock = MutableClock(Date(timeIntervalSince1970: 1_767_225_600)) // 2026-01-01T00:00:00Z
        let authenticator = makeAuthenticator(appAttest: appAttest, credentialStore: credentialStore, clock: clock)
        #expect(try await authenticator.validAccessToken() == "access-1")

        // access-1 has expired, and the assertion fails for a reason that says nothing about the key.
        clock.advance(by: 20)
        appAttest.generateAssertionResult = .failure(DCError(.unknownSystemFailure))
        await #expect(throws: GatewayError.self) { try await authenticator.validAccessToken() }
        #expect(credentialStore.deleteCallCount == 0)
        #expect(try credentialStore.load()?.refreshCredential == "refresh-1")
        #expect(appAttest.generateKeyCallCount == 1)

        // After the backoff, the same credential refreshes; no second key, no second attestation.
        clock.advance(by: 31)
        appAttest.generateAssertionResult = .success(Data("fake-assertion".utf8))
        #expect(try await authenticator.validAccessToken() == "access-2")
        #expect(appAttest.generateKeyCallCount == 1)
        #expect(script.callCount("/v1/auth/attest") == 1)
        #expect(script.callCount("/v1/auth/refresh") == 1)
    }

    @Test(arguments: [DCError.Code.invalidKey, DCError.Code.invalidInput])
    func anAssertionFailureThatCondemnsTheKeyDiscardsTheCredentialAndAttestsFresh(code: DCError.Code) async throws {
        let script = AuthRouteScript()
        script.respond(
            "/v1/auth/challenge",
            with: [
                .init(statusCode: 200, body: challengeResponse("challenge-1")),
                .init(statusCode: 200, body: challengeResponse("challenge-2")),
                .init(statusCode: 200, body: challengeResponse("challenge-3")),
            ],
        )
        script.respond(
            "/v1/auth/attest",
            with: [
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-1", refreshCredential: "refresh-1", accessExpiresAt: "2026-01-01T00:00:10.000Z"),
                ),
                .init(
                    statusCode: 200,
                    body: credentialsResponse(accessToken: "access-2", refreshCredential: "refresh-2", accessExpiresAt: "2026-01-01T01:00:00.000Z"),
                ),
            ],
        )
        StubURLProtocol.handler = script.handler

        let appAttest = FakeAppAttestProvider()
        let credentialStore = InMemoryGatewayCredentialStore()
        let clock = MutableClock(Date(timeIntervalSince1970: 1_767_225_600))
        let authenticator = makeAuthenticator(appAttest: appAttest, credentialStore: credentialStore, clock: clock)
        #expect(try await authenticator.validAccessToken() == "access-1")

        clock.advance(by: 20)
        appAttest.generateAssertionResult = .failure(DCError(code))
        // An invalid key (or a key id the service rejects as input) is a verdict on the key: discard it, then attest fresh, possibly after a backoff.
        _ = try? await authenticator.validAccessToken()
        clock.advance(by: 31)
        #expect(try await authenticator.validAccessToken() == "access-2")
        #expect(credentialStore.deleteCallCount >= 1)
        #expect(appAttest.generateKeyCallCount == 2)
        #expect(script.callCount("/v1/auth/refresh") == 0)
    }

    // MARK: - security review R2-L2: the backoff window rethrows the failure's own mapped error

    @Test func duringTheBackoffWindowACallerSeesTheSameMappedErrorNotAGenericProviderError() async throws {
        let script = AuthRouteScript()
        script.respond("/v1/auth/challenge", with: [.init(statusCode: 200, body: challengeResponse())])
        script.respond("/v1/auth/attest", with: [.init(statusCode: 429, body: jsonData(["error": "rate limit exceeded"]))])
        StubURLProtocol.handler = script.handler

        let clock = MutableClock(Date(timeIntervalSince1970: 1_700_000_000))
        let authenticator = makeAuthenticator(clock: clock)

        do {
            _ = try await authenticator.validAccessToken()
            Issue.record("expected validAccessToken to throw")
        } catch let error as GatewayError {
            guard case .limits = error else {
                Issue.record("expected .limits, got \(error)")
                return
            }
        }
        let attestCallsAfterFirstRejection = script.callCount("/v1/auth/attest")

        // Immediately again, inside the backoff window - before this fix, every caller here got
        // a generic `.provider(message: "gateway unavailable, retry later", retryable: true)`
        // instead of the `.limits` the original 429 actually mapped to.
        do {
            _ = try await authenticator.validAccessToken()
            Issue.record("expected validAccessToken to throw")
        } catch let error as GatewayError {
            guard case .limits = error else {
                Issue.record("expected .limits during the backoff window too, got \(error)")
                return
            }
        }
        #expect(script.callCount("/v1/auth/attest") == attestCallsAfterFirstRejection)
    }
}
