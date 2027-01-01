import Foundation
import Testing

@testable import HomerDomain

@Suite struct MoverListingTests {
    typealias Key = MoverWords.Phrase
    typealias Draft = QuickMoverCheck
    private struct Vectors: Decodable {
        struct Expected: Decodable {
            struct Permit: Decodable {
                let permit: String
                let status: String
                let active: Bool
                let temporary: Bool
            }
            let name: String
            let phone: String?
            let number: String
            let kind: String
            let accountInactive: Bool
            let permit: Permit?
        }
        struct Example: Decodable {
            let title: String
            let route: String
            let edits: [[String]]
            let expected: Expected?
        }
        let raw: [String: String]
        let cases: [Example]
        func selection(_ example: Example) throws -> String {
            let base = try #require(raw[example.route])
            return example.edits.reduce(base) { $0.replacingOccurrences(of: $1[0], with: $1[1]) }
        }
    }
    private func vectors() throws -> Vectors {
        try VectorFixtures.decode(Vectors.self, fromVector: "mover-listing.json")
    }
    private func draft(_ route: Key, role: Key = .carrier) -> Draft {
        var d = Draft()
        d.answer(.route, route)
        d.answer(.role, role)
        return d
    }
    private func confirm(_ d: inout Draft) {
        d.confirmSource(true)
        d.answer(.authority, .carrierActive)
        d.answer(.complaints, .checked)
        d.answer(.response, .confirmed)
    }
    @Test func onlyOneListingAndOnlyForTheRightService() throws {
        let fixture = try vectors()
        #expect(fixture.cases.count >= 80)
        for c in fixture.cases {
            let raw = try fixture.selection(c)
            let route = try #require(Key(rawValue: c.route))
            let got = Draft.readListing(route: route, text: raw)
            let expected = c.expected
            #expect(got?.kind.rawValue == expected?.kind, "\(c.title)")
            #expect(got?.name == expected?.name, "\(c.title)")
            #expect(got?.phone == expected?.phone, "\(c.title)")
            #expect(got?.number == expected?.number, "\(c.title)")
            #expect(got?.accountInactive == expected?.accountInactive, "\(c.title)")
            #expect(got?.permit?.permit == expected?.permit?.permit, "\(c.title)")
            #expect(got?.permit?.active == expected?.permit?.active, "\(c.title)")
            #expect(got?.permit?.status.rawValue == expected?.permit?.status, "\(c.title)")
            #expect(got?.permit?.temporary == expected?.permit?.temporary, "\(c.title)")
            for other in [Key.unknown, .other, route == .wa ? .us : .wa] {
                #expect(Draft.readListing(route: other, text: raw) == nil, "\(c.title)")
            }
            let bad = [
                "\n" + raw, "\r" + (fixture.raw["wa"] ?? ""), "\n" + (fixture.raw["us"] ?? ""),
                "\u{2028}", "\u{2029}", "\u{200B}", String(repeating: "\n", count: 96),
                String(repeating: " ", count: 1025), String(repeating: "x", count: 16385),
            ]
            for suffix in bad { #expect(Draft.readListing(route: route, text: raw + suffix) == nil, "\(c.title)") }
        }
    }
    @Test func newClipboardSelectionReopensConfirmationAndLeavesNoSource() throws {
        let fixture = try vectors()
        for c in fixture.cases {
            let raw = try fixture.selection(c)
            var d = draft(try #require(Key(rawValue: c.route)))
            confirm(&d)
            d.pasteListing(raw)
            #expect(!d.source && d.changed && !d.usingListing)
            #expect(d[.authority] == .unknown)
            #expect(d[.complaints] == .open)
            #expect(d[.response] == .waiting)
            d.useListing(true)
            #expect(d.usingListing == (c.expected != nil))
            let snapshot = String(reflecting: d)
            for forbidden in [
                "Marker", "425-555-0188", "555-0119", "@example", "EXAMPLE WAY", "Box 777", "Main Contact", "Same as",
                "1010101", "9807643", "900123456", "Brisa Example", "41234",
            ] {
                #expect(!snapshot.contains(forbidden))
            }
            #expect(d.fromListing(.registryPhone) == c.expected?.phone)
            #expect(d.fromListing(.registryNumber) == c.expected?.number)
            #expect(d.fromListing(.registryName) == c.expected?.name)
            let initial = d.report
            #expect(initial.alerts.contains(.noListing) == (c.expected == nil))
            for k in [Key.needSource, .needAuthority, .needHistory, .needCall] { #expect(initial.tasks.contains(k)) }
            confirm(&d)
            let report = d.report
            if c.expected?.accountInactive == true { #expect(report.alerts.contains(.inactiveAccount)) }
            if c.expected?.permit?.temporary == true { #expect(report.tasks.contains(.needTerm)) }
            if c.expected?.kind == "negativeText" || c.expected?.permit?.active == false {
                #expect(report.alerts.contains(.listingBlock))
                var removed = d
                removed.removeListing()
                #expect(removed.report.alerts.contains(.prior))
            }
            if c.expected?.kind == "brokerText" {
                #expect(report.alerts.contains(.listingRole))
                #expect(report.tasks.contains(.needCarrier))
            }
            if c.expected?.kind == "mixedText" { #expect(report.tasks.contains(.checkScope)) }
            let changes: [(inout Draft) -> Void] = [
                { $0.pasteListing(raw) }, { $0.removeListing() }, { $0.pasteListing("trash") },
                { $0.answer(.role, .broker) }, { $0.answer(.route, .other) },
            ]
            for change in changes {
                var revised = d
                change(&revised)
                #expect(!revised.source && !revised.usingListing && revised.changed)
                #expect(revised[.response] == .waiting)
                #expect(revised.fromListing(.registryName) == nil)
            }
        }
    }

    @Test func reviewedCopyOnlyFillsBlanksAndCanBeRemoved() throws {
        let source = try #require(try vectors().raw["wa"])
        var d = draft(.wa)
        d.enter(.offerName, "Río Example Moving LLC")
        d.enter(.offerPhone, "206.555.0138")
        d.enter(.offerNumber, "HG 000719")
        d.pasteListing(source)
        #expect(d.report.pairs.allSatisfy { $0.result == .missing })
        #expect(d.report.tasks.contains(.unused))
        d.useListing(true)
        #expect(d.report.pairs.allSatisfy { $0.result == .same })
        #expect(d[.registryNumber] == "" && d[.registryName] == "" && d[.registryPhone] == "")
        confirm(&d)
        #expect(d.report.alerts.isEmpty)
        #expect(d.report.tasks.isEmpty)
        var swapped = d
        swapped.pasteListing(source.replacingOccurrences(of: "206-555-0138", with: "206-555-0139"))
        #expect(!swapped.source && !swapped.usingListing)
        #expect(swapped.report.alerts.contains(.listingDispute))
        swapped.useListing(true)
        #expect(swapped.report.alerts.contains(.phoneDiff))
        var after = d
        after.useListing(false)
        #expect(!after.source && !after.usingListing && !after.prior)
        #expect(after.report.pairs.allSatisfy { $0.result == .missing })
        var denied = d
        denied.answer(.response, .denied)
        #expect(denied.report.alerts.first == .denial)
        denied.removeListing()
        #expect(denied.report.alerts.contains(.prior))
        let options: [(Draft.Detail, String, Key)] = [
            (.registryName, "Other name", .name),
            (.registryPhone, "2065550199", .phone),
            (.registryNumber, "HG00719", .permit),
            (.registryNumber, "HG\u{200b}000719", .permit),
            (.registryPhone, "\u{00a0}", .phone),
            (.row, "207 Household Goods Carriers Inactive HG000720 Permanent", .permit),
        ]
        for (field, value, key) in options {
            var changed = d
            changed.enter(field, value)
            #expect(changed.report.alerts.contains(.listingDispute))
            #expect(changed[field] == value)
            #expect(!changed.report.pairs.contains(where: { $0.id == key && $0.result == .same }))
            #expect(!changed.source && changed.changed)
            changed.removeListing()
            #expect(changed[field] == value)
        }
        var bothWrong = d
        bothWrong.enter(.registryPhone, "2065550139")
        bothWrong.enter(.offerPhone, "2065550139")
        #expect(bothWrong.report.pairs.last?.result == .copyDiff)
        #expect(bothWrong.report.alerts.contains(.listingDispute))
        #expect(bothWrong.report.pairs.first?.result == .same)
        d.enter(.registryName, d[.offerName])
        #expect(d.fromListing(.registryName) == nil)
        d.removeListing()
        #expect(d.report.pairs.first?.result == .same)
        #expect(d.report.pairs.last?.result == .missing)
    }
    @Test func changingCallbackLeavesTheEarlierConcernEvenWhenTheRoleIsStillInDispute() throws {
        let fixture = try vectors()
        let example = try #require(fixture.cases.first(where: { $0.title == "broker statement" }))
        let raw = try fixture.selection(example)
        var d = draft(.us)
        d.enter(.offerName, "Río Example Moving LLC")
        d.enter(.offerPhone, "2065550139")
        d.enter(.offerNumber, "0007341")
        d.pasteListing(raw)
        #expect(d.previewIssues == [.listingRole, .phoneDiff])
        d.useListing(true)
        #expect(d.previewIssues == [.listingRole, .phoneDiff])
        #expect(d.report.alerts == [.listingRole, .phoneDiff])
        d.confirmSource(true)
        d.answer(.authority, .brokerActive)
        d.answer(.response, .denied)
        #expect(d.report.alerts == [.denial, .listingRole, .phoneDiff])
        d.answer(.response, .confirmed)
        #expect(d.report.alerts == [.listingRole, .prior, .phoneDiff])
        d.enter(.offerPhone, "2065550138")
        #expect(d.report.alerts == [.listingRole, .prior])
        #expect(d.report.pairs.allSatisfy { $0.result == .same })
        #expect(!d.source && d.changed)
    }
    @Test func aCopiedRoleDoesNotSetAnyStatus() throws {
        let example = try vectors()
        for route in [Key.us, .wa] {
            let raw = try #require(example.raw[route.rawValue])
            for role in Draft.Question.role.options {
                for authority in Draft.Question.authority.options {
                    var d = draft(route, role: role)
                    d.pasteListing(raw)
                    d.useListing(true)
                    d.answer(.authority, authority)
                    let roleMismatch = (role == .broker || authority == .brokerActive)
                    #expect(d.report.alerts.contains(.listingRole) == roleMismatch)
                    #expect(!d.source && d.report.tasks.contains(.needAuthority))
                }
            }
        }
    }
}
