import Foundation
import HomerContracts

public enum InventoryCopyError: LocalizedError, Equatable {
    case changed, empty, privateFields, unsafe, layout

    public var errorDescription: String? {
        switch self {
        case .changed: "This inventory changed. Reopen it and make a new selection."
        case .empty: "Choose a purpose and at least one confirmed item."
        case .privateFields: "Confirm the extra details you selected for this copy."
        case .unsafe: "Check the selected labels and details for contact information, codes or unsupported characters. You can leave out a field or item."
        case .layout: "A detail could not fit on the page. Check the longest fields or leave out an item."
        }
    }
}

public enum HomeCopyPurpose: String, CaseIterable, Sendable {
    case personal = "Household record"
    case coverage = "Coverage review"
    case service = "Service visit"
}

public enum HomeCopyField: String, CaseIterable, Sendable {
    case room = "Room names"
    case product = "Manufacturer and model"
    case warranty = "Warranty end dates"
    case purchase = "Purchase dates and prices"
    case serial = "Serial numbers"

    public var sensitive: Bool { self != .room }
}

/// The only input the renderer receives. No source IDs, original move, household,
/// contacts, dates of travel, service notes or receipt references travel with it.
public struct HomeCopy: Equatable, Sendable {
    public struct Row: Equatable, Sendable {
        public let label: String
        public let quantity: Int
        public let approximate: Bool
        public let afterMove: Bool
        public let personal: Bool
        public let damage: Int
        public let room: String?
        public let manufacturer: String?
        public let model: String?
        public let serial: String?
        public let purchased: CalendarDate?
        public let paid: Money?
        public let warranty: CalendarDate?

        public var count: String { (approximate ? "~" : "") + "\(quantity)" }
        public var receiptStatus: String {
            if afterMove { return "Added later" }
            if personal { return SeparateChoice.here.title }
            if damage > 0 { return "\(damage) reported damaged" }
            return "Received"
        }
        public var details: [String] {
            var result: [String] = []
            if let room { result.append("Room · " + room) }
            if let manufacturer { result.append("Make · " + manufacturer) }
            if let model { result.append("Model · " + model) }
            if let serial { result.append("Serial · " + serial) }
            if let purchased { result.append("Purchased · " + purchased.description) }
            if let paid { result.append("Paid for line · " + MoveMoney.display(paid)) }
            if let warranty { result.append("Warranty end · " + warranty.description) }
            return result
        }
    }

    public let day: CalendarDate
    public let purpose: HomeCopyPurpose
    public let rows: [Row]
    public var pieces: Int { rows.reduce(0) { $0 + $1.quantity } }
    public var summary: String {
        let estimated = rows.contains { $0.approximate }
        return "\(rows.count) selected lines   /   \(estimated ? "about " : "")\(pieces) pieces"
    }

    fileprivate init(day: CalendarDate, purpose: HomeCopyPurpose, rows: [Row]) {
        self.day = day
        self.purpose = purpose
        self.rows = rows
    }
}

/// Compare the state under review, including changes that have the same text.
/// Selections are frozen. A later card can never inject a new serial or price.
public struct HomeInventoryReview: Equatable, Sendable {
    public struct Line: Identifiable, Equatable, Sendable {
        public let id: UUID
        public let label: String
        public let quantity: Int
        public let approximate: Bool
        public let afterMove: Bool
        public let personal: Bool
        public let damage: Int
        fileprivate let delivery: UUID?
        fileprivate let versions: Set<UUID>
        fileprivate let card: MoveHomeItemRecorded?

        public var summary: String {
            var result = "\(approximate ? "About " : "")\(quantity) × \(label)"
            if afterMove { result += " · Added later" }
            if personal { result += " · " + SeparateChoice.here.title }
            if damage > 0 { result += " · \(damage) reported damaged at delivery" }
            return result
        }

        public func available(_ field: HomeCopyField) -> Bool {
            switch field {
            case .room: true
            case .product: card?.manufacturer != nil || card?.model != nil
            case .warranty: card?.warrantyEndsOn != nil
            case .purchase: card?.purchasedOn != nil || card?.paid != nil
            case .serial: card?.serial != nil
            }
        }

        fileprivate func row(_ fields: Set<HomeCopyField>, room: String) throws -> HomeCopy.Row {
            let row = HomeCopy.Row(label: label, quantity: quantity, approximate: approximate,
                afterMove: afterMove, personal: personal, damage: damage, room: fields.contains(.room) ? room : nil,
                manufacturer: fields.contains(.product) ? card?.manufacturer : nil,
                model: fields.contains(.product) ? card?.model : nil, serial: fields.contains(.serial) ? card?.serial : nil,
                purchased: fields.contains(.purchase) ? card?.purchasedOn : nil,
                paid: fields.contains(.purchase) ? card?.paid : nil,
                warranty: fields.contains(.warranty) ? card?.warrantyEndsOn : nil)
            guard (1...500).contains(quantity), (0...quantity).contains(damage),
                  row.paid.map(MoveMoney.isValid) != false,
                  [row.purchased, row.warranty].compactMap({ $0 }).allSatisfy(CalendarDateMath.isReal) else {
                throw InventoryCopyError.unsafe
            }
            for text in [row.label, row.room, row.manufacturer, row.model, row.serial].compactMap({ $0 }) {
                let normalized = text.precomposedStringWithCompatibilityMapping
                guard text.unicodeScalars.count <= 200, !text.contains(where: \.isNewline),
                      (try? HomeText.check([text])) != nil,
                      normalized.range(of: #"@|://|\bwww\.|\b(?:call me|contact|password|passcode|gate code|account|apt\.?|unit|suite)\s*[:#\d]|\b\d{1,6}\s+(?:[\p{L}\d.'-]+\s+){1,6}(?:road|street|st|ave|avenue|drive|dr|boulevard|blvd|lane|ln|pl|place|ct|court|way|pkwy|nw|sw|ne|se)\b|(?<!\d)(?:\+?1[ .-]?)?\(?\d{3}\)?[ .-]?\d{3}[ .-]?\d{4}(?!\d)"#,
                            options: [.regularExpression, .caseInsensitive]) == nil else { throw InventoryCopyError.unsafe }
            }
            return row
        }
    }

    public struct Room: Identifiable, Equatable, Sendable {
        public let id: String
        public let name: String
        public let lines: [Line]
        public var keys: Set<UUID> { Set(lines.map(\.id)) }
    }

    public let rooms: [Room]
    public let excluded: Int
    private let moveID: UUID
    private let household: UUID
    private let stage: MoveStageChangedStage
    public var lines: [Line] { rooms.flatMap(\.lines) }

    public init(_ board: MoveBoard) {
        moveID = board.move.id
        household = board.move.householdId
        stage = board.stage
        let cargo = Reconciliation(board)
        let delivery = Dictionary(cargo.lines.filter { $0.subject == .item }.map { ($0.id, $0) },
                                  uniquingKeysWith: { a, _ in a })
        var count = 0
        let ready = board.settledRooms(in: cargo).compactMap { group -> Room? in
            let lines = group.items.compactMap { item -> Line? in
                guard board.householdStarted, board.homeHistory[item.id]?.unsettled != true else { return nil }
                let later = board.isAfterMove(item)
                let received = delivery[item.id]
                guard later || received?.confirmedAtHome == true else { return nil }
                count += 1
                return Line(id: item.id, label: item.label, quantity: item.quantity,
                            approximate: item.quantityIsEstimate, afterMove: later, personal: received?.personal == true,
                            damage: received?.damagedUnits ?? 0, delivery: received?.arrivalID, versions: board.homeHistory[item.id]?.allIDs ?? [],
                            card: board.homeRecords[item.id]?.value)
            }
            return lines.isEmpty ? nil : Room(id: group.id, name: group.name, lines: lines)
        }
        rooms = ready
        excluded = board.items.count + board.additions.count - count
    }

    public func matches(_ board: MoveBoard) -> Bool { self == HomeInventoryReview(board) }
}

public struct HomeInventoryDraft: Sendable, Identifiable {
    public let id = UUID()
    public let source: HomeInventoryReview
    public var purpose: HomeCopyPurpose? { didSet { if purpose != oldValue { confirmed = false } } }
    public var selected = Set<UUID>() { didSet { if selected != oldValue { confirmed = false } } }
    public var fields = Set<HomeCopyField>() { didSet { if fields != oldValue { confirmed = false } } }
    public var confirmed = false

    public init(_ board: MoveBoard) { source = HomeInventoryReview(board) }

    public var needsConfirmation: Bool { fields.contains(where: \.sensitive) }
    public var ready: Bool { purpose != nil && !selected.isEmpty && (confirmed || !needsConfirmation) }
    public var chosen: [HomeInventoryReview.Line] { source.lines.filter { selected.contains($0.id) } }

    public func copy(on board: MoveBoard, day: CalendarDate) throws -> HomeCopy {
        guard let purpose, !selected.isEmpty else { throw InventoryCopyError.empty }
        guard confirmed || !needsConfirmation else { throw InventoryCopyError.privateFields }
        guard CalendarDateMath.isReal(day), source.matches(board) else { throw InventoryCopyError.changed }
        var rows = [HomeCopy.Row]()
        for room in source.rooms {
            for item in room.lines where selected.contains(item.id) {
                rows.append(try item.row(fields, room: room.name))
            }
        }
        guard rows.count == selected.count else { throw InventoryCopyError.changed }
        // Without room names, sort by label. Hidden room groupings could
        // otherwise be inferred from the order of selected belongings.
        if !fields.contains(.room) { rows.sort { $0.label < $1.label } }
        return HomeCopy(day: day, purpose: purpose, rows: rows)
    }
}
