import Foundation
import HomerContracts

public extension MoveBoard {
    var canReviewNextMove: Bool {
        [.delivery, .closed].contains(stage) && settledRooms.contains { !$0.items.isEmpty }
    }
}

public enum NextMoveError: LocalizedError, Equatable {
    case stale, choose, room, damaged, alreadyStarted, notDelivered
    public var errorDescription: String? {
        switch self {
        case .stale: "The home or delivery record changed. Reopen this review before making a copy."
        case .choose: "Choose at least one line from your home, or start an empty move."
        case .room: "Enter a short room name for each selected group. Keep access codes out of names."
        case .damaged: "Confirm that you still have each previously damaged item and that it is ready to move."
        case .alreadyStarted: "A move from this inventory already exists. Reopen this screen to check it first."
        case .notDelivered: "Confirm the items at home before copying them."
        }
    }
}

/// A separate home and independent inventory. Never reuse the old destination
/// home ID. A later route edit would otherwise change the earlier agreement.
public struct NextMoveReview: Sendable, Equatable {
    public struct Line: Identifiable, Equatable, Sendable {
        public let id: UUID
        public let label: String
        public let category: ItemCategory
        public let quantity: Int
        public let estimated: Bool
        public let fragile: Bool
        public let recheckDamage: Bool
        public let needsSizing: Bool
        public let volume: VolumeRange
        public let weight: WeightRange
        public let dimensions: DimensionRange?
        public let afterMove: Bool
        public let personal: Bool
        fileprivate let deliveryID: UUID?
        fileprivate let cardID: UUID?

        fileprivate init(_ item: ItemProjection, received: LoadLine?, card: HomeItemRecord?) {
            id = item.id
            label = item.label
            category = item.category
            quantity = item.quantity
            estimated = item.quantityIsEstimate
            fragile = item.fragile
            afterMove = received == nil
            personal = received?.personal == true
            recheckDamage = received?.status == .damaged
            deliveryID = received?.arrivalID
            cardID = card?.id
            // A method string can contain model text. Keep only reviewed
            // numbers with an honest description of their new source.
            needsSizing = item.needsSizing || recheckDamage
            if needsSizing {
                volume = .init(lowCuFt: 0, highCuFt: 0, confidence: nil, method: "review_quantity")
                weight = .init(lowLb: 0, highLb: 0, confidence: nil, method: "review_quantity")
                dimensions = nil
            } else {
                let space = item.currentVolume ?? item.volumeRange
                let pounds = item.currentWeight ?? item.weightRange
                volume = .init(lowCuFt: space.lowCuFt, highCuFt: space.highCuFt,
                               confidence: space.confidence, method: "prior_inventory")
                weight = .init(lowLb: pounds.lowLb, highLb: pounds.highLb,
                               confidence: pounds.confidence, method: "prior_inventory")
                if let side = item.dimensionRange, side.lowIn <= side.highIn, (try? side.validate()) != nil {
                    dimensions = .init(lowIn: side.lowIn, highIn: side.highIn, confidence: side.confidence,
                                       method: "prior_inventory")
                } else { dimensions = nil }
            }
        }
    }

    public struct Room: Identifiable, Equatable, Sendable {
        public let id: String
        public let label: String
        public let kind: RoomKind
        public var lines: [Line]
        public var regular: Set<UUID> { Set(lines.filter { !$0.recheckDamage }.map(\.id)) }
    }

    public enum LeftOut: String, CaseIterable, Sendable {
        case unconfirmed = "Receipt unconfirmed"
        case missing = "Missing"
        case damaged = "Damage still open"
        case setAside = "Set aside"
        case invalid = "Review item details first"
    }

    public let sourceID: UUID
    public let household: UUID
    public let startingCity: Address?
    public let rooms: [Room]
    public let leftOut: [LeftOut: Int]
    public var lines: [Line] { rooms.flatMap(\.lines) }
    public let boxes: Int
    public let stage: MoveStageChangedStage

    public init(_ board: MoveBoard) {
        sourceID = board.move.id
        household = board.move.householdId
        stage = board.stage
        boxes = board.boxes.count
        // An unknown, foreign or partially specified route can be entered
        // explicitly. Never carry over street, unit, postal code or map data.
        if let address = board.destination?.address, ["US", "ZZ"].contains(address.country) {
            startingCity = try? MoveAddress.locality(city: address.city, state: address.country == "US" ? address.region : "")
        } else { startingCity = nil }

        let delivery = Dictionary(Reconciliation(board).lines.filter { $0.subject == .item }.map { ($0.id, $0) },
                                  uniquingKeysWith: { first, _ in first })
        let oldRooms = Dictionary(board.rooms.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var groups = [String: Room](), omitted = [LeftOut: Int]()
        for item in board.items + board.additions {
            guard item.disposition == .move || item.disposition == .undecided else {
                omitted[.setAside, default: 0] += 1
                continue
            }
            let received: LoadLine?
            if board.isAfterMove(item) {
                received = nil
            } else {
                guard let status = delivery[item.id], !status.separateConflict else {
                    omitted[.unconfirmed, default: 0] += 1
                    continue
                }
                if status.status == .missing { omitted[.missing, default: 0] += 1; continue }
                guard status.confirmedAtHome else { omitted[.unconfirmed, default: 0] += 1; continue }
                if status.status == .damaged {
                    guard let report = status.issue, board.issues[report.id]?.value.state == .resolved else {
                        omitted[.damaged, default: 0] += 1
                        continue
                    }
                }
                received = status
            }
            if board.homeHistory[item.id]?.unsettled == true {
                omitted[.invalid, default: 0] += 1
                continue
            }
            guard ItemCategory.allKnown.contains(item.category), (1...500).contains(item.quantity), Self.safe(item.label) else {
                omitted[.invalid, default: 0] += 1
                continue
            }
            let card = board.homeRecords[item.id]
            let room = oldRooms[item.roomId]
            let settled = card?.value.roomLabel
            let name = settled ?? room?.name ?? "Unassigned"
            let label = Self.safe(name) ? name : "Unassigned"
            // Keep two distinct original rooms even if they share a name.
            // Free-form destination room names are grouped as in settledRooms.
            let group = settled == nil ? "room/" + item.roomId.uuidString : "settled/" + label.lowercased()
            let kind: RoomKind = settled == nil && room.map({ RoomKind.allKnown.contains($0.kind) }) == true
                ? room?.kind ?? .other : .other
            groups[group, default: .init(id: group, label: label, kind: kind, lines: [])]
                .lines.append(.init(item, received: received, card: card))
        }
        rooms = groups.values.sorted { ($0.label, $0.id) < ($1.label, $1.id) }
        leftOut = omitted
    }

    fileprivate static func safe(_ text: String) -> Bool {
        let normalized = text.precomposedStringWithCompatibilityMapping
        return (1...200).contains(text.unicodeScalars.count) && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !text.unicodeScalars.contains { $0.properties.isBidiControl || CharacterSet.controlCharacters.contains($0) }
            && ClassERedaction.redactClassE(normalized) == normalized
    }
}

public struct NextMoveDraft: Sendable {
    public let review: NextMoveReview
    public var selected = Set<UUID>()
    public var checkedDamage = Set<UUID>()
    public var names: [String: String] = [:]
    public var kinds: [String: RoomKind] = [:]

    public init(review: NextMoveReview) { self.review = review }

    public var chosen: [NextMoveReview.Line] { review.lines.filter { selected.contains($0.id) } }
    public var pieces: Int { chosen.reduce(0) { $0 + $1.quantity } }
    public var groupCount: Int { review.rooms.filter { group in group.lines.contains { selected.contains($0.id) } }.count }
    public var canStart: Bool { problem == nil }
    public var problem: String? {
        do { try validate(); return nil }
        catch { return (error as? NextMoveError)?.errorDescription ?? "Check this selection." }
    }

    public mutating func include(_ room: NextMoveReview.Room, all: Bool) {
        if all { selected.formUnion(room.regular) }
        else {
            let ids = room.lines.map(\.id)
            selected.subtract(ids)
            checkedDamage.subtract(ids)
        }
    }

    private func validate() throws {
        guard review.stage == .delivery || review.stage == .closed else { throw NextMoveError.notDelivered }
        guard !selected.isEmpty, chosen.count == selected.count else { throw NextMoveError.choose }
        guard chosen.allSatisfy({ !$0.recheckDamage || checkedDamage.contains($0.id) }) else { throw NextMoveError.damaged }
        for room in review.rooms where room.lines.contains(where: { selected.contains($0.id) }) {
            guard NextMoveReview.safe(names[room.id] ?? room.label),
                  RoomKind.allKnown.contains(kinds[room.id] ?? room.kind) else { throw NextMoveError.room }
        }
    }

    /// One deterministic batch. Only item facts from the explicit allowlist
    /// above can become new inventory. New lines are undecided and unpacked.
    public func prepare(on board: MoveBoard, origin: Address, destination: Address, when date: DateWindow?,
                        context: CommandContext) throws -> (id: UUID, events: [EventEnvelope]) {
        guard review == NextMoveReview(board) else { throw NextMoveError.stale }
        try validate()
        let opening = try MoveOpening(household: review.household, origin: origin, destination: destination, date: date,
            start: .inventory(.haveInventory), source: review.sourceID, context: context.part(0))
        guard case .homeAdded(let home) = opening.events.first?.event else { throw MoveInputError.invalid }
        var result = opening.events
        for (i, group) in review.rooms.enumerated() {
            let selectedHere = group.lines.filter { selected.contains($0.id) }
            guard !selectedHere.isEmpty else { continue }
            let label = (names[group.id] ?? group.label).trimmingCharacters(in: .whitespacesAndNewlines)
            let roomContext = context.part(i + 1)
            let newRoom = try Commands.addRoom(householdId: review.household, homeId: home.homeId,
                name: label, kind: kinds[group.id] ?? group.kind, context: roomContext)
            guard case .roomAdded(let room) = newRoom.first?.event else { throw MoveInputError.invalid }
            result += newRoom
            for (j, line) in selectedHere.enumerated() {
                let child = roomContext.part(j + 2)
                let itemID = DeterministicID.derive(from: child.commandId, index: 0)
                let added = ItemAdded(type: "item.added", itemId: itemID, label: line.label, category: line.category,
                    quantity: line.quantity, quantityIsEstimate: line.estimated, volume: line.volume, weight: line.weight,
                    dimensionRange: line.dimensions, fragile: line.fragile, disassemblyNotes: nil, homeId: home.homeId,
                    roomId: room.roomId)
                let (actor, user) = EventEnvelopeBuilder.userActionProvenance(context: child)
                result.append(try EventEnvelopeBuilder.makeEnvelope(index: 1, householdId: review.household,
                    streamType: .item, streamId: itemID, event: .itemAdded(added), actor: actor,
                    provenance: user + [Self.reference(line.id)], proposalId: nil, context: child))
            }
        }
        return (opening.id, result)
    }

    static func reference(_ id: UUID) -> Provenance {
        .init(source: .init(kind: .derived, id: "prior_home/1/" + id.uuidString, locator: nil),
              extractor: .init(kind: .rule, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
              confidence: nil)
    }
}

public extension EventEnvelope {
    var priorMoveID: UUID? {
        let prefix = "prior_home/1/"
        guard case .moveCreated(let move) = event, streamType == .move, streamId == move.moveId,
              let link = provenance.first(where: { $0.source.kind == .derived && $0.source.id.hasPrefix(prefix) })
        else { return nil }
        return UUID(uuidString: String(link.source.id.dropFirst(prefix.count)))
    }
}
