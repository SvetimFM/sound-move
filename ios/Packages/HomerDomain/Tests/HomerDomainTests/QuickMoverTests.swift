import Foundation
import Testing

@testable import HomerDomain

@Suite struct QuickMoverTests {
    private struct Examples: Decodable {
        struct Row: Decodable {
            let permit: String
            let active: Bool
            let status: String
            let temporary: Bool
        }
        struct Example: Decodable {
            let title: String
            let base: String
            let input: [String: String]
            let edits: [[String]]
            let pairs: [String: String]
            let alerts: [String]
            let tasks: [String]
            let row: Row?
        }
        let bases: [String: [String: String]]
        let cases: [Example]
    }
    private func apply(_ key: String, _ value: String, to d: inout QuickMoverCheck) throws {
        if let question = MoverWords.Question(rawValue: key) {
            d.answer(question, try #require(MoverWords.Phrase(rawValue: value)))
        } else if key == "source" {
            d.confirmSource(value == "true")
        } else {
            d.enter(try #require(MoverWords.Detail(rawValue: key)), value)
        }
    }

    @Test func sharedIdentityRehearsals() throws {
        let vectors = try VectorFixtures.decode(Examples.self, fromVector: "mover-identity.json")
        #expect(vectors.cases.count >= 100)
        for example in vectors.cases {
            var d = QuickMoverCheck()
            let data = try #require(vectors.bases[example.base]).merging(example.input) { _, b in b }
            let order =
                ["route", "role"] + MoverWords.Detail.allCases.map(\.rawValue)
                + ["source", "authority", "complaints", "response"]
            for key in order {
                if let value = data[key] { try apply(key, value, to: &d) }
            }
            for edit in example.edits { try apply(edit[0], edit[1], to: &d) }
            let result = d.report
            let pairs = Dictionary(uniqueKeysWithValues: result.pairs.map { ($0.id.rawValue, $0.result.rawValue) })
            #expect(pairs == example.pairs, "\(example.title)")
            #expect(result.alerts.map(\.rawValue) == example.alerts, "\(example.title)")
            #expect(result.tasks.map(\.rawValue) == example.tasks, "\(example.title)")
            #expect(result.row?.permit == example.row?.permit, "\(example.title)")
            #expect(result.row?.status.rawValue == example.row?.status, "\(example.title)")
            #expect(result.row?.active == example.row?.active, "\(example.title)")
            #expect(result.row?.temporary == example.row?.temporary, "\(example.title)")
        }
    }

    @Test func confirmationNeverSurvivesAnEditEvenIfTheVisibleNameIsEquivalent() {
        for field in MoverWords.Detail.allCases {
            var d = QuickMoverCheck()
            d.answer(.route, .wa)
            d.enter(field, "Río")
            d.confirmSource(true)
            d.answer(.authority, .carrierActive)
            d.answer(.response, .confirmed)
            d.answer(.complaints, .checked)
            d.enter(field, "Ri\u{301}o")
            #expect(!d.source && d.changed)
            #expect(d[.response] == .waiting)
            #expect(d[.complaints] == .open)
            #expect(d[.authority] == .unknown)
        }
    }
    @Test func currentRoleAndDenialTakePrecedenceInAllRoutes() {
        var count = 0
        for route in MoverWords.Question.route.options {
            for role in MoverWords.Question.role.options {
                for authority in MoverWords.Question.authority.options {
                    for source in [true, false] {
                        for complaints in MoverWords.Question.complaints.options {
                            for response in MoverWords.Question.response.options {
                                var d = QuickMoverCheck()
                                d.answer(.route, route)
                                d.answer(.role, role)
                                d.confirmSource(source)
                                d.answer(.authority, authority)
                                d.answer(.complaints, complaints)
                                d.answer(.response, response)
                                let report = d.report
                                #expect((report.alerts.first == .denial) == (response == .denied))
                                #expect(report.tasks.contains(.needSource) == !source)
                                #expect(report.alerts.contains(.block) == (authority == .restricted))
                                #expect(report.alerts.contains(.complaintIssue) == (complaints == .concern))
                                if role == .broker { #expect(report.tasks.contains(.needCarrier)) }
                                if route == .unknown || route == .other {
                                    #expect(d.numberLabel == nil && report.tasks.contains(.needRoute))
                                }
                                count += 1
                            }
                        }
                    }
                }
            }
        }
        #expect(count == 864)
    }
    @Test func allInstructionsInBothLanguagesAndNoDynamicLinks() {
        let en = MoverWords(spanish: false)
        let es = MoverWords(spanish: true)
        for key in MoverWords.Phrase.allCases {
            #expect(!en[key].isEmpty && !es[key].isEmpty)
            if let link = MoverWords.link(key) {
                #expect(link.scheme == "https")
                #expect(["www.utc.wa.gov", "www.fmcsa.dot.gov"].contains(link.host))
            }
        }
        #expect(MoverWords.Phrase.allCases.compactMap(MoverWords.link).count == 5)
        #expect(MoverWords.link(.federalFlags)?.absoluteString == "https://www.fmcsa.dot.gov/protect-your-move/red-flags")
        #expect(en[.officeAsk].contains("phone") && es[.officeAsk].contains("teléfono"))
        #expect(en[.advanceAsk].contains("in writing") && es[.advanceAsk].contains("por escrito"))
        #expect(en[.priceAsk].contains("blank") && es[.priceAsk].contains("en blanco"))
        #expect(en[.insuranceAsk].contains("limits") && es[.insuranceAsk].contains("límites"))
    }
}
