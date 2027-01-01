import Foundation
import HomerContracts

/// The quote's history travels as ordinary document events. These indexes
/// are rebuilt with DocumentProjection. They are not another source of truth.
/// A timestamp orders the log but cannot settle two independent decisions.
public struct QuoteFigureHistory: Hashable, Sendable, Codable {
    static let maximumBasis = 3000
    private struct Entry: Hashable, Sendable, Codable {
        let id: UUID
        let reading: UUID?
        let value: String
        let basis: [UUID]
    }
    private struct Receipt: Hashable, Sendable, Codable {
        let reading: UUID
        let basis: [UUID]
    }

    public private(set) var reading: UUID?
    private var readings: Set<UUID> = []
    private var choices: [String: [Entry]] = [:]
    private var receipts: Set<Receipt> = []
    // Optional so a cached price review remains readable after the
    // household gains typed dates. Review IDs come from this same stream.
    private var dates: QuoteScheduleHistory?

    mutating func apply(_ change: QuoteScheduleReviewed, id: UUID, pageCount: Int) -> Bool {
        var next = dates ?? .init()
        guard next.apply(change, id: id, pageCount: pageCount) else { return false }
        dates = next
        return true
    }

    func resolution(_ stop: QuoteStop, pageCount: Int) -> QuoteScheduleHistory.Result? {
        dates?.resolve(stop, reading: reading, known: readings, pageCount: pageCount)
    }
    public init() {}

    mutating func read(_ id: UUID) {
        readings.insert(id)
        reading = id
    }

    /// Earlier clients had no conflict graph. Keep the chronological
    /// outcome among their own writes. A legacy client cannot unknowingly
    /// settle any of the new decisions.
    mutating func legacy(_ id: UUID, path: String, value: String) {
        if let stop = QuoteStop(rawValue: path) {
            var current = dates ?? .init()
            current.legacy(stop, id: id)
            dates = current
            return
        }
        guard CommitPolicy.isFigure(path) else { return }
        let previous = choices[path]?.last { $0.reading == nil }
        choices[path, default: []].append(
            .init(id: id, reading: nil, value: value, basis: previous.map { [$0.id] } ?? []))
    }

    static func sorted(_ ids: Set<UUID>) -> [UUID] {
        ids.sorted { $0.uuidString < $1.uuidString }
    }

    func basis(_ key: String) -> [UUID] {
        Self.sorted(Set(choices[key]?.map(\.id) ?? []))
    }
    var lineBasis: [UUID] {
        Self.sorted(Set(choices.filter { $0.key.hasPrefix("lineItems[") }.values.flatMap { $0.map(\.id) }))
    }
    var listChecked: Bool {
        guard let reading, !receipts.isEmpty else { return false }
        return receipts.contains(.init(reading: reading, basis: lineBasis))
    }
    var missingLineHistory: Bool {
        guard let reading, !receipts.isEmpty else { return false }
        let seen = Set(lineBasis)
        return receipts.contains { $0.reading == reading && !$0.basis.allSatisfy(seen.contains) }
    }

    static let addKey = "lineItems[+]"
    static func added(_ command: UUID, _ reading: UUID) -> String {
        "lineItems[+\(command.uuidString)]@\(reading.uuidString)"
    }
    static func isAddition(_ key: String, on id: UUID) -> Bool {
        let prefix = "lineItems[+"
        guard key.hasPrefix(prefix), let command = UUID(uuidString: String(key.dropFirst(prefix.count).prefix(36)))
        else { return false }
        return key == added(command, id)
    }

    private static func isPath(_ path: String, on reading: UUID) -> Bool {
        if CommitPolicy.scalarFigures.contains(path) || isAddition(path, on: reading) { return true }
        guard path.utf8.count <= 128, path.hasPrefix("lineItems["), let end = path.firstIndex(of: "]"),
            let ordinal = Int(path.dropFirst("lineItems[".count).prefix { $0 != "]" }),
            (0..<QuoteVerification.maximumLines).contains(ordinal)
        else { return false }
        let tail = path[path.index(after: end)...]
        if tail == "@\(reading.uuidString)" { return path == "lineItems[\(ordinal)]\(tail)" }
        // A legacy unprinted suggestion is still keyed by its own digest,
        // scoped to the reading in which this person inspected it.
        let suffix = "@\(reading.uuidString)"
        guard tail.hasPrefix("#"), tail.hasSuffix(suffix) else { return false }
        let hex = tail.dropFirst().dropLast(suffix.count)
        return hex.count == 8 && hex.allSatisfy(\.isHexDigit) && path == "lineItems[\(ordinal)]#\(hex)\(suffix)"
    }

    mutating func apply(_ entry: QuoteFigureReviewed, id: UUID) -> Bool {
        guard entry.type == "quote.figure_reviewed", entry.basisIds.count <= Self.maximumBasis,
            entry.basisIds == Self.sorted(Set(entry.basisIds)), !entry.basisIds.contains(id)
        else { return false }
        let path = entry.factPath
        let value: String
        switch entry.operation {
        case .checkList:
            guard path == "lineItems", entry.value == nil else { return false }
            receipts.insert(.init(reading: entry.readingId, basis: entry.basisIds))
            return true
        case .record:
            guard let answer = entry.value, answer != CommitPolicy.lineItemExcludedValue,
                ClassERedaction.redactClassE(answer) == answer,
                let checked = CommitPolicy.normalizedCorrection(factPath: path, input: answer),
                answer == checked
            else { return false }
            value = checked
        case .omit:
            guard entry.value == nil else { return false }
            value = CommitPolicy.lineItemExcludedValue
        case .unrecognized: return false
        }
        guard Self.isPath(path, on: entry.readingId) else { return false }
        choices[path, default: []].append(.init(id: id, reading: entry.readingId, value: value, basis: entry.basisIds))
        return true
    }

    struct Answer: Equatable {
        /// Empty is a deliberate hold. The legacy overlay understands it
        /// as invalid, never an instruction to fall back to a printed value.
        let value: String
        let competing: [String]
        let waiting: Bool
    }
    func answer(_ key: String) -> Answer? {
        guard let records = choices[key], !records.isEmpty else { return nil }
        let known = Set(records.map(\.id))
        let replaced = Set(records.flatMap(\.basis))
        let current = records.filter { !replaced.contains($0.id) }
        let waiting =
            current.isEmpty
            || current.contains {
                !$0.basis.allSatisfy(known.contains) || ($0.reading.map { !readings.contains($0) } ?? false)
            }
        let safe = current.compactMap { record -> String? in
            guard record.reading.map(readings.contains) != false, record.value.utf16.count <= 300,
                ClassERedaction.redactClassE(record.value) == record.value
            else { return nil }
            return QuoteFigure.representation(record.value, path: key)
        }
        let values = Set(safe)
        let malformed = current.count != safe.count
        if !waiting, !malformed, values.count == 1, let chosen = current.last {
            return .init(value: chosen.value, competing: [], waiting: false)
        }
        return .init(value: "", competing: values.sorted(), waiting: waiting)
    }
    /// A newly arrived reading may supply a missing link. Reevaluate on
    /// every reading and on each change to the affected field.
    func overlay(_ facts: [String: String], key: String? = nil) -> [String: String] {
        var next = facts
        if let key {
            if let resolution = answer(key) { next[key] = resolution.value }
        } else {
            for name in choices.keys { next[name] = answer(name)?.value }
        }
        return next
    }
    var addedKeys: [String] {
        guard let reading else { return [] }
        return choices.keys.filter { Self.isAddition($0, on: reading) }.sorted()
    }

    /// Match earlier household decisions by description AND signed cents,
    /// once each, without attaching a correction by its former position.
    /// A previous omission or unresolved row needs a person to reconcile it.
    func priorDifferences(from current: [QuoteLineItem]) -> [String] {
        guard let reading else { return [] }
        let older = choices.keys.filter { $0.hasPrefix("lineItems[") && !$0.hasSuffix("@\(reading.uuidString)") }
        guard !older.isEmpty else { return [] }
        func signature(_ name: String, _ amount: Money) -> String {
            QuoteNumbers.compact(name).lowercased() + " " + String(amount.amountCents)
        }
        let available = Dictionary(grouping: current) { signature($0.description, $0.amount) }.mapValues(\.count)
        var earlier: [String: [String: Int]] = [:]
        var unresolved = Set<String>()
        for key in older.sorted() {
            guard let latest = choices[key]?.last, latest.reading != reading else { continue }
            guard let answer = answer(key), let line = EffectiveQuoteExtraction.parseLineItem(answer.value) else {
                unresolved.insert("An earlier line was left out or needs review.")
                continue
            }
            let tag = signature(line.description, line.amount)
            let version = latest.reading?.uuidString ?? String(key.split(separator: "@").last ?? "")
            earlier[version, default: [:]][tag, default: 0] += 1
            if earlier[version, default: [:]][tag, default: 0] > available[tag, default: 0] {
                unresolved.insert("\(line.description): \(CommitPolicy.formatMoney(line.amount))")
            }
        }
        return unresolved.sorted()
    }
}
