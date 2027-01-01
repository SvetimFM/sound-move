import CryptoKit
import DeviceCheck
import Foundation
import HomerContracts
import HomerData

/// `AuthAttestRequest`/`AuthRefreshRequest` already have exactly this `validate()` signature
/// (every generated type does - schemas/README.md "Swift, writing"); this just lets
/// `GatewayAuthenticator.validateOrRejected` stay generic over either one, mirroring
/// `GatewayClient`'s own `GatewayTaskInput`.
private protocol ValidatableAuthRequest {
    func validate() throws
}

extension AuthAttestRequest: ValidatableAuthRequest {}
extension AuthRefreshRequest: ValidatableAuthRequest {}

/// Obtains and caches the access token `GatewayClient` sends as `Authorization: Bearer` on every
/// task/lookup call (ADR-0008). An actor so every operation is single-flight by construction:
/// concurrent callers of `validAccessToken()` share one in-flight attestation or refresh rather
/// than each starting their own (TestFlight brief: "an actor, single-flight, so concurrent
/// requests share one attestation or refresh").
///
/// Order of attempts (brief): a still-valid cached access token, then a refresh (if a credential
/// is stored), then a full attestation (first run, or whenever a stored credential turns out to
/// be no good any more). `GatewayClient` is the only thing that ever sees a 401 from a task
/// route - the brief's "on a 401, refresh once and retry once" is split across both types:
/// `GatewayClient` notices the 401 and calls `forceRefresh(after:)`, which does the actual
/// re-derivation here.
public actor GatewayAuthenticator {
    /// Where exactly one stored-credential/device-local attempt landed, before it's mapped to a
    /// `GatewayError` (`obtainAccessToken`) - internal only; `GatewayClient` never sees this
    /// type.
    private enum Failure: Error {
        /// The stored credential (or the key backing it) is no longer good: either
        /// `DCError.invalidKey` from `AppAttestProviding`, or the gateway rejected the
        /// attestation/credential/assertion itself - `AuthErrorCode.attestationInvalid` on
        /// attest, or `.credentialInvalid`/`.assertionInvalid` on refresh (correctness review
        /// finding 1). Always followed by discarding the stored credential and attesting fresh -
        /// never retried as-is.
        case invalidKey
        /// A transient failure with no verdict about the credential itself: a network error, or
        /// `DCError.serverUnavailable` (Apple's own attestation servers), or a 5xx/503 from the
        /// gateway's own `/v1/auth/*` routes. Gets a bounded backoff (brief).
        case serverUnavailable
        /// The challenge itself was stale or already used (`AuthErrorCode.challengeInvalid` /
        /// `.challengeReplayed` - correctness review finding 1: "A challenge error means: fetch
        /// a new challenge and retry once"). Never implies the key or credential is bad - caught
        /// and retried exactly once by `attestFresh`/`refresh` themselves, with a freshly
        /// fetched challenge; only reaches `obtainAccessToken` if that retry itself fails the
        /// same way.
        case challengeRejected
        /// Any other rejection, carrying the `GatewayError` it ultimately surfaces as
        /// (correctness review finding 2: a 429 from these routes must surface as
        /// `GatewayError.limits`, not get flattened to `.auth` the way every non-`invalidKey`
        /// rejection used to be before this fix).
        case rejected(GatewayError)
    }

    private let appAttest: any AppAttestProviding
    private let credentialStore: any GatewayCredentialStoring
    private let baseURL: URL
    private let session: URLSession
    private let clock: @Sendable () -> Date

    private var cachedAccessToken: (token: String, expiresAt: Date)?
    /// The one in-flight `obtainAccessToken()` attempt, shared by every concurrent caller.
    private var inFlight: Task<String, Error>?
    /// Set after any attest/refresh rejection, not only `.serverUnavailable` (security review
    /// L4) - cleared on the next successful attempt. A caller inside this window fails fast
    /// with the failure's own mapped error (carried alongside the date here - security review
    /// R2-L2: this used to always rethrow a generic "gateway unavailable, retry later" during
    /// the window, so a caller who hit this inside, say, a 429's backoff never saw `.limits`)
    /// rather than paying for another doomed network round trip (and, for attestation
    /// specifically, another call to Apple's own attestation service - which both risks Apple's
    /// own rate limiting and inflates this device's attested-key count, the input to Apple's
    /// fraud-risk metric).
    private var retryNotBefore: (date: Date, error: GatewayError)?
    /// Security review L4: a key `appAttest.generateKey()` already produced, whose `attestKey`
    /// call failed with `DCError.serverUnavailable` (Apple's own attestation servers, not a
    /// verdict on the key) - kept so the *next* attestation attempt retries with this same key
    /// instead of generating (and burning) a brand-new one every time. Cleared on any outcome
    /// other than another `serverUnavailable` (a successful `attestKey`, an `invalidKey`, or a
    /// reset) - Apple's own guidance is to retry `attestKey` with the same key after
    /// `serverUnavailable`, never after a rejection that says the key itself is no good.
    private var pendingAttestKeyId: String?

    private static let backoffInterval: TimeInterval = 30
    private static let challengePath = "v1/auth/challenge"
    private static let attestPath = "v1/auth/attest"
    private static let refreshPath = "v1/auth/refresh"

    public init(
        appAttest: some AppAttestProviding,
        credentialStore: some GatewayCredentialStoring,
        baseURL: URL,
        session: URLSession? = nil,
        clock: @escaping @Sendable () -> Date = Date.init,
    ) {
        self.appAttest = appAttest
        self.credentialStore = credentialStore
        self.baseURL = baseURL
        self.session = session ?? GatewayTransport.session
        self.clock = clock
    }

    /// `AppAttestProviding.isSupported` - `GatewayClient` checks this to decide whether to use
    /// this authenticator at all (false on the simulator).
    public var isSupported: Bool {
        appAttest.isSupported
    }

    /// Returns a valid access token: from cache if one hasn't expired yet, otherwise by
    /// refreshing or attesting fresh.
    func validAccessToken(permit: OnlinePermit? = nil) async throws -> String {
        try Self.check(permit)
        if let cached = cachedAccessToken, cached.expiresAt > clock() {
            return cached.token
        }
        return try await singleFlight(permit)
    }

    /// `GatewayClient` calls this after a task-route request authorized with `invalidToken` came
    /// back 401 - discards that cached token (if it's still the one cached; a concurrent
    /// `validAccessToken()` may have already replaced it) and obtains a fresh one the same way
    /// `validAccessToken()` would with nothing cached.
    func forceRefresh(after invalidToken: String, permit: OnlinePermit? = nil) async throws -> String {
        try Self.check(permit)
        if cachedAccessToken?.token == invalidToken {
            cachedAccessToken = nil
        }
        return try await singleFlight(permit)
    }

    /// TestFlight brief, "Reset": "deleting all data also deletes the gateway credentials from
    /// the Keychain, so the next call attests a fresh key." Clears every piece of state this
    /// actor holds, not only the Keychain item, so a call right after this one can't still
    /// return a cached token for the credential that was just deleted.
    public func resetCredentials() {
        cachedAccessToken = nil
        retryNotBefore = nil
        pendingAttestKeyId = nil
        try? credentialStore.delete()
    }

    // No household content is in an auth request. Still stop before
    // another network handoff if the initiating operation was withdrawn.
    private static func check(_ permit: OnlinePermit?) throws {
        do {
            try Task.checkCancellation()
            try permit?.check()
        } catch {
            throw GatewayError.cancelled
        }
    }

    private func singleFlight(_ permit: OnlinePermit?) async throws -> String {
        if let inFlight {
            return try await inFlight.value
        }
        let task = Task { try await self.obtainAccessToken(permit) }
        inFlight = task
        defer { inFlight = nil }
        return try await task.value
    }

    private func obtainAccessToken(_ permit: OnlinePermit?) async throws -> String {
        if let retryNotBefore, retryNotBefore.date > clock() {
            // Security review R2-L2: rethrows the exact `GatewayError` the rejection that opened
            // this window mapped to (`mapFailure` below), not a generic retryable one.
            throw retryNotBefore.error
        }

        if let stored = try? credentialStore.load() {
            do {
                let credentials = try await refresh(stored, permit)
                return cache(credentials)
            } catch Failure.invalidKey {
                // "on... a refresh rejected as an invalid key, discard the key and attest
                // again" - exactly once; attestFresh()'s own failure is not reinterpreted a
                // second time.
                try? credentialStore.delete()
                do {
                    return cache(try await attestFresh(permit))
                } catch {
                    throw mapFailure(error)
                }
            } catch {
                throw mapFailure(error)
            }
        }

        do {
            return cache(try await attestFresh(permit))
        } catch {
            throw mapFailure(error)
        }
    }

    private func mapFailure(_ error: Error) -> GatewayError {
        // A local revocation is not a service rejection. Never put
        // unrelated requests into backoff because the resident paused.
        if case GatewayError.cancelled = error { return .cancelled }
        let mapped: GatewayError
        switch error {
        case Failure.invalidKey:
            mapped = .auth(message: "the attested key is no longer valid")
        case Failure.serverUnavailable:
            mapped = .provider(message: "gateway unavailable", retryable: true)
        case Failure.challengeRejected:
            // The one retry inside attestFresh()/refresh() already failed the same way too.
            mapped = .auth(message: "the gateway rejected every challenge presented for this request")
        case Failure.rejected(let gatewayError):
            mapped = gatewayError
        case let gatewayError as GatewayError:
            mapped = gatewayError
        default:
            mapped = .provider(message: String(describing: error), retryable: false)
        }
        // Security review L4: every terminal attest/refresh rejection gets the same bounded
        // backoff `.serverUnavailable` always did, so a persistent rejection (a bad
        // GATEWAY_APP_ID, H1/H2-style gateway bugs, a Debug device against a gateway that
        // doesn't allow development, ...) doesn't mint a fresh key and call Apple's attestation
        // service on every single call. Security review R2-L2: `mapped` itself is carried
        // alongside the backoff date, so a caller inside the window gets this exact error
        // rethrown (`obtainAccessToken` above), not a generic one. Cleared by `cache(_:)` on the
        // next success.
        retryNotBefore = (clock().addingTimeInterval(Self.backoffInterval), mapped)
        return mapped
    }

    private func cache(_ credentials: AuthCredentials) -> String {
        cachedAccessToken = (credentials.accessToken, credentials.accessExpiresAt)
        retryNotBefore = nil
        return credentials.accessToken
    }

    // MARK: - attestation and refresh flows

    /// Attests a key - a brand-new one, or `pendingAttestKeyId` if the previous attempt's
    /// `attestKey` call only got as far as `DCError.serverUnavailable` (security review L4).
    /// Correctness review finding 1 ("a challenge error means: fetch a new challenge and retry
    /// once"): a `Failure.challengeRejected` from the one attempt below is retried here exactly
    /// once, with a freshly fetched challenge *and a freshly generated key* - unlike `refresh`'s
    /// retry, this can never reuse the same key (see the `catch` block below for why).
    private func attestFresh(_ permit: OnlinePermit?) async throws -> AuthCredentials {
        do {
            return try await attestOnceWithKey(permit)
        } catch Failure.challengeRejected {
            // Unlike `refresh`'s retry (which only has to call `generateAssertion` again, a
            // repeatable operation), attest's retry can never reuse the same key: `attestKey`
            // has already succeeded by the time the gateway can reject the *challenge* - and
            // Apple does not allow attesting an already-attested key a second time, since the
            // existing attestation is irreversibly bound to the (now-stale) challenge's hash.
            // `pendingAttestKeyId` is already `nil` here in the common case (`attestOnce`
            // clears it the moment `attestKey` succeeds); cleared explicitly regardless, so the
            // retry always generates a genuinely fresh key.
            pendingAttestKeyId = nil
            return try await attestOnceWithKey(permit)
        }
    }

    /// Resolves which key to attest - `pendingAttestKeyId` if one is waiting on a retry after
    /// `serverUnavailable` (security review L4), otherwise a freshly generated one - and attests
    /// it once.
    private func attestOnceWithKey(_ permit: OnlinePermit?) async throws -> AuthCredentials {
        try Self.check(permit)
        let keyId: String
        if let pending = pendingAttestKeyId {
            keyId = pending
        } else {
            do {
                keyId = try await appAttest.generateKey()
            } catch {
                throw mapAppAttestError(error)
            }
        }
        return try await attestOnce(keyId: keyId, permit: permit)
    }

    private func attestOnce(keyId: String, permit: OnlinePermit?) async throws -> AuthCredentials {
        let challenge = try await fetchChallenge(permit)
        try Self.check(permit)
        let clientDataHash = Data(SHA256.hash(data: Data(challenge.utf8)))
        let attestation: Data
        do {
            attestation = try await appAttest.attestKey(keyId, clientDataHash: clientDataHash)
        } catch {
            let failure = mapAppAttestError(error)
            // Security review L4: Apple recommends retrying `attestKey` with the same key after
            // `serverUnavailable` (Apple's own servers, not a verdict on the key) - any other
            // outcome (an explicit `invalidKey`, or an unanticipated local failure) means this
            // key is no longer worth keeping around.
            if case .serverUnavailable = failure {
                pendingAttestKeyId = keyId
            } else {
                pendingAttestKeyId = nil
            }
            throw failure
        }
        pendingAttestKeyId = nil // attestKey succeeded - nothing left pending for this key.
        let request = AuthAttestRequest(keyId: keyId, attestation: attestation.base64EncodedString(), challenge: challenge)
        try validateOrRejected(request)
        let credentials = try await postAuth(path: Self.attestPath, body: request, permit: permit)
        try? credentialStore.store(GatewayCredential(keyId: keyId, refreshCredential: credentials.refreshCredential))
        return credentials
    }

    /// Correctness review finding 1: a `Failure.challengeRejected` from the one attempt below is
    /// retried here exactly once, with a freshly fetched challenge (and a freshly generated
    /// assertion over it - an App Attest assertion is only ever valid for the exact challenge it
    /// was computed over).
    private func refresh(_ stored: GatewayCredential, _ permit: OnlinePermit?) async throws -> AuthCredentials {
        do {
            return try await refreshOnce(stored, permit)
        } catch Failure.challengeRejected {
            return try await refreshOnce(stored, permit)
        }
    }

    private func refreshOnce(_ stored: GatewayCredential, _ permit: OnlinePermit?) async throws -> AuthCredentials {
        let challenge = try await fetchChallenge(permit)
        try Self.check(permit)
        let clientDataHash = Data(SHA256.hash(data: Data(challenge.utf8)))
        let assertion: Data
        do {
            assertion = try await appAttest.generateAssertion(stored.keyId, clientDataHash: clientDataHash)
        } catch {
            throw mapAssertionError(error)
        }
        let request = AuthRefreshRequest(
            refreshCredential: stored.refreshCredential, assertion: assertion.base64EncodedString(), challenge: challenge,
        )
        try validateOrRejected(request)
        let credentials = try await postAuth(path: Self.refreshPath, body: request, permit: permit)
        try? credentialStore.store(GatewayCredential(keyId: stored.keyId, refreshCredential: credentials.refreshCredential))
        return credentials
    }

    /// Every generated request type's `validate()` (schemas/README.md "Swift, writing") - checked
    /// here before ever sending the request, the same way `GatewayClient.send` validates a task
    /// input, so a locally-malformed request (a schema change this package hasn't caught up to)
    /// fails fast rather than wasting a network round trip or confusing the gateway's own error
    /// mapping.
    private func validateOrRejected<T: ValidatableAuthRequest>(_ request: T) throws {
        do {
            try request.validate()
        } catch let error as ValidationError {
            throw Failure.rejected(.invalid(message: error.message, details: []))
        }
    }

    private func mapAppAttestError(_ error: Error) -> Failure {
        // Security review R2-L1: this used to also map every *other* DCError code (and any
        // non-DC error) to `.serverUnavailable`, which - at `attestOnce`'s call site below -
        // wrongly kept `pendingAttestKeyId` for a key whose `attestKey` call never actually
        // failed with Apple's own servers being unavailable. Apple's guidance is explicit: retry
        // `attestKey` with the same key only after `DCError.serverUnavailable`; "for any other
        // error, discard the key identifier." `.invalidKey` already means exactly that ("the
        // stored credential, or the key backing it, is no longer good" - this case's own doc
        // comment), so an explicit `DCError.invalidKey`, any other DCError code
        // (`.invalidInput`, `.unknownSystemFailure`, `.featureUnsupported`, ...) and a non-DC
        // error are all treated the same way here - never surfaced with its own message
        // (SECURITY_BAR 6: fail closed, don't guess).
        if let dcError = error as? DCError, dcError.code == .serverUnavailable {
            return .serverUnavailable
        }
        return .invalidKey
    }

    /// `generateAssertion` gets the opposite default from `attestKey` (security review of PR #28):
    /// only `DCError.invalidKey`, or `.invalidInput` (a stored key id the service can't use, so
    /// retrying would fail forever), says the key behind a working refresh credential is gone.
    /// Any other failure (`unknownSystemFailure`, a non-DC error) says nothing about the key, so
    /// the stored credential is kept and the call backs off, rather than throwing away a good
    /// credential and spending a fresh attestation, which also counts against the device in
    /// Apple's fraud metric.
    private func mapAssertionError(_ error: Error) -> Failure {
        if let dcError = error as? DCError, dcError.code == .invalidKey || dcError.code == .invalidInput {
            return .invalidKey
        }
        return .serverUnavailable
    }

    // MARK: - HTTP

    private func fetchChallenge(_ permit: OnlinePermit?) async throws -> String {
        var request = URLRequest(url: baseURL.appendingPathComponent(Self.challengePath))
        request.httpMethod = "POST"

        let data: Data
        let response: URLResponse
        try Self.check(permit)
        do {
            (data, response) = try await session.data(for: request, delegate: GatewayTransport.policy)
        } catch {
            throw Failure.serverUnavailable
        }
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw Failure.serverUnavailable
        }
        do {
            return try HomerJSON.decoder.decode(AuthChallengeResponse.self, from: data).challenge
        } catch {
            throw Failure.serverUnavailable
        }
    }

    private func postAuth<Body: Encodable>(path: String, body: Body, permit: OnlinePermit?) async throws -> AuthCredentials {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try HomerJSON.encoder.encode(body)

        let data: Data
        let response: URLResponse
        try Self.check(permit)
        do {
            (data, response) = try await session.data(for: request, delegate: GatewayTransport.policy)
        } catch {
            throw Failure.serverUnavailable
        }
        guard let httpResponse = response as? HTTPURLResponse else {
            throw Failure.serverUnavailable
        }
        guard httpResponse.statusCode == 200 else {
            // Correctness review finding 1: a 401 from these routes is never blanket-mapped to
            // "the key is bad" any more - `mapAuthErrorBody` reads the machine-readable `code`
            // to tell a stale/replayed challenge apart from an actually-rejected
            // attestation/credential/assertion.
            if httpResponse.statusCode == 401 {
                throw mapAuthErrorBody(data, path: path)
            }
            switch GatewayClient.mapError(statusCode: httpResponse.statusCode, body: data) {
            case .provider(_, true), .timeout, .cancelled:
                throw Failure.serverUnavailable
            case let mapped:
                // Correctness review finding 2: the original mapped `GatewayError` (for example
                // `.limits` for a 429) is preserved here, rather than flattened to `.auth` the
                // way every non-`invalidKey` rejection used to be - `mapFailure` (above) returns
                // it unchanged.
                throw Failure.rejected(mapped)
            }
        }
        do {
            return try HomerJSON.decoder.decode(AuthCredentials.self, from: data)
        } catch {
            throw Failure.rejected(.decoding(message: "the gateway's response did not decode as AuthCredentials"))
        }
    }

    /// Correctness review finding 1: `AuthError.code` on a 401 from `POST /v1/auth/attest` or
    /// `POST /v1/auth/refresh` says exactly which of the five reasons this was. Only
    /// `attestationInvalid` on the attest path, and `credentialInvalid`/`assertionInvalid` on
    /// the refresh path, mean "the key/credential is bad" (`Failure.invalidKey`) - a challenge
    /// error means `Failure.challengeRejected` (retry once), and anything else (an unrecognized
    /// code, a code that doesn't apply to this path, or a body that doesn't even decode as
    /// `AuthError`) is a generic rejection that's never reinterpreted as "the key is bad," which
    /// would wrongly discard a good credential and force needless re-attestation.
    private func mapAuthErrorBody(_ data: Data, path: String) -> Failure {
        guard let decoded = try? HomerJSON.decoder.decode(AuthError.self, from: data) else {
            return .rejected(.auth(message: "gateway returned 401 with an unrecognized body"))
        }
        switch decoded.code {
        case .challengeInvalid, .challengeReplayed:
            return .challengeRejected
        case .attestationInvalid where path == Self.attestPath:
            return .invalidKey
        case .credentialInvalid where path == Self.refreshPath:
            return .invalidKey
        case .assertionInvalid where path == Self.refreshPath:
            return .invalidKey
        default:
            return .rejected(.auth(message: decoded.error))
        }
    }
}
