import Foundation
import HomerContracts

public struct LossLine: Hashable, Sendable, Identifiable {
    public let id: UUID
    public let sourceID: UUID?
    fileprivate let session: UUID?
    public var piece = ""
    public var detail = ""
    public var missing = "0"
    public var damaged = "0"
    public var money = ""
    public var cents: Int? { LossField.cents(money) }

    public init() {
        id = UUID()
        sourceID = nil
        session = nil
    }
    fileprivate init(_ source: LossReport, session: UUID) {
        self.session = session
        id = UUID()
        sourceID = source.id
        missing = String(source.missing)
        damaged = String(source.damaged)
    }
}

/// A temporary worksheet. The only changes this type permits are edits to
/// this letter. It cannot post an event, mark an incident submitted, move
/// money or start a claim with a carrier.
public struct LossLetter: Hashable, Sendable {
    private let session = UUID()
    private let basis: LossBasis?
    public let practice: Bool
    public let reports: [LossReport]
    public var spanish: Bool
    public var service: LossService?
    public var to = ""
    public var from = ""
    public var reference = ""
    public var date: String
    public private(set) var lines = [LossLine]()
    public var evidence = LossSelection()
    public var householdID: UUID? { basis?.move.householdId }
    public var moveID: UUID? { basis?.move.id }
    public var words: LossWords { LossWords(spanish: spanish) }

    public init(
        in board: MoveBoard? = nil, spanish: Bool = false, practice: Bool = false, day: CalendarDate = .civil(Date())
    ) {
        let context = board.map(LossBasis.init)
        basis = context
        reports = board.map(LossReport.reports) ?? []
        self.spanish = spanish
        self.practice = practice
        service = context?.service
        date = LossField.day(day)
    }
    public func current(in board: MoveBoard?) -> Bool { basis == board.map(LossBasis.init) }
    public var available: [LossReport] {
        let selected = Set(lines.compactMap(\.sourceID))
        return reports.filter { !selected.contains($0.id) }
    }
    public var headerProblem: LossProblem? {
        guard service != nil else { return .init(.badService, .service) }
        let fields: [(LossWords.Key, String)] = [(.to, to), (.from, from), (.reference, reference)]
        for (field, value) in fields {
            if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .init(.required, field) }
            guard LossField.clean(field, value) != nil else {
                return .init(field == .reference ? .badReference : .badText, field)
            }
        }
        return LossField.valid(date) ? nil : .init(.badDate, .date)
    }
    public func source(_ line: LossLine) -> LossReport? {
        guard let id = line.sourceID else { return nil }
        return reports.first { $0.id == id }
    }
    public func begin(_ sourceID: UUID? = nil) throws(LossProblem) -> LossLine {
        guard lines.count < LossWords.lineLimit else { throw .init(.limit) }
        guard let sourceID else { return .init() }
        guard let report = reports.first(where: { $0.id == sourceID }), !report.blocked else { throw .init(.uncertain) }
        guard !lines.contains(where: { $0.sourceID == sourceID }) else { throw .init(.duplicate) }
        return .init(report, session: session)
    }
    private func problem(_ row: LossLine, prior: ArraySlice<LossLine>) -> LossProblem? {
        func fail(_ key: LossWords.Key, _ field: LossWords.Key? = nil) -> LossProblem {
            .init(key, field, line: row.id)
        }
        let origin = source(row)
        if row.sourceID != nil {
            guard row.session == session, let origin, !origin.blocked, row.missing == String(origin.missing),
                row.damaged == String(origin.damaged)
            else { return fail(.stale) }
        }
        guard !row.piece.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return fail(.badLine, .piece) }
        guard LossField.clean(.piece, row.piece) != nil else { return fail(.badText, .piece) }
        guard let missing = LossField.count(row.missing) else { return fail(.badCount, .missing) }
        guard let damaged = LossField.count(row.damaged), (1...500).contains(missing + damaged) else {
            return fail(.badCount, .damaged)
        }
        if damaged > 0 && row.detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return fail(.badLine, .detail)
        }
        if !row.detail.isEmpty && LossField.clean(.detail, row.detail) == nil { return fail(.badText, .detail) }
        guard row.cents != nil else { return fail(.badAmount, .money) }
        let key = LossField.key(row.piece)
        for other in prior where other.id != row.id {
            if let origin, let previous = source(other) {
                if let a = origin.offerID, let b = previous.offerID, a != b { return fail(.separate) }
                if origin.overlaps(previous) { return fail(.overlap) }
                if origin.subjectID == previous.subjectID { return fail(.duplicate, .piece) }
            }
            if LossField.key(other.piece) == key { return fail(.duplicate, .piece) }
        }
        return nil
    }
    public mutating func keep(_ row: LossLine) throws(LossProblem) {
        if let problem = problem(row, prior: lines[...]) { throw problem }
        if let index = lines.firstIndex(where: { $0.id == row.id }) {
            guard row.sourceID == lines[index].sourceID else { throw .init(.stale) }
            lines[index] = row
        } else {
            guard lines.count < LossWords.lineLimit else { throw .init(.limit) }
            lines.append(row)
        }
    }
    public mutating func remove(_ id: UUID) {
        guard let i = lines.firstIndex(where: { $0.id == id }) else { return }
        if let report = source(lines[i]) { evidence.photos.subtract(report.proof.values) }
        lines.remove(at: i)
        if lines.isEmpty { evidence = .init() }
    }
    public var propertyProblem: LossProblem? {
        guard !lines.isEmpty else { return .init(.empty) }
        guard lines.count <= LossWords.lineLimit else { return .init(.limit) }
        var seen = Set<UUID>()
        for (i, row) in lines.enumerated() {
            if !seen.insert(row.id).inserted { return .init(.duplicate) }
            if let issue = problem(row, prior: lines[..<i]) { return issue }
        }
        return nil
    }
    public var total: Int {
        // Every inserted row has a validated, positive USD amount. The
        // request belongs to the entire line, regardless of the unit count.
        lines.reduce(0) { $0 + ($1.cents ?? 0) }
    }
    public var differentCarriers: [String] {
        let names = lines.compactMap { source($0)?.carrier }
        let target = LossField.sameCarrier(to)
        return Set(names.filter { LossField.sameCarrier($0) != target }).sorted()
    }

    public var choices: LossOptions {
        LossOptions(
            lines: lines, reports: reports, captures: basis?.captures ?? [], papers: basis?.documents ?? [],
            offers: basis?.offers ?? [], words: words)
    }
    private func letter() throws(LossProblem) -> String {
        let w = words
        func field(_ k: LossWords.Key, _ value: String) -> String { w[k] + " · " + value }
        func clean(_ value: String) -> String { value.trimmingCharacters(in: .whitespaces) }
        let price = MoveMoney.usd(total) + " USD"
        var blocks = [
            [practice ? w[.practice] : nil, w[.letter], field(.date, date)].compactMap { $0 }.joined(separator: "\n"),
            [field(.claimTo, clean(to)), field(.claimFrom, clean(from)), field(.claimRef, clean(reference))].joined(
                separator: "\n"),
            w[.assertion] + " " + price + ".",
        ]
        for (i, line) in lines.enumerated() {
            guard let cents = line.cents else { throw .init(.badAmount, .money, line: line.id) }
            var parts = ["\(i+1). " + clean(line.piece)]
            if line.missing != "0" { parts.append(field(.missing, line.missing)) }
            if line.damaged != "0" { parts.append(field(.damaged, line.damaged)) }
            if !line.detail.isEmpty { parts.append(field(.detail, clean(line.detail))) }
            parts.append(field(.rowAmount, MoveMoney.usd(cents)))
            blocks.append(parts.joined(separator: "\n"))
        }
        blocks += [field(.total, price), w[.receipt]]
        let text = blocks.joined(separator: "\n\n")
        guard text.utf16.count <= 200_000, ClassERedaction.redactClassE(text) == text else { throw .init(.badText) }
        return text
    }
    public func review(in board: MoveBoard?) throws(LossProblem) -> LossReview {
        guard current(in: board) else { throw .init(.stale) }
        if let issue = headerProblem ?? propertyProblem { throw issue }
        let text = try letter()
        let proof = try choices.selected(evidence)
        return LossReview(draft: self, text: text, photos: proof.photos, pages: proof.pages)
    }
}

public struct LossReview: Sendable, Hashable {
    fileprivate let draft: LossLetter
    public let text: String
    public let photos: [ProofPhoto]
    public let pages: [ClaimPage]
    public var attachmentCount: Int { photos.count + pages.count }
    public var differentCarriers: [String] { draft.differentCarriers }
    public var spanish: Bool { draft.spanish }
    public var householdID: UUID? { draft.householdID }
    public var recipient: String { draft.to.trimmingCharacters(in: .whitespaces) }
    public var words: LossWords { draft.words }
}

/// Authorizations belong to one immutable review. A different language,
/// reconstructed worksheet or change to the live sources requires review
/// even when it happens to produce identical text.
public struct LossConsent: Hashable, Sendable {
    public let review: LossReview
    public var intent = false
    public var privateCopy = false
    public var carrierCheck = false
    public init(_ review: LossReview) { self.review = review }
    public var ready: Bool { intent && privateCopy && (review.differentCarriers.isEmpty || carrierCheck) }
    public func approved(_ letter: LossLetter, in board: MoveBoard?) throws(LossProblem) -> LossCopy {
        guard ready else { throw .init(.reviewFirst) }
        guard review.draft == letter, letter.current(in: board), try letter.review(in: board) == review else {
            throw .init(.stale)
        }
        return LossCopy(approved: review)
    }
}

/// No public initializer. Even a plain-text export must pass the review.
public struct LossCopy: Hashable, Sendable {
    fileprivate let approved: LossReview
    public var photos: [ProofPhoto] { approved.photos }
    public var pages: [ClaimPage] { approved.pages }
    public var text: String { approved.text }
    public var householdID: UUID? { approved.householdID }
    public var spanish: Bool { approved.spanish }
    public var practice: Bool { approved.draft.practice }
}
