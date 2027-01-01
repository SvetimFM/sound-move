import Foundation
import HomerContracts

/// Enough about a discovered household to tell it apart from another one in the "multiple
/// households found" chooser (docs/briefs/testflight-document-sync-and-household-setup.md):
/// when it was created, the destination city or move date of its latest move (whichever is
/// readable - never both, so the chooser shows exactly one descriptive line), and how much is in
/// it. Every field is independently optional: a household can be read well enough to summarize
/// even if, say, no home was ever geocoded with a city.
public struct HouseholdSummary: Equatable, Sendable {
    public let householdId: UUID
    public let createdAt: Date?
    /// The latest move's destination city, when its destination home's address was ever added.
    /// `nil` falls back to `latestMoveDateOn` - set only when this is `nil` (the brief's
    /// "destination city **or** move date of the latest move when readable").
    public let destinationCity: String?
    public let latestMoveDateOn: CalendarDate?
    public let roomCount: Int
    public let documentCount: Int

    public init(
        householdId: UUID, createdAt: Date?, destinationCity: String?, latestMoveDateOn: CalendarDate?,
        roomCount: Int, documentCount: Int,
    ) {
        self.householdId = householdId
        self.createdAt = createdAt
        self.destinationCity = destinationCity
        self.latestMoveDateOn = latestMoveDateOn
        self.roomCount = roomCount
        self.documentCount = documentCount
    }
}

/// One entry in the "multiple households found" chooser: either a summary, or - "if reading one
/// fails, show it with 'Details unavailable'" - just the id a failed read still had going in.
/// `HouseholdBootstrapper.summaries(for:)` is the only producer: it calls
/// `HouseholdDiscovery.summarize(householdId:)` for each candidate and catches a throw into
/// `.unavailable` itself, so nothing further up ever has to.
public enum HouseholdChoice: Equatable, Sendable {
    case summary(HouseholdSummary)
    case unavailable(householdId: UUID)

    public var householdId: UUID {
        switch self {
        case .summary(let summary): return summary.householdId
        case .unavailable(let householdId): return householdId
        }
    }
}

/// Builds a `HouseholdSummary` from a household's own events - a pure fold, like every other
/// projector in this file's sibling `Projectors.swift`, just over a household's *entire* event
/// set (every stream, not one) rather than one stream's. `HouseholdDiscovery` implementations
/// fetch the events (a real `CKFetchRecordZoneChangesOperation`-style read for
/// `CloudKitHouseholdDiscovery`, a plain in-memory filter for `InMemoryHouseholdDiscovery`) and
/// hand them here, so both agree on what a summary means and only one of them is actually tested
/// against real data shapes.
public enum HouseholdSummaryBuilder {
    /// Fix round 1 item L2 (security review): incremental fold state - what lets
    /// `CloudKitHouseholdDiscovery.summarize` tally a household's events page by page, never
    /// holding more than one page's worth in memory at a time, instead of collecting every
    /// envelope a long-lived household ever recorded into one array first. `fold`/`finish` below
    /// are the two halves of exactly the same logic `build(householdId:from:)` always ran, just
    /// incremental.
    public struct FoldState: Sendable {
        var createdAt: Date?
        struct LatestAddress {
            let location: Address
            let hlc: String
            let device: String
            let event: String
        }
        var homeAddressesById: [UUID: LatestAddress] = [:]
        var roomCount = 0
        var documentCount = 0
        var moves: [(occurredAt: Date, destinationHomeId: UUID, dateWindow: DateWindow?)] = []

        public init() {}
    }

    /// Folds one more envelope into `state`. Two logical passes across however many calls this
    /// gets, in whatever order the caller feeds it: homes and rooms/documents are tallied as
    /// they're seen, but every move is only ever *collected* - resolved against
    /// `homeAddressesById` only once `finish` runs, so a move that happens to sort before its
    /// own destination home's `home.added` (CloudKit delivers a zone's records in no particular
    /// order) still resolves correctly.
    public static func fold(_ state: FoldState, applying envelope: EventEnvelope) -> FoldState {
        var state = state
        // Discovery pages can be unordered. Keep a small sort key per address
        // rather than letting an old home.added hide a later correction.
        func remember(_ home: UUID, _ address: Address) {
            if let prior = state.homeAddressesById[home],
               !EventOrder.isOrderedBefore(hlc: prior.hlc, deviceId: prior.device, id: prior.event,
                hlc: envelope.hlc, deviceId: envelope.deviceId.uuidString, id: envelope.id.uuidString) { return }
            state.homeAddressesById[home] = .init(location: address, hlc: envelope.hlc,
                device: envelope.deviceId.uuidString, event: envelope.id.uuidString)
        }
        switch envelope.event {
        case .householdCreated:
            state.createdAt = state.createdAt ?? (envelope.recordedAt ?? envelope.occurredAt)
        case .homeAdded(let payload):
            remember(payload.homeId, payload.address)
        case .homeAddressSet(let payload):
            remember(payload.homeId, payload.address)
        case .roomAdded:
            state.roomCount += 1
        case .moveCreated(let payload):
            state.moves.append((occurredAt: envelope.occurredAt, destinationHomeId: payload.destinationHomeId, dateWindow: payload.dateWindow))
        case .documentReceived:
            state.documentCount += 1
        default:
            break
        }
        return state
    }

    /// Resolves the accumulated `FoldState` into a `HouseholdSummary`, once every envelope has
    /// been folded.
    public static func finish(householdId: UUID, state: FoldState) -> HouseholdSummary {
        let latestMove = state.moves.max { $0.occurredAt < $1.occurredAt }
        let destinationCity = latestMove.flatMap { state.homeAddressesById[$0.destinationHomeId]?.location.city }
            .flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        let latestMoveDateOn = destinationCity == nil ? latestMove?.dateWindow?.earliestOn : nil

        return HouseholdSummary(
            householdId: householdId, createdAt: state.createdAt, destinationCity: destinationCity,
            latestMoveDateOn: latestMoveDateOn, roomCount: state.roomCount, documentCount: state.documentCount,
        )
    }

    /// For a caller that already has the whole set in memory - `InMemoryHouseholdDiscovery
    /// .summarize` (a fake "cloud" with nothing to page) and tests. `CloudKitHouseholdDiscovery
    /// .summarize` uses `fold`/`finish` directly instead, precisely to avoid building this array
    /// at all.
    public static func build(householdId: UUID, from envelopes: [EventEnvelope]) -> HouseholdSummary {
        finish(householdId: householdId, state: envelopes.reduce(FoldState()) { fold($0, applying: $1) })
    }
}
