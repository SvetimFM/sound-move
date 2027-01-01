import Foundation
import HomerContracts

/// A short-lived preview, never an event or a change to the shared move.
/// Rebuild it from the store's board inside the same transaction as the plan.
/// A household member can still pack boxes while this review is open.
public struct OfferChoice: Equatable, Sendable, Identifiable {
    public struct Side: Equatable, Sendable {
        public let reference: String
        public let offerID: UUID?
        public let receipts: ReceiptSummary
        public let pickup: DateWindow?
        public let delivery: DateWindow?
        public let pickupText: String
        public let deliveryText: String
        public let handoff: HandoffCheck?
        public let method: MovePlanSelectedMethod?
        fileprivate let plan: MovePlanSelected?
        private let terms: MoveOfferRecorded?
        private let checks: [MoverCheckRecorded]

        fileprivate init(_ board: MoveBoard, now: Date) {
            plan = board.plan
            method = board.plan?.method
            pickup = board.pickup
            delivery = board.delivery
            let offer = board.selected
            func dates(_ window: DateWindow?, _ kind: MoveBookingRecordedKind, quoted: Bool) -> String {
                guard let window else { return "Open" }
                let planned = board.bookings.contains { $0.value.kind == kind }
                let source = planned ? "Timeline" : quoted ? "Offer" : "First plan"
                return window.dates(showYear: true) + " · " + source
            }
            pickupText = dates(board.pickup, .pickup, quoted: offer?.value.terms.pickup != nil)
            deliveryText = dates(board.delivery, .delivery, quoted: offer?.value.terms.delivery != nil)
            terms = offer?.value
            offerID = offer?.id
            reference = offer.map { board.reference($0) } ?? "No offer selected"
            receipts = ReceiptSummary(board, for: offer?.id)
            handoff = offer.map { HandoffCheck(board: board, offer: $0, now: now) }
            checks = offer.flatMap { board.offerChecks[$0.id] }?.map(\.value) ?? []
        }

        public var net: String {
            receipts.included == 0 ? "No linked payments or refunds" : MoveMoney.usd(receipts.linkedCents)
        }
    }

    public let id: UUID
    public let current: Side
    public let preview: Side
    public let conflicts: [String]
    private let household: UUID
    private let route: MoveRoute
    private let daySources: [MoveBookingRecorded]
    private let paid: [MoveMoneyRecorded]

    public var clearing: Bool { preview.offerID == nil }
    public var changesMethod: Bool { current.method != preview.method }

    /// Pass nil only to remove the current reference. Keep a professional
    /// move professional until the resident explicitly chooses another method.
    public init(_ board: MoveBoard, using id: UUID?, now: Date) throws {
        self.id = board.move.id
        household = board.move.householdId
        route = board.route
        guard id != board.selected?.id else { throw MoveInputError.reference }
        if let id {
            guard
                board.offers.contains(where: {
                    $0.id == id && [.estimate, .agreed].contains($0.value.kind)
                })
            else { throw MoveInputError.reference }
        }
        let proposal = board.previewReference(id)
        current = Side(board, now: now)
        preview = Side(proposal, now: now)
        conflicts = proposal.conflicts
        daySources = board.bookings.filter { [.pickup, .delivery].contains($0.value.kind) }.map(\.value)
        paid = board.charges.filter { [.payment, .refund].contains($0.value.kind) }.map(\.value)
    }

    public func matches(_ board: MoveBoard, now: Date) -> Bool {
        (try? OfferChoice(board, using: preview.offerID, now: now)) == self
    }

    func payload(on board: MoveBoard, now: Date) throws -> MovePlanSelected {
        guard matches(board, now: now), let plan = preview.plan else { throw MoveInputError.reference }
        guard MovePlanSelectedPacking.allKnown.contains(plan.packing),
            MovePlanSelectedPriority.allKnown.contains(plan.priority),
            board.methodAnswers.limits(for: .professional).blocks.isEmpty
        else { throw MethodError.blocked }
        return plan
    }
}
