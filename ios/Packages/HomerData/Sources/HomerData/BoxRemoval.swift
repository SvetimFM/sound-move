import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// A carton belongs to a home. Its records can be used by more than one
/// move. Nothing here is persisted or handed to an activity controller.
public struct BoxRemoval: Identifiable, Equatable, Sendable {
    public enum Error: Swift.Error, Equatable { case changed, confirm }

    public let box: BoxProjection
    public var id: UUID { box.id }
    public let moveID: UUID
    public let local: Bool
    public let conflict: BoxNumberConflict?
    public let room: String?
    public let custodyRecords: Int
    public let sticker: StickerLine?
    public var stickerRecords: Int { stickers.count }
    public var conditionRecords: Int { reports.count }
    public var separateRecords: Int { personal.count }
    public var moves: Int { routes.count }
    public func canDelete(matched: Bool) -> Bool { conflict == nil || matched }
    public var title: String { conflict?.title ?? "Box \(box.number)" }

    // Version identity matters even when a replacement has the same number,
    // label, timestamp or count. Server acknowledgments do not change it.
    private let routes: Set<String>
    private let versions: Set<String>
    private let stickers: Set<String>
    private let reports: Set<String>
    private let personal: Set<String>
    private let stage: MoveStageChangedStage
    private let linked: [ItemProjection]
    private let photos: [CaptureProjection]

    init(expected: BoxProjection, in board: MoveBoard, local: Bool, db: Database) throws {
        guard board.move.householdId == expected.householdId, board.move.originHomeId == expected.homeId,
            board.boxes.first(where: { $0.id == expected.id }) == expected
        else { throw Error.changed }
        box = expected
        moveID = board.move.id
        self.local = local
        stage = board.stage
        room = board.rooms.first { $0.id == expected.roomId }?.name
        conflict = BoxNumberConflict.index(board.boxes)[expected.id]
        sticker = StickerIndex(board).lines.first { $0.id.kind == .box && $0.id.id == expected.id }
        let members = Set(expected.itemIds)
        let images = Set(expected.captureIds)
        linked = board.items.filter { members.contains($0.id) }
        photos = board.captures.filter { images.contains($0.id) }
        let owner = expected.householdId.uuidString
        routes = Set(
            try String.fetchAll(
                db,
                sql: "SELECT id FROM moves WHERE householdId = ? AND originHomeId = ?",
                arguments: [owner, expected.homeId.uuidString]))
        typealias Column = EventRow.Columns
        let history = try EventRow.filter(Column.streamId == expected.id.uuidString).fetchAll(db)
        guard routes.contains(board.move.id.uuidString), !history.isEmpty,
            history.allSatisfy({
                $0.householdId == owner && $0.streamType == StreamType.box.rawValue && $0.type != "subject.deleted"
            })
        else {
            throw Error.changed
        }
        versions = Set(history.map(\.id))
        custodyRecords = history.count { $0.type == "box.custody_recorded" }

        let kinds = ["move.tags_recorded", "move.condition_recorded", "move.separate_recorded"]
        let records = try EventRow.filter(
            Column.householdId == owner && Column.streamType == StreamType.moveEntry.rawValue
        )
        .filter(kinds.contains(Column.type)).fetchAll(db)
        var tags = Set<String>()
        var notes = Set<String>(), separate = Set<String>()
        for row in records {
            switch try row.decodeEnvelope().event {
            case .moveTagsRecorded(let tag) where tag.subject == .box && tag.subjectId == expected.id:
                tags.insert(row.id)
            case .moveSeparateRecorded(let value) where value.subject == .box && value.subjectId == expected.id:
                separate.insert(row.id)
            case .moveConditionRecorded(let note) where note.subject == .box && note.subjectId == expected.id:
                notes.insert(row.id)
            default: break
            }
        }
        stickers = tags
        reports = notes
        personal = separate
    }

    /// A swallowed no-op or unexpectedly retained child must roll back the
    /// entire transaction. Independent reports are intentionally retained.
    func verify(_ marker: EventEnvelope, db: Database) throws {
        guard try BoxRow.fetchOne(db, key: id.uuidString) == nil,
            let event = try EventRow.fetchOne(db, key: marker.id.uuidString),
            event.type == "subject.deleted", event.streamType == StreamType.box.rawValue,
            event.streamId == id.uuidString, event.householdId == box.householdId.uuidString
        else { throw Error.changed }
        // Bound SQLite parameters for a carton with a long private history.
        for (ids, present) in [(versions.union(stickers).union(personal), false), (reports, true)] {
            let keys = Array(ids)
            for start in stride(from: 0, to: keys.count, by: 400) {
                let batch = keys[start..<min(start + 400, keys.count)]
                guard
                    try EventRow.filter(batch.contains(EventRow.Columns.id)).fetchCount(db)
                        == (present ? batch.count : 0)
                else { throw Error.changed }
            }
        }
    }
}
