import Foundation
import HomerContracts

/// A reference to the saved bytes. The household, move and capture scope
/// travel with the selection even when reached from a single preview.
public struct OriginalFile: Identifiable, Hashable, Sendable {
    public struct ID: Hashable, Sendable {
        public let household: UUID
        public let move: UUID
        public let subject: UUID
        public let document: Bool
    }
    public let id: ID
    public let bytes: Int
    public let digest: String
    public let date: Date
    public let mediaType: CaptureAddedMediaType?
    public let sharedHome: Bool
    private let origin: UUID
    private let destination: UUID
    private let captureHome: UUID?
    private let room: UUID?

    public var title: String {
        switch mediaType {
        case nil: "PDF"
        case .roomplanSummary: "Room measurement"
        case .jpeg, .heic: "Photo"
        default: "File"
        }
    }
    public var supported: Bool {
        switch mediaType {
        case nil, .jpeg, .heic, .roomplanSummary: true
        default: false
        }
    }
    public init?(move: MoveProjection, document: DocumentProjection) {
        guard document.moveId == move.id, document.householdId == move.householdId else { return nil }
        id = ID(household: move.householdId, move: move.id, subject: document.id, document: true)
        bytes = document.byteCount
        digest = document.sha256
        date = document.receivedAt
        origin = move.originHomeId
        destination = move.destinationHomeId
        captureHome = nil
        sharedHome = false
        mediaType = nil
        room = nil
    }

    public init?(move: MoveProjection, capture: CaptureProjection) {
        guard capture.householdId == move.householdId,
            (capture.homeId == move.originHomeId && (capture.moveId == nil || capture.moveId == move.id))
                || (capture.homeId == move.destinationHomeId && capture.moveId == move.id)
        else { return nil }
        id = ID(household: move.householdId, move: move.id, subject: capture.id, document: false)
        bytes = capture.byteCount
        digest = capture.sha256
        date = capture.takenAt
        origin = move.originHomeId
        destination = move.destinationHomeId
        captureHome = capture.homeId
        sharedHome = capture.moveId == nil
        mediaType = capture.mediaType
        room = capture.roomId
    }
}

/// Keep descriptive names off requests. Use only the current live board
/// to pair a name with the saved copy on the device.
public struct OfflineList: Hashable, Sendable {
    public struct Row: Identifiable, Hashable, Sendable {
        public let file: OriginalFile
        public var id: OriginalFile.ID { file.id }
        public let label: String
    }

    public let move: UUID
    public let household: UUID
    public let rows: [Row]
    public var files: [OriginalFile] { rows.map(\.file) }

    public init(_ board: MoveBoard) {
        move = board.move.id
        household = board.move.householdId
        var names: [UUID: String] = [:]
        for booking in board.reservations {
            if let id = booking.value.documentId { names[id] = "Reservation · " + booking.value.terms.vendor }
        }
        for bid in board.offers {
            if let id = bid.value.documentId { names[id] = bid.value.kind.label + " · " + bid.value.terms.vendor }
        }
        var selected: Row?
        if let bid = board.selected, let id = bid.value.documentId {
            names[id] = "Selected · " + bid.value.terms.vendor
        }
        var paperwork: [Row] = []
        for doc in board.documents.reversed() {
            guard let file = OriginalFile(move: board.move, document: doc) else { continue }
            let row = Row(file: file, label: names[doc.id] ?? "Saved document")
            if board.selected?.value.documentId == doc.id { selected = row } else { paperwork.append(row) }
        }
        var rooms: [UUID: String] = [:]
        for room in board.rooms { rooms[room.id] = room.name }
        for room in board.destinationRooms { rooms[room.id] = "Arrival · " + room.name }
        var evidence: [UUID: String] = [:]
        for note in board.journal {
            if let id = note.value.captureId { evidence[id] = note.value.kind.label }
        }
        if !board.observations.isEmpty {
            for line in Reconciliation(board).lines {
                if let id = line.beforePhotoID { evidence[id] = "Before loading · " + line.label }
                if let id = line.loadingPhotoID { evidence[id] = "Pickup · " + line.label }
                if let id = line.deliveryPhotoID { evidence[id] = "Delivery · " + line.label }
            }
        }
        var reports: [Row] = []
        var others: [Row] = []
        for photo in (board.captures + board.destinationCaptures).reversed() {
            guard let file = OriginalFile(move: board.move, capture: photo) else { continue }
            if let label = evidence[photo.id] {
                reports.append(Row(file: file, label: label))
            } else {
                let place =
                    rooms[photo.roomId] ?? (photo.homeId == board.move.originHomeId ? "At pickup" : "At delivery")
                others.append(Row(file: file, label: file.sharedHome ? place + " · Shared home" : place))
            }
        }
        rows = [selected].compactMap { $0 } + paperwork + reports + others
    }
}

extension MoveBoard {
    public func includesAnyFile(in ids: Set<UUID>) -> Bool {
        guard !ids.isEmpty else { return false }
        return documents.contains { ids.contains($0.id) } || captures.contains { ids.contains($0.id) }
            || destinationCaptures.contains { ids.contains($0.id) }
    }
}
