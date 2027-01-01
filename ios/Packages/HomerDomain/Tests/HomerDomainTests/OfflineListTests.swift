import Foundation
import HomerContracts
import HomerDomain
import Testing

@Suite struct OfflineListTests {
    @Test func keepsEveryLiveFileScopedToTheMoveAndSharesOnlyAtPickup() throws {
        let move = MoveProjection(
            id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(), dateWindow: nil,
            captureIntent: nil)
        func picture(
            _ home: UUID, for trip: UUID?, owner: UUID? = nil,
            media: CaptureAddedMediaType = .jpeg
        ) -> CaptureProjection {
            .init(
                id: UUID(), householdId: owner ?? move.householdId, homeId: home, roomId: UUID(), moveId: trip,
                mediaType: media, widthPx: nil, heightPx: nil, byteCount: 70, sha256: String(repeating: "d", count: 64),
                takenAt: Date(),
                custodyPoint: .survey, source: .camera)
        }
        func pdf(_ owner: UUID, trip: UUID) -> DocumentProjection {
            .init(
                id: UUID(), householdId: owner, moveId: trip, sha256: String(repeating: "e", count: 64),
                pageCount: 1, byteCount: 280, channel: .fileImport, receivedAt: Date(), kind: nil,
                classificationConfidence: nil,
                quoteExtraction: nil, confirmedFacts: [:])
        }
        let mine = pdf(move.householdId, trip: move.id)
        let shared = picture(move.originHomeId, for: nil)
        let specific = picture(move.originHomeId, for: move.id, media: .heic)
        let atDelivery = picture(move.destinationHomeId, for: move.id)
        let measurement = picture(move.originHomeId, for: nil, media: .roomplanSummary)
        let wrong = [
            picture(move.originHomeId, for: UUID()), picture(move.destinationHomeId, for: UUID()),
            picture(move.originHomeId, for: move.id, owner: UUID()),
            picture(UUID(), for: move.id), picture(move.destinationHomeId, for: nil),
        ]
        let wrongPDFs = [pdf(UUID(), trip: move.id), pdf(move.householdId, trip: UUID())]
        let board = MoveBoard(
            move: move, captures: [shared, specific, atDelivery, measurement] + wrong, documents: [mine] + wrongPDFs)
        let list = OfflineList(board)
        #expect(list.files.first?.id.subject == mine.id)
        #expect(Set(list.files.map(\.id.subject)) == [mine.id, shared.id, specific.id, atDelivery.id, measurement.id])
        #expect(list.files.map(\.title).sorted() == ["PDF", "Photo", "Photo", "Photo", "Room measurement"])
        #expect(list.files.filter(\.sharedHome).count == 2)
        #expect(board.captures.count == 3)
        #expect(board.destinationCaptures.count == 1)
        #expect(wrong.compactMap { OriginalFile(move: move, capture: $0) }.isEmpty)
        #expect(wrongPDFs.compactMap { OriginalFile(move: move, document: $0) }.isEmpty)
        #expect(OfflineList(MoveBoard(move: move)).files.isEmpty)
        #expect(OfflineList(board.withPendingCapture(wrong[0])) == list)
    }
}
