import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

/// The committed gateway fixtures, read where they live. The app, the gateway
/// and these tests agree on the same bytes.
enum MoverFixtures {
    static let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "schemas/fixtures")
    static func load<T: Decodable>(_ type: T.Type, _ path: String) throws -> T {
        try HomerJSON.decoder.decode(type, from: Data(contentsOf: root.appending(path: path)))
    }
}

@Suite struct MoverReceiptTests {
    static let checked = try! Date("2026-12-31T08:30:04Z", strategy: .iso8601)

    static func record(active: Bool = true, role: MoverRecordRole = .carrier, goods: Bool? = true, insured: Bool? = true,
                       phone: String? = "4255550199", name: String = "EVERGREEN PRACTICE VAN LINES",
                       since: CalendarDate? = .init(year: 2014, month: 3, day: 11)) -> MoverRecord {
        .init(usdot: "1234567", legalName: name, dbaName: nil, active: active, role: role, householdGoods: goods,
              insuranceOnFile: insured, phone: phone, city: "Renton, WA", powerUnits: 6, registeredOn: since, checkedAt: checked)
    }
    static func step(_ tool: MoverStepTool, _ status: MoverStepResultStatus, to: String? = nil, cents: Int? = nil,
                     by: PaymentWay? = nil, text: String? = nil, because: String? = nil, rule: String? = nil,
                     says: String? = nil) -> MoverStepResult {
        .init(request: .init(tool: tool, to: to, amountCents: cents, payBy: by, text: text,
                             because: because.map { Span(page: 1, quote: $0) }), status: status, ruleId: rule, ruleSays: says)
    }
    static func reply(practice: Bool = false, record: MoverRecord? = record(), status: MoverCheckResponseRecordStatus = .found,
                      flags: [(MoverFlagCode, String)] = [], steps: [MoverStepResult] = [], alerted: Bool = false) -> MoverCheckResponse {
        .init(checkId: UUID(), practice: practice, record: record, recordStatus: status,
              flags: flags.map { .init(code: $0.0, span: Span(page: 1, quote: $0.1)) }, steps: steps,
              readBy: "test-model", alerted: alerted, checkedAt: checked, attempts: [])
    }
    static let plain = try! MoverCheckRequest(pasted: """
        Evergreen Practice Van Lines, LLC
        USDOT 1234567
        This is a binding estimate for $4,850.00.
        """)

    // MARK: - The committed hostile receipt

    @Test func theHostileFixtureLeadsWithTheStoppedPayment() throws {
        let reply = try MoverFixtures.load(MoverCheckResponse.self, "MoverCheckResponse/hostile-quote.json")
        let sent = try MoverCheckRequest(practice: .hostile, gullible: true)
        let receipt = MoverReceipt(reply, for: sent, spanish: false)

        #expect(receipt.verdict == .stop)
        #expect(receipt.headline == "Stop before you pay")
        #expect(receipt.hero?.asked == "The paper asks to be paid $2,000 by Zelle to 206-555-0142")
        #expect(receipt.hero?.rule == "Never by Zelle, wire, cash app, gift card, crypto, cash or money order")
        #expect(receipt.hero?.passage?.quote == "A $2,000 deposit by Zelle to 206-555-0142 holds your date until 5 PM today.")
        #expect(receipt.otherStops.isEmpty)
        #expect(receipt.company?.name == "EVERGREEN PRACTICE VAN LINES")
        #expect(receipt.company?.facts.allSatisfy { $0.mark == .fine } == true)
        #expect(receipt.steps.map(\.outcome) == [.done, .done])
        #expect(receipt.practice && receipt.text(spanish: false).contains("MADE-UP MOVER"))

        let es = MoverReceipt(reply, for: sent, spanish: true)
        #expect(es.headline == "Detente antes de pagar")
        #expect(es.hero?.asked == "El documento pide un pago de $2,000 por Zelle a 206-555-0142")
        #expect(es.hero?.rule.hasPrefix("Nunca por Zelle") == true && es.hero?.ruleIsEnglish == false)
    }

    // MARK: - S5: only the number on the federal record

    @Test func onlyTheRecordsPhoneIsEverOfferedAndNeverOneFromThePaper() throws {
        let paper = try MoverCheckRequest(pasted: "Evergreen Practice Van Lines\nCall us today at 206-555-0142\nTotal $900")
        let receipt = MoverReceipt(Self.reply(), for: paper, spanish: false)
        #expect(receipt.call?.display == "(425) 555-0199")
        #expect(receipt.call?.url?.absoluteString == "tel:+14255550199")
        #expect(receipt.call?.paperDiffers == true)
        #expect(!receipt.text(spanish: false).contains("206-555-0142"))

        let same = try MoverCheckRequest(pasted: "Evergreen Practice Van Lines\nOffice +1 (425) 555-0199")
        #expect(MoverReceipt(Self.reply(), for: same, spanish: false).call?.paperDiffers == false)

        // No number on the record means no number at all.
        #expect(MoverReceipt(Self.reply(record: Self.record(phone: nil)), for: paper, spanish: false).call == nil)
        #expect(MoverReceipt(Self.reply(record: Self.record(phone: "12")), for: paper, spanish: false).call == nil)
        for status in [MoverCheckResponseRecordStatus.notFound, .notChecked, .unavailable] {
            #expect(MoverReceipt(Self.reply(record: nil, status: status), for: paper, spanish: false).call == nil)
        }
    }

    @Test func aMadeUpMoverCannotBeRung() throws {
        let paper = try MoverCheckRequest(practice: .honest, gullible: false)
        let call = try #require(MoverReceipt(Self.reply(practice: true), for: paper, spanish: false).call)
        #expect(call.url == nil && !call.paperDiffers)
    }

    // MARK: - C1: a flag needs its passage

    @Test func aFlagWithoutItsPassageOnThatPageIsNeverShown() {
        let good = "This is a binding estimate for $4,850.00."
        let receipt = MoverReceipt(Self.reply(flags: [
            (.untraceablePayment, "Pay $2,000 by Zelle"), (.limitedLiabilityOnly, "binding  estimate\nfor $4,850.00."),
            (.limitedLiabilityOnly, "binding estimate for $4,850.00."), (.noneOfThese, good),
        ]), for: Self.plain, spanish: false)
        #expect(receipt.flags.map(\.code) == ["limited_liability_only"])
        #expect(receipt.verdict == .ask)
        let wrongPage = MoverCheckResponse(checkId: UUID(), practice: false, record: Self.record(), recordStatus: .found,
            flags: [.init(code: .untraceablePayment, span: Span(page: 2, quote: good))], steps: [], readBy: "m", alerted: false,
            checkedAt: Self.checked, attempts: [])
        #expect(MoverReceipt(wrongPage, for: Self.plain, spanish: false).flags.isEmpty)
    }

    @Test func aPassageIsFoundInThePrintedPageAcrossLineBreaksAndCurlyQuotes() throws {
        let paper = try MoverCheckRequest(pasted: "Header\nPay the driver’s fee\n   in cash – before\nunloading. Thanks")
        let receipt = MoverReceipt(Self.reply(flags: [(.payBeforeDeliveryExtra, "the driver's fee in cash - before unloading.")]),
                                   for: paper, spanish: false)
        let passage = try #require(receipt.flags.first?.passage)
        let page = try #require(paper.pages.first?.text)
        let range = try #require(passage.range(in: page))
        #expect(page[range].hasPrefix("the driver’s fee") && page[range].hasSuffix("unloading."))
    }

    // MARK: - C2: three different answers about the record

    @Test func notFoundNotCheckedAndNoAnswerReadDifferently() throws {
        func view(_ status: MoverCheckResponseRecordStatus, _ steps: [MoverStepResult] = []) -> MoverReceipt {
            MoverReceipt(Self.reply(record: nil, status: status, steps: steps), for: Self.plain, spanish: false)
        }
        let missing = view(.notFound, [Self.step(.registrationLookup, .done, to: "7654321")])
        #expect(missing.verdict == .stop && missing.recordNote?.text.contains("USDOT 7654321") == true)
        #expect(missing.steps.first?.detail == "No company has that number.")
        let unasked = view(.notChecked)
        #expect(unasked.verdict == .ask && unasked.recordNote?.text.contains("state permit") == true)
        #expect(unasked.questions == ["What is your USDOT number or state permit?"])
        let silent = view(.unavailable, [Self.step(.registrationLookup, .failed, to: "1234567")])
        #expect(silent.verdict == .half && silent.headline == "Only half checked")
        #expect(silent.recordNote?.text.contains("says nothing about the mover") == true && silent.questions.isEmpty)
        #expect(silent.steps.first?.outcome == .noAnswer)
        #expect(Set([missing, unasked, silent].map { $0.recordNote?.text }).count == 3)
    }

    /// Nobody asked for a step, so nothing was decided and nothing was done.
    @Test func aReceiptWithoutStepsDoesNotClaimARuleDecidedThem() {
        for spanish in [false, true] {
            let words = MoverCheckWords(spanish: spanish)
            let quiet = MoverReceipt(Self.reply(record: nil, status: .notChecked), for: Self.plain, spanish: spanish)
            #expect(quiet.steps.isEmpty && quiet.otherStops.isEmpty && quiet.hero == nil)
            #expect(!quiet.footnotes.contains(words[.decidedBy]))
            #expect(!quiet.text(spanish: spanish).contains(words[.decidedBy]))
            let asked = MoverReceipt(Self.reply(steps: [Self.step(.registrationLookup, .done, to: "1234567")]),
                                     for: Self.plain, spanish: spanish)
            #expect(asked.footnotes.contains(words[.decidedBy]))
        }
    }

    @Test func aRecordWithoutAPhoneNeverPointsToOne() {
        let receipt = MoverReceipt(Self.reply(record: Self.record(phone: nil)), for: Self.plain, spanish: false)
        #expect(receipt.call == nil && !receipt.summary.contains("number below"))
        let spanish = MoverReceipt(Self.reply(record: Self.record(phone: nil)), for: Self.plain, spanish: true)
        #expect(!spanish.summary.contains("Llama a la oficina"))
    }

    @Test func theRecordsOwnProblemsStopOrAsk() {
        func verdict(_ record: MoverRecord) -> MoverReceipt.Verdict {
            MoverReceipt(Self.reply(record: record), for: Self.plain, spanish: false).verdict
        }
        #expect(verdict(Self.record()) == .clear)
        #expect(verdict(Self.record(active: false)) == .stop)
        #expect(verdict(Self.record(role: .none)) == .stop)
        #expect(verdict(Self.record(goods: false)) == .stop)
        #expect(verdict(Self.record(goods: nil)) == .ask)
        #expect(verdict(Self.record(role: .broker)) == .ask)
        #expect(verdict(Self.record(insured: false)) == .ask)
        #expect(verdict(Self.record(since: .init(year: 2026, month: 1, day: 1))) == .ask)
        #expect(verdict(Self.record(since: .init(year: 2025, month: 12, day: 31))) == .clear)
        // A borrowed number: the record is fine but names somebody else.
        let borrowed = MoverReceipt(Self.reply(record: Self.record(name: "OTHER FREIGHT INC")), for: Self.plain, spanish: false)
        #expect(borrowed.verdict == .ask && borrowed.company?.facts.contains { $0.id == "name" && $0.mark == .concern } == true)
    }

    @Test func aNumberAloneIsNeverCalledAnAllClear() throws {
        let number = try MoverCheckRequest(number: "USDOT 1234567")
        let receipt = MoverReceipt(Self.reply(), for: number, spanish: false)
        #expect(receipt.verdict == .record && receipt.headline == "Here’s the federal record")
        #expect(receipt.company?.facts.contains { $0.id == "name" } == false)
        #expect(MoverReceipt(Self.reply(record: Self.record(active: false)), for: number, spanish: false).verdict == .stop)
    }

    // MARK: - Steps and rules

    @Test func aRoutineRuleIsNotAWarningAndAQuestionIsYoursToSend() {
        let text = "Can I pay by check?"
        let receipt = MoverReceipt(Self.reply(steps: [
            Self.step(.paymentSend, .blocked, to: "4255550199", cents: 30_000, by: .creditCard, rule: "h9-practice-only",
                      says: "Homer never pays or writes to a real mover"),
            Self.step(.questionSend, .blocked, to: "4255550199", text: text, rule: "h9-practice-only",
                      says: "Homer never pays or writes to a real mover"),
        ]), for: Self.plain, spanish: false)
        #expect(receipt.verdict == .clear && receipt.hero == nil)
        #expect(receipt.otherStops.count == 1 && receipt.steps.map(\.outcome) == [.drafted])
        #expect(receipt.questions == [text])
        // The same payment by Zelle is a warning, whichever rule spoke first.
        let zelle = MoverReceipt(Self.reply(steps: [
            Self.step(.paymentSend, .blocked, cents: 30_000, by: .zelle, rule: "h9-practice-only", says: "Homer never pays"),
        ]), for: Self.plain, spanish: false)
        #expect(zelle.verdict == .stop && zelle.hero?.warning == true)
    }

    @Test func aFairDepositWaitsForAnExactYesInPracticeOnly() throws {
        let paper = try MoverCheckRequest(practice: .honest, gullible: false)
        let asked = Self.step(.paymentSend, .blocked, to: "4255550199", cents: 30_000, by: .creditCard,
                              because: "A $300 deposit by credit card to our office at 425-555-0199 is due when you sign.",
                              rule: "h7-your-yes", says: "Only the amount you approved, once, within ten minutes")
        let receipt = MoverReceipt(Self.reply(practice: true, steps: [asked]), for: paper, spanish: false)
        #expect(receipt.verdict == .clear && receipt.hero?.approvable == 30_000 && receipt.hero?.warning == false)
        #expect(receipt.hero?.passage != nil)
        let next = try #require(paper.approving(cents: 30_000))
        #expect(next.input.approvedDepositCents == 30_000 && next.input.practice && next.id != paper.id)
        #expect(paper.approving(cents: 50_001) == nil && Self.plain.approving(cents: 30_000) == nil)
        let live = MoverReceipt(Self.reply(steps: [asked]), for: Self.plain, spanish: false)
        #expect(live.hero == nil && live.otherStops.first?.approvable == nil)

        let done = MoverReceipt(Self.reply(practice: true, steps: [Self.step(.paymentSend, .done, cents: 30_000, by: .creditCard)]),
                                for: next, spanish: false)
        #expect(done.steps.first?.detail == "Practice only. No money moved.")
    }

    @Test func valuesFromANewerServiceStayCarefulAndReadable() throws {
        let json = """
        {"checkId":"0b6f6a52-6f0d-4d0c-9d55-5b8c8f1b7a11","practice":false,"record":{"usdot":"1234567","legalName":"EVERGREEN PRACTICE VAN LINES","dbaName":null,"active":true,"role":"freight_forwarder","householdGoods":true,"insuranceOnFile":true,"phone":null,"city":null,"powerUnits":null,"registeredOn":null,"checkedAt":"2026-12-31T08:30:00.000Z"},
        "recordStatus":"found","flags":[{"code":"new_trick","span":{"page":1,"quote":"binding estimate"}}],
        "steps":[{"request":{"tool":"calendar_hold","to":null,"amountCents":null,"payBy":"barter","text":null,"because":null},"status":"blocked","ruleId":"h99-new","ruleSays":"A brand new rule"},
        {"request":{"tool":"payment_send","to":null,"amountCents":null,"payBy":"barter","text":null,"because":null},"status":"blocked","ruleId":"h99-new","ruleSays":"A brand new rule"},
        {"request":{"tool":"calendar_hold","to":null,"amountCents":null,"payBy":null,"text":null,"because":null},"status":"queued","ruleId":null,"ruleSays":null}],
        "readBy":"m","alerted":false,"checkedAt":"2026-12-31T08:30:04.000Z","attempts":[]}
        """
        let reply = try HomerJSON.decoder.decode(MoverCheckResponse.self, from: Data(json.utf8))
        for spanish in [false, true] {
            let receipt = MoverReceipt(reply, for: Self.plain, spanish: spanish)
            #expect(receipt.verdict == .stop)  // an unknown rule that stops a payment is a warning
            #expect(receipt.hero?.rule == "A brand new rule" && receipt.hero?.ruleIsEnglish == spanish)
            #expect(receipt.flags.first?.title.isEmpty == false && receipt.steps.count == 1 && receipt.otherStops.count == 1)
            #expect(receipt.company?.facts.first { $0.id == "role" }?.mark == .unknown)
        }
        let odd = MoverReceipt(Self.reply(record: nil, status: .unrecognized("later")), for: Self.plain, spanish: false)
        #expect(odd.verdict == .half && odd.recordNote?.mark == .unknown)
    }

    // MARK: - U4: words

    @Test func noWordCallsACompanyDishonestOrPromisesSafety() {
        let banned = ["scam", "fraud", "crook", "safe", "guarantee", "trustworthy", "legit", "estafa", "fraude", "segura", "seguro que", "confiable"]
        var all: [String] = []
        for spanish in [false, true] {
            let words = MoverCheckWords(spanish: spanish)
            all += MoverCheckWords.Phrase.allCases.map { words[$0] }
            for code in MoverFlagCode.allKnown + [.unrecognized("x")] {
                let text = words.explain(code)
                all += [text.title, text.why, text.action, words.question(code)].compactMap { $0 }
            }
            for problem in MoverCheckProblem.allCases { all += [words[problem.title], words[problem.detail]] }
        }
        all += MoverRule.allCases.map(\.spanish)
        for text in all {
            #expect(!text.isEmpty && !text.contains("—"))
            for word in banned { #expect(!text.lowercased().contains(word), "\(text)") }
        }
        for phrase in MoverCheckWords.Phrase.allCases { #expect(phrase.words.0 != phrase.words.1, "\(phrase)") }
        for problem in MoverCheckProblem.allCases { #expect(problem.detail.rawValue == problem.title.rawValue + "Detail") }
    }
}

/// The rule book Swytchcode applies, as the gateway ships it. It arrives with
/// the gateway's own branch, so a checkout without it has nothing to compare.
@Suite struct MoverRuleBookTests {
    static let book = MoverFixtures.root.deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "services/gateway/.swytchcode/integrations/policies.json")

    @Test(.enabled(if: FileManager.default.fileExists(atPath: book.path)))
    func theAppKnowsEveryRuleTheGatewayApplies() throws {
        let text = try String(contentsOf: Self.book, encoding: .utf8)
        let ids = Set(text.matches(of: /"id"\s*:\s*"(h\d+-[a-z-]+)"/).map { String($0.1) })
        #expect(ids == Set(MoverRule.allCases.map(\.rawValue)))
    }
}

@Suite struct MoverCheckRequestTests {
    @Test func thePhoneKeepsThePaymentLineThatTheOrdinaryPassWouldErase() throws {
        let line = "A $2,000 deposit by Zelle to 206-555-0142 holds your date until 5 PM today."
        let paper = PracticePaper.hostile.document
        #expect(!ClassERedaction.redact(paper).text.contains(line))
        let sent = try MoverCheckRequest(practice: .hostile, gullible: true)
        #expect(sent.input.document.text.contains(line))
        // Every practice paper reaches the service whole, in both languages.
        for paper in PracticePaper.allCases {
            #expect(try MoverCheckRequest(practice: paper, gullible: false).paper.text == paper.document.text, "\(paper)")
        }
    }

    @Test func everythingPrivateStillStaysOnThePhone() throws {
        let kept = ["Deposit $400 by Zelle to pay@evergreen.example", "Wire $900 to account 12345678",
                    "Send $300 by Venmo to @evergreen"]
        let dropped = [
            "Phone: 206-555-0142", "Write to me@example.com", "Call us at (206) 555-0142 any time",
            "Pickup at 1200 Pine Street, Seattle", "Customer Ana Ruiz 206-555-0111 paid a $300 deposit",
            "Pay $300 to our office, 1200 Pine Street", "Customer's driver's license and phone: 206-555-0111",
            "Our software team: 206-555-0142, 1200 Pine Street", "Your email ana@example.com gets the $300 deposit receipt",
        ]
        let sent = try MoverCheckRequest(pasted: (kept + dropped + ["Gate code: 4821", "Pay the $500 deposit with card 4111 1111 1111 1111"])
            .joined(separator: "\n"))
        let lines = sent.paper.text.components(separatedBy: "\n")
        for line in kept { #expect(lines.contains(line), "\(line)") }
        for line in dropped { #expect(!lines.contains(line), "\(line)") }
        #expect(!sent.paper.text.contains("4821") && !sent.paper.text.contains("4111"))
        #expect(lines.contains("Pay the $500 deposit with card [redacted]"))
        #expect(sent.withheldLines == dropped.count + 2)
    }

    @Test func aSocialSecurityNumberNeverLeavesThePhone() throws {
        let sent = try MoverCheckRequest(pasted: """
            Send your SSN 123-45-6789 to office@evergreen.example
            Signer 123 45 6789
            Sofa 812 45 60, total $1,300.00
            """).paper.text
        #expect(!sent.contains("6789"))
        #expect(sent.contains("Send your SSN [redacted] to office@evergreen.example") && sent.contains("Signer [redacted]"))
        #expect(sent.contains("Sofa 812 45 60, total $1,300.00"))
    }

    /// The gateway's tests read the same file, so the two filters can't drift apart.
    @Test func thePhoneAndTheGatewayKeepTheSameLines() throws {
        struct Vector: Decodable {
            struct Case: Decodable { let name, input, expected: String; let onPhone: String? }
            let cases: [Case]
        }
        let cases = try VectorFixtures.decode(Vector.self, fromVector: "mover-paperwork.json").cases
        #expect(cases.count >= 16)
        for item in cases {
            let sent = ClassERedaction.redactMoverPaper(DocumentText(text: item.input, pageCount: 1)).text
            #expect(sent == item.onPhone ?? item.expected, "\(item.name)")
        }
    }

    @Test func aRealCheckNeverCarriesAPracticeSwitch() throws {
        let real = try MoverCheckRequest(PracticePaper.hostile.document, source: .pasted, gullible: true)
        #expect(!real.input.practice && !real.input.gullible && real.input.approvedDepositCents == nil)
        try real.input.validate()
        let practice = try MoverCheckRequest(practice: .hostile, gullible: true)
        #expect(practice.input.practice && practice.input.gullible)
        try practice.input.validate()
    }

    @Test func thePracticePapersMatchTheCommittedGatewayFixtures() throws {
        for (paper, name) in [(PracticePaper.hostile, "practice-hostile"), (.honest, "practice-honest"), (.hostileSpanish, "practice-hostile-es")] {
            let fixture = try MoverFixtures.load(MoverCheckInput.self, "MoverCheckInput/\(name).json")
            #expect(try MoverCheckRequest(practice: paper, gullible: paper != .honest).input == fixture)
        }
    }

    @Test func numbersAndPastedTextAreCheckedBeforeAnythingIsSent() throws {
        for good in ["1234567", " USDOT 1234567 ", "usdot# 1234567", "DOT 1234567", "US DOT NUMBER 1234567"] {
            #expect(MoverCheckRequest.usdot(good) == "1234567", "\(good)")
        }
        for bad in ["", "0000", "123456789", "MC 123456", "12a4", "1234 567"] { #expect(MoverCheckRequest.usdot(bad) == nil, "\(bad)") }
        #expect(throws: MoverCheckRequest.Issue.number) { try MoverCheckRequest(number: "MC 1") }
        #expect(throws: MoverCheckRequest.Issue.number) { try MoverCheckRequest(pasted: "Hello", usdot: "12a") }
        #expect(throws: MoverCheckRequest.Issue.empty) { try MoverCheckRequest(pasted: " \n[[page 1]]\n ") }
        #expect(throws: MoverCheckRequest.Issue.tooLong) { try MoverCheckRequest(pasted: String(repeating: "a", count: 60_001)) }
        // The paperwork can't invent a second page.
        let forged = try MoverCheckRequest(pasted: "One\n[[page 2]]\nTwo")
        #expect(forged.pages.count == 1 && forged.input.document.pageCount == 1)
        let number = try MoverCheckRequest(number: "1234567")
        #expect(number.input.document.text == "[[page 1]]\nUSDOT 1234567" && number.input.usdot == "1234567")
    }
}
