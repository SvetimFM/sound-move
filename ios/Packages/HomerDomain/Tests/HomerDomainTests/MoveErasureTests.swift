import Foundation
import HomerContracts
import HomerDomain
import Testing

@Suite struct MoveErasureTests {
    private let household = UUID()
    private let moveID = UUID()
    private let first = UUID()
    private let last = UUID()
    private var move: MoveProjection {
        .init(
            id: moveID, householdId: household, originHomeId: first, destinationHomeId: last, dateWindow: nil,
            captureIntent: nil)
    }
    private func command() -> CommandContext { .init(deviceId: UUID(), hlcGenerator: HLCGenerator()) }

    @Test func theMarkerOnlyAppliesToTheReviewedGraph() throws {
        let action = try Commands.eraseMove(move, context: command())
        let body = try #require(action.moveErasure)
        let doc = try #require(
            try JSONSerialization.jsonObject(with: HomerJSON.encoder.encode(body)) as? [String: String])
        #expect(Set(doc.keys) == ["type", "moveId", "originHomeId", "destinationHomeId"])
        #expect(action.isRemoval(of: move))
        #expect(MoveProjector.reduce(move, applying: action) == nil)
        for sample in [
            (UUID(), moveID, first, last), (household, UUID(), first, last),
            (household, moveID, UUID(), last), (household, moveID, first, UUID()),
            (household, moveID, last, first),
        ] {
            let other = MoveProjection(
                id: sample.1, householdId: sample.0, originHomeId: sample.2,
                destinationHomeId: sample.3, dateWindow: nil, captureIntent: nil)
            #expect(!action.isRemoval(of: other))
            #expect(MoveProjector.reduce(other, applying: action) == other)
        }
        let same = MoveProjection(
            id: moveID, householdId: household, originHomeId: first,
            destinationHomeId: first, dateWindow: nil, captureIntent: nil)
        #expect(throws: MoveErasureError.incomplete) { try Commands.eraseMove(same, context: command()) }
    }

    @Test func aMemberMarkerKeepsThePublicIdentityAndNoOriginalText() throws {
        func box(_ home: UUID, _ id: UUID) throws -> EventEnvelope {
            try BoxCommands.addBox(
                householdId: id, homeId: home, roomId: UUID(), number: 17,
                contentsSummary: "Fictional green teacup", fragile: true, captureIds: [], itemIds: [],
                context: command()
            ).envelope
        }
        let action = try Commands.eraseMove(move, context: command())
        let local = try box(first, household)
        let removed = try action.memberTombstone(for: local)
        #expect(removed.streamId == local.streamId && removed.streamType == .box)
        #expect(removed.erasingMoveID == move.id)
        #expect(try removed == action.memberTombstone(for: local))
        #expect(!String(decoding: try HomerJSON.encoder.encode(removed), as: UTF8.self).contains("teacup"))
        #expect(throws: MoveErasureError.incomplete) { try action.memberTombstone(for: box(UUID(), household)) }
        #expect(throws: MoveErasureError.incomplete) { try action.memberTombstone(for: box(first, UUID())) }
        #expect(throws: MoveErasureError.incomplete) { try action.memberTombstone(for: removed) }
    }
}
