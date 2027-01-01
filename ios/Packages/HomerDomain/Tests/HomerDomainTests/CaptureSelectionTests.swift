import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private func capture(takenAt: Date, id: UUID = UUID(), mediaType: CaptureAddedMediaType = .jpeg) -> CaptureProjection {
    CaptureProjection(
        id: id, householdId: UUID(), homeId: UUID(), roomId: UUID(), moveId: nil, mediaType: mediaType,
        widthPx: mediaType == .roomplanSummary ? nil : 100, heightPx: mediaType == .roomplanSummary ? nil : 100,
        byteCount: 1000, sha256: String(repeating: "ab", count: 32),
        takenAt: takenAt, custodyPoint: .survey, source: mediaType == .roomplanSummary ? .roomplanScan : .camera,
    )
}

private let day0 = Date(timeIntervalSince1970: 0)

// --- fix round 1 item 8: "which photos are scanned" ----------------------------------------------

@Test func selectsNewestFirstWhenNothingIsScannedYet() {
    let oldest = capture(takenAt: day0)
    let middle = capture(takenAt: day0.addingTimeInterval(100))
    let newest = capture(takenAt: day0.addingTimeInterval(200))

    let selected = CaptureSelection.select(from: [oldest, middle, newest], observedCaptureIds: [])
    #expect(selected.map(\.id) == [newest.id, middle.id, oldest.id])
}

@Test func prefersUnscannedCapturesEvenWhenTheyAreOlderThanAScannedOne() {
    let scannedButNewest = capture(takenAt: day0.addingTimeInterval(200))
    let unscannedButOldest = capture(takenAt: day0)

    let selected = CaptureSelection.select(from: [scannedButNewest, unscannedButOldest], observedCaptureIds: [scannedButNewest.id])
    #expect(selected.map(\.id) == [unscannedButOldest.id, scannedButNewest.id])
}

@Test func ordersWithinEachUnscannedAndScannedGroupNewestFirst() {
    let scannedOld = capture(takenAt: day0)
    let scannedNew = capture(takenAt: day0.addingTimeInterval(50))
    let unscannedOld = capture(takenAt: day0.addingTimeInterval(100))
    let unscannedNew = capture(takenAt: day0.addingTimeInterval(150))

    let selected = CaptureSelection.select(
        from: [scannedOld, scannedNew, unscannedOld, unscannedNew], observedCaptureIds: [scannedOld.id, scannedNew.id],
    )
    #expect(selected.map(\.id) == [unscannedNew.id, unscannedOld.id, scannedNew.id, scannedOld.id])
}

@Test func capsAtMaxCapturesPerRun() {
    let captures = (0..<14).map { capture(takenAt: day0.addingTimeInterval(Double($0))) }
    let selected = CaptureSelection.select(from: captures, observedCaptureIds: [])
    #expect(selected.count == CaptureSelection.maxCapturesPerRun)
    #expect(CaptureSelection.maxCapturesPerRun == 10)
    // The 10 newest - the last 10 of the ascending-by-time fixture list above.
    #expect(Set(selected.map(\.id)) == Set(captures.suffix(10).map(\.id)))
}

@Test func selectingFromFewerThanTheCapDoesNotPadOrDuplicate() {
    let captures = (0..<3).map { capture(takenAt: day0.addingTimeInterval(Double($0))) }
    #expect(CaptureSelection.select(from: captures, observedCaptureIds: []).count == 3)
}

/// With 14 total captures and 10 selected (the cap), this is exactly the gap the review screen's
/// "Scanned 10 of 14 photos... Scan the rest" reads off (`InventoryProposal.images.count` vs
/// `totalCapturesInRoom`).
@Test func selectsExactlyTenOfFourteenLeavingFourForTheNextRun() {
    let captures = (0..<14).map { capture(takenAt: day0.addingTimeInterval(Double($0))) }
    let selected = CaptureSelection.select(from: captures, observedCaptureIds: [])
    #expect(selected.count == 10)
    #expect(captures.count - selected.count == 4)
}

// RoomPlan 1 (docs/briefs/roomplan-1-capture-per-room.md): a room's RoomPlan summary capture has
// no pixels and must never be sent to inventory_from_capture as though it were a photo - even
// when it is the newest, unscanned capture in the room, which would otherwise win first pick.
@Test func neverSelectsARoomPlanSummaryCaptureEvenWhenItIsTheNewestUnscannedOne() {
    let photo = capture(takenAt: day0)
    let roomPlanSummary = capture(takenAt: day0.addingTimeInterval(100), mediaType: .roomplanSummary)

    let selected = CaptureSelection.select(from: [photo, roomPlanSummary], observedCaptureIds: [])
    #expect(selected.map(\.id) == [photo.id])
}
