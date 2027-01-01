import Foundation
import HomerData
import HomerDomain

/// The gateway's error taxonomy (docs/briefs/phase-1b-ios-quote-flow.md: "typed errors (auth,
/// limits, timeout, provider, invalid)"), mapped from `services/gateway/src/app.ts`'s HTTP
/// responses:
///
/// | HTTP | Gateway outcome | Maps to |
/// |---|---|---|
/// | 401 | auth_error (missing/malformed header, invalid token, no dev token configured) | `.auth` |
/// | 400 | validation_error (bad JSON, schema failure, text/page-sequence checks) | `.invalid` |
/// | 413 | body_too_large | `.limits` |
/// | 429 | rate_limited | `.limits` |
/// | 503 | spend_cap_exceeded (`error` mentions "spend cap") | `.limits` |
/// | 503 | provider_error, retryable (`error` does not mention "spend cap") | `.provider(retryable: true)` |
/// | 502 | provider_error, not retryable (all candidates failed, or a non-retryable adapter error) | `.provider(retryable: false)` |
/// | 504 | timeout (the task's own budget, or the client disconnecting) | `.timeout` |
/// | 500 | internal_error | `.provider(retryable: false)` |
public enum GatewayError: Error, Equatable, Sendable {
    public struct ValidationDetail: Equatable, Sendable {
        public let path: String
        public let message: String

        public init(path: String, message: String) {
            self.path = path
            self.message = message
        }
    }

    case auth(message: String)
    case limits(message: String)
    case timeout
    /// This device has no connection, or lost it. Worth telling apart from a provider failure,
    /// because only one of them is fixed by finding a signal.
    case offline
    case provider(message: String, retryable: Bool)
    case invalid(message: String, details: [ValidationDetail])
    /// The calling `Task` was cancelled, or the underlying request was cancelled directly - not
    /// one of the gateway's own outcomes, but a real way a call ends.
    case cancelled
    /// A 200 response whose body didn't decode as the expected type - a contract mismatch
    /// between this client and the gateway, not a gateway-reported outcome.
    case decoding(message: String)
    /// `POST /v1/lookups/fmcsa` only (docs/briefs/phase-1d-wiring.md deliverable 1): the gateway
    /// has no `FMCSA_WEB_KEY` configured, so the lookup route always returns 503 "lookup
    /// unavailable" - distinct from `.provider(retryable: true)`'s ordinary transient 503, since
    /// retrying this one can never succeed until the gateway itself is reconfigured. The app shows
    /// "Couldn't check registration yet", never "unverified = bad" (the brief's own wording).
    case lookupUnavailable
    /// TestFlight brief / ADR-0008: `GatewayClient` has no way to authorize this request at all -
    /// App Attest is unsupported (the simulator) and no dev token is configured, or App Attest
    /// is supported but `GatewayAuthenticator` has no attested key yet and attestation itself
    /// failed. Never a gateway-reported outcome (no HTTP response is ever attempted in the
    /// first case). Flows through the same generic error handling as every other `GatewayError`
    /// case, which already surfaces as "Couldn't read this... Retry" wherever a task's result is
    /// shown - no UI change needed for this case specifically.
    case notAuthorized(message: String)
}

extension MoverCheckProblem {
    /// What to tell somebody when a check could not finish. Never a provider's own words.
    public init?(_ error: any Error) {
        if error is CancellationError { return nil }
        switch error {
        case let problem as MoverCheckProblem: self = problem
        case let issue as MoverCheckRequest.Issue: self = .init(issue)
        case let access as OnlineAccessError:
            self = switch access { case .paused: .paused; case .changed, .purpose: .changed; case .unavailable: .unavailable }
        case let reading as DocumentTextExtractor.ExtractionError:
            self = switch reading { case .tooLong: .tooLong; case .emptyDocument: .empty; case .unreadablePDF, .lockedPDF: .unreadable }
        case is PaperScan.Failure: self = .unreadable
        case let gateway as GatewayError:
            switch gateway {
            case .cancelled: return nil
            case .limits(let message): self = message.contains("size limit") ? .tooLong : .limit
            case .timeout: self = .timeout
            case .invalid(let message, _): self = message.contains("-character limit") ? .tooLong : .refused
            case .offline: self = .offline
            case .auth, .provider, .decoding, .lookupUnavailable, .notAuthorized: self = .unavailable
            }
        default: self = .unavailable
        }
    }
}
