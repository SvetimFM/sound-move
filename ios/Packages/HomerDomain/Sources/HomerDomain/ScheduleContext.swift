import Foundation
import HomerContracts

/// A location can withdraw a proposed day. The warning is intentionally
/// incapable of holding the line text, a replacement date or a contact.
public struct ScheduleConcern: Sendable, Hashable, Identifiable {
    public enum Field: String, Sendable, CaseIterable {
        case pickup, delivery, cancellationOn, startWindow, endWindow
        public var label: String {
            switch self {
            case .pickup: "Pickup"
            case .delivery: "Delivery"
            case .cancellationOn: "Cancel by"
            case .startWindow: "Start date"
            case .endWindow: "End date"
            }
        }
    }

    public struct Location: Hashable, Sendable {
        public let page: Int?
        public let line: Int
        public var description: String {
            if let page { return "page \(page), line \(line)" }
            return "line \(line)"
        }
    }
    public let field: Field
    public let anchor: Location
    public enum Check: Hashable, Sendable {
        case line(Location)
        case image(Int)
        case incomplete
    }
    public let check: Check
    public var other: Location? {
        if case .line(let written) = check { return written }
        return nil
    }
    public var pageToCheck: Int? {
        switch check {
        case .line(let other): other.page
        case .image(let number): number
        case .incomplete: anchor.page
        }
    }
    public fileprivate(set) var count: Int
    public fileprivate(set) var limited: Bool
    public var id: Field { field }

    public var explanation: String {
        switch check {
        case .incomplete:
            return
                "\(field.label) left open. Some pages could not be checked. Review the entire PDF before entering a date."
        case .image(let page):
            return
                "\(field.label) left open. The page image could not confirm this date. Check page \(page) in the original."
        case .line(let other):
            if limited {
                return
                    "\(field.label) · The schedule check could not cover the whole document. Review the original before entering a date."
            }
            return "\(field.label) · Compare \(anchor.description) and \(other.description). The date may have changed."
                + (count > 1 ? " Check all other mentions too." : "")
        }
    }
}

extension OfferField {
    var scheduleField: ScheduleConcern.Field? {
        switch self {
        case .pickup: .pickup
        case .delivery: .delivery
        case .cancel: .cancellationOn
        default: nil
        }
    }
}
extension ReservationField {
    var scheduleField: ScheduleConcern.Field? {
        switch self {
        case .startWindow: .startWindow
        case .endWindow: .endWindow
        default: nil
        }
    }
}

struct ScheduleSource: Sendable {
    let field: ScheduleConcern.Field
    let position: ScheduleConcern.Location
    let window: DateWindow?
    init(_ field: ScheduleConcern.Field, page: Int? = nil, line: Int, window: DateWindow? = nil) {
        self.window = window
        self.field = field
        position = .init(page: page, line: line)
    }
}

/// Run on the supplied lines BEFORE private or unsupported text is
/// discarded. This is an independent veto, not a way to extract new facts.
struct ScheduleContext {
    typealias Field = ScheduleConcern.Field
    typealias Location = ScheduleConcern.Location
    private typealias W = ScheduleWords

    let issues: [ScheduleConcern]
    func contains(_ field: Field?) -> Bool {
        guard let field else { return false }
        return issues.contains { $0.field == field }
    }

    init(
        _ pages: [(Int?, String)], sources: [ScheduleSource], rental: Bool = false,
        surrounding: [ScheduleSource] = [], rendered: AgreementPageScan? = nil
    ) {
        guard !sources.isEmpty else {
            issues = []
            return
        }
        let sources = sources.sorted {
            ($0.position.page ?? 0, $0.position.line) < ($1.position.page ?? 0, $1.position.line)
        }
        var active: [Field: Location] = [:]
        var positions: [Location: Field] = [:]
        for item in sources {
            if active[item.field] == nil { active[item.field] = item.position }
            positions[item.position] = item.field
        }
        // A pickup can belong to both the move and truck readers. Respect
        // the nearest label even when it belongs only to the other reader.
        // Still inspect it for a named conflict (for example, two pickups).
        var outside = Set(surrounding.map(\.position))
        outside.subtract(positions.keys)
        let first = sources[0]
        var previous: Field? =
            outside.contains {
                ($0.page ?? 0, $0.line) < (first.position.page ?? 0, first.position.line)
            } ? nil : first.field
        var count = 0
        var concerns: [Field: ScheduleConcern] = [:]
        let all = Set(active.keys)
        outer: for (page, text) in pages {
            for (index, row) in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated() {
                guard !row.isEmpty else { continue }
                let position = Location(page: page, line: index + 1)
                if let marker = positions[position] {
                    previous = marker
                    continue
                }
                if outside.contains(position) { previous = nil }
                if row.allSatisfy(\.isWhitespace) { continue }
                count += 1
                let limited = count > 16_384 || row.utf8.count > 4096
                let selected: Set<Field>
                if limited {
                    selected = all
                } else {
                    switch Self.risk(String(row), rental: rental) {
                    case .none: continue
                    case .adjacent:
                        guard let previous else { continue }
                        selected = [previous]
                    case .named(let keys): selected = keys
                    }
                }
                for field in selected {
                    guard let ref = active[field] else { continue }
                    var issue =
                        concerns[field]
                        ?? ScheduleConcern(field: field, anchor: ref, check: .line(position), count: 0, limited: false)
                    issue.count += 1
                    if limited { issue.limited = true }
                    concerns[field] = issue
                }
                if count > 16_384 { break outer }
            }
        }
        if let rendered {
            let image = rendered.schedule(for: pages)
            for source in sources where concerns[source.field] == nil {
                let objection: ScheduleConcern.Check?
                if let image { objection = image.check(source) } else { objection = .incomplete }
                guard let objection else { continue }
                concerns[source.field] = ScheduleConcern(
                    field: source.field, anchor: source.position, check: objection, count: 1,
                    limited: objection == .incomplete)
            }
        }
        issues = Field.allCases.compactMap { concerns[$0] }
    }

    static func unrelated(_ raw: String) -> Bool {
        guard raw.utf8.count <= 4096 else { return false }
        if case .none = risk(raw, rental: false) { return true }
        return false
    }

    private enum Signal {
        case none, adjacent
        case named(Set<Field>)
    }

    /// Fold accents and identify clipped or reordered labels only for
    /// withholding a suggestion. Never pass this spelling to a field parser.
    private static func clean(_ input: String) -> (String, Bool) {
        var output = String.UnicodeScalarView()
        var space = false
        var unsafe = false
        for c in input.lowercased().decomposedStringWithCompatibilityMapping.unicodeScalars {
            switch c.properties.generalCategory {
            case .control where c.value == 9:
                space = true
                continue
            case .control, .format, .surrogate:
                unsafe = true
                continue
            case .nonspacingMark, .spacingMark, .enclosingMark: continue
            default: break
            }
            let word = W.lookalikes[c] ?? c
            if word != c { unsafe = true }
            guard (97...122).contains(word.value) || (48...57).contains(word.value) else {
                space = true
                continue
            }
            if !output.isEmpty && space { output.append(" ") }
            space = false
            output.append(word)
        }
        return (String(output), unsafe)
    }

    private static func risk(_ raw: String, rental: Bool) -> Signal {
        let (words, unsafe) = clean(raw)
        guard !words.isEmpty else { return .none }
        let range = NSRange(location: 0, length: words.utf16.count)
        func has(_ re: NSRegularExpression) -> Bool {
            re.firstMatch(in: words, range: range) != nil
        }
        if !unsafe && has(W.notice) { return .none }
        var named = Set<Field>()
        let deadline = has(W.deadline)
        if rental {
            if has(W.pickup) || has(W.start) { named.insert(.startWindow) }
            if has(W.end) { named.insert(.endWindow) }
        } else {
            if has(W.pickup) { named.insert(.pickup) }
            if has(W.delivery) && !words.contains("empty container") { named.insert(.delivery) }
            if deadline { named.insert(.cancellationOn) }
        }
        let spelled = raw.precomposedStringWithCompatibilityMapping
        let day =
            has(W.day) || has(W.weekday) || has(W.relative)
            || (spelled.contains("/")
                && W.shortDay.firstMatch(in: spelled, range: NSRange(spelled.startIndex..., in: spelled)) != nil)
        let changed = has(W.changedService) || has(W.scheduledChange)
        let other = has(W.other)
        if has(W.unaffected) && !changed && !day { return .none }
        if !changed && !deadline
            && (has(W.independent) || (has(W.transaction) && !(day && has(W.dateTopic) && !named.isEmpty)))
        {
            return .none
        }
        if has(W.noFee) && !day { return .none }
        let signal = changed || has(W.uncertain) || has(W.negative) || has(W.update)
        if !named.isEmpty {
            if (deadline && !other) || day || signal || unsafe || has(W.dateTopic) || has(W.singleService) {
                return .named(named)
            }
            return .none
        }
        if has(W.start) || has(W.end) || (rental && (deadline || has(W.delivery))) { return .none }
        if has(W.schedule) && (signal || day || has(W.superseded) || words.contains("estimates")) {
            return .named(rental ? [.startWindow, .endWindow] : [.pickup, .delivery])
        }
        if has(W.superseded) { return .named(Set(Field.allCases)) }
        if other { return .none }
        if has(W.exclusive) || has(W.bareDay)
            || (has(W.asLead) && (day || signal || has(W.dateTopic) || has(W.orNumber))) || (day && (signal || unsafe))
            || (has(W.dateTopic) && signal)
        {
            return .adjacent
        }
        return .none
    }
}
