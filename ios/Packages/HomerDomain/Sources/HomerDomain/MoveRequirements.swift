import Foundation
import HomerContracts

public enum ScopeInputError: LocalizedError, Equatable {
    case whole(Int), range, boxes, ambiguous
    public var errorDescription: String? {
        switch self {
        case .whole(let maximum): "Use a whole number from 0 to \(maximum), or leave the count blank."
        case .range: "Use a low and high total in order. For a flat extra charge, enter the same amount twice."
        case .boxes: "Choose which boxes you counted or enter a planned total."
        case .ambiguous: "This list needs review. Use a new line for each item and write counts as 3 × Chair."
        }
    }
}

func scopeNumber(_ raw: String, maximum: Int) throws -> Int? {
    let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !value.isEmpty else { return nil }
    guard value.utf8.count <= 8, value.utf8.allSatisfy({ (48...57).contains($0) }),
          let number = Int(value), number <= maximum else { throw ScopeInputError.whole(maximum) }
    return number
}

public extension MovingService {
    var label: String {
        switch self {
        case .stairs: "Flights of stairs"
        case .elevator: "Elevator access"
        case .longCarry: "Carry distance"
        case .shuttle: "Smaller truck or shuttle"
        case .assembly: "Disassembly and reassembly"
        case .packing: "Packing and materials"
        case .specialHandling: "Special handling"
        case .additionalStop: "Extra pickup or stop"
        case .storage: "Storage and redelivery"
        case .waiting: "Waiting time"
        case .protection: "Loss and damage protection"
        case .fuel: "Travel, fuel and tolls"
        default: "Other service"
        }
    }
}

public extension BuildingAccessTruck {
    var label: String {
        switch self {
        case .suitable: "Room for a large truck"
        case .limited: "Access is limited"
        default: "Still checking"
        }
    }
}

public extension BuildingAccess {
    static var empty: Self { .init(stairs: nil, elevator: nil, carryFeet: nil, truck: .unknown) }

    /// A reason to ask about a fee. No universal stair, distance or shuttle
    /// threshold is assumed. The actual terms depend on the mover and site.
    var topics: Set<MovingService> {
        var options: Set<MovingService> = []
        if let stairs, stairs > 0 { options.insert(.stairs) }
        if elevator == true { options.insert(.elevator) }
        if let carryFeet, carryFeet > 0 { options.insert(.longCarry) }
        if truck == .limited { options.insert(.shuttle) }
        return options
    }

    var summary: String? {
        var parts: [String] = []
        if let stairs { parts.append(stairs == 0 ? "no stair carry" : "\(stairs) flight\(stairs == 1 ? "" : "s")") }
        if let elevator { parts.append(elevator ? "elevator needed" : "no elevator needed") }
        if let carryFeet { parts.append("about \(carryFeet) ft from curb") }
        if truck != .unknown { parts.append(truck.label.lowercased()) }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}

public struct AccessFields: Equatable, Sendable {
    public var stairs: String
    public var elevator: Bool?
    public var carry: String
    public var truck: BuildingAccessTruck

    public init(_ value: BuildingAccess = .empty) {
        stairs = value.stairs.map(String.init) ?? ""
        elevator = value.elevator
        carry = value.carryFeet.map(String.init) ?? ""
        truck = value.truck
    }

    public func reviewed() throws -> BuildingAccess {
        .init(stairs: try scopeNumber(stairs, maximum: 200), elevator: elevator,
              carryFeet: try scopeNumber(carry, maximum: 100_000), truck: truck)
    }
}

public struct RequirementsDraft: Sendable {
    private let revision: UUID?
    private let move: UUID
    private let homes: [Address?]
    public var pickup: AccessFields
    public var delivery: AccessFields
    public var selected: Set<MovingService>

    public init(_ board: MoveBoard) {
        revision = board.requirements?.id
        move = board.move.id
        homes = [board.origin?.address, board.destination?.address]
        pickup = .init(board.requirements?.value.origin ?? .empty)
        delivery = .init(board.requirements?.value.destination ?? .empty)
        selected = Set(board.requirements?.value.services ?? [])
    }

    public var accessTopics: Set<MovingService> {
        let a = (try? pickup.reviewed().topics) ?? []
        let b = (try? delivery.reviewed().topics) ?? []
        return a.union(b)
    }

    func reviewed(_ board: MoveBoard) throws -> MoveRequirementsSet {
        guard board.move.id == move, board.requirements?.id == revision,
              [board.origin?.address, board.destination?.address] == homes else { throw MoveInputError.reference }
        let services = MovingService.allKnown.filter(selected.contains)
        guard services.count == selected.count else { throw MoveInputError.invalid }
        return .init(type: "move.requirements_set", moveId: move, origin: try pickup.reviewed(),
                     destination: try delivery.reviewed(), services: services)
    }
}

public extension MoveRequirementsSet {
    var topics: [MovingService] {
        let included = origin.topics.union(destination.topics).union(services)
        return MovingService.allKnown.filter(included.contains)
    }
    var locations: [String] {
        [origin.summary.map { "Pickup · " + $0 }, destination.summary.map { "Delivery · " + $0 }].compactMap { $0 }
    }
}

public extension MoveBoard {
    var serviceTopics: [MovingService] { requirements?.value.topics ?? [] }

    /// A request for comparable estimates. Explicitly omit the street address,
    /// item labels, high-value marks, serials, private notes and access codes.
    var estimateRequest: String {
        EstimateRequest(self, include: Set(MoverLeadUpdateIncluded.allKnown)).text
    }
}
