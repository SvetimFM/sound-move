import Foundation
import Testing
import HomerGateway

@Suite struct AppServiceConfigurationTests {
    private let testURL = "https://gateway.test"
    private let sampleToken = String(repeating: "a", count: 32)

    @Test func publicExamplesLeaveTheServiceUnavailable() {
        for example in [
            "replace-with-your-local-gateways-dev-token-at-least-32-characters-long",
            "replace-with-a-long-random-dev-token",
            "replace-with-a-long-random-token-secret-at-least-32-characters",
            "  replace-with-a-long-random-dev-token  ",
        ] {
            for base in ["http://127.0.0.1:8787", testURL] {
                #expect(GatewayClientConfiguration(appBaseURL: base, devToken: example) == nil)
            }
        }
    }

    @Test func aMissingOrMalformedURLDoesNotConstructAService() {
        let addresses: [String?] = [
            nil, "", " ", "$(HOMER_GATEWAY_BASE_URL)", "http:", "https:",
            "relative", "//gateway.test", "https:///missing-host",
            "file:///example", "https://gateway.test/test path",
            "https://sample@gateway.test", "https://gateway.test?query", "https://gateway.test/#test",
        ]
        for address in addresses {
            #expect(GatewayClientConfiguration(appBaseURL: address, devToken: nil) == nil)
        }
    }

    @Test func anExplicitAddressAllowsAppAttestWithNoDevelopmentToken() throws {
        let service = try #require(GatewayClientConfiguration(appBaseURL: testURL, devToken: ""))
        #expect(service.baseURL.absoluteString == testURL)
        #expect(service.devToken == nil)
        let prefix = try #require(GatewayClientConfiguration(appBaseURL: testURL + "/v2", devToken: nil))
        #expect(prefix.baseURL.path == "/v2")
        #expect(prefix.devToken == nil)
    }

    @Test func doNotSendAPartialValueOrATokenList() {
        for token in [
            "   ", "short", "$(HOMER_GATEWAY_DEV_TOKEN)", sampleToken + "\n", " " + sampleToken,
            sampleToken + "," + sampleToken, "a b" + sampleToken,
        ] {
            #expect(GatewayClientConfiguration(appBaseURL: testURL, devToken: token) == nil)
        }
    }

    @Test func aConfiguredDevelopmentClientIsForDebugOnly() throws {
        let local = "http://127.0.0.1:8787"
        #if DEBUG
        let service = try #require(GatewayClientConfiguration(appBaseURL: local, devToken: sampleToken))
        #expect(service.baseURL.absoluteString == local)
        #expect(service.devToken == sampleToken)
        #else
        #expect(GatewayClientConfiguration(appBaseURL: local, devToken: nil) == nil)
        #expect(GatewayClientConfiguration(appBaseURL: testURL, devToken: sampleToken) == nil)
        #endif
    }
}
