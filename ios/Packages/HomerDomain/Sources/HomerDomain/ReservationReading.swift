import Foundation
import HomerContracts

public enum ReservationField: String, CaseIterable, Sendable {
    case vendor, kind, equipment, fromCity, toCity, startWindow, endWindow, coverage, hours, workers, total

    public var label: String {
        switch self {
        case .vendor: "Company"
        case .kind: "Service"
        case .equipment: "Equipment"
        case .fromCity: "From city"
        case .toCity: "To city"
        case .startWindow: "Start date"
        case .endWindow: "End date"
        case .coverage: "Protection"
        case .hours: "Booked hours"
        case .workers: "Crew size"
        case .total: "Total"
        }
    }

    static let labels: [String: Self] = [
        "vendor": .vendor, "company": .vendor, "provider": .vendor, "rental company": .vendor, "moving help provider": .vendor,
        "service": .kind, "rental type": .kind, "service type": .kind, "equipment type": .kind,
        "equipment": .equipment, "truck size": .equipment, "trailer size": .equipment, "container size": .equipment,
        "equipment size": .equipment, "service description": .equipment,
        "pickup city": .fromCity, "pick-up city": .fromCity, "origin city": .fromCity, "service city": .fromCity,
        "from city": .fromCity, "loading city": .fromCity, "return city": .toCity, "drop-off city": .toCity,
        "destination city": .toCity, "to city": .toCity, "unloading city": .toCity, "dropoff city": .toCity,
        "pickup date": .startWindow, "pick-up date": .startWindow, "service date": .startWindow,
        "start date": .startWindow, "delivery of empty container": .startWindow, "drop-off date": .endWindow,
        "pickup window": .startWindow, "start window": .startWindow, "service window": .startWindow,
        "job window": .startWindow, "end window": .endWindow, "return window": .endWindow,
        "drop-off window": .endWindow, "collection window": .endWindow,
        "return date": .endWindow, "end date": .endWindow, "collection date": .endWindow,
        "coverage": .coverage, "protection": .coverage, "coverage selected": .coverage, "protection plan": .coverage,
        "labor hours": .hours, "hours": .hours, "booked hours": .hours,
        "crew size": .workers, "workers": .workers, "helpers": .workers, "movers": .workers,
        "total": .total, "grand total": .total, "reservation total": .total, "booking total": .total
    ]

    func matches(_ a: ReservationTerms, _ b: ReservationTerms) -> Bool {
        switch self {
        case .vendor: a.vendor == b.vendor
        case .kind: a.kind == b.kind
        case .equipment: a.equipment == b.equipment
        case .fromCity: a.fromCity == b.fromCity
        case .toCity: a.toCity == b.toCity
        case .startWindow: a.startWindow == b.startWindow
        case .endWindow: a.endWindow == b.endWindow
        case .coverage: a.coverage == b.coverage
        case .hours: a.hours == b.hours
        case .workers: a.workers == b.workers
        case .total: a.total == b.total
        }
    }
}

public struct ReservationAnchor: Sendable, Hashable {
    public let field: ReservationField
    public let page: Int?
    public let line: Int
    public let model: ReservationModelSource?
    var message: MessageSource?

    init(field: ReservationField, page: Int?, line: Int, model: ReservationModelSource? = nil) {
        self.field = field
        self.page = page
        self.line = line
        self.model = model
    }

    public var location: String { (page.map { "p. \($0) · " } ?? "") + "line \(line)" }
}

public struct ReservationHint: Identifiable, Sendable {
    public var id: ReservationAnchor { anchor }
    public let anchor: ReservationAnchor
    public let excerpt: String
    public let used: Bool
}

public enum ReservationInputError: LocalizedError, Equatable {
    case hours, workers, city
    public var errorDescription: String? {
        switch self {
        case .hours: "Use a number of booked hours from 0.01 to 500, with up to two decimal places."
        case .workers: "Use a whole number from 1 to 100 for the crew size."
        case .city: "Enter just the city. Leave out streets, postal codes, phone numbers and access details."
        }
    }
}

public enum ReservationInput {
    public static func hours(_ text: String) throws -> Double? {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        guard s.range(of: #"^\d{1,3}(\.\d{1,2})?$"#, options: .regularExpression) != nil,
              let v = Double(s), (0.01...500).contains(v) else { throw ReservationInputError.hours }
        return v
    }

    public static func workers(_ text: String) throws -> Int? {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        guard s.allSatisfy(\.isNumber), let n = Int(s), (1...100).contains(n) else { throw ReservationInputError.workers }
        return n
    }

    /// Require a city field. Never try to extract a missing city from a street.
    public static func city(_ text: String) throws -> String? {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty { return nil }
        guard MoveTextPrivacy.city(raw) else { throw ReservationInputError.city }
        return raw
    }
}

/// Reads only explicit labels on the device. A repeated or malformed field remains
/// open. Line pointers, not excerpts or pasted source text, can become provenance.
public struct ReservationReading: Sendable {
    public let terms: ReservationTerms
    public let hints: [ReservationHint]
    public let unresolved: [ReservationField]
    public let priceIssues: [AgreementPriceIssue]
    public let dateIssues: [ScheduleConcern]

    public func anchors(for reviewed: ReservationTerms, message: MessageSource? = nil) -> [ReservationAnchor] {
        hints.compactMap { hint in
            guard hint.used, hint.anchor.field.matches(reviewed, terms) else { return nil }
            var anchor = hint.anchor
            anchor.message = message
            return anchor
        }
    }

    public init(pdf: DocumentText, rendered: AgreementPageScan? = nil) throws {
        guard pdf.text.utf8.count <= 800_000, (1...1000).contains(pdf.pageCount),
              SpanNormalization.validatePageSequence(pdf.text, pageCount: pdf.pageCount) == nil else { throw MoveInputError.invalid }
        self.init(pages: SpanNormalization.splitPages(pdf.text, preservingEdges: true).map { (Optional($0.page), $0.text) }, rendered: rendered)
    }

    public init(pasted text: String) throws {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw MoveInputError.required }
        guard text.utf8.count <= 200_000 else { throw MoveInputError.invalid }
        self.init(pages: [(nil, text)])
    }

    /// Review against the original local evidence. The narrower request omits
    /// skipped lines, but omitting a line must not erase a local conflict.
    public init(pdf: DocumentText, sent: ReservationDocument, response: ExtractRentalReservationResponse, runID: UUID, rendered: AgreementPageScan? = nil) throws {
        let checks = try ReservationVerification(original: ReservationDocument(pdf), sent: sent, response: response, runID: runID)
        self.init(pages: SpanNormalization.splitPages(pdf.text, preservingEdges: true).map { (Optional($0.page), $0.text) }, online: checks, rendered: rendered)
    }

    public var hasOnlineFields: Bool { hints.contains { $0.used && $0.anchor.model != nil } }

    enum Value: Equatable {
        case text(String), kind(ReservationTermsKind), hours(Double), crew(Int), amount(Money), date(DateWindow)
    }
    private struct Candidate {
        let anchor: ReservationAnchor
        let excerpt: String
        let value: Value?
    }

    private static func read(_ s: String, field: ReservationField) -> Value? {
        let word = s.lowercased()
        guard !word.isEmpty && !["unknown","tbd","none stated","not stated","n/a","pending"].contains(word) else { return nil }
        switch field {
        case .vendor: return s.count <= 160 && MoveTextPrivacy.publicField(s) && s.contains(where: \.isLetter) ? .text(s) : nil
        case .equipment: return s.count <= 120 ? .text(s) : nil
        case .coverage: return s.count <= 350 ? .text(s) : nil
        case .kind:
            switch word {
            case "truck", "rental truck", "moving truck", "truck rental": return .kind(.truck)
            case "trailer", "cargo trailer", "trailer rental": return .kind(.trailer)
            case "container", "portable container", "u-box", "u-box container": return .kind(.container)
            case "labor", "moving labor", "moving help", "labor only", "loading", "unloading": return .kind(.labor)
            case "storage": return .kind(.storage)
            default: return nil
            }
        case .startWindow, .endWindow: return OfferReading.labeledWindow(s).map(Value.date)
        case .hours: return (try? ReservationInput.hours(s)).map(Value.hours)
        case .workers: return (try? ReservationInput.workers(s)).map(Value.crew)
        case .fromCity, .toCity: return (try? ReservationInput.city(s)).map(Value.text)
        case .total: return OfferReading.labeledAmount(s).map(Value.amount)
        }
    }

    private init(pages: [(Int?, String)], online: ReservationVerification? = nil, rendered: AgreementPageScan? = nil) {
        var candidates: [ReservationField: [Candidate]] = [:], overflow = Set<ReservationField>()
        for (page, text) in pages {
            for (index, line) in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated() {
                guard let colon = line.prefix(64).firstIndex(of: ":") else { continue }
                let label = line[..<colon].lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
                guard let field = ReservationField.labels[label] else { continue }
                if candidates[field, default: []].count >= 5 { overflow.insert(field); continue }
                let raw = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
                let cleaned = raw.precomposedStringWithCompatibilityMapping
                let safe = cleaned.unicodeScalars.count <= 350 && ClassERedaction.redactClassE(cleaned) == cleaned &&
                    !cleaned.unicodeScalars.contains(where: { $0.properties.isBidiControl || CharacterSet.controlCharacters.contains($0) })
                let value = safe ? Self.read(raw, field: field) : nil
                let show = safe && (value != nil || (field != .fromCity && field != .toCity))
                let excerpt = show ? String(line).trimmingCharacters(in: .whitespaces) : "Inspect the original"
                let anchor = ReservationAnchor(field: field, page: page, line: index + 1)
                candidates[field, default: []].append(.init(anchor: anchor, excerpt: excerpt, value: value))
            }
        }
        // Preserve a deterministic match when both readers agree. A strict
        // online match may explain a label the local reader could not parse.
        for proposed in online?.verified ?? [] {
            let anchor = proposed.hint.anchor
            let field = anchor.field
            var group = candidates[field] ?? []
            if let index = group.firstIndex(where: { $0.anchor.page == anchor.page && $0.anchor.line == anchor.line }) {
                if group[index].value == proposed.value { continue }
                if group[index].value == nil { group.remove(at: index) }
            }
            if group.count >= 5 { overflow.insert(field); continue }
            group.append(.init(anchor: anchor, excerpt: proposed.hint.excerpt, value: proposed.value))
            candidates[field] = group
        }
        let sources = candidates.flatMap { field, group -> [ScheduleSource] in
            guard let role = field.scheduleField else { return [] }
            return group.compactMap { row in
                guard case .date(let dates) = row.value else { return nil }
                return ScheduleSource(role, page: row.anchor.page, line: row.anchor.line, window: dates)
            }
        }
        let schedule = ScheduleContext(pages, sources: sources, rental: true, rendered: rendered)
        dateIssues = schedule.issues
        let priceIssue: AgreementPriceIssue?
        if let row = candidates[.total]?.first, case .amount(let money) = row.value {
            priceIssue = AgreementPrices(pages, rendered: rendered).issue(.total, expected: money, page: row.anchor.page)
        } else { priceIssue = nil }
        priceIssues = priceIssue.map { [$0] } ?? []
        var fields: [ReservationField: Value] = [:], rows: [ReservationHint] = [], check: [ReservationField] = []
        for field in ReservationField.allCases {
            guard let group = candidates[field], let first = group.first else { continue }
            let accept = (field != .total || priceIssue == nil) && !schedule.contains(field.scheduleField)
                && first.value != nil && !overflow.contains(field) && group.allSatisfy { $0.value == first.value }
            if accept { fields[field] = first.value } else { check.append(field) }
            for (n, c) in group.enumerated() {
                rows.append(.init(anchor: c.anchor, excerpt: c.excerpt, used: accept && n == 0))
            }
        }
        func text(_ field: ReservationField) -> String? {
            if case .text(let v) = fields[field] { return v }
            return nil
        }
        func date(_ field: ReservationField) -> DateWindow? {
            if case .date(let v) = fields[field] { return v }
            return nil
        }
        var kind = ReservationTermsKind.other, hours: Double?, workers: Int?, amount: Money?
        if case .kind(let value) = fields[.kind] { kind = value }
        if case .hours(let value) = fields[.hours] { hours = value }
        if case .crew(let value) = fields[.workers] { workers = value }
        if case .amount(let value) = fields[.total] { amount = value }
        terms = .init(vendor: text(.vendor) ?? "", kind: kind, equipment: text(.equipment), fromCity: text(.fromCity),
                      toCity: text(.toCity), startWindow: date(.startWindow), endWindow: date(.endWindow),
                      coverage: text(.coverage), hours: hours, workers: workers, total: amount)
        hints = rows
        unresolved = check
    }
}
