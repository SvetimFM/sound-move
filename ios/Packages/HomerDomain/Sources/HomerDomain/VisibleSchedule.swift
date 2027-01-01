import Foundation
import HomerContracts

/// A printed label can corroborate or block a date proposed from the
/// original text. Only field, day and page survive the local comparison.
/// There is no way to request a suggestion from these observations.
struct VisibleSchedule: Sendable {
    private typealias Field = ScheduleConcern.Field
    private var claims = [Field: [ScheduleSource]]()
    private var reopen = [Field: Int]()
    private var interrupted = false

    // Ordinary document review can skip OCR for a page set with no possible
    // date proposals and no money. Include all headings the optional booking
    // reader can recognize, even those excluded from the local form.
    static func mayContainDates(_ text: String) -> Bool {
        text.split(whereSeparator: \.isNewline).contains { row in
            guard row.utf8.contains(where: { (48...57).contains($0) }),
                let label = label(row)
            else { return false }
            return !label.fields.isEmpty
        }
    }

    private struct Label {
        let fields: [Field]
        let optionalRental: Bool
        let raw: Substring
    }

    private static let alternativeStart: Set<String> = [
        "pickup", "pick-up", "pick up", "start", "service", "delivery of empty container", "job",
        "job date", "pick up date", "pick up window", "delivery of empty container date",
        "delivery of empty container window",
    ]
    private static let alternativeEnd: Set<String> = [
        "return", "end", "collection", "drop off", "dropoff", "drop-off", "drop off date", "drop off window",
        "dropoff date", "dropoff window",
    ]

    private static func label(_ row: Substring) -> Label? {
        // The first colon or a separated dash introduces a value. Preserve
        // hyphens in the field itself and in calendar dates.
        let prefix = row.prefix(64)
        guard let mark = prefix.firstIndex(of: ":") ?? prefix.range(of: " - ")?.lowerBound else { return nil }
        let key = prefix[..<mark].lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        var fields: [Field] = []
        if let role = OfferField.labels[key]?.scheduleField { fields.append(role) }
        let rental = ReservationField.labels[key]?.scheduleField
        if let rental {
            fields.append(rental)
        } else if alternativeStart.contains(key) {
            fields.append(.startWindow)
        } else if alternativeEnd.contains(key) {
            fields.append(.endWindow)
        }
        guard !fields.isEmpty else { return nil }
        let raw = row[mark...].dropFirst(row[mark] == ":" ? 1 : 3)
        return Label(fields: fields, optionalRental: rental == nil, raw: raw)
    }

    private mutating func record(_ row: Substring, page: Int, line: Int) {
        guard let heading = Self.label(row) else { return }
        let raw = String(heading.raw)
        let clean = !row.unicodeScalars.contains {
            $0.properties.generalCategory == .format || $0.properties.isBidiControl
                || ($0.value != 9 && CharacterSet.controlCharacters.contains($0))
        }
        var text = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if text.last == "." { text.removeLast() }
        for field in heading.fields where reopen[field] == nil {
            guard clean, let days = OfferReading.agreementWindow(text, single: field == .cancellationOn) else {
                // The optional aliases include city names ("Return:
                // Bellevue") and service names ("Service: Truck"). All
                // rows still pass through the contextual check.
                if heading.optionalRental && (field == .startWindow || field == .endWindow) { continue }
                reopen[field] = page
                continue
            }
            guard claims[field, default: []].count < 5 else {
                reopen[field] = page
                continue
            }
            claims[field, default: []].append(ScheduleSource(field, page: page, line: line, window: days))
        }
    }

    init(pages: [(Int?, String)]) {
        var count = 0
        for (page, text) in pages {
            guard let page else {
                interrupted = true
                return
            }
            for (index, row) in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated()
            where !row.isEmpty {
                count += 1
                guard row.utf8.count <= 4096, count <= 16_384 else {
                    interrupted = true
                    return
                }
                record(row, page: page, line: index + 1)
            }
        }
        let offer = [Field.pickup, .delivery, .cancellationOn].flatMap { claims[$0] ?? [] }
        let booking = [Field.startWindow, .endWindow].flatMap { claims[$0] ?? [] }
        for scan in [
            ScheduleContext(pages, sources: offer, surrounding: booking),
            ScheduleContext(pages, sources: booking, rental: true, surrounding: offer),
        ] {
            for issue in scan.issues where reopen[issue.field] == nil {
                reopen[issue.field] = issue.pageToCheck
                if issue.limited { interrupted = true }
            }
        }
    }

    /// Match against the explicitly marked position. Whitespace may
    /// change in a PDF. A hidden character or a line break cannot splice
    /// together separate facts or remove a preceding negation.
    func includes(_ claim: SourcedDateWindow, field: ScheduleConcern.Field, pageText: String) -> Bool {
        guard let span = claim.span, span.quote.utf16.count <= 4096,
            !span.quote.contains(where: \.isNewline),
            !span.quote.unicodeScalars.contains(where: {
                $0.properties.generalCategory == .format || $0.properties.isBidiControl
                    || ($0.value != 9 && CharacterSet.controlCharacters.contains($0))
            }), let group = claims[field]
        else { return false }
        let possible = Set(
            group.filter { $0.position.page == span.page && $0.window == claim.value }.map { $0.position.line })
        guard !possible.isEmpty else { return false }
        let quote = SpanNormalization.normalizeWhitespace(span.quote)
        return pageText.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated().contains {
            n, line in
            possible.contains(n + 1)
                && SpanNormalization.normalizeWhitespace(String(line)).utf8.elementsEqual(quote.utf8)
        }
    }

    func check(_ source: ScheduleSource) -> ScheduleConcern.Check? {
        check(source.field, window: source.window, page: source.position.page)
    }

    func check(_ field: ScheduleConcern.Field, window: DateWindow?, page: Int?) -> ScheduleConcern.Check? {
        guard !interrupted, let page, let window else { return .incomplete }
        if let conflict = reopen[field] { return .image(conflict) }
        guard let group = claims[field], group.contains(where: { $0.position.page == page }) else {
            return .image(page)
        }
        if let clash = group.first(where: { $0.window != window }) { return .image(clash.position.page ?? page) }
        return nil
    }
}
