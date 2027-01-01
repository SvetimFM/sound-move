import Foundation
import HomerContracts

/// A reversible choice of proposals, never the original communication.
/// Only the private Filtered representation may enter the temporary inbox.
public struct IncomingMessage: Equatable, Sendable {
    private struct Filtered: Codable, Equatable, Sendable {
        let version: Int
        let source: MessageSource
        let terms: [IncomingTerm]
        let keys: [String]
        let stopped: Bool
        let skipped: Int

        func encoded() throws -> Data {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            return try encoder.encode(self)
        }
    }
    private let data: Filtered
    public var source: MessageSource { data.source }
    public var terms: [IncomingTerm] { data.terms }
    public var topics: [PaymentTopic] { data.keys.compactMap(PaymentTopic.init(rawValue:)) }
    public var stoppedAtEarlierMessage: Bool { data.stopped }
    public var skipped: Int { data.skipped }
    public var hasUnclearLines: Bool { terms.contains { $0.value == nil } }
    public static let stagedLimit = 65_536

    public init(pasted: String) throws {
        try self.init(plain: MessageBody.bound(pasted), source: .pasted)
    }

    public init(sharedText: Data) throws {
        try self.init(plain: MessageBody.selection(sharedText), source: .selected)
    }

    public init(email: Data) throws {
        try self.init(plain: MessageBody.email(email), source: .email)
    }

    private init(plain: String, source: MessageSource) throws {
        var newest: [String] = [], terms: [IncomingTerm] = []
        var stopped = false, skipped = 0, content = false, stopIndex: Int?
        let lines = plain.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        for (index, raw) in lines.enumerated() {
            guard index < 500 else { throw MessageInputError.size }
            let text = raw.trimmingCharacters(in: .whitespaces)
            if Self.startsHistory(text) {
                stopped = true
                stopIndex = index
                if Self.mayBeOrigin(text, after: lines.dropFirst(index + 1)) {
                    terms = terms.map { $0.withoutRequestedAmount.withoutDate }
                }
                break
            }
            if text.isEmpty { continue }
            content = true
            newest.append(text)
            guard let row = IncomingTerm.read(text, line: index + 1) else { skipped += 1; continue }
            guard terms.count < 100 else { throw MessageInputError.size }
            terms.append(row)
        }
        guard content else { throw MessageInputError.empty }
        let current = newest.joined(separator: "\n")
        let topics = PaymentReview.topics(in: current)
        let original = lines.prefix(stopIndex ?? lines.count).joined(separator: "\n")
        let eligible = Self.checkedSchedule(terms, original: original)
        data = Filtered(version: 3, source: source, terms: Self.checked(eligible, current: current), keys: topics.map(\.rawValue),
                        stopped: stopped, skipped: skipped)
    }

    // Run before filtering. An unsupported correction can withdraw a price
    // without adding any free text to the terms held in the app group.
    private static func checked(_ terms: [IncomingTerm], current: String) -> [IncomingTerm] {
        guard terms.contains(where: { $0.price != nil }) else { return terms }
        let review = AgreementPrices([(nil, current)])
        return terms.map { row in
            guard let field = row.price, let raw = row.value, let expected = OfferReading.labeledAmount(raw),
                  review.issue(field, expected: expected) != nil else { return row }
            return row.withoutPrice
        }
    }

    /// A clear date may be contradicted by a line that cannot go into the
    /// app group. Veto it before losing that context. A dual-use pickup
    /// line travels through both the offer and equipment readers.
    private static func checkedSchedule(_ terms: [IncomingTerm], original: String) -> [IncomingTerm] {
        guard terms.contains(where: { !$0.dateFields.isEmpty }) else { return terms }
        var sources = [ScheduleSource](), rental = [ScheduleSource]()
        var denied = Set<ScheduleConcern.Field>()
        var choices: [ScheduleConcern.Field: String] = [:]
        for row in terms {
            for role in row.dateFields {
                guard let raw = row.value else { denied.insert(role); continue }
                let input = raw.lowercased()
                let signature = OfferReading.agreementWindow(input, single: role == .cancellationOn)?.completeDates ?? input
                if let prior = choices.updateValue(signature, forKey: role), prior != signature {
                    denied.insert(role)
                }
                let position = ScheduleSource(role, line: row.line)
                if role == .startWindow || role == .endWindow { rental.append(position) }
                else { sources.append(position) }
            }
        }
        denied.formUnion(ScheduleContext([(nil, original)], sources: sources, surrounding: rental).issues.map(\.field))
        denied.formUnion(ScheduleContext([(nil, original)], sources: rental, rental: true, surrounding: sources).issues.map(\.field))
        return terms.map { row in
            denied.isDisjoint(with: row.dateFields) ? row : row.withoutDate
        }
    }

    private static func normalizedBoundary(_ value: String) -> String {
        String(value.precomposedStringWithCompatibilityMapping.lowercased()
            .unicodeScalars.filter { $0.properties.generalCategory != .format })
            .trimmingCharacters(in: .whitespaces)
    }

    /// A route can look like an email header. Stop collecting terms either
    /// way. A likely origin means we may also have skipped the *current*
    /// prices. Look only for that ambiguity, never import the next lines.
    static func mayBeOrigin(_ line: String, after: ArraySlice<Substring>) -> Bool {
        let text = normalizedBoundary(line)
        guard (text.hasPrefix("from:") || text.hasPrefix("de:")), !text.contains("@") else { return false }
        if text.contains("$") || text.contains("→") || text.contains(" -> ") { return true }
        if let region = text.split(separator: ",").dropFirst().last,
           MoveRoute.stateCode(String(region)) != nil { return true }
        for row in after.prefix(5) {
            let next = normalizedBoundary(String(row))
            if next.isEmpty { continue }
            if next.contains("@") || startsHistory(next) { break }
            if ["to:", "destination:", "a:", "hasta:", "destino:"].contains(where: next.hasPrefix) {
                return true
            }
        }
        return false
    }

    static func startsHistory(_ line: String) -> Bool {
        let text = normalizedBoundary(line)
        if text.hasPrefix(">") || text == "--" || text.hasPrefix("_____") { return true }
        if ["from:", "sent:", "sent from my ", "get outlook for ", "begin forwarded message:",
            "de:", "von:", "forwarded message", "original message", "message d’origine"].contains(where: text.hasPrefix) { return true }
        if text.hasPrefix("-"), text.contains("original message") || text.contains("forwarded message") { return true }
        if text.hasPrefix("on "), text.contains("wrote:") || text.contains("@") { return true }
        return text.hasSuffix("wrote:") || text.hasSuffix("escribió:") || text.hasSuffix("a écrit :")
    }

    public func temporaryCopy() throws -> Data {
        guard source != .pasted else { throw MessageInputError.format }
        return try data.encoded()
    }

    public init(temporaryCopy bytes: Data) throws {
        guard bytes.count <= Self.stagedLimit else { throw MessageInputError.size }
        let stored = try JSONDecoder().decode(Filtered.self, from: bytes)
        guard stored.source != .pasted, (1...3).contains(stored.version), stored.terms.count <= 100,
              (0...500).contains(stored.skipped), stored.skipped + stored.terms.count <= 500,
              stored.keys == PaymentTopic.allCases.map(\.rawValue).filter(stored.keys.contains),
              try stored.encoded() == bytes else { throw MessageInputError.format }
        var previous = 0
        for term in stored.terms {
            guard term.line > previous, term.line <= 500, term.text.utf8.count <= 320,
                  IncomingTerm.read(term.text, line: term.line,rechecking:true) == term else { throw MessageInputError.format }
            previous = term.line
        }
        if stored.version < 3 {
            // Earlier filtered formats cannot prove that a discarded
            // sentence did not change a date. Version 1 also predates
            // the contextual checks on prices.
            let eligible = stored.terms.map { row in
                stored.version == 1 ? row.withoutPrice.withoutDate : row.withoutDate
            }
            data = Filtered(version: 3, source: stored.source, terms: eligible,
                            keys: stored.keys, stopped: stored.stopped, skipped: stored.skipped)
        } else {
            data = stored
        }
    }

    /// Blank lines are deliberate. The reviewed locators refer to the
    /// supplied plain body, including positions with no retained text.
    private func lines(_ render: (IncomingTerm) -> String?) -> String {
        var rows = Array(repeating: "", count: terms.last?.line ?? 0)
        for row in terms { rows[row.line - 1] = render(row) ?? "" }
        return rows.joined(separator: "\n")
    }

    public var offer: OfferReading? {
        guard terms.contains(where: { $0.offerField != nil }) else { return nil }
        return try? OfferReading(pasted: lines { $0.offerField == nil ? nil : $0.text })
    }

    public var reservation: ReservationReading? {
        guard terms.contains(where: { $0.rentalField != nil }) else { return nil }
        return try? ReservationReading(pasted: lines { $0.rentalField == nil ? nil : $0.text })
    }

    public var containsRentalTerms: Bool {
        terms.contains { row in
            guard let field = row.rentalField else { return false }
            return ![.vendor, .total].contains(field) && row.offerField == nil
        }
    }

    public func dates(on board: MoveBoard?) -> DateMessage? {
        guard terms.contains(where: { $0.dateLine != nil }) else { return nil }
        return try? DateMessage(lines(\.dateLine), pickup: board?.pickup, delivery: board?.delivery)
    }

    private func single(_ key: ExtraField) -> (value: String, line: Int)? {
        let rows = terms.filter { $0.extraField == key }
        guard rows.count <= 5, let first = rows.first, let raw = first.value,
              let amount = key.number(raw),
              rows.allSatisfy({ $0.value.flatMap(key.number) == amount }) else { return nil }
        return (amount, first.line)
    }

    public var hasExtraLine: Bool { terms.contains { $0.extraField == .extra } }
    public var extra: IncomingExtra? {
        guard let amount = single(.extra), let money = try? MoveMoney.parse(amount.value) else { return nil }
        let volume = single(.volume), weight = single(.weight)
        return IncomingExtra(source: source, amount: money, line: amount.line,
                             volume: volume?.value ?? "", volumeLine: volume?.line,
                             weight: weight?.value ?? "", weightLine: weight?.line)
    }
}

/// Recheck the duplicate set inside the write transaction, including
/// records made on a second phone while the review was open.
public struct ExtraDecision: Equatable, Sendable {
    public let offerID: UUID?
    public let amount: Money
    public let measurement: ShipmentReading?
    public let similar: [UUID]
    let moveID: UUID
    let householdID: UUID
    let hint: IncomingExtra

    public var action: MoveAction {
        .money(.extraRequested, amount, reason: "Extra requested in a message", link: .specified(offerID), message: self)
    }

    func validate(_ board: MoveBoard, amount: Money, offerID: UUID?) throws {
        guard self == hint.decision(on: board, amount: amount, offerID: offerID, measurement: measurement)
        else { throw MessageInputError.stale }
    }

    func sources(forSize: Bool, context: CommandContext) -> [Provenance] {
        func ref(_ name: String, line: Int) -> Provenance {
            let locator = SourceLocator(page: nil, section: "\(hint.source.title) · \(name) · line \(line)",
                                        quote: nil, charStart: nil, charEnd: nil, frameMs: nil, boundingBox: nil)
            return .init(source: .init(kind: .userInput, id: context.commandId.uuidString, locator: locator),
                         extractor: .init(kind: .rule, task: "message_extra", taskVersion: "1",
                                          model: nil, promptVersion: nil, runId: nil), confidence: nil)
        }
        guard forSize else { return hint.amount == amount ? [ref("Extra requested", line: hint.line)] : [] }
        var result: [Provenance] = []
        if let line = hint.volumeLine, let value = measurement?.volume, ShipmentReading.number(value) == hint.volume {
            result.append(ref("Volume", line: line))
        }
        if let line = hint.weightLine, let value = measurement?.weight, ShipmentReading.number(value) == hint.weight {
            result.append(ref("Weight", line: line))
        }
        return result
    }
}

public struct IncomingExtra: Equatable, Sendable {
    public let source: MessageSource
    public let amount: Money
    public let line: Int
    public let volume: String
    public let volumeLine: Int?
    public let weight: String
    public let weightLine: Int?

    public func decision(on board: MoveBoard, amount: Money, offerID: UUID?, measurement: ShipmentReading?) -> ExtraDecision {
        let similar = board.charges.filter { $0.value.kind == .extraRequested && $0.value.amount == amount }.map(\.id)
        return .init(offerID: offerID, amount: amount, measurement: measurement, similar: similar,
                     moveID: board.move.id, householdID: board.move.householdId, hint: self)
    }
}

/// Offer only decisions supported by an actual line. The reader still
/// exposes conflicts and unsupported terms for inspection without saving.
public struct MessageOverview: Sendable {
    public enum Action: String, Identifiable, Sendable {
        case extra, dates, offer, rental
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .extra: "Review an extra request"
            case .dates: "Compare with my timeline"
            case .offer: "Review a mover’s offer"
            case .rental: "Review a reservation"
            }
        }
        public var recorded: String {
            switch self {
            case .extra: "Extra request recorded. No payment logged."
            case .dates: "Timeline updated."
            case .offer: "Offer saved for comparison."
            case .rental: "Reservation recorded in Sound Move."
            }
        }
    }
    public let actions: [Action]
    public let warnings: [String]
    public let dates: DateMessage?
    public let offer: OfferReading?
    public let booking: ReservationReading?
    public let extra: IncomingExtra?

    public init(_ message: IncomingMessage, board: MoveBoard?, preferBooking: Bool = false) {
        dates = message.dates(on: board)
        offer = message.offer
        booking = message.reservation
        extra = message.extra
        var items = [Action](), issues = [String]()
        if extra != nil { items.append(.extra) }
        else if message.hasExtraLine { issues.append("No single extra amount was clear. Check the request before entering it manually.") }
        let bookingFirst = message.containsRentalTerms || preferBooking
        let hasOffer = message.terms.contains { row in
            guard let field = row.offerField, field != .pickup && field != .delivery else { return false }
            return !message.containsRentalTerms || row.rentalField == nil
        }
        if let offer, hasOffer, !offer.hints.isEmpty { items.append(.offer) }
        if let booking, !booking.hints.isEmpty {
            if bookingFirst { items.insert(.rental, at: extra == nil ? 0 : 1) }
            else if !hasOffer && message.terms.contains(where: { $0.rentalField == .vendor || $0.rentalField == .total }) {
                items.append(.rental)
            }
        }
        if let dates, !message.containsRentalTerms {
            if !dates.hints.isEmpty || !dates.questions.isEmpty { items.append(.dates) }
            issues.append(contentsOf: dates.warnings)
        }
        if let fields = offer?.unresolved, !fields.isEmpty, items.contains(.offer) {
            issues.append("Offer fields left open · " + fields.map(\.rawValue).joined(separator: ", "))
        }
        if let fields = booking?.unresolved, !fields.isEmpty, items.contains(.rental) && bookingFirst {
            issues.append("Booking fields left open · " + fields.map(\.label).joined(separator: ", "))
        }
        if message.stoppedAtEarlierMessage {
            issues.append("Stopped at a possible signature, sender or earlier message. If this was the start of a route, check the prices and dates that follow in your original.")
        }
        if message.hasUnclearLines {
            issues.append("Some lines were unclear or may contain private details. Check the original.")
        }
        actions = items
        warnings = issues
    }
}

public extension MoveBoard {
    func reviewedLines(for entry: UUID) -> [String] {
        let ids = [entry] + (measurements[entry].map { [$0.id] } ?? [])
        return entries.filter { ids.contains($0.streamId) }.flatMap { record in
            record.provenance.compactMap { source in
                guard source.source.kind == .userInput, source.extractor.kind == .rule,
                      ["labeled_offer", "labeled_reservation", "message_extra"].contains(source.extractor.task ?? "")
                else { return nil }
                return source.source.locator?.section
            }
        }
    }
}
