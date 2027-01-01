import Foundation
import HomerContracts

/// A deliberately small reader for labelled lines. Never infer a missing field from an
/// earlier version, pick a side in a conflict or turn a price range into a binding total.
public enum OfferField: String, Sendable, CaseIterable {
    case vendor = "Company"
    case role = "Role"
    case carrier = "Carrier"
    case identifier = "Registration"
    case total = "Total"
    case type = "Estimate"
    case deposit = "Deposit"
    case pickup = "Pickup"
    case delivery = "Delivery"
    case valuation = "Valuation"
    case cancel = "Cancel by"
    case terms = "Other terms"
    case cash = "Cash only"

    public func matches(_ a: MoveTerms, _ b: MoveTerms) -> Bool {
        switch self {
        case .vendor: a.vendor == b.vendor
        case .role: a.role == b.role
        case .carrier: a.carrier == b.carrier
        case .identifier: a.identifier == b.identifier
        case .total: a.total == b.total
        case .type: a.quoteType == b.quoteType
        case .deposit: a.deposit == b.deposit
        case .pickup: a.pickup == b.pickup
        case .delivery: a.delivery == b.delivery
        case .valuation: a.valuation == b.valuation
        case .cancel: a.cancellationOn == b.cancellationOn
        case .terms: a.terms == b.terms
        case .cash: a.cashOnly == b.cashOnly
        }
    }


}

public struct OfferAnchor: Hashable, Sendable {
    public let field: OfferField
    public let page: Int?
    public let line: Int
    var message: MessageSource?

    public var location: String {
        if let page { return "Page \(page) · line \(line)" }
        return "Line \(line)"
    }
}

public struct OfferHint: Identifiable, Hashable, Sendable {
    public let anchor: OfferAnchor
    public let excerpt: String
    public let used: Bool
    public var id: OfferAnchor { anchor }
}

public struct OfferReading: Hashable, Sendable {
    public let terms: MoveTerms
    public let hints: [OfferHint]
    public let unresolved: [OfferField]
    public let passages: [AgreementSection]
    public let priceIssues: [AgreementPriceIssue]
    public let dateIssues: [ScheduleConcern]
    public let skippedLongLines: Int
    public var needsManualReview: Bool { hints.isEmpty || !unresolved.isEmpty }

    /// Keep only the page and line for fields the reviewer retained unchanged.
    /// Excerpts belong to the source, never to independent activity history.
    public func anchors(for reviewed: MoveTerms, message: MessageSource? = nil) -> [OfferAnchor] {
        hints.compactMap { hint in
            guard hint.used, hint.anchor.field.matches(terms, reviewed) else { return nil }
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

    public init(pasted: String) throws {
        guard !pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw MoveInputError.required }
        guard pasted.utf8.count <= 200_000 else { throw MoveInputError.invalid }
        self.init(pages: [(nil, pasted)])
    }

    private enum Value: Hashable {
        case text(String), rate(QuoteType), money(Money), dates(DateWindow), protection(ValuationType), role(VendorRole), cash
    }
    private struct Candidate {
        let anchor: OfferAnchor
        let excerpt: String
        let value: Value?
    }

    private init(pages: [(Int?, String)], rendered: AgreementPageScan? = nil) {
        var scan = AgreementPassages()
        var found: [OfferField: [Candidate]] = [:]
        var overflow = Set<OfferField>()
        for (page, text) in pages {
            for (offset, part) in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated() {
                var read = false
                defer {
                    if !read { scan.inspect(part, page: page, line: offset + 1) }
                }
                guard let colon = part.prefix(64).firstIndex(of: ":") else { continue }
                let label = part[..<colon].lowercased().replacingOccurrences(of: "#", with: "")
                    .split(whereSeparator: \.isWhitespace).joined(separator: " ")
                guard let field = OfferField.labels[label] else { continue }
                if found[field, default: []].count >= 5 { overflow.insert(field); continue }
                let raw = String(part[part.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
                let safe = raw.unicodeScalars.count <= 600 && ClassERedaction.redactClassE(raw) == raw &&
                    !raw.unicodeScalars.contains(where: { $0.properties.isBidiControl || CharacterSet.controlCharacters.contains($0) })
                let value = safe && !raw.isEmpty ? Self.parse(raw, field: field, label: label) : nil
                let anchor = OfferAnchor(field: field, page: page, line: offset + 1)
                read = value != nil && field != .terms
                let show = safe && (value != nil || MoveTextPrivacy.publicField(raw, registration: field == .identifier))
                let quote = show ? String(part).trimmingCharacters(in: .whitespaces) : field.rawValue + " · inspect the original"
                found[field, default: []].append(.init(anchor: anchor, excerpt: quote, value: value))
            }
        }
        let sources = found.flatMap { field, group -> [ScheduleSource] in
            guard let role = field.scheduleField else { return [] }
            return group.compactMap { row in
                guard case .dates(let dates) = row.value else { return nil }
                return ScheduleSource(role, page: row.anchor.page, line: row.anchor.line, window: dates)
            }
        }
        let schedule = ScheduleContext(pages, sources: sources, rendered: rendered)
        dateIssues = schedule.issues
        let prices = (found[.total] != nil || found[.deposit] != nil) ? AgreementPrices(pages, rendered: rendered) : nil
        var issues: [AgreementPriceIssue] = []
        var accepted: [OfferField: Value] = [:]
        var needsCheck: [OfferField] = []
        var hints: [OfferHint] = []
        for field in OfferField.allCases {
            guard let rows = found[field], let first = rows.first else { continue }
            let issue: AgreementPriceIssue?
            if case .money(let amount) = first.value {
                issue = prices?.issue(field == .deposit ? .deposit : .total, expected: amount, page: first.anchor.page)
            } else { issue = nil }
            if let issue { issues.append(issue) }
            let use = issue == nil && !schedule.contains(field.scheduleField) && !overflow.contains(field) && first.value != nil && rows.allSatisfy { $0.value == first.value }
            if use { accepted[field] = first.value } else { needsCheck.append(field) }
            for row in (use ? Array(rows.prefix(1)) : rows) {
                hints.append(.init(anchor: row.anchor, excerpt: row.excerpt, used: use))
            }
        }
        func string(_ f: OfferField) -> String? { if case .text(let v) = accepted[f] { return v }; return nil }
        func money(_ f: OfferField) -> Money? { if case .money(let v) = accepted[f] { return v }; return nil }
        func dates(_ f: OfferField) -> DateWindow? { if case .dates(let v) = accepted[f] { return v }; return nil }
        var role = VendorRole.unknown, type = QuoteType.unknown, protection = ValuationType.unknown
        if case .role(let value) = accepted[.role] { role = value }
        if case .rate(let value) = accepted[.type] { type = value }
        if case .protection(let value) = accepted[.valuation] { protection = value }
        terms = .init(vendor: string(.vendor) ?? "", role: role, carrier: string(.carrier), identifier: string(.identifier),
                      quoteType: type, total: money(.total), deposit: money(.deposit), pickup: dates(.pickup), delivery: dates(.delivery),
                      valuation: protection, cancellationOn: dates(.cancel)?.earliestOn, terms: string(.terms),
                      written: false, surveyed: false, cashOnly: accepted[.cash] != nil, blankFields: false)
        priceIssues = issues
        unresolved = needsCheck
        self.hints = hints
        passages = scan.list
        skippedLongLines = scan.skipped
    }

    private static func parse(_ raw: String, field: OfferField, label: String) -> Value? {
        let lower = raw.lowercased()
        switch field {
        case .vendor, .carrier:
            guard raw.unicodeScalars.count <= 160, raw.contains(where: \.isLetter), MoveTextPrivacy.publicField(raw),
                  !["unknown","n/a","tbd","none","not stated","not assigned","pending"].contains(lower) else { return nil }
            return .text(raw)
        case .identifier:
            guard MoveTextPrivacy.publicField(raw, registration: true),
                  raw.range(of: #"^[A-Za-z0-9-]{1,44}$"#, options: .regularExpression) != nil, raw.contains(where: \.isNumber) else { return nil }
            if label.starts(with: "mc") || label.starts(with: "us") {
                guard raw.range(of: #"^[0-9]{1,12}$"#, options: .regularExpression) != nil else { return nil }
                return .text((label.starts(with: "mc") ? "MC " : "USDOT ") + raw)
            }
            return .text(raw)
        case .total, .deposit:
            return labeledAmount(raw).map(Value.money)
        case .pickup, .delivery, .cancel:
            return agreementWindow(raw, single: field == .cancel).map(Value.dates)
        case .role:
            if ["carrier", "motor carrier"].contains(lower) { return .role(.carrier) }
            if lower == "broker" { return .role(.broker) }
        case .type:
            switch lower {
            case "binding": return .rate(.binding)
            case "binding not to exceed", "binding, not to exceed", "binding not-to-exceed": return .rate(.bindingNotToExceed)
            case "nonbinding", "non-binding", "non binding": return .rate(.nonbinding)
            case "hourly": return .rate(.hourly)
            default: return nil
            }
        case .valuation:
            if ["full value","full value protection"].contains(lower) { return .protection(.fullValue) }
            if ["released value","released value protection"].contains(lower) { return .protection(.releasedValue) }
        case .terms: return MoveTextPrivacy.publicField(raw) ? .text(raw) : nil
        case .cash: if ["cash only", "cash payments only"].contains(lower) { return .cash }
        }
        return nil
    }

    static func labeledAmount(_ raw: String) -> Money? {
        // An unadorned number might be a percentage, currency other than USD or a rate.
        let lower = raw.lowercased()
        var amount = raw
        if lower.hasPrefix("usd ") { amount = String(raw.dropFirst(4)) }
        else if lower.hasSuffix(" usd") { amount = String(raw.dropLast(4)) }
        else if !raw.hasPrefix("$") { return nil }
        return try? MoveMoney.parse(amount)
    }

    static func labeledWindow(_ raw: String, single: Bool = false) -> DateWindow? {
        let parts = raw.lowercased().replacingOccurrences(of: " – ", with: " to ").replacingOccurrences(of: " - ", with: " to ")
            .components(separatedBy: " to ")
        guard (1...2).contains(parts.count), !single || parts.count == 1,
              let a = date(parts[0]), let b = date(parts[parts.count - 1]), CalendarDateMath.daysBetween(a, b) >= 0 else { return nil }
        return .init(earliestOn: a, latestOn: b, flexibility: a == b ? .exact : .flexible)
    }

    private static func date(_ text: String) -> CalendarDate? {
        let raw = text.trimmingCharacters(in: .whitespaces)
        let iso: String
        if raw.range(of: #"^[0-9]{4}-[0-9]{2}-[0-9]{2}$"#, options: .regularExpression) != nil {
            iso = raw
        } else if raw.range(of: #"^[0-9]{1,2}/[0-9]{1,2}/[0-9]{4}$"#, options: .regularExpression) != nil {
            let p = raw.split(separator: "/")
            guard let m = Int(p[0]), let d = Int(p[1]) else { return nil }
            iso = "\(p[2])-" + String(format: "%02d-%02d", m, d)
        } else { return nil }
        guard let result = try? JSONDecoder().decode(CalendarDate.self, from: Data("\"\(iso)\"".utf8)), result.year >= 1900 else { return nil }
        return result
    }
}
