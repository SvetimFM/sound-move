import Foundation
import Testing

@testable import HomerDomain

// --- BoxQRCode: the payload is the opaque id only -----------------------------------------------

@Test func encodeProducesExactlyThePrefixPlusTheLowercasedId() {
    let boxId = UUID(uuidString: "B0C1D2E3-F4A5-4B6C-8D7E-8F9A0B1C2D3E")!
    let payload = BoxQRCode.encode(boxId: boxId)
    #expect(payload == "homer:box:b0c1d2e3-f4a5-4b6c-8d7e-8f9a0b1c2d3e")
    // Negative: the payload never carries anything beyond the prefix and the id - no household
    // id, no room, no contents (SECURITY_BAR item 10).
    #expect(!payload.contains("household"))
    #expect(payload.count == BoxQRCode.payloadPrefix.count + 36)
}

@Test func decodeRecoversTheExactIdEncodeWasGiven() {
    let boxId = UUID()
    #expect(BoxQRCode.decode(BoxQRCode.encode(boxId: boxId)) == boxId)
}

@Test func decodeIsCaseInsensitiveOnTheUUIDItself() {
    let boxId = UUID()
    let upper = BoxQRCode.payloadPrefix + boxId.uuidString.uppercased()
    #expect(BoxQRCode.decode(upper) == boxId)
}

// --- negative: a foreign code is rejected, not half-parsed ---------------------------------------

@Test func decodeRejectsAPlainUUIDWithNoPrefix() {
    #expect(BoxQRCode.decode(UUID().uuidString) == nil)
}

@Test func decodeRejectsAnUnrelatedURL() {
    #expect(BoxQRCode.decode("https://example.com/not-a-box") == nil)
}

@Test func decodeRejectsAPrefixWithGarbageInPlaceOfTheId() {
    #expect(BoxQRCode.decode("homer:box:not-a-uuid") == nil)
}

@Test func decodeRejectsEmptyString() {
    #expect(BoxQRCode.decode("") == nil)
}

// --- BoxScanOutcome: resolve against known boxes --------------------------------------------------

@Test func resolveRecognizesAKnownBox() {
    let boxId = UUID()
    let outcome = BoxScanOutcome.resolve(scannedPayload: BoxQRCode.encode(boxId: boxId), knownBoxIds: [boxId, UUID()])
    #expect(outcome == .recognized(boxId: boxId))
    #expect(outcome.rejectionMessage == nil)
}

@Test func resolveRejectsAWellFormedCodeForAnUnknownBox() {
    let boxId = UUID()
    let outcome = BoxScanOutcome.resolve(scannedPayload: BoxQRCode.encode(boxId: boxId), knownBoxIds: [])
    #expect(outcome == .unknownBox(boxId: boxId))
    #expect(outcome.rejectionMessage != nil)
}

@Test func resolveRejectsAForeignCodePolitely() {
    let outcome = BoxScanOutcome.resolve(scannedPayload: "https://example.com", knownBoxIds: [UUID()])
    #expect(outcome == .foreignCode)
    #expect(outcome.rejectionMessage != nil)
    #expect(outcome.rejectionMessage != BoxScanOutcome.unknownBox(boxId: UUID()).rejectionMessage)
}

// --- BoxLabelContent: never more than the brief names ---------------------------------------------

@Test func labelContentCarriesOnlyNumberRoomFragileAndTheOpaquePayload() throws {
    let box = BoxProjection(
        id: UUID(), householdId: UUID(), homeId: UUID(), roomId: UUID(), number: 14,
        contentsSummary: "Books, jewelry, the home safe combination",  // must never leak into the label
        fragile: true, captureIds: [], itemIds: [],
    )
    let room = RoomProjection(id:box.roomId, householdId:box.householdId, homeId:box.homeId, name:"PRIVATE",kind:.kitchen)
    let board = MoveBoard(move:.init(id:UUID(), householdId:box.householdId,originHomeId:box.homeId,
                                     destinationHomeId:UUID(), dateWindow:nil, captureIntent:nil),
                            rooms:[room], boxes:[box])
    let content = try #require(BoxLabelContent.reviewed(on:board,id:box.id))
    #expect(content.numberLabel == "Box 14")
    #expect(content.roomName == "Kitchen · \(RoomMarker(id:room.id,room:room).code)")
    #expect(!content.roomName.contains("PRIVATE"))
    #expect(content.fragile == true)
    #expect(content.qrPayload == BoxQRCode.encode(boxId: box.id))
    #expect(BoxQRCode.decode(content.qrPayload) == box.id)
}
