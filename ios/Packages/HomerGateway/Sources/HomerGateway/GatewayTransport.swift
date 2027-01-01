import Foundation
import HomerContracts
import HomerData
import HomerDomain

/// Only explicit requests to the configured endpoint. A redirect may
/// otherwise replay a POST body or an authorization header.
final class GatewayTransport: NSObject, URLSessionTaskDelegate {
    static let policy = GatewayTransport()

    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration, delegate: policy, delegateQueue: nil)
    }()

    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        nil
    }
}

/// Keep new task types exhaustive here. The input itself is prepared and
/// validated by the task's own type. An unrelated live permit has no effect.
enum GatewayRoute {
    case lookup(FmcsaLookupInput)
    case task(GatewayTask)
    case moverCheck(MoverCheckRequest)

    func accepts(_ purpose: OnlinePurpose) -> Bool {
        switch self {
        case .moverCheck(let input):
            if case .moverCheck(let reviewed) = purpose { return reviewed.id == input.id && reviewed.input == input.input }
            return false
        case .lookup(let input):
            switch purpose {
            case .quote: return true
            case .registration(let request): return input == request.input
            default: return false
            }
        case .task(let task):
            switch task {
            case .classifyDocument, .extractQuote:
                if case .quote = purpose { return true }
            case .extractRentalReservation:
                if case .booking = purpose { return true }
            case .inventoryFromCapture:
                if case .inventory = purpose { return true }
            case .packingGuidance:
                if case .guidance = purpose { return true }
            case .planPacking:
                if case .plan = purpose { return true }
            case .boxContentsStep:
                if case .carton = purpose { return true }
            case .walkthroughStep:
                if case .walkthrough = purpose { return true }
            }
            return false
        }
    }

    func check(_ permit: OnlinePermit?) throws {
        if Task.isCancelled { throw GatewayError.cancelled }
        if let permit {
            guard accepts(permit.purpose) else { throw OnlineAccessError.purpose }
            if case .lookup(let input) = self {
                try permit.check(lookup: input)
            } else {
                try permit.check()
            }
        }
    }
}
