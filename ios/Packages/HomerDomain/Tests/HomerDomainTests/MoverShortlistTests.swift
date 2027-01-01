import Foundation
import HomerContracts
import Testing
@testable import HomerDomain

private let checkDay = CalendarDate(year: 2028, month: 2, day: 29)
private let at = checkDay.noon()
private let directory = """
Company Detail | 91405 | North Sample LLC | DBA: Star Ferry | 604777111 | 991085 | Household Goods Carriers | [Active]
Company Detail | 91713 | Example Two LLC |  | 604777112 |  | Household Goods Carriers | [Inactive]
Company Detail | 22222 | Sample Fuel |  | 604777113 |  | Hazardous Materials | [Active]
"""
private func offer(_ name: String = "North Sample LLC", _ number: String? = "USDOT 991085",
                   role: VendorRole = .carrier, carrier: String? = nil, written: Bool = true,
                   cents: Int = 343350, blank: Bool = false) -> MoveTerms {
    .init(vendor: name, role: role, carrier: carrier, identifier: number, quoteType: .nonbinding,
          total: .init(amountCents: cents, currency: "USD"), deposit: nil, pickup: nil, delivery: nil,
          valuation: .fullValue, cancellationOn: nil, terms: "Private contract", written: written,
          surveyed: true, cashOnly: false, blankFields: blank)
}

private func listed(name: String = "North Sample LLC", dba: String? = "Star Ferry", dot: String = "991085",
                    mc: [String] = ["190817"], carrier: Bool = true, broker: Bool = false, cargo: Bool? = true,
                    active: Bool = true, stopped: Bool = false, date: Date = at, broken: Bool = false,
                    source: VendorRegistrationSource = .fmcsaQcmobile) -> VendorRegistration {
    .init(source: source, usdot: dot, legalName: name, dbaName: dba, mcNumbers: mc,
          allowedToOperate: active, operatingStatus: active ? .active : .notAuthorized,
          authorities: [.init(kind: .carrierCommon, status: carrier ? .active : .none),
                        .init(kind: broken ? .carrierCommon : .carrierContract, status: .none),
                        .init(kind: .broker, status: broker ? .active : .none)],
          householdGoods: cargo, outOfServiceOn: stopped ? checkDay : nil, safetyRating: nil, checkedAt: date)
}

private struct Search {
    let move = MoveProjection(id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
                              dateWindow: nil, captureIntent: nil)
    let device = UUID()
    let clock = HLCGenerator()
    var log: [EventEnvelope] = []
    var items: [ItemProjection] = []
    var boxes: [BoxProjection] = []
    var from = "WA"
    var to = "OR"
    var firstCity = "Seattle"
    var board: MoveBoard {
        let homes = [(move.originHomeId, firstCity, from), (move.destinationHomeId, "Portland", to)].map {
            HomeProjection(id: $0.0, householdId: move.householdId, address: .init(line1: "113 Private Blvd", line2: "Cottage",
                city: $0.1, region: $0.2, postalCode: "98102", country: "US", latitude: 47.6, longitude: -122.4), kind: nil)
        }
        return .init(move: move, homes: homes, items: items, boxes: boxes, events: log.reversed())
    }
    func context() -> CommandContext { .init(deviceId: device, hlcGenerator: clock, occurredAt: at) }
    var north: Prospect { board.shortlist[0] }
    var summary: LeadAssessment { .init(north, route: board.route, now: at) }
    var snapshot: LeadSnapshot { .init(board, north) }
    @discardableResult mutating func save(_ action: MoveAction, linkedTo lead: LeadSnapshot? = nil) throws -> UUID {
        let entries = try board.batch(action, context: context(), custody: context(), prospect: lead)
        log += entries
        return entries[0].streamId
    }
    mutating func add(_ role: MoverProfileRole = .carrier) throws {
        var input = MoverProfileReview(board)
        input.fields.name = "North Sample LLC"
        input.fields.tradeName = "Star Ferry"
        input.fields.permit = "HG009105"
        input.fields.usdot = "991085"
        input.fields.mc = "190817"
        input.fields.role = role
        input.fields.origin = .incoming
        input.confirmed = true
        try save(.prospect(.record(input)))
    }
    func match(closing: Bool = false) -> LeadCheckReview {
        var input = LeadCheckReview(board, north)
        input.identity = .matches
        input.service = .carrierConfirmed
        input.phone = .comparing("+1 206-555-0141", "(206) 555-0141")
        input.complaints = .reviewed
        input.addressesConcerns = closing
        input.confirmed = true
        return input
    }

    mutating func piece(_ quantity: Int, category: ItemCategory = .books, packed: Bool = false) {
        let id = UUID(), room = UUID()
        let line = InventoryLine("Diary", quantity: quantity)
        items.append(.init(id: id, householdId: move.householdId, homeId: move.originHomeId,
                           roomId: room, label: "Diary", category: category, quantity: quantity, quantityIsEstimate: false,
                           volumeRange: line.volume, weightRange: line.weight, dimensionRange: nil, fragile: true,
                           disassemblyNotes: "Master key", disposition: .move, highValue: true))
        if packed {
            boxes.append(.init(id: UUID(), householdId: move.householdId, homeId: move.originHomeId, roomId: room,
                               number: 4, contentsSummary: "Jewelry", fragile: true, captureIds: [], itemIds: [id]))
        }
    }
}

@Suite struct MoverShortlistTests {
    @Test func pasteRowsAndDatedSourcesWithoutPermitsOrContacts() throws {
        let hints = try WashingtonDirectory(pasted: directory + "\nContact | 206-555-0191 | note@example.test")
        #expect(hints.suggestions.count == 2)
        #expect(hints.skipped == 2)
        let suggestion = hints.suggestions[0]
        #expect(hints.suggestions[1].caution)
        #expect(suggestion.profile.name == "North Sample LLC" && suggestion.profile.tradeName == "Star Ferry")
        #expect(suggestion.profile.usdot == "991085" && suggestion.profile.permit == nil && suggestion.profile.role == .unknown)
        #expect(suggestion.profile.companyPage?.absoluteString == "https://www.utc.wa.gov/company/91405")
        var move = Search()
        move.to = "WA"
        var draft = MoverProfileReview(move.board, suggestion: suggestion)
        #expect(throws: ProspectError.confirm) { try move.save(.prospect(.record(draft))) }
        draft.confirmed = true
        try move.save(.prospect(.record(draft)))
        #expect(move.north.original.occurredAt == at)
        #expect(move.summary.personalReview == nil && move.north.checks.isEmpty && move.north.updates.isEmpty)
        #expect(move.board.offers.isEmpty && move.board.charges.isEmpty && move.board.selected == nil)
        #expect(BidComparison(move.board).groups.isEmpty)
        #expect(move.log[0].provenance.contains { $0.extractor.task == "utc_directory" && $0.source.locator?.section == "Directory row 1" })
        let json = String(decoding: try HomerJSON.encoder.encode(move.log), as: UTF8.self)
        for forbidden in ["555-0191", "note@example", "[Active]", "604777111", "Example Two", "Hazardous", "https://"] {
            #expect(!json.contains(forbidden))
        }
        var separate = MoverProfileReview(move.board, suggestion: suggestion)
        separate.fields.name = "Alias Example"
        separate.fields.tradeName = ""
        separate.confirmed = true
        #expect(separate.overlaps(move.board).map(\.id) == [move.north.id])
        #expect(throws: ProspectError.duplicate) { try move.save(.prospect(.record(separate))) }
        separate.keepSeparate = true
        try move.save(.prospect(.record(separate)))
        #expect(!move.log[1].provenance.contains { $0.extractor.task == "utc_directory" })
        #expect(move.board.shortlist.count == 2)
    }

    @Test func multipleIndustriesAndClippedColumnsCannotSuggestAPermit() throws {
        let detail = "4824\tStar Sample Inc.\t604777115\t\tHousehold Goods Carriers (207)\n\tActive"
        let rows = try WashingtonDirectory(pasted: detail + "\n" + detail + "\n207 | Household Goods Carriers | Inactive | 991085 | HG009105 | Permanent")
        #expect(rows.suggestions.count == 2 && rows.suggestions.allSatisfy { $0.fromDetail && $0.repeated })
        #expect(rows.suggestions.allSatisfy { $0.profile.permit == nil && $0.profile.usdot == nil })
        for invalid in ["1234 | Star LLC | 604777115 | | Freight (207) | Active",
            "48822 | Star LLC | 604777115 | 206-555-0162 | Household Goods Carriers (207) | Active",
            "Alpha 2222 Star LLC Household Goods Carriers (207) Active",
            "2222|https://malicious.invalid|604777115||Household Goods Carriers (207)|Active",
            "4421 | Star LLC | 604777115 | | Household Goods Carriers (207) | Not Active",
            "4421 | Star LLC | 604777115 | | Household Goods Carriers (207) | Active | false",
            "Company Detail|4421|Star LLC|604777115|1234567|Household Goods Carriers|Active",
            "4421 | Star LLC | 604777115 | | Household Goods Carriers (207) | Active\tInactive",
            String(repeating: "a", count: 90_001)] {
            #expect(throws: ProspectError.input) { try WashingtonDirectory(pasted: invalid) }
        }
        #expect(WashingtonPermitRow("207 | Household Goods Carriers | Inactive | 991085 | HG009105 | Permanent")?.authority == .restricted)
    }

    @Test func businessNamesAndPublicIdsRejectLinksAddressControlsAndCodes() throws {
        var fields = BusinessFields()
        for name in ["Sam Movers 206 555 0179", "Sam ７７７７７７", "Tel 206.555.0123",
                     "bad.example", "http://company", "name＠example.com", "Name \u{2066} Movers",
                     "Sam\nCrew", "Access code 8142", "Unit 3", "123 Pine Ave", "bad/../url"] {
            fields.name = name
            #expect(throws: ProspectError.self) { try fields.profile() }
        }
        fields.name = "Sam Moving"
        fields.permit = "HG00172"
        fields.utcID = "18344"
        for id in ["98100-47","123\n456","123456789","0000","https://123","1 2","１２３"] {
            fields.usdot = id
            #expect(throws: ProspectError.self) { try fields.profile() }
        }
        fields.usdot = "903782"
        #expect(try fields.profile().usdot == "903782")
    }

    @Test(arguments: VendorRegistrationSource.allKnown)
    func everyFederalSourceCanCheckAMover(source: VendorRegistrationSource) throws {
        var move = Search()
        try move.add()
        let result = try FederalQuery(move.board, move.north).response(listed(source: source), on: move.board, now: at)
        #expect(result.service == .carrierListing && result.alerts.isEmpty)
    }

    @Test func onlyOnePublicNumberIsInLookupBodyAndEveryReturnedFieldIsChecked() throws {
        var move = Search()
        try move.add()
        let q = try FederalQuery(move.board, move.north)
        let mc = try FederalQuery(move.board, move.north, useMC: true)
        #expect(String(decoding: try HomerJSON.encoder.encode(q.input), as: UTF8.self) == #"{"mcNumber":null,"usdot":"991085"}"#)
        #expect(String(decoding: try HomerJSON.encoder.encode(mc.input), as: UTF8.self) == #"{"mcNumber":"190817","usdot":null}"#)
        for mismatch in [listed(name: "North Test"), listed(dba: nil), listed(dot: "123"), listed(mc: [])] {
            let result = try q.response(mismatch, on: move.board, now: at)
            #expect(!result.alerts.isEmpty && result.identity == .different)
        }
        let restricted = try mc.response(listed(stopped: true), on: move.board, now: at)
        #expect(restricted.alerts.first?.contains("Out-of-service") == true)
        #expect(restricted.service == .restricted)
        #expect(try q.response(listed(active: false), on: move.board, now: at).service == .restricted)
        #expect(try q.response(listed(carrier: false), on: move.board, now: at).service == .restricted)
        #expect(throws: ProspectError.lookup) { try q.response(listed(broken: true), on: move.board, now: at) }
        let broker = try q.response(listed(carrier: false, broker: true), on: move.board, now: at)
        #expect(broker.service == .brokerListing && !broker.alerts.isEmpty)
        let both = try q.response(listed(broker: true), on: move.board, now: at)
        #expect(both.service == .dualListing && !both.alerts.isEmpty)
        for cargo in [nil, false] as [Bool?] {
            let no = try q.response(listed(cargo: cargo), on: move.board, now: at)
            #expect(!no.alerts.isEmpty && no.cargo != .listed)
        }
        for date in [at.addingTimeInterval(2), at.addingTimeInterval(-30 * 86_400 - 1)] {
            #expect(throws: ProspectError.expired) { try q.response(listed(date: date), on: move.board, now: at) }
        }
        let good = try q.response(listed(), on: move.board, now: at)
        #expect(good.alerts.isEmpty && good.service == .carrierListing)
        #expect(move.north.checks.isEmpty)
        var save = good.review
        #expect(throws: ProspectError.confirm) { try move.save(.prospect(.check(save))) }
        save.confirmed = true
        save.service = .carrierConfirmed
        save.phone = .same
        save.addressesConcerns = true
        try move.save(.prospect(.check(save)))
        let row = try #require(move.north.checks.first?.value)
        #expect(row.service == .carrierListing && row.phone == .unknown && !row.addressesConcerns)
        #expect(move.summary.personalReview == nil)
        #expect(move.summary.gaps.contains { $0.contains("authority") })
        #expect(move.log.last?.provenance.contains { $0.source.kind == .externalApi && $0.source.id == q.id.uuidString } == true)
        #expect(throws: ProspectError.stale) { try q.response(listed(), on: move.board, now: at) }
    }

    @Test func lateResponseOrStaleEditorCannotAttachToANewRouteOrCompany() throws {
        var move = Search()
        try move.add()
        let q = try FederalQuery(move.board, move.north)
        let response = try q.response(listed(), on: move.board, now: at)
        var save = response.review
        save.confirmed = true
        move.to = "WA"
        #expect(throws: ProspectError.source) { try FederalQuery(move.board, move.north) }
        #expect(throws: ProspectError.stale) { try q.response(listed(), on: move.board, now: at) }
        #expect(throws: ProspectError.stale) { try move.save(.prospect(.check(save))) }
        move.from = "OR"
        move.to = "OR"
        #expect(move.board.route == .otherState && move.board.route.registry == nil)
        #expect(throws: ProspectError.source) { try move.save(.prospect(.check(move.match()))) }
        move.from = "WA"
        var edit = MoverProfileReview(move.board, editing: move.north)
        edit.fields.name = "Revised Sample"
        edit.confirmed = true
        try move.save(.prospect(.record(edit)))
        #expect(throws: ProspectError.stale) { try move.save(.prospect(.check(save))) }
        #expect(throws: ProspectError.stale) { try move.save(.prospect(.record(edit))) }
        #expect(move.north.checks.isEmpty)
    }

    @Test func phoneAndComplaintConcernsSurviveAMatchAndLaterLookupsUntilExplicitReview() throws {
        var move = Search()
        try move.add()
        var discrepancy = move.match()
        discrepancy.phone = .comparing("2065550141", "2065550142")
        discrepancy.complaints = .concern
        try move.save(.prospect(.check(discrepancy)))
        #expect(move.summary.concerns.count == 2)
        let data = String(decoding: try HomerJSON.encoder.encode(move.log), as: UTF8.self)
        #expect(!data.contains("55501"))
        let query = try FederalQuery(move.board, move.north)
        var good = try query.response(listed(), on: move.board, now: at).review
        good.confirmed = true
        try move.save(.prospect(.check(good)))
        try move.save(.prospect(.check(move.match())))
        #expect(move.summary.concerns.count == 2)
        #expect(move.summary.personalReview == nil)
        var incomplete = move.match(closing: true)
        incomplete.phone = .unknown
        #expect(throws: ProspectError.resolution) { try move.save(.prospect(.check(incomplete))) }
        try move.save(.prospect(.check(move.match(closing: true))))
        #expect(move.summary.personalReview == at && move.summary.concerns.isEmpty)
        let expired = LeadAssessment(move.north, route: .interstate, now: at.addingTimeInterval(31 * 86_400))
        #expect(expired.personalReview == nil && expired.gaps.contains { $0.contains("30 days") })
        #expect(move.north.checks.count == 4)
    }

    @Test func surveyLetterUsesOnlyChosenGroupsAndNeverPrivateOrCompetingDetails() throws {
        var move = Search()
        try move.add()
        move.piece(201, packed: true)
        move.piece(46)
        move.piece(5, category: .boxes)
        var needs = RequirementsDraft(move.board)
        needs.delivery.stairs = "3"
        needs.pickup.carry = "123"
        needs.selected = [.packing, .assembly]
        try move.save(.requirements(needs))
        try move.save(.offer(offer("Competitor LLC"), kind: .estimate, baseline: nil, document: nil))
        let basic = EstimateRequest(move.board, lead: move.north)
        #expect(basic.included.isEmpty && !basic.text.contains("Seattle") && !basic.text.contains("123") && !basic.text.contains("boxes"))
        #expect(basic.text.contains("survey"))
        let service = EstimateRequest(move.board, include: [.services])
        #expect(service.text.contains("Packing and materials") && !service.text.contains("stairs") && !service.text.contains("123"))
        let all = EstimateRequest(move.board, lead: move.north, include: Set(MoverLeadUpdateIncluded.allKnown))
        #expect(!all.included.contains(.windows))
        #expect(all.text.contains("46 pieces") && all.text.contains("1 numbered box") && all.text.contains("5 planned boxes"))
        #expect(all.text.contains("may overlap") && all.text.contains("Seattle, WA") && all.text.contains("3 flights"))
        for secret in ["Diary", "Master", "Jewelry", "fragile", "valuable", "201", "Private", "Cottage", "Competitor",
                       "North Sample", "991085", "3433", "98102", "47.6", "contract", move.device.uuidString] {
            #expect(!all.text.contains(secret))
        }
        #expect(move.north.updates.isEmpty)
        move.firstCity = "One Private Avenue"
        #expect(!all.isCurrent(move.board))
        #expect(!EstimateRequest(move.board, include: [.cities]).text.contains("Avenue"))
    }

    @Test func confirmationRetainsFingerprintAndFlagsOnlyChangesInSharedDetails() throws {
        var move = Search()
        try move.add()
        move.piece(247)
        var needs = RequirementsDraft(move.board)
        needs.pickup.stairs = "1"
        try move.save(.requirements(needs))
        let draft = EstimateRequest(move.board, lead: move.north, include: [.access, .quantities])
        #expect(draft.text.contains("247 pieces"))
        var note = ContactReview(move.board, move.north, request: draft)
        #expect(throws: ProspectError.confirm) { try move.save(.prospect(.update(note))) }
        note.confirmed = true
        try move.save(.prospect(.update(note)))
        #expect(move.north.latest?.value.scopeMark == draft.mark && move.north.latest?.value.included == [.access, .quantities])
        let stored = String(decoding: try HomerJSON.encoder.encode(move.log.last), as: UTF8.self)
        #expect(!stored.contains("247 pieces") && !stored.contains("1 flight") && !stored.contains("written"))
        #expect(!move.north.requestChanged(on: move.board))
        var other = RequirementsDraft(move.board)
        other.selected = [.packing]
        try move.save(.requirements(other))
        #expect(!move.north.requestChanged(on: move.board))
        let second = EstimateRequest(move.board, lead: move.north, include: [.access, .services])
        var late = ContactReview(move.board, move.north, request: second)
        late.confirmed = true
        var revised = RequirementsDraft(move.board)
        revised.pickup.stairs = "2"
        try move.save(.requirements(revised))
        #expect(!second.isCurrent(move.board))
        #expect(throws: ProspectError.stale) { try move.save(.prospect(.update(late))) }
        #expect(move.north.requestChanged(on: move.board))
        #expect(move.board.prompts(now: at).contains { $0.detail.contains("request has changed") })
    }

    @Test func remindersUseOnlyReviewedDatesAndAnonymousCalendarTitles() throws {
        var move = Search()
        try move.add()
        try move.save(.book(.pickup, "Freight", checkDay.shifted(2), checkDay.shifted(2)))
        var edit = ContactReview(move.board, move.north)
        edit.confirmed = true
        edit.kind = .survey
        edit.surveyOn = checkDay.shifted(2)
        edit.followUpOn = checkDay
        #expect(throws: ProspectError.date) { try move.save(.prospect(.update(edit))) }
        edit.followUpOn = checkDay.shifted(4)
        try move.save(.prospect(.update(edit)))
        let calendar = MoveCalendar(board: move.board, today: checkDay)
        #expect(calendar.events.contains { $0.title == "Move · Mover survey" && $0.start == checkDay.shifted(2) })
        let file = String(decoding: calendar.export(now: at), as: UTF8.self)
        #expect(!file.contains("North") && !file.contains(move.north.id.uuidString) && !file.contains("991085"))
        let questions = move.north.contactQuestions(on: move.board, today: checkDay.shifted(5))
        #expect(questions.count == 2 && questions.contains { $0.contains("overdue") })
        var reply = ContactReview(move.board, move.north)
        reply.confirmed = true
        reply.kind = .declined
        try move.save(.prospect(.update(reply)))
        #expect(move.board.schedule(today: checkDay).allSatisfy { !$0.id.hasPrefix("lead-") })
        #expect(move.north.paused && move.north.updates.count == 2)
    }

    @Test func competingUpdatesRemainUntilExplicitlyReviewedAndLateChecksSurviveResolution() throws {
        var move = Search()
        try move.add()
        let common = move.board
        let stale = move.snapshot
        for kind in [MoverLeadUpdateKind.declined, .called] {
            var input = ContactReview(common, common.shortlist[0])
            input.kind = kind
            input.confirmed = true
            move.log.append(try common.record(.prospect(.update(input)), context: move.context()))
        }
        #expect(move.north.currentUpdates.count == 2 && move.north.latest == nil && !move.north.paused)
        #expect(throws: ProspectError.erased) { try move.save(.prospect(.erase(stale))) }
        var resolved = ContactReview(move.board, move.north)
        resolved.kind = .replied
        resolved.confirmed = true
        try move.save(.prospect(.update(resolved)))
        #expect(move.north.currentUpdates.count == 1 && move.north.latest?.value.previousIds.count == 2)
        var alarm = move.match()
        alarm.service = .restricted
        let otherDevice = try move.board.record(.prospect(.check(alarm)), context: move.context())
        var denied = move.match()
        denied.phone = .different
        try move.save(.prospect(.check(denied)))
        try move.save(.prospect(.check(move.match(closing: true))))
        #expect(move.summary.concerns.isEmpty)
        move.log.append(otherDevice)
        #expect(move.north.currentChecks.count == 2)
        #expect(move.summary.concerns.count == 1 && move.summary.concerns[0].contains("restriction"))
        try move.save(.prospect(.check(move.match(closing: true))))
        #expect(move.north.currentChecks.count == 1 && move.summary.personalReview == at)
    }

    @Test func estimateRequestBecomesStaleWhenALinkedOfficeDisputesTermsAndPrivateFindingsStayLocal() throws {
        var s = Search()
        try s.add()
        let paper = offer()
        let initial = try s.save(.offer(paper, kind: .estimate, baseline: nil, document: nil), linkedTo: s.snapshot)
        let draft = EstimateRequest(s.board, lead: s.north, include: [.cities])
        let general = EstimateRequest(s.board)
        let unrelated = try s.save(.offer(offer("Elsewhere", "MC 42"), kind: .estimate, baseline: nil, document: nil))
        try s.save(.check(unrelated, .discrepancy, name: nil, number: nil))
        #expect(draft.isCurrent(s.board) && s.board.outreachConcerns(s.north, now: at).isEmpty)
        let dispute = CompanyInquiry(authority: .carrierActive, phone: .different, callback: .denied)
        try s.save(.check(initial, .discrepancy, name: "Secret extra name", number: "90019", inquiry: dispute))
        #expect(!draft.isCurrent(s.board) && general.isCurrent(s.board))
        let alerts = s.board.outreachConcerns(s.north, now: at)
        #expect(alerts.count == 2 && alerts.allSatisfy { $0.contains("North Sample LLC") })
        #expect(s.north.nextAction(on: s.board, now: at).contains("payee"))
        let revised = EstimateRequest(s.board, lead: s.north, include: [.cities])
        #expect(revised.text == draft.text && revised.id == draft.id && revised.isCurrent(s.board))
        #expect(!revised.text.contains("90019") && !revised.text.contains("North Sample") && !revised.text.contains("Secret"))
        var sent = ContactReview(s.board, s.north, request: draft)
        sent.confirmed = true
        #expect(throws: ProspectError.stale) { try s.save(.prospect(.update(sent))) }
        var pause = ContactReview(s.board, s.north)
        pause.kind = .declined
        pause.confirmed = true
        try s.save(.prospect(.update(pause)))
        #expect(s.north.paused && s.north.nextAction(on: s.board, now: at).contains("payee"))
        pause = ContactReview(s.board, s.north)
        pause.kind = .reopen
        pause.confirmed = true
        try s.save(.prospect(.update(pause)))
        #expect(!s.north.paused && s.board.outreachConcerns(s.north, now: at) == alerts)
    }

    @Test func profileForkCannotBeHiddenByTimeOrUsedForLookupAndRootIsRequired() throws {
        var move = Search()
        try move.add()
        let root = move.north.id
        let common = move.board
        for name in ["One Sample Name", "Another Name"] {
            var input = MoverProfileReview(common, editing: common.shortlist[0])
            input.fields.name = name
            input.confirmed = true
            move.log.append(try common.record(.prospect(.record(input)), context: move.context()))
        }
        #expect(move.north.version == nil && move.north.currentProfiles.count == 2)
        #expect(throws: ProspectError.source) { try FederalQuery(move.board, move.north) }
        var choose = MoverProfileReview(move.board, editing: move.north)
        choose.fields = BusinessFields(move.north.currentProfiles[1].value.profile)
        choose.confirmed = true
        try move.save(.prospect(.record(choose)))
        #expect(move.north.currentProfiles.count == 1 && move.north.profile?.name == "Another Name")
        #expect(move.north.version?.value.previousIds.count == 2)
        #expect(throws: ProspectError.erased) { try move.save(.delete(root)) }
        let first = move.log.remove(at: 0)
        #expect(move.board.shortlist.isEmpty)
        move.log.append(first)
        move.log.append(first)
        #expect(move.board.shortlist.count == 1 && move.north.profiles.count == 4)
        try move.save(.prospect(.erase(move.snapshot)))
        #expect(move.board.shortlist.isEmpty && move.board.entries.isEmpty)
    }

    @Test func revisionsBrokersAndAliasesCannotInflateWrittenComparison() throws {
        var move = Search()
        try move.add()
        let entry = try move.save(.offer(offer(), kind: .estimate, baseline: nil, document: nil), linkedTo: move.snapshot)
        let second = try move.save(.offer(offer("Star Ferry", "MC 190817"), kind: .agreed, baseline: entry, document: nil))
        try move.save(.offer(offer("New trading name", "MC 1234"), kind: .agreed, baseline: second, document: nil))
        try move.save(.offer(offer("Star Ferry, Inc.", nil), kind: .estimate, baseline: nil, document: nil))
        try move.save(.offer(offer("Sample Agent", nil, role: .broker, carrier: "Star Ferry"), kind: .estimate, baseline: nil, document: nil))
        try move.save(.offer(offer("Sample Agent Two", nil, role: .broker, carrier: "North Sample"), kind: .estimate, baseline: nil, document: nil))
        #expect(move.north.offerIDs.count == 3)
        #expect(BidComparison(move.board).groups.count == 1)
        for bad in [offer("Verbal", nil, written: false), offer("Missing carrier", nil, role: .broker),
                    offer("Missing dollars", nil, cents: 0), offer("Open fields", nil, blank: true)] {
            try move.save(.offer(bad, kind: .estimate, baseline: nil, document: nil))
        }
        try move.save(.offer(offer("Unsigned proposal", nil), kind: .proposed, baseline: nil, document: nil))
        try move.save(.offer(offer("Third Sample", "USDOT 800818"), kind: .estimate, baseline: nil, document: nil))
        try move.save(.offer(offer("Fourth Sample", "USDOT 800819"), kind: .estimate, baseline: nil, document: nil))
        let groups = BidComparison(move.board)
        #expect(groups.groups.count == 3 && groups.repeated == 5 && groups.uncounted == 5)
    }

    @Test func establishedConcernsFollowRoleChangesAndRevisionsEvenWithIndependentOfferCheck() throws {
        var move = Search()
        try move.add()
        let seed = try #require(move.north.profile?.offerSeed(move.board.route))
        #expect(seed.identifier == "USDOT 991085" && seed.total == nil && !seed.written && !seed.surveyed)
        var bad = move.match()
        bad.phone = .different
        try move.save(.prospect(.check(bad)))
        let first = try move.save(.offer(offer(), kind: .estimate, baseline: nil, document: nil), linkedTo: move.snapshot)
        let changed = offer(role: .broker, carrier: "Other Carrier", cents: 110_000)
        let new = try move.save(.offer(changed, kind: .agreed, baseline: first, document: nil))
        try move.save(.check(new, .matched, name: changed.vendor, number: changed.identifier,
            inquiry: .init(authority: .brokerActive, phone: .same, callback: .confirmed)))
        let agreed = try #require(move.board.offers.last)
        let summary = HandoffCheck(board: move.board, offer: agreed, now: at)
        #expect(summary.concerns.contains { $0.contains("phone") })
        #expect(summary.concerns.contains { $0.contains("role changed") })
        #expect(summary.gaps.contains { $0.contains("Other Carrier") })
        #expect(OfferReview(board: move.board, offer: agreed, now: at).findings.contains { $0.contains("phone") })
        #expect(move.board.billingChain(for: new) == [new])
        try move.save(.delete(first))
        #expect(move.north.offerIDs == [new])
        #expect(HandoffCheck(board: move.board, offer: agreed, now: at).concerns.contains { $0.contains("phone") })
        try move.save(.prospect(.check(move.match(closing: true))))
        #expect(!HandoffCheck(board: move.board, offer: agreed, now: at).concerns.contains { $0.contains("phone") })
        #expect(HandoffCheck(board: move.board, offer: agreed, now: at).concerns.contains { $0.contains("role changed") })
    }

    @Test func laborRequestStaysSeparateAndLinksCanBeRemovedWithoutDestroyingTheOffer() throws {
        var move = Search()
        try move.add(.labor)
        let text = EstimateRequest(move.board, lead: move.north)
        #expect(text.labor && text.text.contains("without transportation"))
        #expect(throws: ProspectError.source) { try FederalQuery(move.board, move.north) }
        let first = try move.save(.offer(offer(), kind: .estimate, baseline: nil, document: nil))
        #expect(throws: ProspectError.source) { try move.save(.prospect(.link(move.snapshot, offerID: first))) }
        var edit = MoverProfileReview(move.board, editing: move.north)
        edit.confirmed = true
        edit.fields.role = .carrier
        try move.save(.prospect(.record(edit)))
        let link = try move.save(.prospect(.link(move.snapshot, offerID: first)))
        #expect(throws: ProspectError.linked) { try move.save(.prospect(.link(move.snapshot, offerID: first))) }
        try move.save(.delete(link))
        #expect(move.board.offers.count == 1 && move.north.links.isEmpty)
        try move.save(.prospect(.erase(move.snapshot)))
        #expect(move.board.shortlist.isEmpty && move.board.offers.count == 1)
    }
}

extension MoverShortlistTests {
    @Test func aProfileDifferenceLeadsToTheRecordAndIsNotACall() throws {
        var s = Search()
        try s.add()
        let id = try s.save(
            .offer(offer("Other Sample Company", "USDOT 32852"), kind: .estimate, baseline: nil, document: nil),
            linkedTo: s.snapshot)
        let b = s.board
        let alert = try #require(b.prompts(now: at).compactMap(\.companyAlert).first)
        let evidence = try #require(alert.evidence(in: b, now: at))
        #expect(alert.offerID == id && alert.subject == nil && alert.checkID == nil)
        #expect(evidence.record == nil && evidence.companies.map(\.id) == [s.north.id])
        #expect(alert.action(in: b) == "Compare shortlist · Offer #1")
        try s.save(.prospect(.check(s.match())))
        #expect(alert.evidence(in: s.board, now: at) == nil)
        let revised = try #require(s.board.prompts(now: at).compactMap(\.companyAlert).first)
        #expect(revised != alert && revised.detail == alert.detail)
        try s.save(.prospect(.erase(s.snapshot)))
        #expect(revised.evidence(in: s.board, now: at) == nil)
        #expect(s.board.offers.first?.id == id)
    }
}
