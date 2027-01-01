import Foundation
import HomerContracts

/// A local proposal for a single pickup or delivery line. A year inferred
/// from an existing plan must be explicitly reviewed. No message body persists.
public struct DateHint: Sendable, Identifiable, Equatable {
    public let kind: MoveBookingRecordedKind
    public let window: DateWindow
    public let line: Int
    public let inferredYear: Bool
    public internal(set) var confirmedWeekday = false
    var relatedDay: CalendarDate? = nil
    public var id: String { kind.rawValue }
    public var explanation: String {
        if confirmedWeekday { return "Line \(line) · You chose the calendar date for this weekday." }
        return "Line \(line)" + (inferredYear ? " · Year inferred from your plan. Check the year." : "")
    }
}

public struct DateMessage: Sendable, Equatable {
    public let hints: [DateHint]
    public let warnings: [String]
    public let questions: [WeekdayChange]

    public init(_ text: String, pickup: DateWindow?, delivery: DateWindow?) throws {
        guard text.utf8.count <= 40_000 else { throw DateChangeError.message }
        var matches: [MoveBookingRecordedKind: [DateHint]] = [:]
        var refused = Set<MoveBookingRecordedKind>()
        var proposed: [MoveBookingRecordedKind: [WeekdayChange]] = [:]
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        var stop = lines.count
        var uncertainBoundary = false
        for (i, raw) in lines.enumerated() {
            let input = raw.trimmingCharacters(in: .whitespaces)
            if IncomingMessage.startsHistory(input) {
                stop = i
                uncertainBoundary = IncomingMessage.mayBeOrigin(input, after: lines.dropFirst(i + 1))
                break
            }
            guard !input.isEmpty else { continue }
            let found = DateLine.services(input)
            guard !found.isEmpty else { continue }
            guard found.count == 1 else { continue }
            guard input.utf16.count <= 280,
                !raw.unicodeScalars.contains(where: {
                    $0.properties.isBidiControl || $0.properties.generalCategory == .format
                }),
                ClassERedaction.redactClassE(input.precomposedStringWithCompatibilityMapping)
                    == input.precomposedStringWithCompatibilityMapping
            else {
                refused.formUnion(found)
                continue
            }
            guard let kind = found.first else { continue }
            let reference = kind == .pickup ? pickup : delivery
            guard let value = DateLine.value(input, kind: kind) else {
                let explicit = input.prefix(64).firstIndex(of: ":").flatMap { colon in
                    OfferField.labels[
                        input[..<colon].lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")]?
                        .scheduleField
                }
                if explicit != nil || !ScheduleContext.unrelated(input) { refused.insert(kind) }
                continue
            }
            if let change = WeekdayChange(value, kind: kind, reference: reference, line: i + 1) {
                proposed[kind, default: []].append(change)
                continue
            }
            guard let (dates, inferred) = Self.extract(value, reference: reference) else {
                refused.insert(kind)
                continue
            }
            let dependsOnDay = inferred || value.hasPrefix("from ") || value.contains(" instead of ")
            matches[kind, default: []].append(
                .init(
                    kind: kind, window: dates, line: i + 1, inferredYear: inferred,
                    relatedDay: dependsOnDay ? reference?.earliestOn : nil))
        }
        var sources = [ScheduleSource]()
        for kind: MoveBookingRecordedKind in [.pickup, .delivery] {
            let field: ScheduleConcern.Field = kind == .pickup ? .pickup : .delivery
            sources += (matches[kind] ?? []).map { ScheduleSource(field, line: $0.line) }
            sources += (proposed[kind] ?? []).map { ScheduleSource(field, line: $0.line) }
        }
        let latest = lines.prefix(stop).joined(separator: "\n")
        let schedule = ScheduleContext([(nil, latest)], sources: sources)
        var hints: [DateHint] = []
        var warnings: [String] = []
        var questions = [WeekdayChange]()
        for kind: MoveBookingRecordedKind in [.pickup, .delivery] {
            let options = matches[kind] ?? []
            let weeks = proposed[kind] ?? []
            if let issue = schedule.issues.first(where: { $0.field == (kind == .pickup ? .pickup : .delivery) }) {
                warnings.append(issue.explanation)
                continue
            }
            if uncertainBoundary && (!options.isEmpty || !weeks.isEmpty) {
                warnings.append(
                    "Confirm the \(kind.label.lowercased()) date by hand. Part of the route may look like an older message."
                )
                continue
            }
            guard !refused.contains(kind), Set(options.map(\.window)).count <= 1,
                Set(weeks.map(\.requested)).count <= 1, weeks.isEmpty || options.isEmpty
            else {
                warnings.append(
                    "Check \(kind.label.lowercased()) by hand. The message has unclear or conflicting dates.")
                continue
            }
            if let hint = options.first { hints.append(hint) }
            if let question = weeks.first { questions.append(question) }
        }
        self.questions = questions
        if questions.isEmpty && hints.isEmpty && warnings.isEmpty {
            warnings.append("No clear date lines found. Enter the dates below.")
        }
        self.hints = hints
        self.warnings = warnings
    }

    private static func extract(_ value: String, reference: DateWindow?) -> (DateWindow, Bool)? {
        var remainder = value
        var assumedEarlierYear = false
        // "from ... to ..." names a change, not a two-day service window.
        if remainder.hasPrefix("from ") {
            let pair = remainder.dropFirst(5).components(separatedBy: " to ")
            guard pair.count == 2, let reference, reference.flexibility == .exact,
                let old = day(pair[0], reference: reference), old.0 == reference.earliestOn,
                reference.earliestOn == reference.latestOn
            else { return nil }
            assumedEarlierYear = old.1
            remainder = pair[1]
        } else if remainder.contains(" instead of ") {
            let pair = remainder.components(separatedBy: " instead of ")
            guard pair.count == 2, let reference, reference.flexibility == .exact,
                reference.earliestOn == reference.latestOn,
                let old = day(pair[1], reference: reference), old.0 == reference.earliestOn
            else { return nil }
            assumedEarlierYear = old.1
            remainder = pair[0]
        }
        let parts = remainder.replacingOccurrences(of: " – ", with: " to ").replacingOccurrences(
            of: " - ", with: " to "
        )
        .replacingOccurrences(of: " through ", with: " to ").components(separatedBy: " to ")
        guard (1...2).contains(parts.count), let (first, inferred) = day(parts[0], reference: reference) else {
            return nil
        }
        let end: CalendarDate
        var missingYear = inferred || assumedEarlierYear
        if parts.count == 2 {
            guard let (last, other) = day(parts[1], reference: reference),
                CalendarDateMath.daysBetween(first, last) >= 0
            else { return nil }
            end = last
            missingYear = missingYear || other
        } else {
            end = first
        }
        return (.init(earliestOn: first, latestOn: end, flexibility: first == end ? .exact : .flexible), missingYear)
    }

    private static func day(_ raw: String, reference: DateWindow?) -> (CalendarDate, Bool)? {
        let text = raw.trimmingCharacters(in: .whitespaces)
        if text.range(of: #"^[0-9]{4}-[0-9]{2}-[0-9]{2}$"#, options: .regularExpression) != nil {
            guard let number = OfferReading.labeledWindow(text, single: true)?.earliestOn, number.year <= 2199 else {
                return nil
            }
            return (number, false)
        }
        // 6/7 may mean two different days. Only take US slash format when
        // the second component could not be a month.
        if text.range(of: #"^[0-9]{1,2}/[0-9]{1,2}/[0-9]{4}$"#, options: .regularExpression) != nil {
            guard let number = OfferReading.labeledWindow(text, single: true)?.earliestOn,
                number.day > 12, number.year <= 2199
            else { return nil }
            return (number, false)
        }
        let monthNames = DateVocabulary.months
        let week = DateVocabulary.days
        var words = text.replacingOccurrences(of: ", ", with: " ").split(separator: " ").map(String.init)
        var weekday: Int?
        if let first = words.first, let index = week.firstIndex(where: { first == $0 || first == String($0.prefix(3)) })
        {
            weekday = index + 1
            words.removeFirst()
        }
        guard (2...3).contains(words.count),
            let position = monthNames.firstIndex(where: { words[0] == $0 || words[0] == String($0.prefix(3)) }),
            words[1].range(of: #"^[0-9]{1,2}$"#, options: .regularExpression) != nil,
            let day = Int(words[1])
        else { return nil }
        let inferred = words.count == 2
        let years: [Int]
        if inferred {
            guard let reference, reference.flexibility == .exact, reference.earliestOn == reference.latestOn else {
                return nil
            }
            let year = reference.earliestOn.year
            years = [year - 1, year, year + 1]
        } else {
            guard words[2].count == 4, let year = Int(words[2]) else { return nil }
            years = [year]
        }
        let dates = years.compactMap { year -> CalendarDate? in
            guard (1900...2199).contains(year),
                let candidate = OfferReading.labeledWindow(
                    String(format: "%04d-%02d-%02d", year, position + 1, day),
                    single: true)?.earliestOn
            else { return nil }
            if let reference, inferred, abs(CalendarDateMath.daysBetween(reference.earliestOn, candidate)) > 60 {
                return nil
            }
            if let weekday {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = .gmt
                guard calendar.component(.weekday, from: candidate.noon(zone: .gmt)) == weekday else { return nil }
            }
            return candidate
        }
        guard dates.count == 1 else { return nil }
        return (dates[0], inferred)
    }
}
