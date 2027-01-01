import CryptoKit
import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// A value snapshot of what a live session may use in this room. The
/// completed session can be reviewed offline. Device-only review IDs and
/// revision markers never enter a model request.
public struct WalkthroughRoom: Equatable, Sendable {
    public let room: RoomProjection
    public let moveID: UUID
    private let period: InventoryPeriod
    public var canAddItems: Bool { period.open }
    public let measured: CaptureProjection?
    public let measurementHasRemovedItems: Bool
    public let items: [ItemProjection]
    public let pendingMeasurements: [InventoryProposal.Candidate]
    public let reviews: [InventoryProposal]
    let revisions: Set<String>
    let batches: [String: Data]
    let captures: Set<CaptureProjection>

    init(room: RoomProjection, moveID: UUID, db: Database) throws {
        let owner = room.householdId.uuidString
        let place = room.id.uuidString
        guard try HouseholdStore.launchState(db).id == room.householdId,
            try RoomRow.fetchOne(db, key: place)?.toProjection() == room,
            let move = try MoveRow.fetchOne(db, key: moveID.uuidString)?.toProjection(),
            move.householdId == room.householdId, move.originHomeId == room.homeId,
            try !MoveCleanup.isErasedHome(room.homeId, household: room.householdId, db: db)
        else { throw GuidedIssue.changed }
        self.room = room
        self.moveID = moveID
        period = try InventoryPeriod(move, db: db)

        let rows = try ItemRow.filter(ItemRow.Columns.roomId == place)
            .order(ItemRow.Columns.id).fetchAll(db)
        let live = rows.compactMap { $0.toProjection() }
        guard live.count == rows.count,
            live.allSatisfy({ $0.householdId == room.householdId && $0.homeId == room.homeId && $0.roomId == room.id })
        else { throw GuidedIssue.changed }
        items = live

        // The projection alone misses an edit followed by a reversal, or
        // a removal that invalidates an older source.
        typealias E = EventRow.Columns
        let changes = EventRow.filter(E.householdId == owner && E.streamType == StreamType.item.rawValue)
            .filter(
                sql: "streamId IN (SELECT id FROM items WHERE roomId = ?) OR type = 'subject.deleted'",
                arguments: [place])
        revisions = Set(try String.fetchAll(db, changes.select(E.id)))
        let available = try CaptureRow.filter(CaptureRow.Columns.roomId == place)
            .fetchAll(db).compactMap { $0.toProjection() }.filter {
                RoomPlanAvailability.survey($0, room: room, move: moveID)
            }
        captures = Set(available)
        let latest = RoomPlanAvailability.currentRoomPlanCapture(in: available)
        measured = latest
        if let latest {
            let removals = try EventRow.filter(E.householdId == owner && E.streamType == StreamType.item.rawValue)
                .filter(E.type == "subject.deleted").fetchAll(db)
            measurementHasRemovedItems = try removals.contains {
                InventoryReferences.sources.ids(in: try $0.decodeEnvelope())?.contains(latest.id) == true
            }
        } else {
            measurementHasRemovedItems = false
        }
        let reviews = try InventoryProposalRow.filter(InventoryProposalRow.Columns.roomId == place)
            .filter(InventoryProposalRow.Columns.householdId == owner).fetchAll(db)
        batches = Dictionary(
            uniqueKeysWithValues: reviews.map { ($0.id, Data(SHA256.hash(data: $0.inventoryProposalJSON))) })
        let proposals = reviews.compactMap { $0.toProposal() }.filter { proposal in
            Self.available(proposal, room: room, move: moveID, captures: available, items: live)
        }.sorted { ($0.createdAt, $0.id.uuidString) > ($1.createdAt, $1.id.uuidString) }
        self.reviews = proposals
        if let latest {
            // Only measurements from the current scan of this room may
            // accompany the session. An explicit earlier decision wins.
            let candidates =
                proposals
                .flatMap(\.candidates).filter { $0.origin == .measured && $0.sourceCaptureId == latest.id }
            var seen = Set(candidates.filter { $0.status != .pending }.map(\.id))
            // A photograph added to a measurement by merging two lines has
            // indices scoped to the old review. Leave that line there.
            pendingMeasurements = candidates.filter { seen.insert($0.id).inserted && $0.seenIn.isEmpty }
        } else {
            pendingMeasurements = []
        }
    }

    static func available(
        _ review: InventoryProposal, room: RoomProjection, move: UUID,
        captures: [CaptureProjection], items: [ItemProjection]
    ) -> Bool {
        guard review.roomId == room.id, review.householdId == room.householdId, review.homeId == room.homeId,
            review.moveId == nil || review.moveId == move,
            ["roomplan_scan", "inventory_from_capture", "walkthrough_step"].contains(review.task)
        else { return false }
        let pictures = Set(RoomPlanAvailability.photoCaptures(from: captures).map(\.id))
        let measurements = Set(captures.filter { $0.mediaType == .roomplanSummary }.map(\.id))
        let sources = Set(review.images.map(\.index))
        let confirmed = Set(items.map(\.id))
        guard review.images.allSatisfy({ pictures.contains($0.captureId) }),
            review.roomPlanCaptureId.map(measurements.contains) ?? true
        else { return false }
        return review.candidates.allSatisfy { candidate in
            if let id = candidate.committedItemId, !confirmed.contains(id) { return false }
            if let source = candidate.sourceCaptureId, !measurements.contains(source) { return false }
            return candidate.seenIn.allSatisfy { sources.contains($0.imageIndex) }
        }
    }

    /// Watch just the lifetime of this room on this move. A photograph
    /// being written by this very sheet should not dismiss its own review.
    func permitsCapture(_ db: Database) throws -> Bool {
        guard canAddItems, try HouseholdStore.launchState(db).id == room.householdId,
            try RoomRow.fetchOne(db, key: room.id.uuidString)?.toProjection() == room,
            let move = try MoveRow.fetchOne(db, key: moveID.uuidString)?.toProjection(),
            move.householdId == room.householdId, move.originHomeId == room.homeId,
            try !MoveCleanup.isErasedHome(room.homeId, household: room.householdId, db: db)
        else { return false }
        return try InventoryPeriod(move, db: db) == period
    }

    func check(_ db: Database) throws {
        guard canAddItems, try Self(room: room, moveID: moveID, db: db) == self else { throw GuidedIssue.changed }
    }

    /// Human-readable names are tested separately from internal identities.
    /// No local item ID, value marker, notes or earlier rejected suggestions.
    public var known: [WalkthroughStep.KnownItem] {
        var result: [WalkthroughStep.KnownItem] = []
        func add(_ name: String, _ category: ItemCategory, _ count: Int, _ status: WalkthroughStep.KnownItemStatus) {
            guard result.count < WalkthroughStep.maxKnownItems, (1...500).contains(count),
                ItemCategory.allKnown.contains(category),
                let label = GuidedInventory.contextLabel(name)
            else { return }
            result.append(
                .init(
                    ref: "prior-\(result.count)", label: label, category: category,
                    quantity: count, status: status))
        }
        for entry in items { add(entry.label, entry.category, entry.quantity, .confirmed) }
        for entry in pendingMeasurements { add(entry.label, entry.category, entry.quantity, .measured) }
        return result
    }

    public func roomSurvey(id: UUID) -> CaptureProjection? {
        captures.first { $0.id == id && $0.mediaType == .roomplanSummary }
    }

    public func stored(_ id: UUID) throws -> StoredInventory {
        guard let entry = reviews.first(where: { $0.id == id }) else { throw GuidedIssue.changed }
        return try StoredInventory(entry, existing: items)
    }

    /// Room names can include a real name or an access instruction. The
    /// service gets the kind and a neutral label. Recognition never needs
    /// this household's private nickname for the room.
    public struct Sharing: Equatable, Sendable {
        public var itemNames: Bool
        public var measurement: Bool
        public init(itemNames: Bool = false, measurement: Bool = false) {
            self.itemNames = itemNames
            self.measurement = measurement
        }
    }

    public func visibleItems(_ sharing: Sharing) -> [WalkthroughStep.KnownItem] {
        guard sharing.itemNames else { return [] }
        return known.filter { $0.status == .confirmed || sharing.measurement }
    }

    public func start(_ sharing: Sharing, files: CaptureBlobStore) throws -> WalkthroughSession {
        guard canAddItems, RoomKind.allKnown.contains(room.kind) else { throw GuidedIssue.changed }
        let summary: RoomPlanSummary?
        if sharing.measurement {
            guard let measured, let bytes = try? files.reviewedCapture(measured),
                let value = try? JSONDecoder().decode(RoomPlanSummary.self, from: bytes),
                (try? value.validate()) != nil
            else { throw GuidedIssue.measurement }
            summary = value
        } else {
            summary = nil
        }
        return WalkthroughSessionEngine.start(
            roomKind: room.kind, roomLabel: "Room",
            roomPlanSummary: summary, seededKnownItems: visibleItems(sharing))
    }

    public func review(
        session: WalkthroughSession, sharing: Sharing, frames: [UUID: WalkthroughKeyframeBuffer.Keyframe],
        createdAt: Date = Date()
    ) throws -> GuidedReview {
        guard canAddItems, session.roomKind == room.kind, session.seededKnownItems == visibleItems(sharing),
            session.roomLabel == "Room", (session.roomPlanSummary != nil) == sharing.measurement,
            !session.isStepInFlight
        else { throw GuidedIssue.changed }
        let live = Set(session.referencedKeyframeIds)
        let referenced = frames.filter { live.contains($0.key) && $0.key == $0.value.id && !$0.value.jpegData.isEmpty }
        let proposal = WalkthroughSessionEngine.buildInventoryProposal(
            session, householdId: room.householdId, homeId: room.homeId, roomId: room.id,
            model: "walkthrough_step", runId: UUID(), createdAt: createdAt,
            missingKeyframeIds: live.subtracting(referenced.keys), carriedForwardMeasured: pendingMeasurements,
            moveId: moveID)
        return try GuidedReview(
            basis: self, inventory: GuidedInventory(proposal: proposal, existing: items, usage: session.usage),
            frames: referenced)
    }
}

/// Retains only the sampled JPEGs still needed for another pending choice.
/// Editing this value performs no storage or network work.
public struct GuidedReview: Sendable {
    public let basis: WalkthroughRoom
    public private(set) var inventory: GuidedInventory
    private var frames: [UUID: WalkthroughKeyframeBuffer.Keyframe]

    init(basis: WalkthroughRoom, inventory: GuidedInventory, frames: [UUID: WalkthroughKeyframeBuffer.Keyframe]) {
        self.basis = basis
        self.inventory = inventory
        let pending = inventory.pendingFrameIDs
        self.frames = frames.filter { pending.contains($0.key) }
    }
    public func image(_ id: UUID) -> WalkthroughKeyframeBuffer.Keyframe? { frames[id] }
    public mutating func skip(_ id: UUID) throws {
        try inventory.skip(id)
        releaseUnused()
    }
    public mutating func edit(_ id: UUID, label: String, category: ItemCategory, quantity: Int, notes: String?) throws {
        try inventory.edit(id, label: label, category: category, quantity: quantity, notes: notes)
    }
    public mutating func resolve(_ source: UUID, into target: UUID, as decision: GuidedInventory.Resolution) throws {
        try inventory.resolve(source, into: target, as: decision)
        releaseUnused()
    }
    private mutating func releaseUnused() {
        let retained = inventory.pendingFrameIDs
        frames = frames.filter { retained.contains($0.key) }
    }
    func refreshed(after commit: GuidedInventory.Commit, db: Database) throws -> Self {
        let next = try WalkthroughRoom(room: basis.room, moveID: basis.moveID, db: db)
        guard Set(next.items) == Set(commit.review.existing) else { throw GuidedIssue.changed }
        return Self(basis: next, inventory: commit.review, frames: frames)
    }
}
