import Foundation
import HomerContracts

public enum MoveAddressError: LocalizedError, Equatable {
    case city, state, address

    public var errorDescription: String? {
        switch self {
        case .city: "Use only a city name here or leave it open. For a street address, use the full address option."
        case .state: "Use a US state such as WA or leave it open. Choose a full address for other countries."
        case .address: "Check the address and country code. Leave out access codes."
        }
    }
}

public enum MoveAddress {
    /// An undecided route can have no state or country. Never substitute WA.
    public static func locality(city: String = "", state: String = "") throws -> Address {
        guard !forbiddenCharacter(city) else { throw MoveAddressError.city }
        guard !forbiddenCharacter(state) else { throw MoveAddressError.state }
        var name = city.trimmingCharacters(in: .whitespacesAndNewlines)
        let input = state.trimmingCharacters(in: .whitespacesAndNewlines)
        var region = ""
        if !input.isEmpty {
            guard let code = MoveRoute.stateCode(input) else { throw MoveAddressError.state }
            region = code
        }
        // Accept a pasted city/state pair only when the two fields agree.
        // "Portland" alone is deliberately ambiguous.
        let parts = name.components(separatedBy: ",")
        if parts.count == 2 {
            guard let code = MoveRoute.stateCode(parts[1]), region.isEmpty || code == region else {
                throw MoveAddressError.state
            }
            name = parts[0].trimmingCharacters(in: .whitespaces)
            region = code
        }
        guard name.isEmpty || MoveTextPrivacy.city(name) else { throw MoveAddressError.city }
        let value = Address(line1: "", line2: nil, city: name, region: region, postalCode: "",
                            country: region.isEmpty ? "ZZ" : "US", latitude: nil, longitude: nil)
        try validate(value)
        return value
    }

    static func forbiddenCharacter(_ value: String) -> Bool {
        value.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) ||
            CharacterSet.newlines.contains($0) }
    }

    public static func validate(_ address: Address) throws {
        try address.validate()
        for text in [address.line1, address.line2, address.city, address.region, address.postalCode].compactMap({ $0 }) {
            let canonical = text.precomposedStringWithCompatibilityMapping
            guard text.unicodeScalars.count <= 240,
                  !text.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) ||
                      (0x202a...0x202e).contains($0.value) || (0x2066...0x2069).contains($0.value) }),
                  ClassERedaction.redactClassE(canonical) == canonical else { throw MoveAddressError.address }
        }
    }
}

public extension Commands {
    static func setAddress(for home: HomeProjection, address: Address, context: CommandContext) throws -> EventEnvelope {
        try MoveAddress.validate(address)
        let event = HomeAddressSet(type: "home.address_set", homeId: home.id, address: address)
        let (actor, human) = EventEnvelopeBuilder.userActionProvenance(context: context)
        return try EventEnvelopeBuilder.makeEnvelope(index: 0, householdId: home.householdId,
            streamType: .household, streamId: home.householdId, event: .homeAddressSet(event),
            actor: actor, provenance: human, proposalId: nil, context: context)
    }
}

public extension MoveBoard {
    /// Check the snapshot being edited. A stale form cannot silently overwrite
    /// an address which just changed through sync.
    func changeRoute(from: Address, to: Address, wasOrigin: Address, wasDestination: Address,
                     context: CommandContext) throws -> [EventEnvelope] {
        guard let origin, let destination, origin.address == wasOrigin, destination.address == wasDestination,
              origin.id != destination.id else { throw MoveInputError.reference }
        var updates: [EventEnvelope] = []
        if from != origin.address {
            updates.append(try Commands.setAddress(for: origin, address: from, context: context.part(0)))
        }
        if to != destination.address {
            updates.append(try Commands.setAddress(for: destination, address: to, context: context.part(1)))
        }
        if !updates.isEmpty, requirements != nil {
            // A curb or elevator constraint belongs to a particular address.
            // Keep unrelated services and the end they didn't change.
            var refreshed = RequirementsDraft(self)
            if from != origin.address { refreshed.pickup = .init() }
            if to != destination.address { refreshed.delivery = .init() }
            updates.append(try record(.requirements(refreshed), context: context.part(2)))
        }
        return updates
    }
}

/// The first thing someone needs might be an extra charge at a truck. The
/// receipt, move and homes commit together, with no placeholder date or vendor.
public struct MoveOpening: Sendable {
    public let id: UUID
    public let events: [EventEnvelope]

    public enum Start: Sendable {
        case inventory(CaptureIntent)
        case reviewMover
        case plan(MovePlanSelectedMethod, MovePlanSelectedPacking, MovePlanSelectedPriority)
        case extra(Money, reason: String?)
        case release(ReleaseReport)
        case crew(CrewStamp, part: CrewShiftPart = .wholeMove)
    }

    public init(household: UUID, origin: Address, destination: Address, date: DateWindow?,
                sameDay: CalendarDate? = nil, start: Start, source: UUID? = nil, context: CommandContext) throws {
        try OpeningDays.check(date, sameDay: sameDay)
        try MoveAddress.validate(origin)
        try MoveAddress.validate(destination)
        let a = try Commands.addHome(householdId: household, address: origin, kind: nil, context: context.part(0))
        let b = try Commands.addHome(householdId: household, address: destination, kind: nil, context: context.part(1))
        guard case .homeAdded(let from) = a.first?.event, case .homeAdded(let to) = b.first?.event else {
            throw MoveInputError.invalid
        }
        let intent: CaptureIntent?
        if case .inventory(let chosen) = start { intent = chosen } else { intent = nil }
        let c = try Commands.createMove(householdId: household, originHomeId: from.homeId, destinationHomeId: to.homeId,
                                       dateWindow: date, captureIntent: intent, inventorySource: source, context: context.part(2))
        guard case .moveCreated(let move) = c.first?.event else { throw MoveInputError.invalid }
        id = move.moveId
        var list = a + b + c
        let first: MoveAction?
        switch start {
        case .plan(let method, let packing, let priority):
            first = .plan(method, packing, priority, offer: nil)
        case .extra(let price, let note):
            let clean = note?.trimmingCharacters(in: .whitespacesAndNewlines)
            let reason = clean.flatMap { $0.isEmpty ? nil : $0 } ?? "Extra charge requested"
            first = .money(.extraRequested, price, reason: reason)
        case .crew(let stamp, let part): first = .crew(.start(stamp, part: part))
        case .release(let report): first = .release(report)
        case .inventory, .reviewMover: first = nil
        }
        if first != nil || sameDay != nil {
            let board = MoveBoard(move: .init(id: move.moveId, householdId: household, originHomeId: from.homeId,
                destinationHomeId: to.homeId, dateWindow: date, captureIntent: intent))
            if let first { list.append(try board.record(first, context: context.part(3))) }
            if let sameDay {
                list.append(try board.record(.book(.delivery, "Check the delivery time", sameDay, sameDay), context: context.part(4)))
            }
        }
        events = list
    }
}
