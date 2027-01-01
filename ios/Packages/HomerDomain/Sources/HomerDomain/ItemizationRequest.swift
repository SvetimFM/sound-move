import Foundation
import HomerContracts

/// The short request can be opened from the home, issue and payment
/// screens. It contains the stated numbers only. The optional household
/// ranges have a separate, historical review.
public struct ItemizationRequest: Equatable, Identifiable, Sendable {
    public var id: UUID { request.id }
    public let text: String
    public let request: ShipmentEntry
    private let offer: ShipmentEntry?

    public init?(_ charge: Charge, in board: MoveBoard) {
        guard charge.value.kind == .extraRequested,
            let active = board.charges.first(where: { $0.id == charge.id }),
            active.value == charge.value, active.occurredAt == charge.occurredAt,
            let request = ShipmentEntry(board, entry: charge.id)
        else { return nil }
        self.request = request
        self.offer = active.value.offerId.flatMap { ShipmentEntry(board, entry: $0) }
        self.text = board.itemizationRequest(active)
    }

    public func current(on board: MoveBoard?) -> Bool {
        guard let board, let active = board.charges.first(where: { $0.id == id }) else { return false }
        return self == ItemizationRequest(active, in: board)
    }
}

extension MoveBoard {
    /// A matching unit does not make the other unit comparable. Keep
    /// questions aligned in an itemization request and an incident copy.
    func shipmentQuestions(for charge: Charge) -> [String] {
        guard let reference = offers.first(where: { $0.id == charge.value.offerId }) else {
            return ["Which offer and shipment figures did you use for this request? Please include the units."]
        }
        let pair = StatedFigures(original: reading(for: reference.id), reported: reading(for: charge.id))
        var lines: [String] = []
        if let change = pair.change {
            lines.append("Difference between the reported figures for matching units · \(change).")
        }
        if let question = pair.missing.question { lines.append(question) }
        return lines
    }
}
