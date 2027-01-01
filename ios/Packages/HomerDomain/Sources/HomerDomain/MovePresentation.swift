import Foundation
import HomerContracts

public extension MoveStageChangedStage {
    var label: String {
        switch self {
        case .planning: "Planning"
        case .pickup: "Pickup"
        case .transit: "In transit"
        case .delivery: "Delivery"
        case .closed: "Moved in"
        default: "Your move"
        }
    }
}
public extension MovePlanSelectedMethod {
    var label: String {
        switch self {
        case .professional: "Professional mover"
        case .container: "Portable container"
        case .rental: "Rental truck"
        case .selfMove: "Own vehicle or friends"
        default: "Other"
        }
    }
}
public extension MoveBookingRecordedKind {
    var label: String {
        switch self {
        case .pickup: "Pickup"
        case .delivery: "Delivery"
        case .elevatorOrigin: "Elevator at pickup"
        case .elevatorDestination: "Elevator at delivery"
        case .parkingOrigin: "Parking at pickup"
        case .parkingDestination: "Parking at delivery"
        case .utility: "Utilities"
        case .servicesOld: "Old home · utility date"
        case .servicesNew: "New home · utility date"
        case .deposit: "Deposit due"
        case .homeCare: "Home maintenance"
        default: "Reminder"
        }
    }
}
public extension MoveMoneyRecordedKind {
    var label: String {
        switch self {
        case .extraRequested: "Extra requested"
        case .payment: "Paid to mover"
        case .refund: "Refund received"
        case .expense: "Other expense"
        default: "Unknown"
        }
    }
}
public extension MoveJournalRecordedKind {
    var label: String {
        switch self {
        case .crew: "Crew and truck"
        case .paperwork: "Paperwork"
        case .loadingStarted: "Loading started"
        case .loadingFinished: "Loading finished"
        case .promise: "What was promised"
        case .correspondence: "Call, email or message"
        default: "Note"
        }
    }
}

public extension MoveBoard {
    var destinations: [MoveDestination] {
        switch stage {
        case .closed: [.household,.issues,.schedule,.truck,.money,.movers,.transport,.rooms,.packing,.history]
        case _ where householdStarted: [.truck,.money,.issues,.household,.schedule,.movers,.transport,.packing,.rooms,.history]
        case .planning: [.schedule,.movers,.transport,.rooms,.packing,.truck,.money,.issues,.history]
        default: [.truck,.money,.issues,.schedule,.movers,.transport,.packing,.rooms,.history]
        }
    }

    private static func count(_ number: Int, _ one: String) -> String { "\(number) \(one)\(number == 1 ? "" : "s")" }

    func summary(for section: MoveDestination) -> String? {
        switch section {
        case .movers:
            if let selected { return "\(selected.value.terms.vendor) · \(MoveMoney.display(selected.value.terms.total))" }
            if !offers.isEmpty || !documents.isEmpty { return Self.count(offers.count, "offer") + " · " + Self.count(documents.count, "document") }
            return route.title
        case .transport:
            if reservations.isEmpty { return EquipmentSizing(self).guidance }
            return "\(reservations.count) \(reservations.count == 1 ? "reservation" : "reservations") · Compare equipment and coverage"
        case .rooms: return Self.count(rooms.count, "room") + " · " + Self.count(items.count, "inventory line")
        case .packing: return boxes.isEmpty ? "Plan boxes and supplies" : "\(boxes.count) \(boxes.count == 1 ? "box" : "boxes") labeled"
        case .money: return charges.isEmpty ? "Record a surprise charge or payment" : "\(MoveMoney.usd(MoveBalance(self).paidCents)) paid to mover, net"
        case .truck: return stage == .planning ? "Record the handoff, even offline" : nil
        case .issues: return openIncidents.isEmpty ? nil : "\(openIncidents.count) open"
        case .household:
            let count = settledRooms.reduce(0) { $0 + $1.pieces }
            return "\(count) at home · Service history and warranties"
        case .schedule: return stage == .closed ? "Unpacking, home care and reminders" : plan?.method.label ?? "Choose a method and manage dates"
        default: return nil
        }
    }

    var planAdvice: String {
        guard let plan else { return "Choose how you’ll move to tailor your checklist. You can change this later." }
        let target = switch plan.priority {
        case .cost: "Compare the same inventory and include labor, mileage, fuel, access and storage."
        case .timing: "Confirm the pickup window in writing before reserving the elevator or curb."
        default: "Ask for packing, loading and setup in the same written scope."
        }
        let method = switch plan.method {
        case .container: "Check drop-off clearance, placement permission, pickup lead time and storage charges."
        case .rental: "Check truck payload, ramp access, mileage, insurance and return location."
        case .selfMove: "Confirm equipment and helpers. Keep the loading order and box labels handy."
        default: "Check the company taking custody independently of the person selling the move."
        }
        return "\(method) \(target)"
    }

    var transportSize: String? {
        guard let volume = InventoryTotals.totalVolume(moving), let weight = InventoryTotals.totalWeight(moving) else { return nil }
        return "\(InventoryPrecision.range(volume.lowCuFt, volume.highCuFt)) ft³ · \(InventoryPrecision.range(weight.lowLb, weight.highLb)) lb"
    }
}
