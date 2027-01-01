import Foundation
import HomerContracts
import HomerDomain
import Testing

@Suite struct SeattleCompanyTests {
    private struct Desk {
        let device = UUID()
        let generator = HLCGenerator()
        let move = MoveProjection(id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
                                  dateWindow: nil, captureIntent: nil)
        var events: [EventEnvelope] = []
        var last = "WA"
        var board: MoveBoard {
            let homes = [(move.originHomeId, "WA"), (move.destinationHomeId, last)].map {
                HomeProjection(id: $0.0, householdId: move.householdId,
                    address: Address(line1: "", line2: nil, city: "", region: $0.1, postalCode: "", country: "US",
                                     latitude: nil, longitude: nil), kind: nil)
            }
            return MoveBoard(move: move, homes: homes, events: events.reversed())
        }
        func record(_ action: MoveAction) throws -> EventEnvelope {
            try board.record(action, context: .init(deviceId: device, hlcGenerator: generator))
        }
        @discardableResult mutating func add(_ action: MoveAction) throws -> UUID {
            let envelope = try record(action)
            events.append(envelope)
            return envelope.streamId
        }
        mutating func open(role: VendorRole = .carrier, actual: String? = nil) throws -> Offer {
            let terms = MoveTerms(vendor: "Fictional Harbor", role: role, carrier: actual,
                identifier: last == "WA" ? "HG000001" : (role == .broker ? "MC 10101" : "USDOT 14008"),
                quoteType: .binding, total: .init(amountCents: 168000, currency: "USD"),
                deposit: .init(amountCents: 0, currency: "USD"), pickup: nil, delivery: nil, valuation: .fullValue,
                cancellationOn: nil, terms: "Refundable", written: true, surveyed: true, cashOnly: false, blankFields: false)
            try add(.offer(terms, kind: .estimate, baseline: nil, document: nil))
            return try #require(board.offers.last)
        }
    }

    @Test func companyIdentityAndRegistrationAreNeverPhoneNotepads() throws {
        var desk = Desk()
        let offer = try desk.open()
        let phone = "+1 (206) 555–0140"
        for action: MoveAction in [
            .check(offer.id, .discrepancy, name: "Crew", number: phone),
            .check(offer.id, .discrepancy, name: "Crew sample@example.org", number: "HG00312"),
            .reservation(.init(vendor: "Crew " + phone, kind: .labor, equipment: nil, fromCity: nil,
                 toCity: nil, startWindow: nil, endWindow: nil, coverage: nil, hours: nil, workers: nil, total: nil),
                 supersedes: nil, document: nil)
        ] {
            #expect(throws: MoveInputError.businessOnly) { try desk.record(action) }
        }
        for fields in [("Sample " + phone, nil as String?, nil as String?), ("Sample", phone, nil), ("Sample", nil, phone)] {
            let terms = MoveTerms(vendor: fields.0, role: .carrier, carrier: fields.1, identifier: fields.2,
                quoteType: .binding, total: nil, deposit: nil, pickup: nil, delivery: nil, valuation: .fullValue,
                cancellationOn: nil, terms: nil, written: true, surveyed: true, cashOnly: false, blankFields: false)
            #expect(throws: MoveInputError.businessOnly) {
                try desk.record(.offer(terms, kind: .estimate, baseline: nil, document: nil))
            }
        }
        try desk.add(.check(offer.id, .discrepancy, name: "Fictional", number: "HG123456789012"))
        #expect(desk.events.count == 2)
    }

    @Test func onlyCompleteUSOrCanadaNumbersCompare() {
        for value in ["(206) 555-0128", "1 206 555 0128", "+1 (206) 555.0128"] {
            #expect(CompanyInquiry.comparePhone(value, "2065550128") == .same)
        }
        for value in ["1234", "+44 20 7654 4321", "+2065550128", "2065550128 ext 4", "2065550128\u{2067}", "2065550128\u{0000}"] {
            #expect(CompanyInquiry.comparePhone(value, "2065550128") == .unknown)
        }
        #expect(CompanyInquiry.comparePhone("2065550129", "+1 206 555 0128") == .different)
    }

    @Test func nameAndNumberCannotOverrideAnIndependentConflict() throws {
        var desk = Desk()
        let offer = try desk.open()
        var seen = Set<String>()
        for inquiry in [
            CompanyInquiry(authority: .carrierActive, phone: .different, callback: .confirmed),
            CompanyInquiry(authority: .restricted, phone: .same, callback: .confirmed),
            CompanyInquiry(authority: .carrierActive, phone: .same, callback: .denied),
            CompanyInquiry(authority: .brokerActive, phone: .same, callback: .confirmed)
        ] {
            #expect(throws: MoveInputError.registration) {
                try desk.record(.check(offer.id, .matched, name: "Fictional Harbor", number: "HG000001", inquiry: inquiry))
            }
            try desk.add(.check(offer.id, .discrepancy, name: "Fictional Harbor", number: "HG000001", inquiry: inquiry))
            let check = HandoffCheck(board: desk.board, offer: offer, now: Date())
            seen.formUnion(inquiry.concerns(role: .carrier).map { "Fictional Harbor · " + $0 })
            #expect(check.concerns.count == seen.count && Set(check.concerns) == seen)
            #expect(check.firstAction.contains("Fictional Harbor"))
            let review = OfferReview(board: desk.board, offer: offer, now: Date())
            #expect(review.findings.first == check.firstAction)
            #expect(review.questions.contains("authorized to collect"))
            #expect(desk.board.activity.first?.detail?.contains(inquiry.summary) == true)
        }
    }

    @Test func independenceRecheckAndABlankPhoneAreDistinct() throws {
        var desk = Desk()
        let offer = try desk.open()
        let partial = CompanyInquiry(authority: .unclear, phone: .unknown, callback: .unanswered)
        let first = InquirySnapshot(board: desk.board, id: offer.id, subject: .company)
        let incomplete = MoveAction.check(offer.id, .matched, name: "Fictional Harbor", number: "HG000001", inquiry: partial, snapshot: first)
        try desk.add(incomplete)
        #expect(throws: MoveInputError.reference) { try desk.record(incomplete) }
        let check = HandoffCheck(board: desk.board, offer: offer, now: Date())
        #expect(check.gaps.count == 3 && check.concerns.isEmpty)
        let inquiry = CompanyInquiry(authority: .carrierActive, phone: CompanyInquiry.comparePhone("+12065550128", "2065550128"), callback: .confirmed)
        let snapshot = InquirySnapshot(board: desk.board, id: offer.id, subject: .company)
        let full = MoveAction.check(offer.id, .matched, name: "Fictional Harbor", number: "HG000001", inquiry: inquiry, snapshot: snapshot)
        desk.last = "OR"
        #expect(throws: MoveInputError.reference) { try desk.record(full) }
        desk.last = "WA"
        try desk.add(full)
        let encoded = try JSONEncoder().encode(desk.events.last)
        #expect(!String(decoding: encoded, as: UTF8.self).contains("2065550128"))
        #expect(HandoffCheck(board: desk.board, offer: offer, now: Date()).gaps.isEmpty)
        #expect(HandoffCheck(board: desk.board, offer: offer, now: Date().addingTimeInterval(31 * 86400)).firstAction.contains("Recheck"))
        #expect(HandoffCheck(board: desk.board, offer: offer, now: Date()).firstAction.contains("payee again"))
        desk.last = "OR"
        #expect(HandoffCheck(board: desk.board, offer: offer, now: Date()).firstAction.contains("Recheck"))
    }

    @Test func olderAndImportedRecordsDoNotResolveTheOfficeCheck() throws {
        var desk = Desk()
        let offer = try desk.open()
        try desk.add(.check(offer.id, .matched, name: "Fictional Harbor", number: "HG000001"))
        let original = try #require(desk.board.checks[offer.id])
        let legacy = try JSONEncoder().encode(original.value)
        var dict = try #require(JSONSerialization.jsonObject(with: legacy) as? [String: Any])
        dict.removeValue(forKey: "inquiry")
        let old = try JSONDecoder().decode(MoverCheckRecorded.self, from: JSONSerialization.data(withJSONObject: dict))
        #expect(old.inquiry == nil)
        #expect(HandoffCheck(board: desk.board, offer: offer, now: Date()).firstAction.contains("office"))
    }

    @Test func contactsDoNotTransferBetweenArrangerAndCarrier() throws {
        var desk = Desk()
        desk.last = "OR"
        let offer = try desk.open(role: .broker, actual: "Fictional Valley")
        let broker = CompanyInquiry(authority: .brokerActive, phone: .same, callback: .confirmed)
        try desk.add(.check(offer.id, .matched, name: "Fictional Harbor", number: "MC 10101", inquiry: broker))
        #expect(HandoffCheck(board: desk.board, offer: offer, now: Date()).firstAction.contains("Fictional Valley"))
        let denial = CompanyInquiry(authority: .carrierActive, phone: .same, callback: .denied)
        try desk.add(.check(offer.id, .discrepancy, name: "Fictional Valley", number: "USDOT 1234567", subject: .carrier, inquiry: denial))
        let check = HandoffCheck(board: desk.board, offer: offer, now: Date())
        #expect(check.parties.count == 2)
        #expect(check.firstAction.contains("Fictional Valley") && check.firstAction.contains("payee"))
        #expect(check.parties[0].concerns.isEmpty && check.parties[0].gaps.isEmpty)
        #expect(offer.value.terms.callScript(for: .carrier).contains("Fictional Valley"))
    }

    @Test func onlyACompleteAndExplicitReviewCanCloseExactlyTheConcernsSeenOnThisOffer() throws {
        var desk = Desk()
        let offer = try desk.open()
        let denial = CompanyInquiry(authority: .carrierActive, phone: .same, callback: .denied)
        let deniedID = try desk.add(.check(offer.id, .discrepancy, name: nil, number: nil, inquiry: denial))
        func status(_ desk: Desk) -> HandoffCheck {
            HandoffCheck(board: desk.board, offer: offer, now: Date())
        }
        func action(_ desk: Desk, inquiry: CompanyInquiry?, resolve: Bool, freeze: Bool = true) -> MoveAction {
            .check(offer.id, .matched, name: "Fictional Harbor", number: "HG000001", inquiry: inquiry,
                   snapshot: freeze ? .init(board: desk.board, id: offer.id, subject: .company) : nil, resolve: resolve)
        }
        let complete = CompanyInquiry(authority: .carrierActive, phone: .same, callback: .confirmed)
        for incomplete: CompanyInquiry? in [
            nil, .init(authority: .carrierActive, phone: .same, callback: .unanswered),
            .init(authority: .unclear, phone: .same, callback: .confirmed),
            .init(authority: .carrierActive, phone: .unknown, callback: .confirmed)
        ] {
            #expect(throws: MoveInputError.resolution) { try desk.record(action(desk, inquiry: incomplete, resolve: true)) }
            try desk.add(action(desk, inquiry: incomplete, resolve: false))
            #expect(status(desk).firstAction.contains("payee"))
        }
        #expect(throws: MoveInputError.resolution) { try desk.record(action(desk, inquiry: complete, resolve: true, freeze: false)) }
        try desk.add(action(desk, inquiry: complete, resolve: false))
        #expect(status(desk).firstAction.contains("payee"))
        let other = try desk.record(.check(offer.id, .discrepancy, name: nil, number: nil,
                                            inquiry: .init(authority: .restricted, phone: .same, callback: .confirmed)))
        let stale = action(desk, inquiry: complete, resolve: true)
        var second = desk
        second.events.append(other)
        #expect(throws: MoveInputError.reference) { try second.record(stale) }
        let fix = try desk.add(stale)
        let review = try #require(desk.board.checks[offer.id])
        #expect(review.value.resolvedCheckIds == [deniedID])
        #expect(status(desk).concerns.isEmpty && status(desk).gaps.isEmpty)
        #expect(desk.board.activity.first?.detail?.contains("resolved · 1") == true)
        desk.last = "OR"
        #expect(status(desk).firstAction.contains("payee"))
        desk.last = "WA"
        desk.events.append(other)
        #expect(status(desk).concerns.count == 1 && status(desk).firstAction.contains("restricted"))
        try desk.add(.delete(fix))
        #expect(status(desk).concerns.count == 2)
        try desk.add(action(desk, inquiry: complete, resolve: true))
        #expect(Set(desk.board.checks[offer.id]?.value.resolvedCheckIds ?? []) == Set([deniedID, other.streamId]))
        #expect(status(desk).concerns.isEmpty)
    }

    @Test func changingCarriersOrReplacingAnEstimateCannotClearASeparateOfficeDenial() throws {
        var desk = Desk()
        desk.last = "OR"
        let first = try desk.open(role: .broker, actual: "Fictional Valley")
        let denial = CompanyInquiry(authority: .carrierActive, phone: .same, callback: .denied)
        try desk.add(.check(first.id, .discrepancy, name: nil, number: nil, subject: .carrier, inquiry: denial))
        let replacement = try desk.open(role: .carrier, actual: nil)
        try desk.add(.offer(replacement.value.terms, kind: .agreed, baseline: first.id, document: nil))
        let last = try #require(desk.board.offers.last)
        let full = CompanyInquiry(authority: .carrierActive, phone: .same, callback: .confirmed)
        try desk.add(.check(last.id, .matched, name: "Fictional Harbor", number: "USDOT 14008", inquiry: full))
        let unrelated = HandoffCheck(board: desk.board, offer: replacement, now: Date())
        #expect(unrelated.concerns.isEmpty && !unrelated.gaps.isEmpty)
        let flagged = HandoffCheck(board: desk.board, offer: last, now: Date())
        #expect(flagged.firstAction.contains("Earlier offer · Fictional Valley"))
        #expect(flagged.concerns.count == 1)
        let wrong = InquirySnapshot(board: desk.board, id: last.id, subject: .company)
        #expect(throws: MoveInputError.resolution) {
            try desk.record(.check(last.id, .matched, name: "Fictional Harbor", number: "USDOT 14008",
                                   inquiry: full, snapshot: wrong, resolve: true))
        }
        let correct = InquirySnapshot(board: desk.board, id: first.id, subject: .carrier)
        try desk.add(.check(first.id, .matched, name: "Fictional Valley", number: "USDOT 876543",
                            subject: .carrier, inquiry: full, snapshot: correct, resolve: true, carrierPaper: "US DOT #876543"))
        #expect(HandoffCheck(board: desk.board, offer: last, now: Date()).concerns.isEmpty)
        #expect(HandoffCheck(board: desk.board, offer: first, now: Date()).firstAction.contains("Fictional Harbor"))
    }

    @Test func sameNameCarrierNoteStillRequiresItsOwnReview() throws {
        var desk = Desk()
        let offer = try desk.open(actual: "Fictional Harbor")
        #expect(!desk.board.reviewsCarrier(offer))
        try desk.add(.check(offer.id, .discrepancy, name: nil, number: nil, subject: .carrier,
                            inquiry: .init(authority: .carrierActive, phone: .same, callback: .denied)))
        let complete = CompanyInquiry(authority: .carrierActive, phone: .same, callback: .confirmed)
        try desk.add(.check(offer.id, .matched, name: "Fictional Harbor", number: "HG000001", inquiry: complete))
        #expect(desk.board.reviewsCarrier(offer))
        #expect(HandoffCheck(board: desk.board, offer: offer, now: Date()).firstAction.contains("payee"))
        let carrier = InquirySnapshot(board: desk.board, id: offer.id, subject: .carrier)
        try desk.add(.check(offer.id, .matched, name: "Fictional Harbor", number: "HG000001", subject: .carrier,
                            inquiry: complete, snapshot: carrier, resolve: true))
        let final = HandoffCheck(board: desk.board, offer: offer, now: Date())
        #expect(final.gaps.isEmpty && final.concerns.isEmpty)
    }

    @Test func theHouseholdGoodsRowMattersEvenWithAnActiveCompanyHeader() throws {
        let text = "207  | Household Goods Carriers  | Canceled  |  | HG000001  | Permanent"
        let row = try #require(WashingtonPermitRow(text))
        #expect(row.permit == "HG000001" && row.status == "Canceled")
        #expect(!row.temporary && row.authority == .restricted)
        let other = try #require(WashingtonPermitRow("207\tHousehold Goods Carriers\tActive\t1122334\tTHG000011\tTemporary"))
        #expect(other.temporary && other.authority == .carrierActive)
        for invalid in ["UTC Company Details · Active", "Household Goods Carriers  | [Active]",
                        text + "\n" + text, text + " extra", text.replacingOccurrences(of: "Canceled", with: "Active?"),
                        text.replacingOccurrences(of: "Household Goods Carriers", with: "Motor Freight Carrier"),
                        text.replacingOccurrences(of: "HG000001", with: "USDOT000001")] {
            #expect(WashingtonPermitRow(invalid) == nil)
        }
        #expect(MoveRoute.washington.registry?.path == "/companies")
        #expect(MoveRoute.washington.registry?.query?.contains("exposed_select_industry=568") == true)
    }
}

extension SeattleCompanyTests {
    @Test func disputedOfficeRemainsVisibleThroughHandoffWithASubstitute() throws {
        var desk = Desk()
        desk.last = "OR"
        let first = try desk.open(role: .broker, actual: "Fictional Valley")
        try desk.add(
            .check(
                first.id, .discrepancy, name: nil, number: nil, subject: .carrier,
                inquiry: .init(authority: .carrierActive, phone: .same, callback: .denied)))
        let second = try desk.open()
        let chosen = try desk.add(.offer(second.value.terms, kind: .agreed, baseline: first.id, document: nil))
        try desk.add(.plan(.professional, .household, .timing, offer: chosen))
        try desk.add(
            .check(
                chosen, .discrepancy, name: nil, number: nil,
                inquiry: .init(authority: .carrierActive, phone: .different, callback: .confirmed)))
        try desk.add(.money(.extraRequested, .init(amountCents: 23599, currency: "USD"), reason: "At the door"))
        let now = Date()
        for stage in MoveStageChangedStage.allKnown {
            try desk.add(.stage(stage))
            let board = desk.board
            let prompt = board.nextStep(today: .civil(now))
            let related = board.prompts(now: now, primary: prompt)
            #expect(related.count <= 3)
            let office = related.filter { $0.detail.contains("Fictional Valley") && $0.detail.contains("payee") }
            if stage == .closed {
                #expect(office.isEmpty && prompt.destination == .household)
            } else {
                #expect(office.count == 1, "Stage \(stage.rawValue)")
                #expect(prompt.destination == (stage == .planning ? .money : .truck))
            }
        }
        let board = desk.board
        let handoff = HandoffCheck(board: board, offer: try #require(board.selected), now: now)
        #expect(handoff.firstAction.contains("Fictional Valley"))
        #expect(PaymentContext(board, now: now).reminder?.contains("payee") == true)
    }
}

extension SeattleCompanyTests {
    @Test func theOriginalCallHasItsOwnIdentityEvenAfterANewMatchOrCarrierChange() throws {
        let now = Date()
        var desk = Desk()
        desk.last = "OR"
        let first = try desk.open(role: .broker, actual: "Fictional Ferry")
        let deny = CompanyInquiry(authority: .carrierActive, phone: .same, callback: .denied)
        let originalID = try desk.add(
            .check(
                first.id, .discrepancy, name: "Fictional Ferry", number: "USDOT 40001", subject: .carrier, inquiry: deny
            ))
        let match = CompanyInquiry(authority: .carrierActive, phone: .same, callback: .confirmed)
        let newer = try desk.add(
            .check(
                first.id, .matched, name: "Fictional Ferry", number: "USDOT 40001", subject: .carrier, inquiry: match,
                carrierPaper: "USDOT 40001"))
        let sameName = try desk.open(role: .broker, actual: "Fictional Ferry")
        let replacement = try desk.open()
        let draft = try desk.add(.offer(replacement.value.terms, kind: .proposed, baseline: first.id, document: nil))
        let active = try desk.add(.offer(replacement.value.terms, kind: .agreed, baseline: draft, document: nil))
        try desk.add(.plan(.professional, .household, .cost, offer: active))
        let phone = CompanyInquiry(authority: .carrierActive, phone: .different, callback: .confirmed)
        try desk.add(.check(active, .discrepancy, name: nil, number: nil, inquiry: phone))
        try desk.add(.stage(.delivery))
        func top(_ b: MoveBoard) -> CompanyAlert? {
            b.prompts(now: now).first?.companyAlert
        }
        let b = desk.board
        let alert = try #require(top(b))
        let evidence = try #require(alert.evidence(in: b, now: now))
        #expect(alert.earlier && alert.contextID == active && alert.offerID == first.id)
        #expect(alert.subject == .carrier && alert.checkID == originalID)
        #expect(alert.action(in: b) == "Review carrier check · Offer #1")
        #expect(alert.contextLabel(in: b) == "From offer #5")
        #expect(alert == PaymentContext(b, now: now).alert)
        #expect(evidence.offer.id == first.id && evidence.context.id == active)
        #expect(evidence.record?.value.inquiry == deny)
        #expect(evidence.record?.id == originalID && b.carrierChecks[first.id]?.id == newer)
        #expect(evidence.registry == "FMCSA" && evidence.companies.isEmpty)
        #expect(HandoffCheck(board: b, offer: sameName, now: now).alerts.isEmpty)
        let revised = OfferReview(board: b, offer: try #require(b.selected), now: now)
        #expect(revised.alert == alert)
        #expect(!revised.questions.contains("Fictional Ferry") && !revised.questions.contains("40001"))
        var missing = desk
        missing.events.removeAll { $0.streamId == originalID }
        #expect(alert.evidence(in: missing.board, now: now) == nil)
        #expect(top(missing.board)?.subject == .company)
        missing = desk
        missing.events.removeAll { $0.streamId == draft }
        #expect(alert.evidence(in: missing.board, now: now) == nil)
        let moved = MoveProjection(
            id: b.move.id, householdId: UUID(), originHomeId: b.move.originHomeId,
            destinationHomeId: b.move.destinationHomeId, dateWindow: nil, captureIntent: nil)
        #expect(alert.evidence(in: MoveBoard(move: moved, events: desk.events), now: now) == nil)
        let snapshot = InquirySnapshot(board: b, id: first.id, subject: .carrier)
        try desk.add(
            .check(
                first.id, .matched, name: "Fictional Ferry", number: "USDOT 40001", subject: .carrier, inquiry: match,
                snapshot: snapshot, resolve: true, carrierPaper: "US DOT 40001"))
        let next = desk.board
        #expect(alert.evidence(in: next, now: now) == nil)
        #expect(top(next)?.offerID == active && top(next)?.detail.contains("phone") == true)
        #expect(next.selected?.id == active && next.offers.count == 5)
    }

    @Test func releaseAndPaymentStaySeparateAndNoOtherCompanyBorrowsTheConcern() throws {
        let now = Date()
        var desk = Desk()
        let offer = try desk.open(actual: "Fictional Harbor")
        try desk.add(.plan(.professional, .household, .cost, offer: offer.id))
        #expect(desk.board.prompts(now: now).allSatisfy { $0.companyAlert == nil })
        try desk.add(
            .check(
                offer.id, .discrepancy, name: nil, number: nil, subject: .carrier,
                inquiry: .init(authority: .restricted, phone: .same, callback: .unanswered)))
        try desk.add(
            .check(
                offer.id, .discrepancy, name: nil, number: nil,
                inquiry: .init(authority: .carrierActive, phone: .different, callback: .confirmed)))
        let initial = desk.board
        let concern = try #require(initial.prompts(now: now).first?.companyAlert)
        #expect(concern.subject == .carrier && concern.detail.contains("restricted") && !concern.earlier)
        #expect(concern.evidence(in: initial, now: now)?.registry == "Washington UTC")
        try desk.add(.money(.payment, .init(amountCents: 1800, currency: "USD"), reason: "First payment"))
        try desk.add(.money(.extraRequested, .init(amountCents: 23599, currency: "USD"), reason: "Extra requested"))
        try desk.add(
            .release(
                .init(
                    kind: .bothRefused, company: nil, basis: .unknown, demanded: nil, offered: nil, paid: nil, note: nil
                )))
        try desk.add(.stage(.delivery))
        let b = desk.board
        let focus = b.nextStep(today: .civil(now))
        let prompts = b.prompts(now: now, primary: focus)
        #expect(focus.destination == .issues)
        #expect(prompts.map(\.destination) == [.truck, .movers, .issues])
        #expect(prompts.compactMap(\.companyAlert) == [concern])
        #expect(MoveBalance(b).paidCents == 1800 && MoveBalance(b).requestedCents == 23599)
        try desk.add(.plan(.rental, .household, .cost, offer: nil))
        #expect(desk.board.prompts(now: now).allSatisfy { $0.companyAlert == nil })
        #expect(concern.evidence(in: desk.board, now: now) != nil)
        #expect(PaymentContext(desk.board, now: now).alert == nil)
    }
}

extension SeattleCompanyTests {
    @Test func strayNumbersAndOneSidedCarrierLookupsCannotEraseAnOfficeDenial() throws {
        var desk = Desk()
        let offer = try desk.open(role: .broker, actual: "Sample carrier")
        try desk.add(
            .check(
                offer.id, .discrepancy, name: "Sample carrier", number: "HG12345", subject: .carrier,
                inquiry: .init(authority: .carrierActive, phone: .same, callback: .denied)))
        let snapshot = InquirySnapshot(board: desk.board, id: offer.id, subject: .carrier)
        for registration in ["HG000001", "UTC 42", "1", "A-4", "HG00000", "USDOT 1234567", "HG12345"] {
            for resolve in [true, false] {
                #expect(throws: MoveInputError.registration) {
                    try desk.record(
                        .check(
                            offer.id, .matched, name: "Sample carrier", number: registration,
                            subject: .carrier,
                            inquiry: .init(authority: .carrierActive, phone: .same, callback: .confirmed),
                            snapshot: snapshot, resolve: resolve))
                }
            }
        }
        #expect(HandoffCheck(board: desk.board, offer: offer, now: Date()).firstAction.contains("payee"))
    }
}

extension SeattleCompanyTests {
    @Test func comparisonIsRequiredAtCommitAndAgainWhenTheLogIsReplayed() throws {
        var desk = Desk()
        let offer = try desk.open(role: .broker, actual: "Sample carrier")
        let denied = try desk.add(
            .check(
                offer.id, .discrepancy, name: "Sample carrier", number: "HG12345", subject: .carrier,
                inquiry: .init(authority: .carrierActive, phone: .same, callback: .denied)))
        let original = desk
        var form = CompanyCheckDraft(desk.board, offer: offer, subject: .carrier)
        #expect(form.separate && form.carrierPaper.isEmpty && form.number.isEmpty)
        form.name = "Sample carrier"
        form.number = "HG12345"
        form.result = .matched
        #expect(form.guidance?.contains("paperwork") == true && form.blocker != nil)
        form.carrierPaper = "HG-12345"
        #expect(form.result == .unresolved)
        form.authority = .carrierActive
        form.result = .matched
        form.officialPhone = "(206) 555-0110"
        form.offeredPhone = "2065550110"
        form.callback = .confirmed
        #expect(form.blocker == nil)
        var alone = desk
        try alone.add(form.action())
        #expect(HandoffCheck(board: alone.board, offer: offer, now: Date()).alerts.first?.checkID == denied)
        form.resolve = true
        #expect(form.blocker == nil)
        let action = try form.action()
        #expect(throws: MoveInputError.reference) { try alone.record(action) }
        let corrected = try desk.add(action)
        let record = try #require(desk.board.carrierChecks[offer.id])
        #expect(record.value.carrierNumberMatched == true)
        #expect(record.value.resolvedCheckIds == [denied])
        #expect(CompanyReview(board: desk.board, offer: offer, subject: .carrier, now: Date()).gaps.isEmpty)
        #expect(HandoffCheck(board: desk.board, offer: offer, now: Date()).alerts.isEmpty)
        #expect(desk.board.activity.first?.detail?.contains("resolved · 1") == true)
        let bytes = try JSONEncoder().encode(desk.events.last)
        let text = String(decoding: bytes, as: UTF8.self)
        for privateEntry in ["HG-12345", "2065550110", "555-0110", "carrierPaper"] {
            #expect(!text.contains(privateEntry))
        }
        for error in ["noEvidence", "disagreed", "account", "repeated", "otherRoute", "phone", "spelling"] {
            var root = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            var event = try #require(root["event"] as? [String: Any])
            switch error {
            case "noEvidence": event.removeValue(forKey: "carrierNumberMatched")
            case "disagreed": event["carrierNumberMatched"] = false
            case "account": event["registration"] = "UTC 42"
            case "repeated": event["registration"] = "HG-000001"
            case "otherRoute": event["source"] = "fmcsa"
            case "phone":
                var inquiry = try #require(event["inquiry"] as? [String: Any])
                inquiry["phone"] = "unknown"
                event["inquiry"] = inquiry
            default: event["registeredName"] = "Samplecarrier"
            }
            root["event"] = event
            let entry = try JSONDecoder().decode(EventEnvelope.self, from: JSONSerialization.data(withJSONObject: root))
            var copy = original
            copy.events.append(entry)
            let projected = copy.board
            let review = HandoffCheck(board: projected, offer: offer, now: Date())
            #expect(review.alerts.first?.checkID == denied, "\(error)")
            #expect(projected.carrierChecks[offer.id]?.id == corrected)
            #expect(projected.activity.first?.detail?.contains("resolved · 1") == false)
            #expect(projected.activity.first?.detail?.contains("Review the earlier checks again") == true)
        }
        try desk.add(.delete(corrected))
        #expect(HandoffCheck(board: desk.board, offer: offer, now: Date()).alerts.first?.checkID == denied)
    }
    @Test func editingEitherSourceRequiresFreshAnswersAndPreservesBadNews() throws {
        var desk = Desk()
        let offer = try desk.open(role: .broker, actual: "Sample carrier")
        try desk.add(.check(offer.id, .discrepancy, name: nil, number: nil, subject: .carrier))
        var form = CompanyCheckDraft(desk.board, offer: offer, subject: .carrier)
        form.name = "Sample carrier"
        form.number = "HG12345"
        form.carrierPaper = "HG12345"
        form.authority = .carrierActive
        form.result = .matched
        form.offeredPhone = "2065550110"
        form.officialPhone = "2065550110"
        form.callback = .confirmed
        form.resolve = true
        #expect(form.blocker == nil)
        for field in [\CompanyCheckDraft.name, \.number, \.carrierPaper, \.rawRow] {
            var copy = form
            let original = copy[keyPath: field]
            copy[keyPath: field] = original + "X"
            copy[keyPath: field] = original
            #expect(copy.callback == .unanswered && copy.authority == .unclear)
            #expect(copy.result == .unresolved && !copy.resolve)
        }
        for field in [\CompanyCheckDraft.offeredPhone, \.officialPhone] {
            var copy = form
            copy[keyPath: field] = "(000) 000-0000"
            #expect(copy.incompletePhone && copy.callback == .unanswered && !copy.resolve)
            #expect(throws: MoveInputError.registration) { try copy.action() }
        }
        for number in ["HG000001", "HG-000001", "HG0001", "A-4", "UTC 42", "USDOT 42", "HG00000"] {
            #expect(throws: MoveInputError.registration) {
                try desk.record(
                    .check(
                        offer.id, .matched, name: "Sample carrier", number: number, subject: .carrier,
                        inquiry: form.inquiry, snapshot: form.snapshot, resolve: true, carrierPaper: number))
            }
        }
        form.callback = .denied
        form.authority = .restricted
        form.result = .discrepancy
        form.carrierPaper = "HG12346"
        form.offeredPhone = "2065550111"
        #expect(
            !form.resolve && form.callback == .denied && form.authority == .restricted && form.result == .discrepancy)
        #expect(form.concerns.count == 4 && form.blocker == nil)
        let id = try desk.add(form.action())
        let history = HandoffCheck(board: desk.board, offer: offer, now: Date())
        #expect(history.alerts.filter { $0.checkID == id }.count == 4 && history.firstAction.contains("payee"))
        #expect(desk.board.carrierChecks[offer.id]?.value.carrierNumberMatched == false)
        let data = try JSONEncoder().encode(desk.events)
        #expect(!String(decoding: data, as: UTF8.self).contains("HG12346"))
    }
    @Test func aCopiedLineCanOnlyHelpWithTranscription() throws {
        var desk = Desk()
        let offer = try desk.open()
        var form = CompanyCheckDraft(desk.board, offer: offer, subject: .company)
        let line = "207 | Household Goods Carriers | Active | 123456 | HG000001 | Permanent"
        form.rawRow = line
        #expect(form.blocker != nil && form.permitConflict == nil)
        form.usePermit()
        #expect(form.rawRow.isEmpty && form.number == "HG000001")
        #expect(form.authority == .unclear && form.result == .unresolved && form.callback == .unanswered)
        form.rawRow = line.replacingOccurrences(of: "HG000001", with: "HG000002")
        #expect(form.permitConflict != nil)
        form.usePermit()
        #expect(form.number == "HG000001")
        form.rawRow = line.replacingOccurrences(of: "Active", with: "Canceled")
        form.usePermit()
        #expect(form.authority == .restricted)
        form.rawRow = line
        #expect(form.permitConflict != nil)
        form.usePermit()
        #expect(form.authority == .restricted && form.blocker != nil)
        form.rawRow = ""
        let receipt = try desk.add(form.action())
        #expect(HandoffCheck(board: desk.board, offer: offer, now: Date()).alerts.first?.checkID == receipt)
    }
}

extension SeattleCompanyTests {
    @Test func mixedRowsNeverSupplyAnOfferCheckOrTheCarriersPaperwork() throws {
        let examples = try VectorFixtures.decode(PermitReviewTests.Examples.self, fromVector: "utc-permits.json")
        let text = try examples.sample("prefix")
        var desk = Desk()
        let offer = try desk.open(role: .broker, actual: "Fictional Lake")
        var carrier = CompanyCheckDraft(desk.board, offer: offer, subject: .carrier)
        var seller = CompanyCheckDraft(desk.board, offer: offer, subject: .company)
        #expect(seller.writtenNumber == "HG000001")
        #expect(carrier.writtenNumber.isEmpty)
        seller.pasteListing(text)
        #expect(seller.listing?.multiple?.compare(with: seller.writtenNumber).note == .severalAbsent)
        carrier.name = "Manual"
        carrier.officialPhone = "206-555-0131"
        carrier.authority = .carrierActive
        carrier.callback = .confirmed
        carrier.result = .matched
        carrier.resolve = true
        let accepted = carrier.pasteListing(text)
        let pending = try #require(carrier.listing)
        let review = try #require(pending.multiple)
        #expect(accepted && carrier.blocker != nil && !carrier.includeListedPhone)
        #expect(carrier.authority == .unclear && carrier.callback == .unanswered)
        #expect(carrier.result == .unresolved && !carrier.resolve)
        #expect(review.compare(with: carrier.writtenNumber).note == .severalPaper)
        carrier.carrierPaper = "CC000719"
        #expect(review.compare(with: carrier.writtenNumber).note == .severalRestricted)
        #expect(carrier.listedReview?.count == 0 && carrier.listedReview?.stop == .unreadable)
        carrier.carrierPaper = "HG000719"
        #expect(review.compare(with: carrier.writtenNumber).note == .severalFound)
        carrier.includeListedPhone = true
        carrier.rawRow = "207 | Household Goods Carriers | Active | 123456 | HG000777 | Permanent"
        carrier.usePermit()
        #expect(carrier.number.isEmpty)
        let filled = carrier.fillListing(id: pending.id)
        let replaced = carrier.pasteListing(text)
        let stale = carrier.discardListing(id: try #require(seller.listing?.id))
        #expect(filled == nil && !replaced && !stale)
        #expect(carrier.listing?.id == pending.id)
        #expect(throws: MoveInputError.registration) { try carrier.action() }
        carrier.callback = .denied
        let discarded = carrier.discardListing(id: pending.id)
        #expect(discarded && carrier.listing == nil && !carrier.includeListedPhone)
        #expect(carrier.number.isEmpty && carrier.name == "Manual" && carrier.officialPhone == "206-555-0131")
        #expect(carrier.callback == .denied && !carrier.resolve)
        #expect(!String(reflecting:carrier).contains("CC000719"))
        try desk.add(.check(offer.id, .discrepancy, name: "Fictional Lake", number: "HG000719", subject: .carrier))
        #expect(!carrier.isCurrent(on: desk.board))
    }
}

extension SeattleCompanyTests {
    @Test func copiedDayCannotStandInForAnOfficeCheck() throws {
        var desk = Desk()
        desk.last = "OR"
        let offer = try desk.open()
        let past = try ListingDataDateTests.record()
            .replacingOccurrences(of: "Río Example Moving LLC", with: "Fictional Harbor")
            .replacingOccurrences(of: "RÍO EXAMPLE MOVING LLC", with: "Fictional Harbor")
            .replacingOccurrences(of: "0007341", with: "14008")
            .replacingOccurrences(of: "12/12/2026", with: "2/29/2000")
        let impossible = past.replacingOccurrences(of: "2/29/2000", with: "2/29/1900")
        var draft = CompanyCheckDraft(desk.board, offer: offer, subject: .company)
        draft.offeredPhone = "206-555-0138"
        draft.pasteListing(impossible)
        let pending = try #require(draft.listing?.id)
        #expect(draft.listedReview?.stop == .date && !draft.includeListedPhone)
        draft.includeListedPhone = true
        let rejected = draft.fillListing(id: pending)
        #expect(rejected == nil && draft.name.isEmpty && draft.number.isEmpty && draft.officialPhone.isEmpty)
        #expect(throws: MoveInputError.registration) { try draft.action() }
        draft.discardListing(id: pending)
        draft.pasteListing(past)
        let dated = try #require(draft.listing)
        #expect(dated.record?.stamp?.label(spanish: false) == "February 29, 2000")
        let stale = draft.fillListing(id: pending)
        let used = draft.fillListing(id: dated.id)
        #expect(stale == nil && used == 3 && draft.listing == nil)
        #expect(draft.result == .unresolved && draft.authority == .unclear && draft.callback == .unanswered)
        #expect(draft.number == "USDOT 14008" && !draft.resolve)
        draft.authority = .carrierActive
        draft.callback = .confirmed
        draft.result = .matched
        let before = Date()
        let receipt = try desk.record(draft.action())
        #expect(receipt.occurredAt >= before.addingTimeInterval(-1) && receipt.occurredAt <= Date())
        guard case let .moverCheckRecorded(check) = receipt.event else {
            Issue.record("Expected the resident's recorded comparison")
            return
        }
        #expect(check.result == .matched && check.inquiry?.callback == .confirmed)
        let encoded = String(decoding: try JSONEncoder().encode(check), as: UTF8.self)
            .replacingOccurrences(of: offer.id.uuidString, with: "")
            .replacingOccurrences(of: desk.move.id.uuidString, with: "")
        for text in ["2000", "1900", "stamp", "555", "EXAMPLE WAY", "The data is from"] {
            #expect(!encoded.contains(text))
        }
    }

    @Test func aBadDayCannotHideTheSellersRoleOrSupplyASecondCompany() throws {
        var desk = Desk()
        desk.last = "OR"
        let offer = try desk.open(role: .broker, actual: "Fictional Valley")
        var carrier = CompanyCheckDraft(desk.board, offer: offer, subject: .carrier)
        var seller = CompanyCheckDraft(desk.board, offer: offer, subject: .company)
        let text = try ListingDataDateTests.record()
            .replacingOccurrences(of: "Río Example Moving LLC", with: "Fictional Valley")
            .replacingOccurrences(of: "RÍO EXAMPLE MOVING LLC", with: "Fictional Valley")
        let invalid = text.replacingOccurrences(of: "12/12/2026", with: "11/31/2026")
        seller.pasteListing(invalid)
        carrier.pasteListing(invalid)
        #expect(seller.listedReview?.stop == .role && seller.listing?.record?.stamp?.kind == .impossible)
        #expect(carrier.listedReview?.stop == .date && carrier.writtenNumber.isEmpty)
        carrier.discardListing(id: try #require(carrier.listing?.id))
        carrier.pasteListing(invalid.replacingOccurrences(
            of: "authorized by FMCSA to transport Household Goods",
            with: "NOT authorized by FMCSA to transport or arrange the transportation of Household Goods"))
        #expect(carrier.listedReview?.stop == .restricted && carrier.listing?.record?.stamp?.kind == .impossible)
        carrier.discardListing(id: try #require(carrier.listing?.id))
        carrier.offeredPhone = "206-555-0122"
        carrier.carrierPaper = "USDOT 70000"
        carrier.pasteListing(text)
        #expect(carrier.listedReview?.stop == .paper)
        carrier.carrierPaper = "USDOT 0007341"
        #expect(carrier.listedReview?.notes.contains(.different) == true)
        #expect(carrier.callback == .unanswered && carrier.authority == .unclear && !carrier.resolve)
        try desk.add(.check(offer.id, .discrepancy, name: nil, number: nil, subject: .carrier))
        #expect(!carrier.isCurrent(on: desk.board))
    }
}
