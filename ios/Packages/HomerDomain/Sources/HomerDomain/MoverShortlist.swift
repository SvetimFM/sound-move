import Foundation
import HomerContracts

public typealias LeadVersion = MoveRecord<MoverLeadRecorded>
public typealias LeadUpdate = MoveRecord<MoverLeadUpdate>
public typealias LeadCheck = MoveRecord<MoverLeadChecked>
public typealias LeadAssociation = MoveRecord<MoverLeadLinked>

extension EventEnvelope {
    var leadKey: UUID? {
        switch event {
        case .moverLeadRecorded(let v): v.leadId ?? streamId
        case .moverLeadChecked(let v): v.leadId
        case .moverLeadUpdate(let v): v.leadId
        case .moverLeadLinked(let v): v.leadId
        default: nil
        }
    }
}

/// Keep concurrent branches visible. Event timestamps order the history only.
/// A later edit can replace exactly the versions its author reviewed.
public struct Prospect: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let original: LeadVersion
    public let profiles: [LeadVersion]
    public let updates: [LeadUpdate]
    public let checks: [LeadCheck]
    public let links: [LeadAssociation]
    public let currentProfiles: [LeadVersion]
    public let currentUpdates: [LeadUpdate]
    public let currentChecks: [LeadCheck]
    public let incomplete: Bool
    let streams: Set<UUID>

    public var version: LeadVersion? {
        currentProfiles.count == 1 && !incomplete ? currentProfiles.first : nil
    }
    public var latest: LeadUpdate? { currentUpdates.count == 1 ? currentUpdates.first : nil }
    public var profile: MoverProfile? { version?.value.profile }
    public var name: String { profile?.name ?? original.value.profile.name }
    public var paused: Bool { latest?.value.kind.stopsContact == true }
    public var offerIDs: Set<UUID> { Set(links.map(\.value.offerId)) }
    public var keys: Set<String> {
        profiles.reduce(into: Set<String>()) { $0.formUnion($1.value.profile.overlapKeys) }
    }
    public var activeQuestions: [String] {
        var messages: [String] = []
        if incomplete { messages.append("Some company records are still missing. Check sync before continuing.") }
        if currentProfiles.count > 1 { messages.append("Two versions of this company need review.") }
        if currentChecks.count > 1 { messages.append("Check both sets of findings before relying on a review.") }
        if currentUpdates.count > 1 { messages.append("Choose the current contact status and dates.") }
        return messages
    }

    static func project(_ events: [EventEnvelope], offers: Set<UUID>) -> [Self] {
        let groups = Dictionary(grouping: events.filter { $0.leadKey != nil }, by: \.leadKey)
        return events.compactMap { root in
            guard case .moverLeadRecorded(let v) = root.event, v.leadId == nil,
                  let rows = groups[root.streamId], (try? BusinessFields(v.profile).profile()) == v.profile else { return nil }
            return Self(original: .init(root, v), rows: rows, offers: offers)
        }
    }

    private init(original: LeadVersion, rows: [EventEnvelope], offers: Set<UUID>) {
        self.original = original
        id = original.id
        streams = Set(rows.map(\.streamId))
        var versions: [LeadVersion] = [], notes: [LeadUpdate] = [], results: [LeadCheck] = [], joined: [LeadAssociation] = []
        var missing = false
        for row in rows {
            switch row.event {
            case .moverLeadRecorded(let v):
                guard (try? BusinessFields(v.profile).profile()) == v.profile,
                      (v.leadId == nil) == v.previousIds.isEmpty else { missing = true; continue }
                versions.append(.init(row, v))
            case .moverLeadChecked(let v): results.append(.init(row, v))
            case .moverLeadUpdate(let v): notes.append(.init(row, v))
            case .moverLeadLinked(let v):
                if offers.contains(v.offerId) { joined.append(.init(row, v)) }
            default: break
            }
        }
        profiles = versions
        updates = notes
        checks = results
        links = joined
        let valid = Set(versions.map(\.id))
        let related = notes.map(\.value.profileId) + results.map(\.value.profileId) + joined.map(\.value.profileId)
        if !Set(related).isSubset(of: valid) { missing = true }
        func heads<V>(_ history: [MoveRecord<V>], _ prior: (V) -> [UUID]) -> [MoveRecord<V>] {
            let ids = Set(history.map(\.id))
            let replaced = Set(history.flatMap { prior($0.value) })
            if !replaced.isSubset(of: ids) || (!ids.isEmpty && ids == replaced) { missing = true }
            return history.filter { !replaced.contains($0.id) }
        }
        currentProfiles = heads(versions, { $0.previousIds })
        currentUpdates = heads(notes, { $0.previousIds })
        currentChecks = heads(results, { $0.previousIds })
        incomplete = missing
    }
}

/// Optimistic concurrency for every prospect workflow, including erasure.
/// A server acknowledgment alone cannot invalidate a resident's draft.
public struct LeadSnapshot: Equatable, Sendable {
    public let householdID: UUID
    public let moveID: UUID
    public let id: UUID
    public let route: MoveRoute
    private let stops: [RequestStop]
    private let streams: Set<UUID>
    public let version: LeadVersion?

    public init(_ board: MoveBoard, _ prospect: Prospect) {
        householdID = board.move.householdId
        moveID = board.move.id
        id = prospect.id
        route = board.route
        stops = [RequestStop(reviewed: board.origin?.address), RequestStop(reviewed: board.destination?.address)]
        streams = prospect.streams
        version = prospect.version
    }

    public func matches(_ board: MoveBoard) -> Bool {
        guard let row = board.prospect(id) else { return false }
        let live = LeadSnapshot(board, row)
        return householdID == live.householdID && moveID == live.moveID && route == live.route &&
            stops == live.stops && streams == live.streams && version?.id == live.version?.id
    }

    func reviewed(_ board: MoveBoard, needsVersion: Bool = true) throws -> Prospect {
        guard let p = board.prospect(id) else { throw ProspectError.missing }
        guard matches(board) else { throw ProspectError.stale }
        guard !needsVersion || p.version != nil else { throw ProspectError.conflict }
        return p
    }
}

public struct MoverProfileReview: Sendable, Identifiable {
    public let id = UUID()
    public let existing: LeadSnapshot?
    public let suggestion: WashingtonDirectory.Suggestion?
    public var fields: BusinessFields
    public var confirmed = false
    public var keepSeparate = false
    private let moveID: UUID
    private let householdID: UUID
    private let route: MoveRoute
    private let prior: [UUID: Set<UUID>]

    public init(_ board: MoveBoard, editing: Prospect? = nil, suggestion: WashingtonDirectory.Suggestion? = nil) {
        moveID = board.move.id
        householdID = board.move.householdId
        route = board.route
        existing = editing.map { LeadSnapshot(board, $0) }
        self.suggestion = suggestion
        fields = (editing?.profile ?? suggestion?.profile).map(BusinessFields.init) ?? BusinessFields()
        prior = Dictionary(uniqueKeysWithValues: board.shortlist.map { ($0.id, Set($0.profiles.map(\.id))) })
    }

    public func overlaps(_ board: MoveBoard) -> [Prospect] {
        guard let p = try? fields.profile() else { return [] }
        return board.shortlist.filter { $0.id != existing?.id && !$0.keys.isDisjoint(with: p.overlapKeys) }
    }

    func reviewed(_ board: MoveBoard, context: CommandContext, sources: inout [Provenance]) throws -> MoverLeadRecorded {
        guard board.move.id == moveID, board.move.householdId == householdID, board.route == route else { throw ProspectError.stale }
        let old = try existing?.reviewed(board, needsVersion: false)
        guard old?.incomplete != true else { throw ProspectError.conflict }
        let profile = try fields.profile()
        if suggestion != nil && route != .washington { throw ProspectError.source }
        let others = overlaps(board)
        if !others.isEmpty {
            guard keepSeparate, others.allSatisfy({ prior[$0.id] == Set($0.profiles.map(\.id)) }) else { throw ProspectError.duplicate }
        }
        guard confirmed else { throw ProspectError.confirm }
        if let suggestion, profile == suggestion.profile {
            let locator = SourceLocator(page: nil, section: "Directory row \(suggestion.id)", quote: nil,
                charStart: nil, charEnd: nil, frameMs: nil, boundingBox: nil)
            sources.append(.init(source: .init(kind: .userInput, id: context.commandId.uuidString, locator: locator),
                extractor: .init(kind: .rule, task: "utc_directory", taskVersion: "1", model: nil, promptVersion: nil, runId: nil),
                confidence: nil))
        }
        return .init(type: "mover.lead_recorded", moveId: moveID, leadId: old?.id,
                     previousIds: old?.currentProfiles.map(\.id) ?? [], profile: profile)
    }
}

public enum ProspectCommand: Sendable {
    case record(MoverProfileReview)
    case check(LeadCheckReview)
    case update(ContactReview)
    case link(LeadSnapshot, offerID: UUID)
    case erase(LeadSnapshot)
}

public extension MoveBoard {
    func prospect(_ id: UUID) -> Prospect? { shortlist.first { $0.id == id } }
    func prospectForEntry(_ entryID: UUID) -> Prospect? { shortlist.first { $0.streams.contains(entryID) } }
}
