import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private func capture(takenAt: Date, mediaType: CaptureAddedMediaType) -> CaptureProjection {
    CaptureProjection(
        id: UUID(), householdId: UUID(), homeId: UUID(), roomId: UUID(), moveId: nil, mediaType: mediaType,
        widthPx: mediaType == .roomplanSummary ? nil : 100, heightPx: mediaType == .roomplanSummary ? nil : 100,
        byteCount: 1000, sha256: String(repeating: "ab", count: 32),
        takenAt: takenAt, custodyPoint: .survey, source: mediaType == .roomplanSummary ? .roomplanScan : .camera,
    )
}

/// The device-check decision (docs/briefs/roomplan-1-capture-per-room.md exit criterion: "the
/// photo flow is unchanged on unsupported devices... a test for the device-check decision, which
/// lives outside the view"). `RoomCaptureSession.isSupported` itself cannot be called or faked
/// here (no RoomPlan on macOS) - these tests cover everything the view does with that one boolean
/// once it already has it.
struct RoomPlanAvailabilityTests {
    @Test func B2649SameRoomInAnotherMoveIsOutsideTheGalleryAndEveryScan() {
        let room = RoomProjection(id: UUID(), householdId: UUID(), homeId: UUID(), name: "Study", kind: .other)
        let move = UUID()
        func image(_ id: UUID?, home: UUID? = nil, household: UUID? = nil, place: UUID? = nil,
                   point: CustodyPoint = .survey) -> CaptureProjection {
            CaptureProjection(
                id: UUID(), householdId: household ?? room.householdId, homeId: home ?? room.homeId,
                roomId: place ?? room.id, moveId: id, mediaType: .jpeg, widthPx: 640, heightPx: 480,
                byteCount: 1000, sha256: String(repeating: "ab", count: 32), takenAt: Date(),
                custodyPoint: point, source: .camera)
        }
        let here = image(move), legacy = image(nil), box = image(move, point: .other)
        let inputs = [here, image(UUID()), image(move, place: UUID()), legacy,
                      image(nil, home: UUID()), image(move, household: UUID()), box]
        #expect(inputs.filter { RoomPlanAvailability.includes($0, room: room, move: move) } == [here, legacy, box])
        #expect(inputs.filter { RoomPlanAvailability.survey($0, room: room, move: move) } == [here, legacy])
    }

    @Test func offersScanOnlyWhenTheDeviceReportsSupport() {
        #expect(RoomPlanAvailability.shouldOfferScan(isSupported: true))
        #expect(!RoomPlanAvailability.shouldOfferScan(isSupported: false))
    }

    @Test func currentRoomPlanCaptureIsNilWhenTheRoomHasNoScan() {
        let photosOnly = [capture(takenAt: Date(), mediaType: .jpeg)]
        #expect(RoomPlanAvailability.currentRoomPlanCapture(in: photosOnly) == nil)
    }

    @Test func currentRoomPlanCaptureIsTheNewestScanWhenTheRoomWasScannedMoreThanOnce() {
        let older = capture(takenAt: Date(timeIntervalSince1970: 0), mediaType: .roomplanSummary)
        let newer = capture(takenAt: Date(timeIntervalSince1970: 100), mediaType: .roomplanSummary)
        let photo = capture(takenAt: Date(timeIntervalSince1970: 50), mediaType: .jpeg)

        let current = RoomPlanAvailability.currentRoomPlanCapture(in: [older, photo, newer])
        #expect(current?.id == newer.id)
    }

    @Test func photoCapturesExcludesRoomPlanSummariesButKeepsEveryImageMediaType() {
        let heic = capture(takenAt: Date(), mediaType: .heic)
        let jpeg = capture(takenAt: Date(), mediaType: .jpeg)
        let roomPlan = capture(takenAt: Date(), mediaType: .roomplanSummary)

        let photos = RoomPlanAvailability.photoCaptures(from: [heic, jpeg, roomPlan])
        #expect(Set(photos.map(\.id)) == Set([heic.id, jpeg.id]))
    }

    @Test func photoCapturesOfAnEmptyListIsEmpty() {
        #expect(RoomPlanAvailability.photoCaptures(from: []).isEmpty)
    }

    /// Security review fix round 1, L4 (negative test, SECURITY_BAR item 10): `photoCaptures` is
    /// an allowlist of known image media types, not a denylist of `.roomplanSummary` - an
    /// unrecognized media type (a newer app version's capture, synced in from another household
    /// device) must be excluded, not quietly treated as a photo and sent to the gateway.
    @Test func photoCapturesExcludesAnUnrecognizedMediaType() {
        let jpeg = capture(takenAt: Date(), mediaType: .jpeg)
        let unknown = capture(takenAt: Date(), mediaType: .unrecognized("document_page"))

        let photos = RoomPlanAvailability.photoCaptures(from: [jpeg, unknown])
        #expect(photos.map(\.id) == [jpeg.id])
    }
}
