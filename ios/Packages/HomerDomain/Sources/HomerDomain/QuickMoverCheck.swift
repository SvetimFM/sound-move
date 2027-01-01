import Foundation

/// An independent, unsaved comparison for one company on one offer.
/// The only links are agency URLs. Neither expressions nor comparisons establish
/// a caller's identity, a permit's currency or the authority to perform a job.
public struct QuickMoverCheck: Sendable {
    public typealias Phrase = MoverWords.Phrase
    public typealias Question = MoverWords.Question
    public typealias Detail = MoverWords.Detail
    private typealias Pattern = MoverWords.Pattern

    public struct Row: Equatable, Sendable {
        public let status: Phrase
        public var active: Bool { status == .active }
        public let permit: String
        public let temporary: Bool
    }
    public struct Pair: Equatable, Identifiable, Sendable {
        public let id: Phrase
        public let result: Phrase
    }
    public struct Report: Equatable, Sendable {
        public let row: Row?
        public let pairs: [Pair]
        public let alerts: [Phrase]
        public let tasks: [Phrase]
    }

    public private(set) var listing: Listing?
    public private(set) var multiple: PermitReview?

    public func displayAlert(_ key: Phrase) -> Phrase {
        multiple != nil && key == .noListing ? .severalPending : key
    }

    public private(set) var pasted = false
    public private(set) var usingListing = false

    /// A resident initiates each read. The source text is never a detail field.
    public mutating func pasteListing(_ text: String) {
        guard numberLabel != nil else { return }
        let previous = self
        defer { keepHistory(previous) }
        reset()
        let selection = Self.selection(route: self[.route], text: text)
        listing = selection?.listing
        multiple = selection?.multiple
        pasted = true
        usingListing = false
    }
    public mutating func removeListing() {
        guard pasted else { return }
        let previous = self
        defer { keepHistory(previous) }
        reset()
        clearListing()
    }
    private mutating func clearListing() {
        listing = nil
        multiple = nil
        pasted = false
        usingListing = false
    }
    public mutating func useListing(_ enabled: Bool) {
        guard listing != nil, listing?.stamp?.kind != .impossible, usingListing != enabled else { return }
        let previous = self
        defer { keepHistory(previous) }
        reset()
        usingListing = enabled
    }
    public func fromListing(_ field: Detail) -> String? {
        guard let listing, listing.stamp?.kind != .impossible, usingListing, self[field].utf8.allSatisfy({ $0 == 32 }) else { return nil }
        switch field {
        case .registryName: return listing.name
        case .registryNumber: return row == nil ? listing.number : nil
        case .registryPhone: return listing.phone
        default: return nil
        }
    }

    private var copyConflicts: Set<Phrase> {
        guard let listing, let numberLabel else { return [] }
        var conflicts = Set<Phrase>()
        if let row, row != listing.permit { conflicts.insert(.permit) }
        func check(_ key: Phrase, _ registry: Detail, _ offer: Detail, _ value: String?) {
            guard let value else { return }
            let fields = usingListing ? [registry] : [registry, offer]
            for field in fields where self[field].utf8.contains(where: { $0 != 32 }) {
                if Self.normalized(key, self[field]) != Self.normalized(key, value) { conflicts.insert(key) }
            }
        }
        check(.name, .registryName, .offerName, listing.name)
        check(numberLabel, .registryNumber, .offerNumber, listing.number)
        check(.phone, .registryPhone, .offerPhone, listing.phone)
        return conflicts
    }

    public var listingIssues: [Phrase] {
        guard let listing else { return [] }
        var issues: [Phrase] = []
        if listing.kind == .negativeText || listing.permit?.active == false { issues.append(.listingBlock) }
        if listing.accountInactive { issues.append(.inactiveAccount) }
        if listing.stamp?.kind == .impossible { issues.append(.dataInvalid) }
        if ((listing.kind == .carrierText || listing.kind == .permitText)
            && (self[.role] == .broker || self[.authority] == .brokerActive))
            || (listing.kind == .brokerText && (self[.role] == .carrier || self[.authority] == .carrierActive))
        {
            issues.append(.listingRole)
        }
        if !copyConflicts.isEmpty { issues.append(.listingDispute) }
        return issues
    }

    private var selections: [Question: Phrase] = [:]
    private var details: [Detail: String] = [:]
    public private(set) var source = false
    public private(set) var changed = false
    public private(set) var prior = false
    public init() {}
    public subscript(answer: Question) -> Phrase {
        selections[answer] ?? answer.options[0]
    }
    public subscript(field: Detail) -> String { details[field] ?? "" }

    public var numberLabel: Phrase? {
        switch self[.route] {
        case .wa: .permit
        case .us: .dot
        default: nil
        }
    }
    private var differentRoles: Bool {
        (self[.role] == .carrier && self[.authority] == .brokerActive)
            || (self[.role] == .broker && self[.authority] == .carrierActive)
    }
    private var concerns: Set<Phrase> {
        var active = Set<Phrase>()
        if multiple != nil { active.insert(.severalPending) }
        if self[.response] == .denied { active.insert(.denial) }
        if self[.complaints] == .concern { active.insert(.complaints) }
        if self[.authority] == .restricted { active.insert(.restricted) }
        if row?.active == false { active.insert(.block) }
        if differentRoles { active.insert(.role) }
        for issue in listingIssues
        where issue != .listingDispute || source || self[.authority] != .unknown || self[.response] != .waiting {
            active.insert(issue)
        }
        return active
    }
    private mutating func keepHistory(_ previous: Self) {
        if !previous.concerns.isSubset(of: concerns) { prior = true }
    }

    public var previewIssues: [Phrase] {
        guard let listing, let numberLabel else { return [] }
        var copy = self
        copy.usingListing = true
        var issues = copy.listingIssues
        func compare(_ type: Phrase, _ manual: Detail, _ value: String?, _ issue: Phrase) {
            guard let value, let a = Self.normalized(type, self[manual]), !a.isEmpty,
                let b = Self.normalized(type, value), !b.isEmpty
            else { return }
            if a != b { issues.append(issue) }
        }
        compare(.name, .offerName, listing.name, .nameDiff)
        compare(numberLabel, .offerNumber, listing.number, .numberDiff)
        compare(.phone, .offerPhone, listing.phone, .phoneDiff)
        return issues
    }
    private mutating func reset() {
        changed =
            changed || source || self[.authority] != .unknown || self[.complaints] != .open
            || self[.response] != .waiting
        source = false
        selections = [.route: self[.route], .role: self[.role]]
    }

    public mutating func enter(_ key: Detail, _ text: String) {
        // Capture an edit even if two spellings have the same canonical form.
        guard !self[key].utf8.elementsEqual(text.utf8) else { return }
        let previous = self
        defer { keepHistory(previous) }
        reset()
        details[key] = text
    }

    public mutating func confirmSource(_ checked: Bool) {
        guard source != checked else { return }
        let previous = self
        defer { keepHistory(previous) }
        reset()
        source = checked
        if checked {
            changed = false
            if previous[.response] == .denied { selections[.response] = .denied }
            if previous[.complaints] == .concern { selections[.complaints] = .concern }
            if previous[.authority] == .restricted { selections[.authority] = .restricted }
        }
    }

    public mutating func answer(_ key: Question, _ value: Phrase) {
        guard key.options.contains(value), value != self[key] else { return }
        let previous = self
        defer { keepHistory(previous) }
        if key == .route || key == .role {
            reset()
            details.removeAll()
            clearListing()
            selections[key] = value
            return
        }
        selections[key] = value
        if key == .authority && previous[.response] != .waiting {
            selections[.response] = .waiting
            changed = true
            if previous[.response] == .denied { prior = true }
        }
        if key == .response && value != .waiting && source { changed = false }
    }

    static func matches(_ pattern: String, _ text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
            let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
        else { return nil }
        return (1..<match.numberOfRanges).map { i in
            guard let range = Range(match.range(at: i), in: text) else { return "" }
            return String(text[range])
        }
    }
    static func clean(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping.split(separator: " ").joined(separator: " ")
    }

    // nil denotes an invalid transcription, "" denotes an unanswered field.
    static func normalized(_ key: Phrase, _ raw: String) -> String? {
        guard raw.utf16.count <= 256,
            raw.unicodeScalars.allSatisfy({
                ![.control, .format, .lineSeparator, .paragraphSeparator].contains($0.properties.generalCategory)
            })
        else { return nil }
        let s = clean(raw)
        if s.isEmpty { return "" }
        if key == .name {
            guard matches(Pattern.rawName, raw) != nil, matches(Pattern.name, s) != nil,
                matches(Pattern.letter, s) != nil,
                matches(Pattern.domain, s.lowercased()) == nil
            else { return nil }
            return s.lowercased()
        }
        guard raw.utf8.allSatisfy({ (32...126).contains($0) }) else { return nil }
        let pattern = key == .phone ? Pattern.phone : key == .permit ? Pattern.wa : Pattern.us
        guard let groups = matches(pattern, s.uppercased()),
            key == .phone || groups.last?.contains(where: { ("1"..."9").contains($0) }) == true
        else { return nil }
        return groups.joined()
    }

    /// Optional paste aid. Require one row, not account status, a whole page,
    /// a phone number or a successful network lookup. If delimiters are present
    /// check the position of the optional USDOT column, even when empty.
    public var row: Row? {
        guard self[.route] == .wa else { return nil }
        return Self.parsePermitRow(self[.row])
    }
    static func parsePermitRow(_ raw: String) -> Row? {
        guard raw.utf16.count <= 400, raw.utf8.allSatisfy({ $0 == 9 || (32...126).contains($0) }) else { return nil }
        var line = Self.clean(raw)
        if let sep = ["|", "\t"].first(where: { line.contains($0) }) {
            let columns = line.components(separatedBy: sep).map(Self.clean)
            guard columns.count == 6, columns[0] == "207",
                columns[1].uppercased() == "HOUSEHOLD GOODS CARRIERS",
                Self.matches("^[0-9]{0,10}$", columns[3]) != nil,
                [2, 4, 5].allSatisfy({ !columns[$0].isEmpty && !columns[$0].contains(" ") })
            else { return nil }
            line = Self.clean(columns.joined(separator: " "))
        }
        guard let tokens = Self.matches(Pattern.row, line.uppercased()),
            tokens[1].contains(where: { ("1"..."9").contains($0) })
        else { return nil }
        let value = tokens[0] == "CANCELLED" ? "canceled" : tokens[0].lowercased()
        guard let status = Phrase(rawValue: value) else { return nil }
        return .init(status: status, permit: tokens[1], temporary: tokens[2] == "TEMPORARY")
    }
    private func pair(_ key: Phrase, _ offer: Detail, _ official: Detail, fallback: String? = nil) -> Pair {
        guard let a = Self.normalized(key, self[offer]),
            let b = Self.normalized(key, self[official])
        else { return .init(id: key, result: .invalid) }
        let right = b.isEmpty ? (fallback ?? fromListing(official).flatMap { Self.normalized(key, $0) } ?? "") : b
        if a.isEmpty || right.isEmpty { return .init(id: key, result: .missing) }
        return .init(id: key, result: a == right ? .same : .different)
    }

    public var report: Report {
        let wa = self[.route] == .wa
        let row = row
        var pairs = [pair(.name, .offerName, .registryName)]
        if let numberLabel {
            pairs.append(pair(numberLabel, .offerNumber, .registryNumber, fallback: row?.permit))
        }
        pairs.append(pair(.phone, .offerPhone, .registryPhone))
        let conflicts = copyConflicts
        for i in pairs.indices where pairs[i].result == .same && conflicts.contains(pairs[i].id) {
            pairs[i] = .init(id: pairs[i].id, result: .copyDiff)
        }
        var alerts: [Phrase] = []
        var tasks: [Phrase] = []
        if self[.response] == .denied { alerts.append(.denial) }
        if self[.authority] == .restricted || row?.active == false { alerts.append(.block) }
        if differentRoles { alerts.append(.mismatch) }
        if let row {
            let manual = Self.normalized(.permit, self[.registryNumber]) ?? ""
            if (!manual.isEmpty && manual != row.permit) || self[.authority] == .brokerActive
                || (row.active && self[.authority] == .restricted)
                || (!row.active && self[.authority] == .carrierActive)
            {
                alerts.append(.rowDispute)
            }
        }
        let issues = listingIssues
        if issues.contains(.listingRole) { alerts.removeAll { $0 == .mismatch } }
        alerts += issues
        if pasted && listing == nil { alerts.append(.noListing) }
        if prior { alerts.append(.prior) }
        if changed { tasks.append(.changed) }
        if numberLabel == nil { tasks.append(.needRoute) }
        if self[.role] == .unknown { tasks.append(.needRole) }
        if self[.role] == .broker || self[.authority] == .brokerActive || listing?.kind == .brokerText {
            tasks.append(.needCarrier)
        }
        if !source { tasks.append(.needSource) }
        if wa && self[.row].contains(where: { $0 != " " && $0 != "\t" }) && row == nil { tasks.append(.invalidRow) }
        if row?.temporary == true || listing?.permit?.temporary == true { tasks.append(.needTerm) }
        if listing?.kind == .mixedText { tasks.append(.checkScope) }
        if listing != nil && !usingListing { tasks.append(.unused) }
        for item in pairs {
            if item.result == .different {
                alerts.append(item.id == .name ? .nameDiff : item.id == .phone ? .phoneDiff : .numberDiff)
            }
            if item.result == .missing || item.result == .invalid {
                switch item.id {
                case .name: tasks.append(.needName)
                case .permit: tasks.append(.needPermit)
                case .dot: tasks.append(.needDOT)
                default: tasks.append(.needPhone)
                }
            }
        }
        if self[.complaints] == .concern { alerts.append(.complaintIssue) }
        if !source || self[.authority] == .unknown || (wa && self[.authority] == .brokerActive) {
            tasks.append(.needAuthority)
        }
        if !source || self[.complaints] == .open { tasks.append(.needHistory) }
        if self[.response] != .denied && (!source || self[.response] == .waiting) { tasks.append(.needCall) }
        return .init(row: row, pairs: pairs, alerts: alerts, tasks: tasks)
    }
}
