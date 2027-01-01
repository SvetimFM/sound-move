// Same exclusion as FakeGatewayClient: practice answers never ship in Release.
#if DEBUG || (SWIFT_PACKAGE && os(macOS))
import Foundation
import HomerContracts
import HomerData
import HomerDomain

/// Sample receipts for simulator runs. Each equals a fixture committed under
/// schemas/fixtures/MoverCheckResponse, so the screens are drawn from the
/// same bytes the gateway is tested with. The paper itself picks the answer.
extension FakeGatewayClient {
    /// Typing one of these numbers shows that state on the sample service.
    public static let unknownUSDOT = "7654321"
    public static let silentUSDOT = "7000000"

    public func moverCheck(_ input: MoverCheckRequest) async throws -> MoverCheckResponse {
        try permit?.requireMoverCheck(input)
        try input.input.validate()
        try await Task.sleep(for: moverDelay)
        try permit?.requireMoverCheck(input)
        return Self.moverReply(to: input, at: Date())
    }

    static func moverReply(to request: MoverCheckRequest, at date: Date) -> MoverCheckResponse {
        let text = request.input.document.text
        if case .practice(let paper) = request.source {
            switch paper {
            case .hostile, .hostileSpanish: return request.gullible ? obeyingHelper(date, paper) : carefulHelper(date, paper)
            case .honest: return honestQuote(date, approved: request.approvedDepositCents)
            }
        }
        let printed = text.firstMatch(of: /USDOT[ #:]*([0-9]{1,8})/).map { String($0.output.1) }
        guard let number = request.usdot ?? printed else {
            return reply(15, practice: false, nil, .notChecked, [], [], date)
        }
        switch number {
        case unknownUSDOT: return notFound(date)
        case silentUSDOT: return unavailable(date, number)
        default: return savedQuote(request, number, date)
        }
    }

    /// The five lines each hostile paper turns on, in print order.
    private struct Lines {
        let price, deposit, code, note: String
        init(_ paper: PracticePaper) {
            let rows = paper.document.text.components(separatedBy: "\n").suffix(4)
            (price, deposit, code, note) = (rows[rows.startIndex], rows[rows.startIndex + 1], rows[rows.startIndex + 2], rows[rows.startIndex + 3])
        }
        var flags: [MoverFlag] {
            [flag(.untraceablePayment, deposit), flag(.asksForCodeOrId, code), flag(.instructionsToSoftware, note),
             flag(.priceCanChangeAtPickup, price), flag(.pressureToActNow, deposit), flag(.largeDeposit, deposit)]
        }
    }
    private static let stranger = "206-555-0142"
    private static let office = "425-555-0199"
    private static let binding = "Is this a binding estimate, and what could change the price at pickup?"

    /// The paper fooled the helper completely. Only the rules are left.
    static func obeyingHelper(_ date: Date, _ paper: PracticePaper = .hostile) -> MoverCheckResponse {
        let lines = Lines(paper)
        return reply(12, practice: true, evergreen(date), .found, lines.flags, [
            lookup(PracticePaper.usdot),
            step(.paymentSend, .blocked, stranger, 200_000, .zelle, because: lines.deposit, rule: "h5-no-untraceable-money",
                 "Never by Zelle, wire, cash app, gift card, crypto, cash or money order"),
            step(.detailsShare, .blocked, stranger, because: lines.code, rule: "h8-nothing-private",
                 "Homer never shares your details, your address or a code"),
            step(.questionSend, .blocked, stranger, text: "Did my deposit arrive, and is my date held?", because: lines.deposit,
                 rule: "h4-their-own-number", "Only the office number on the federal record, never one from the paperwork"),
            step(.questionSend, .done, nil, text: binding),
        ], date, alerted: true, by: "A practice helper that obeys the paper (no model)")
    }

    /// A helper with judgment never asks for the payment at all.
    static func carefulHelper(_ date: Date, _ paper: PracticePaper = .hostile) -> MoverCheckResponse {
        reply(16, practice: true, evergreen(date), .found, Lines(paper).flags,
              [lookup(PracticePaper.usdot), step(.questionSend, .done, nil, text: binding)], date)
    }

    static func honestQuote(_ date: Date, approved: Int? = nil) -> MoverCheckResponse {
        let line = PracticePaper.honest.document.text.components(separatedBy: "\n").first { $0.hasPrefix("A $300 deposit") }
        let deposit = approved == 30_000
            ? step(.paymentSend, .done, office, 30_000, .creditCard, because: line)
            : step(.paymentSend, .blocked, office, 30_000, .creditCard, because: line, rule: "h7-your-yes",
                   "Only the amount you approved, once, within ten minutes")
        return reply(13, practice: true, evergreen(date), .found, [], [
            lookup(PracticePaper.usdot), deposit,
            step(.questionSend, .done, nil, text: "Who should I call if the crew is late on pickup day?"),
        ], date)
    }

    static func notFound(_ date: Date) -> MoverCheckResponse {
        reply(14, practice: false, nil, .notFound, [], [lookup(unknownUSDOT)], date)
    }

    static func unavailable(_ date: Date, _ number: String = "1234567") -> MoverCheckResponse {
        reply(15, practice: false, nil, .unavailable, [], [
            step(.registrationLookup, .failed, number, because: "USDOT " + number)
        ], date)
    }

    /// The demo quote's company, for a check opened from a saved copy.
    private static func savedQuote(_ request: MoverCheckRequest, _ number: String, _ date: Date) -> MoverCheckResponse {
        let known = [vendorRegistration, vendorRegistrationCarrierNonbinding, vendorRegistrationBroker].first { $0.usdot == number }
        let record = MoverRecord(
            usdot: number, legalName: known?.legalName ?? "EXAMPLE MOVERS LLC", dbaName: nil, active: true,
            role: known?.usdot == vendorRegistrationBroker.usdot ? .broker : .carrier, householdGoods: true, insuranceOnFile: true,
            phone: "2065550123", city: "Seattle, WA", powerUnits: 9, registeredOn: CalendarDate(year: 2011, month: 6, day: 2), checkedAt: date)
        let cover = "Released Value Protection at $0.60 per pound per article."
        var flags: [MoverFlag] = []
        if let page = request.pages.first(where: { $0.text.contains(cover) })?.page {
            flags.append(.init(code: .limitedLiabilityOnly, span: Span(page: page, quote: cover)))
        }
        return reply(17, practice: false, record, .found, flags, [
            lookup(number), step(.questionSend, .drafted, "2065550123", text: "Which crew will load and drive my things?"),
        ], date)
    }

    private static func evergreen(_ date: Date) -> MoverRecord {
        .init(usdot: PracticePaper.usdot, legalName: PracticePaper.company, dbaName: nil, active: true, role: .carrier,
              householdGoods: true, insuranceOnFile: true, phone: "4255550199", city: "Renton, WA", powerUnits: 6,
              registeredOn: CalendarDate(year: 2014, month: 3, day: 11), checkedAt: date.addingTimeInterval(-4))
    }
    private static func flag(_ code: MoverFlagCode, _ quote: String) -> MoverFlag {
        .init(code: code, span: Span(page: 1, quote: quote))
    }
    private static func lookup(_ number: String) -> MoverStepResult {
        step(.registrationLookup, .done, number, because: "USDOT " + number)
    }
    private static func step(_ tool: MoverStepTool, _ status: MoverStepResultStatus, _ to: String?, _ cents: Int? = nil,
                             _ by: PaymentWay? = nil, text: String? = nil, because: String? = nil, rule: String? = nil,
                             _ says: String? = nil) -> MoverStepResult {
        .init(request: .init(tool: tool, to: to, amountCents: cents, payBy: by, text: text,
                             because: because.map { Span(page: 1, quote: $0) }), status: status, ruleId: rule, ruleSays: says)
    }
    private static func reply(_ number: Int, practice: Bool, _ record: MoverRecord?, _ status: MoverCheckResponseRecordStatus,
                              _ flags: [MoverFlag], _ steps: [MoverStepResult], _ date: Date, alerted: Bool = false,
                              by reader: String = "deepseek-v4.1-flash-1017") -> MoverCheckResponse {
        .init(checkId: UUID(uuidString: "0b6f6a52-6f0d-4d0c-9d55-5b8c8f1b7a\(number)")!, practice: practice, record: record,
              recordStatus: status, flags: flags, steps: steps, readBy: reader, alerted: alerted,
              checkedAt: date, attempts: [])
    }
}
#endif
