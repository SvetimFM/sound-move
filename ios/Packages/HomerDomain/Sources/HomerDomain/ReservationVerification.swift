import Foundation
import HomerContracts

/// An accepted suggestion can identify its run without copying PDF text into the event.
public struct ReservationModelSource: Hashable, Sendable {
    public let version: String
    public let model: String
    public let runID: UUID
}

/// Booking review is an independent check against the exact rows selected on the
/// device. A valid schema and a server "verified" flag alone can never fill a field.
/// Unknown service types, missing support and ambiguous values remain for the user.
struct ReservationVerification {
    typealias Field = ReservationField
    typealias Value = ReservationReading.Value
    struct Supported {
        let hint: ReservationHint
        let value: Value
    }

    let verified: [Supported]

    init(original: ReservationDocument, sent: ReservationDocument,
         response: ExtractRentalReservationResponse, runID: UUID) throws {
        let selected = try original.selecting(Set(sent.lines.map(\.id)))
        guard selected.lines == sent.lines, selected.documentText == sent.documentText else {
            throw ReservationDocumentError.stale
        }
        try response.validate()
        guard let last = response.attempts.last,
              ["1", "2"].contains(last.taskVersion),
              response.attempts.allSatisfy({ $0.task == "extract_rental_reservation" && $0.taskVersion == last.taskVersion }),
              last.outcome == .valid || last.outcome == .repaired,
              last.model.range(of: #"^[A-Za-z0-9._:/-]{1,160}$"#, options: .regularExpression) != nil else {
            verified = []
            return
        }
        let source = ReservationModelSource(version: last.taskVersion, model: last.model, runID: runID)
        var supported: [Supported] = []
        func check(_ field: Field, _ value: Value, _ span: Span?) {
            guard let span, span.quote.utf16.count <= 300 else { return }
            let text = SpanNormalization.normalizeSpanText(span.quote)
            let audit = response.verification.spans.filter { $0.factPath == field.rawValue }
            guard text.count >= 4, audit.count == 1, let audit = audit.first,
                  audit.verified, audit.page == span.page,
                  audit.quote.map(SpanNormalization.normalizeSpanText) == text,
                  let match = sent.lines.first(where: {
                      $0.id.page == span.page && SpanNormalization.normalizeSpanText($0.text) == text
                  }),
                  Self.supports(field, value: value, text: text) else { return }
            // A user can omit lines for privacy. That must not turn a second
            // different price on the original into a single uncontested price.
            if let otherLabel = Self.competingLabels[field],
               original.lines.contains(where: {
                   let other = SpanNormalization.normalizeSpanText($0.text)
                   return other != text && Self.matches(other, otherLabel)
               }) { return }
            let anchor = ReservationAnchor(field: field, page: span.page, line: match.id.line, model: source)
            supported.append(.init(hint: .init(anchor: anchor, excerpt: match.text, used: true), value: value))
        }

        let result = response.output
        if let v = result.vendor { check(.vendor, .text(v.value), v.span) }
        if let v = result.kind { check(.kind, .kind(.init(rawValue: v.value.rawValue)), v.span) }
        if let v = result.equipment { check(.equipment, .text(v.value), v.span) }
        if let v = result.fromCity { check(.fromCity, .text(v.value), v.span) }
        if let v = result.toCity { check(.toCity, .text(v.value), v.span) }
        if let v = result.coverage { check(.coverage, .text(v.value), v.span) }
        if let v = result.total { check(.total, .amount(v.value), v.span) }
        if let v = result.hours { check(.hours, .hours(v.value), v.span) }
        if let v = result.workers, let count = Int(exactly: v.value) { check(.workers, .crew(count), v.span) }
        let start = result.startWindow?.value.earliestOn
        let end = result.endWindow?.value.latestOn
        let ordered = start.flatMap { a in end.map { CalendarDateMath.daysBetween(a, $0) >= 0 } } ?? true
        if ordered && response.verification.dates.allSatisfy(\.passed) {
            if let v = result.startWindow { check(.startWindow, .date(v.value), v.span) }
            if let v = result.endWindow { check(.endWindow, .date(v.value), v.span) }
        }
        verified = supported
    }

    private static let totalLabel = #"^(?:(?:grand|reservation|booking|estimated|rental) )?total(?: charges?)?(?:\s*:\s*|\s+)"#
    private static let coverageLabel = #"^(?:coverage(?: selected)?|protection(?: plan)?|insurance)\s*[:-]\s*"#
    private static let companyLabel = #"^(?:vendor|(?:rental )?company|(?:moving help )?provider)\s*[:-]\s*"#
    private static let workerLabel = #"^(?:crew size|helpers|workers|movers)\s*[:-]\s*"#
    private static let hoursLabel = #"^(?:(?:booked|labor) )?hours\s*[:-]\s*"#
    private static let competingLabels: [Field: String] = [
        .total: totalLabel, .coverage: coverageLabel, .vendor: companyLabel,
        .startWindow: #"^(?:pick[- ]?up|start|service|delivery of empty container|job)(?: date| window)\s*[:-]"#,
        .endWindow: #"^(?:return|end|collection|drop[- ]?off)(?: date| window)\s*[:-]"#,
        .workers: #"^(?:(?:crew size|helpers|workers|movers)\s*[:-]|\d+\s+(?:helpers?|movers?|workers?)\b)"#,
        .hours: #"^(?:(?:(?:booked|labor) )?hours\s*[:-]|\d+ (?:helpers?|movers?|workers?) for \d)"#,
    ]
    private static let services: [ReservationTermsKind: String] = [
        .truck: #"\btruck\b"#, .trailer: #"\btrailer\b"#, .container: #"\b(?:container|u[- ]?box|pods)\b"#,
        .labor: #"\b(?:labor|moving help|loading|unloading|helpers?)\b"#, .storage: #"\bstorage\b"#, .other: #"\bother\b"#,
    ]
    private static func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }
    private static func removing(_ text: String, _ pattern: String) -> String? {
        guard let prefix = text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) else { return nil }
        return String(text[prefix.upperBound...]).trimmingCharacters(in: .whitespaces)
    }

    private static func supports(_ field: Field, value: Value, text: String) -> Bool {
        func body(_ label: String) -> String? { removing(text, label) }
        func exact(_ name: String, label: String, max: Int) -> Bool {
            let normalized = SpanNormalization.normalizeSpanText(name)
            guard (1...max).contains(name.utf16.count), name == name.trimmingCharacters(in: .whitespacesAndNewlines),
                  ClassERedaction.redactClassE(name.precomposedStringWithCompatibilityMapping) == name.precomposedStringWithCompatibilityMapping,
                  !name.unicodeScalars.contains(where: { $0.properties.isBidiControl || CharacterSet.controlCharacters.contains($0) }),
                  !["pending", "tbd", "unknown", "not stated", "n/a"].contains(normalized.lowercased()) else { return false }
            return normalized == body(label)
        }
        switch (field, value) {
        case let (.vendor, .text(name)):
            if matches(name, #"^(?:u[- ]?haul|u[- ]?box|pods|penske(?: truck rental)?|moving help)$"#),
               (name == text || text.lowercased().hasPrefix(name.lowercased() + " ")) { return true }
            return name.contains(where: \.isLetter) && exact(name, label: companyLabel, max: 160)
        case let (.kind, .kind(kind)):
            guard matches(text, #"^(?:service(?: type| description)?|equipment(?: type)?|reserved equipment|rental type|vehicle|(?:truck|trailer|container) size)\s*[:-]"#),
                  !matches(text, #"\b(?:optional|offered|cancelled|canceled|declined)\b"#) else { return false }
            return services.compactMap { matches(text, $0.value) ? $0.key : nil } == [kind]
        case let (.equipment, .text(size)):
            return exact(size, label: #"^(?:equipment(?: size)?|(?:truck|trailer|container) size|service description|reserved equipment|vehicle)\s*[:-]\s*"#, max: 120)
        case let (.coverage, .text(wording)):
            return exact(wording, label: coverageLabel, max: 300)
        case let (.fromCity, .text(city)), let (.toCity, .text(city)):
            let label = field == .fromCity
                ? #"^(?:pick[- ]?up|from|origin|loading|service|job)(?: city)?\s*[:-]\s*"#
                : #"^(?:drop[- ]?off|to|destination|unloading|return)(?: city)?\s*[:-]\s*"#
            guard let enough = body(label), let accepted = try? ReservationInput.city(city), accepted == city else { return false }
            return SpanNormalization.normalizeSpanText(city) == enough.replacingOccurrences(of: #",\s*[A-Z]{2}$"#, with: "", options: .regularExpression)
        case let (.total, .amount(total)):
            guard let number = body(totalLabel), MoveMoney.isValid(total) else { return false }
            return OfferReading.labeledAmount(number) == total
        case let (.hours, .hours(hours)):
            if let amount = body(hoursLabel) { return (try? ReservationInput.hours(amount)) == hours }
            return crewDetails(text)?.hours == hours
        case let (.workers, .crew(workers)):
            if let amount = body(workerLabel) { return (try? ReservationInput.workers(amount)) == workers }
            return crewDetails(text)?.workers == workers
        case let (.startWindow, .date(dates)), let (.endWindow, .date(dates)):
            let label = field == .startWindow
                ? #"^(?:pick[- ]?up|start|service|delivery of empty container|job)(?: date| window)?\s*[:-]\s*"#
                : #"^(?:return|end|collection|drop[- ]?off)(?: date| window)?\s*[:-]\s*"#
            guard let date = body(label) else { return false }
            return matchesWindow(date, dates)
        default: return false
        }
    }

    static func crewDetails(_ text: String) -> (workers: Int, hours: Double?)? {
        guard matches(text, #"^\d{1,3}\s+(?:helpers?|movers?|workers?)(?:\s+for\s+\d{1,3}(?:[.]\d{1,2})?\s+(?:hours?|hrs?))?$"#) else { return nil }
        let words = text.split(whereSeparator: \.isWhitespace)
        guard let first = words.first, let crew = try? ReservationInput.workers(String(first)) else { return nil }
        if words.count == 5, let hours = try? ReservationInput.hours(String(words[3])) {
            return (crew, hours)
        }
        return (crew, nil)
    }

    private static func matchesWindow(_ source: String, _ value: DateWindow) -> Bool {
        let parts = source.lowercased().replacingOccurrences(of: " - ", with: " to ").components(separatedBy: " to ")
        guard (1...2).contains(parts.count), let first = parts.first, let last = parts.last,
              CalendarDateMath.daysBetween(value.earliestOn, value.latestOn) >= 0,
              value.flexibility == (value.earliestOn == value.latestOn ? .exact : .flexible) else { return false }
        func date(_ raw: String, _ day: CalendarDate) -> Bool {
            guard day.year >= 1900 else { return false }
            if raw == day.description { return true }
            guard matches(raw, #"^(?:\d{1,2}/\d{1,2}/\d{4}|[A-Z]{3,9}\.?\s+\d{1,2},?\s+\d{4})$"#) else { return false }
            return ValueQuoteMatch.quoteContainsDate(raw, day.description, raw)
        }
        return date(first, value.earliestOn) && date(last, value.latestOn)
    }
}

#if DEBUG || (SWIFT_PACKAGE && os(macOS))
extension ReservationDocument {
    /// Demonstrates headings and combined labor counts in the offline gateway.
    /// Every fixture value is taken from the caller's own selected lines.
    public func demoResponse() -> ExtractRentalReservationResponse {
        var vendor: SourcedText?
        var crew: SourcedNumber?
        var hours: SourcedNumber?
        var checks: [FactSpanCheck] = []
        for line in lines {
            let span = Span(page: line.id.page, quote: line.text)
            func record(_ key: String) {
                checks.append(.init(factPath: key, page: span.page, quote: span.quote, verified: true, reason: nil))
            }
            if vendor == nil, let brand = ["Penske Truck Rental", "U-Haul", "U-Box", "PODS", "Moving Help"].first(where: {
                line.text == $0 || line.text.hasPrefix($0 + " ")
            }) {
                vendor = .init(value: brand, span: span)
                record("vendor")
            }
            if crew == nil, let counts = ReservationVerification.crewDetails(line.text) {
                crew = .init(value: Double(counts.workers), span: span)
                record("workers")
                if let number = counts.hours {
                    hours = .init(value: number, span: span)
                    record("hours")
                }
            }
        }
        return .init(output: .init(vendor: vendor, kind: nil, equipment: nil, fromCity: nil, toCity: nil,
                                   startWindow: nil, endWindow: nil, coverage: nil, hours: hours, workers: crew, total: nil),
                     verification: .init(spans: checks, arithmetic: [], dates: []),
                     attempts: [.init(task: "extract_rental_reservation", taskVersion: "2", adapter: "fake", model: "demo",
                                      inputTokens: 0, outputTokens: 0, costMicroUsd: 0, latencyMs: 0, outcome: .valid)])
    }
}
#endif
