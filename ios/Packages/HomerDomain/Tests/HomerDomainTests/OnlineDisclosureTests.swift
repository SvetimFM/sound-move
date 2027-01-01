import Foundation
import Testing

@testable import HomerDomain

@Suite struct OnlineDisclosureTests {
    @Test func B2593ToB2599EachReviewNamesTheRecipientDataAndScope() {
        let topics: [(OnlineDisclosure, [String])] = [
            (.document, ["PDF", "text", "names", "addresses", "FMCSA", "retry", "turn off", "pause"]),
            (.booking, ["selected lines", "page numbers", "one request", "PDF stays out"]),
            (.inventory, ["room photos", "room type", "measurements", "location metadata"]),
            (.walkthrough, ["camera stills", "answers", "inventory", "measurements", "repeated"]),
            (.carton, ["camera stills", "notes", "number", "packing plan", "repeated"]),
            (.advice, ["item details", "packing preferences", "once"]),
            (.plan, ["inventory", "packing preferences", "once"]),
            (.moverCheck, ["this text", "Swytchcode", "rules decide", "FMCSA", "codes", "can miss"]),
        ]
        #expect(Set(topics.map(\.0)) == Set(OnlineDisclosure.allCases))
        #expect(OnlineDisclosure.documentNotice == "adaption-quote-fmcsa-v1")
        for (topic, phrases) in topics {
            let live = topic.message(practice: false)
            for word in ["Homer’s service", "Adaption Labs", "open AI models", "third-party AI", "asks it not to keep a copy"] + phrases {
                #expect(live.contains(word))
            }
            let practice = topic.message(practice: true)
            #expect(practice.contains("no live service") && !practice.contains("Adaption") && !live.contains("Anthropic"))
        }
        let spanish = OnlineDisclosure.moverCheck.message(practice: false, spanish: true)
        for word in ["Adaption Labs", "Swytchcode", "FMCSA", "no guarde una copia", "puede fallar"] { #expect(spanish.contains(word)) }
        #expect(!OnlineDisclosure.moverCheck.message(practice: true, spanish: true).contains("Adaption"))
    }

    @Test func B2607AndB2608OmitUnconfiguredOrAmbiguousLinks() throws {
        let url = "https://developer.apple.com/app-store/review/guidelines/"
        let link = PublicationLinks(policy: url, support: "https://support.apple.com")
        #expect(link.policy?.absoluteString == url)
        #expect(link.support?.absoluteString == "https://support.apple.com")
        for raw: String? in [
            nil, "", "https:", "$(HOMER_POLICY_URL)", "file:///private/report",
            "http://example.org/policy", "https://example.org/support", "https://support.example.com",
            "mailto:feedback@example.net", "https://localhost/legal", "https://home.local/privacy",
            "https://[::1]/", "https://0x7f000001", "https://127.0.0.1/help", "https://10.1.1.50/",
            "https://my.invalid/help", "https://user:pass@developer.apple.com", "https://developer.apple.com:444",
            "https://developer.apple.com/?utm=tag", "https://developer.apple.com/help#place",
            "https://.apple.com", "https://apple..com", "https://xn--name.net", "https://some.site./",
            "https://-test.site", "https://a-.site", "https://user@developer.apple.com", "https://help.example",
            "https://apple.com/a/../b", "https://apple.com/./", "https://apple.com//host.com",
            "https://apple.com/ %2F", "https://apple.com/%2e%2e", "https://apple.com/\nhelp",
            "https://apple.com/" + String(repeating: "x", count: 513),
        ] {
            let invalid = PublicationLinks(policy: raw, support: raw)
            #expect(invalid.policy == nil && invalid.support == nil)
        }
        #expect(PublicationLinks(policy: url, support: nil).policy == link.policy)
    }
}
