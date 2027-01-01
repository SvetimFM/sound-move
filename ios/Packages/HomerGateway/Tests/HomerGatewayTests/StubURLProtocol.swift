import Foundation

/// A `URLProtocol` stub so `GatewayClientTests` can drive `GatewayClient` against scripted HTTP
/// responses with no real network (docs/briefs/phase-1b-ios-quote-flow.md exit criteria: "the
/// gateway client against a URLProtocol stub"). `handler` is a shared, mutable global because
/// `URLSession` instantiates `URLProtocol` subclasses itself - there is no way to inject per-
/// instance state through the public API - so every test that uses it runs serialized
/// (`GatewayClientTests` is `@Suite(.serialized)`) to avoid two tests racing on the same handler.
final class StubURLProtocol: URLProtocol {
    struct StubResponse {
        let statusCode: Int
        let body: Data
        let headers: [String: String]

        init(statusCode: Int, body: Data, headers: [String: String] = ["Content-Type": "application/json"]) {
            self.statusCode = statusCode
            self.body = body
            self.headers = headers
        }
    }

    nonisolated(unsafe) static var handler: ((URLRequest) -> StubResponse)?
    nonisolated(unsafe) static var lastRequest: URLRequest?
    nonisolated(unsafe) static var simulatedError: URLError?

    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lastRequest = request

        if let simulatedError = Self.simulatedError {
            client?.urlProtocol(self, didFailWithError: simulatedError)
            return
        }

        guard let handler = Self.handler, let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        let stub = handler(request)
        let response = HTTPURLResponse(url: url, statusCode: stub.statusCode, httpVersion: "HTTP/1.1", headerFields: stub.headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: stub.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
