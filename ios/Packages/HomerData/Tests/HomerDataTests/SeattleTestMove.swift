import CryptoKit
import Foundation
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

private let testMoveDate = CalendarDate(year: 2027, month: 4, day: 24)

/// All real commands, validation, SQL writes, and queries. No in-test projection shortcuts.
struct SeattleTestMove {
    /// In the external rehearsal, identify the actual synthetic input the
    /// test opened. A passing run on the repository fallback won't match.
    /// No path, password, unlocked contents or resident records are logged.
    static func acknowledgeExample(_ name: String, at url: URL) throws {
        guard ProcessInfo.processInfo.environment["HOMER_TEST_ACKNOWLEDGE"] == "1" else { return }
        let bytes = try Data(contentsOf: url)
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        print("Homer practice input \(name) \(digest)")
    }

    let store: HouseholdStore
    let householdID: UUID
    let moveID: UUID
    let roomID: UUID
    let device = UUID()
    let clock = HLCGenerator()

    init(_ storage: HouseholdStore) throws {
        store = storage
        let device = device, clock = clock
        func cmd() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
        let creation = try Commands.createHousehold(context: cmd())
        let household = creation[0].streamId
        householdID = household
        try storage.append(creation)
        func home(_ city: String) throws -> UUID {
            let address = Address(line1: "123 Example Road", line2: nil, city: city, region: "WA", postalCode: "98101",
                                  country: "US", latitude: nil, longitude: nil)
            let events = try Commands.addHome(householdId: household, address: address, kind: nil, context: cmd())
            guard case .homeAdded(let value) = events[0].event else { throw MoveInputError.invalid }
            try storage.append(events)
            return value.homeId
        }
        let origin = try home("Seattle")
        let destination = try home("Bellevue")
        let move = try Commands.createMove(householdId: household, originHomeId: origin, destinationHomeId: destination,
            dateWindow: .init(earliestOn: testMoveDate, latestOn: testMoveDate, flexibility: .exact), captureIntent: .quickEstimate, context: cmd())
        try storage.append(move)
        moveID = move[0].streamId
        let room = try Commands.addRoom(householdId: household, homeId: origin, name: "Kitchen", kind: .kitchen, context: cmd())
        guard case .roomAdded(let value) = room[0].event else { throw MoveInputError.invalid }
        try storage.append(room)
        roomID = value.roomId
    }

    var board: MoveBoard { get throws { try #require(try store.moveBoard(id: moveID)) } }
    func command() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }

    @discardableResult func act(_ action: MoveAction) throws -> UUID {
        let commands = try board.batch(action, context: command(), custody: command())
        try store.append(commands)
        return commands[0].streamId
    }

    func add(_ text: String) throws {
        try store.append(board.addList(InventoryLine.parse(text), roomID: roomID, acceptDuplicates: false, context: command()))
    }

    func capture(_ data: Data, point: CustodyPoint) throws -> UUID {
        let batch = try Commands.addCapture(householdId: householdID, homeId: board.move.originHomeId, roomId: roomID,
            moveId: moveID, mediaType: .jpeg, widthPx: 3, heightPx: 3, byteCount: data.count,
            sha256: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined(),
            takenAt: Date(), custodyPoint: point, source: .camera, context: command())
        guard case .captureAdded(let capture) = batch[0].event else { throw MoveInputError.invalid }
        try store.append(batch)
        return capture.captureId
    }
}
