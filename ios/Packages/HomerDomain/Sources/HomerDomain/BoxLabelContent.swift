import Foundation

/// A sticker will be visible to strangers. It never offers a household
/// room name, even if a helper gets a more detailed handout privately.
public struct BoxLabelContent: Hashable, Sendable {
    public let numberLabel: String
    public let roomName: String
    public let fragile: Bool
    public let qrPayload: String
    public let spanish: Bool

    private init(_ box: BoxProjection, room: String, fragile: Bool, spanish: Bool) {
        numberLabel = (spanish ? "Caja " : "Box ") + String(box.number)
        roomName = room
        self.fragile = fragile
        qrPayload = BoxQRCode.encode(boxId: box.id)
        self.spanish = spanish
    }

    /// The board, line, number and group come from the same read. A later
    /// observation is also needed if a linked item gains a fragile flag.
    public static func reviewed(on board: MoveBoard, id: UUID, spanish: Bool = false) -> Self? {
        guard let box = board.boxes.first(where: { $0.id == id }), (1...9999).contains(box.number),
            board.boxes.count(where: { $0.id == id || $0.number == box.number }) == 1,
            !board.items.contains(where: { $0.id == id }),
            let marker = RoomMarkers(rooms: board.rooms)[box.roomId]
        else { return nil }
        let members = Set(box.itemIds)
        let fragile = box.fragile || board.items.contains { $0.fragile && members.contains($0.id) }
        return Self(box, room: marker.label(spanish: spanish), fragile: fragile, spanish: spanish)
    }
}
