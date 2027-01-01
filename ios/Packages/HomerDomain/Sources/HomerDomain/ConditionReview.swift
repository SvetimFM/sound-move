import Foundation
import HomerContracts

/// The subject and facts a resident actually saw. A newer report, a quantity or room edit,
/// another carrier or even leaving and returning to this phase requires a fresh review.
/// Unrelated items, photos, tasks and notes don't prevent a save.
public struct ConditionReview: Identifiable, Equatable, Sendable {
    public var id: UUID { line.id }
    public var moveID: UUID { revision.move.id }
    public var householdID: UUID { revision.move.householdId }
    public var originID: UUID { revision.move.originHomeId }
    public let line: LoadLine
    public var phase: MoveStageChangedStage { revision.phase }
    private let revision: Revision
    public var arrival: Bool { phase.isArrival }

    public init(_ line: LoadLine, on board: MoveBoard) {
        self.line = line
        revision = Revision(line, on: board)
    }

    public func check(on board: MoveBoard) throws {
        let cargo = Reconciliation(board)
        guard let fresh = cargo.lines.first(where: { $0.key == line.key }),
            revision == Revision(fresh, on: board, knownCargo: cargo),
            line == fresh || line.beforeReceipts == fresh.beforeReceipts
        else { throw CountError.stale }
    }

    // Device time, value, selected photos and every decision this
    // report can replace must match. Receiving a transport timestamp alone
    // does not change the evidence, even while a picture is being prepared.
    private struct Revision: Equatable, Sendable {
        let move: MoveProjection
        let phase: MoveStageChangedStage
        let stages: [UUID]
        let choiceID: UUID?
        let offer: Offer?
        let issue: MoveRecord<MoveIssueUpdated>?
        let value: MoveRecord<MoveLossValueRecorded>?
        let stickers: [MoveRecord<MoveTagsRecorded>]
        let item: ItemProjection?
        let currentRoom: String?
        let separatelyPacked: Bool
        let cartons: [BoxProjection]
        let linked: [LoadLine]
        let assignments: [StickerLine]
        let route: RouteRevision
        let photos: [CaptureProjection]

        init(_ line: LoadLine, on board: MoveBoard, knownCargo: Reconciliation? = nil) {
            move = board.move
            route = board.routeRevision
            phase = board.stage
            stages = board.phases.map(\.id)
            choiceID =
                board.entries.last {
                    if case .movePlanSelected = $0.event { return true }
                    return false
                }?.streamId
            offer = board.selected?.beforeReceipt
            issue = line.issue.flatMap { board.issues[$0.id]?.beforeReceipt }
            value = line.issue.flatMap { board.lossValues[$0.id]?.beforeReceipt }
            let piece = line.subject == .item
            item = piece ? board.items.first { $0.id == line.id } : nil
            currentRoom = piece && line.confirmedAtHome ? board.homeRecords[line.id]?.value.roomLabel : nil
            separatelyPacked = piece && board.done.contains(MoveBoard.packedKey(line.id))
            let involved = board.boxes.filter { piece ? $0.itemIds.contains(line.id) : $0.id == line.id }
            cartons = involved
            if (!piece || involved.isEmpty) && board.stickers.isEmpty {
                linked = []
                stickers = []
                assignments = []
            } else {
                let cargo = knownCargo ?? Reconciliation(board)
                let ids = Set(involved.map(\.id))
                let others = piece ? cargo.lines.filter { $0.subject == .box && ids.contains($0.id) } : []
                linked = others.map(\.beforeReceipts)
                let targets = Set(([line] + others).map(StickerSubject.init))
                stickers = board.stickers.filter { targets.contains(StickerSubject($0.value)) }.map(\.beforeReceipt)
                // A conflicting assignment can arrive on a different line.
                // Compare its effect, leaving unrelated sticker edits alone.
                assignments = stickers.isEmpty ? [] :
                    StickerIndex(board, cargo: cargo).lines.filter { targets.contains($0.id) }
            }
            let ids = Set(ConditionMoment.allCases.compactMap { line.photo(at: $0) })
            photos = ids.isEmpty ? [] : board.captures.filter { ids.contains($0.id) }
        }
    }

    public var options: [MoveConditionRecordedStatus] {
        if line.reviewSeparate { return [] }
        if arrival {
            return line.isGroup ? [.countedDelivery] : MoveConditionRecordedStatus.choices(arrival: true)
        }
        var values: [MoveConditionRecordedStatus] = line.isGroup ? [.countedPickup, .withheld] : [.loaded, .withheld]
        if line.deliveryNote != nil || line.scanAt != nil || line.unloadingAfterPickup { values.removeAll { $0 == .withheld } }
        if line.canRecordBefore && [.planning, .pickup].contains(phase) { values.insert(.beforeLoading, at: 0) }
        return values
    }

    public var quickAction: MoveConditionRecordedStatus? {
        line.quickAction(arrival: arrival)
    }
}

public extension LoadLine {
    func quickAction(arrival: Bool) -> MoveConditionRecordedStatus? {
        guard collision == nil, !isGroup, !reviewSeparate, issue == nil else { return nil }
        if arrival { return !received && deliveryNote == nil ? .received : nil }
        guard !loaded, pickupNote == nil, deliveryNote == nil, scanAt == nil else { return nil }
        return .loaded
    }
}

/// Full replacement counts, never increments. A confirmation applies to one
/// specific correction, not later edits made after the toggle was selected.
public struct ConditionEdit: Sendable {
    public let review: ConditionReview
    public var status: MoveConditionRecordedStatus
    public var counts: CountDraft
    public var detail: String
    public var matchedCarton = false
    public var needsCartonMatch: Bool { review.line.collision != nil && !matchedCarton }
    private var confirmed: Change?
    private struct Change: Equatable, Sendable {
        let status: MoveConditionRecordedStatus
        let tally: PieceTally?
    }

    public init(_ review: ConditionReview) {
        self.review = review
        let line = review.line
        counts = CountDraft(line, delivery: review.arrival)
        if review.arrival {
            status = line.isGroup ? .countedDelivery : (line.deliveryRecount ? .unchecked : line.status)
        } else if line.reviewSeparate {
            status = .withheld
        } else if line.restored && !line.isGroup && !line.loaded {
            status = .unchecked
        } else if line.isGroup {
            status = .countedPickup
        } else if review.options.contains(.beforeLoading) {
            status = .beforeLoading
        } else {
            status = .loaded
        }
        let prior = review.arrival ? line.deliveryNote : status == .beforeLoading ? line.beforeNote : line.pickupNote
        detail = !review.arrival && line.restored ? "" : prior?.value.detail ?? ""
    }

    public mutating func select(_ value: MoveConditionRecordedStatus) {
        if status == .beforeLoading || value == .beforeLoading {
            let original = status == .beforeLoading ? review.line.beforeNote : review.line.pickupNote
            let next = value == .beforeLoading ? review.line.beforeNote : review.line.pickupNote
            let oldText = review.line.restored && status != .beforeLoading ? "" : original?.value.detail ?? ""
            if detail == oldText {
                detail = review.line.restored && value != .beforeLoading ? "" : next?.value.detail ?? ""
            }
        }
        status = value
    }

    public var usesCounts: Bool { status == .countedPickup || status == .countedDelivery }
    private var change: Change? {
        if usesCounts {
            guard let tally = try? counts.checked() else { return nil }
            return Change(status: status, tally: tally)
        }
        return Change(status: status, tally: nil)
    }

    private var chosenPhotoFor: Change?

    /// Changing a report normally starts a separate set of evidence. A
    /// resident can explicitly associate the current delivery photo with a
    /// newly reported mark after looking closely. Never inherit an absence,
    /// a different count review or a photo taken at pickup.
    public var canKeepDeliveryPhoto: Bool {
        let line = review.line
        guard review.arrival, !line.deliveryRecount, line.deliveryPhotoID != nil,
              let next = change, let old = line.deliveryNote?.value, old.status != .missing,
              next.status == .damaged || (next.status == .countedDelivery && (next.tally?.damaged ?? 0) > 0)
        else { return false }
        return next.status != old.status || next.tally?.damaged != old.tally?.damaged ||
            next.tally?.missing != old.tally?.missing
    }

    public var keepDeliveryPhoto: Bool {
        get { canKeepDeliveryPhoto && chosenPhotoFor != nil && chosenPhotoFor == change }
        set { chosenPhotoFor = newValue && canKeepDeliveryPhoto ? change : nil }
    }

    public var changesLoss: Bool {
        guard review.arrival, review.line.issue != nil, let old = review.line.deliveryNote?.value else { return false }
        guard let next = change, next.status == old.status else { return true }
        return old.tally?.expected != next.tally?.expected || old.tally?.damaged != next.tally?.damaged ||
            old.tally?.missing != next.tally?.missing
    }

    public var correctionConfirmed: Bool {
        get { confirmed != nil && confirmed == change }
        set { confirmed = newValue ? change : nil }
    }

    public func events(on board: MoveBoard, captureID: UUID? = nil, context: CommandContext) throws -> [EventEnvelope] {
        try review.check(on: board)
        guard !needsCartonMatch else { throw BoxLabelError.confirm }
        guard review.options.contains(status), counts.delivery == review.arrival,
              counts.expected == review.line.quantity else { throw CountError.stale }
        let tally = usesCounts ? try counts.checked() : nil
        guard !changesLoss || correctionConfirmed else { throw CountError.correction }
        let note = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard captureID == nil || !keepDeliveryPhoto else { throw CountError.stale }
        let attachment = keepDeliveryPhoto ? review.line.deliveryPhotoID : captureID
        let action = MoveAction.condition(review.line.id, review.line.subject, status,
            detail: note.isEmpty ? nil : note, capture: attachment, tally: tally)
        return try board.batch(action, context: context, custody: context.part(2))
    }
}

public extension CaptureProjection {
    var proofSource: String {
        switch source {
        case .camera: "Camera"
        case .photoLibrary: "Selected photo"
        default: "Source unavailable"
        }
    }
}

// Condition and carton reviews compare these local copies. MoveRecord and
// LoadLine retain normal equality and the actual receipt in every view.
extension MoveRecord {
    var beforeReceipt: Self { recordedAt == nil ? self : Self(reviewing: self) }

    fileprivate init(reviewing record: Self) {
        id = record.id
        occurredAt = record.occurredAt
        recordedAt = nil
        fromGuide = record.fromGuide
        value = record.value
    }
}

extension LoadLine {
    var beforeReceipts: Self {
        .init(
            id: id, subject: subject, label: label, room: room, roomId: roomId, fragile: fragile, highValue: highValue,
            quantity: quantity, approximate: approximate, beforeNote: beforeNote?.beforeReceipt,
            beforePhotoID: beforePhotoID, loadingPhotoID: loadingPhotoID, addedLater: addedLater, loaded: loaded,
            pickupNote: pickupNote?.beforeReceipt, deliveryNote: deliveryNote?.beforeReceipt,
            pickupPhotoID: pickupPhotoID,
            deliveryPhotoID: deliveryPhotoID, firstReport: firstReport?.beforeReceipt, scanAt: scanAt,
            contents: contents, collision: collision, separate: separate, unloadingAfterPickup: unloadingAfterPickup)
    }
}

extension ConditionEdit {
    /// Validate the effective record in the same transaction as the append.
    /// Event existence alone cannot catch an older clock or a later QR scan.
    public func requireApplied(_ events: [EventEnvelope], on board: MoveBoard) throws {
        guard board.move.id == review.moveID, board.move.householdId == review.householdID,
            let entry = events.first, case .moveConditionRecorded(let expected) = entry.event,
            expected.status == status, expected.subjectId == review.id, expected.subject == review.line.subject,
            let line = Reconciliation(board).lines.first(where: { $0.id == review.id && $0.subject == expected.subject }
            ),
            let moment = ConditionMoment(status)
        else { throw CountError.stale }
        let saved: Condition?
        switch moment {
        case .before:
            saved = line.beforeNote
        case .pickup:
            saved = line.pickupNote
            guard !line.pickupRecount, line.withheld == (status == .withheld),
                line.loaded == (expected.observed == .loaded)
            else { throw CountError.timing }
        case .delivery:
            saved = line.deliveryNote
            guard !line.deliveryRecount, line.status == expected.observed else { throw CountError.timing }
        }
        guard saved?.id == entry.streamId, saved?.value == expected else { throw CountError.timing }
        if let photo = expected.captureId, line.photo(at: moment) != photo { throw CountError.stale }
        for event in events.dropFirst() {
            guard case .boxCustodyRecorded(let scan) = event.event,
                expected.subject == .box, scan.boxId == review.id,
                let box = board.boxes.first(where: { $0.id == review.id }), box.hasReached(scan.custodyPoint)
            else { throw CountError.stale }
        }
    }
}
