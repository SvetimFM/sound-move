import Foundation
import HomerContracts

/// The source shown at the start of review. Matching just the printed
/// extraction misses a new reading with identical text, a withheld date
/// and an offline disagreement about charges. Unrelated drafts, messages
/// and recomputed opinions must not invalidate the review.
public struct QuoteDraftSource: Equatable, Sendable {
    public let id: UUID
    private let household: UUID
    private let move: UUID
    private let digest: String
    private let pageCount: Int
    private let kind: DocumentKind?
    private let facts: [String: String]
    private let extraction: QuoteExtraction?
    private let audit: QuoteFigureAudit?
    private let history: QuoteFigureHistory

    public init(_ document: DocumentProjection) {
        id = document.id
        household = document.householdId
        move = document.moveId
        digest = document.sha256
        pageCount = document.pageCount
        kind = document.kind
        facts = document.confirmedFacts
        extraction = document.quoteExtraction
        audit = document.figureAudit
        history = document.figureHistory
    }
    public func matches(_ board: MoveBoard) -> Bool {
        guard board.move.id == move, board.move.householdId == household,
            let document = board.documents.first(where: { $0.id == id })
        else { return false }
        return self == QuoteDraftSource(document)
    }
}

/// A temporary receipt of exactly which terms and source were on screen.
/// This value is never persisted. Validate it again inside the append transaction.
/// Sync of an unrelated item or payment, or a server timestamp, cannot change it.
public struct TermsReview: Equatable, Sendable {
    private enum Review: Equatable, Sendable {
        case offer(MoveOfferRecorded, [OfferAnchor], ShipmentReading?, MoveOfferRecorded?, MoveMeasurementRecorded?)
        case reservation(MoveReservationRecorded, [ReservationAnchor], MoveReservationRecorded?)
    }
    private let householdID: UUID
    private let review: Review
    private let source: QuoteDraftSource?
    private let pickup: DateWindow?
    private let delivery: DateWindow?
    private let access: [MoveBookingRecorded]
    public let receipts: ReceiptPreview?

    public init(_ action: MoveAction, measurement: ShipmentReading? = nil, on board: MoveBoard) throws {
        householdID = board.move.householdId
        let documentID: UUID?
        switch action {
        case .offer(let terms, let kind, let baseline, let document, let anchors):
            let previous = board.offers.first { $0.id == baseline }
            guard previous?.id == baseline else { throw MoveInputError.reference }
            receipts = ReceiptPreview(board, revising: previous, to: terms)
            let recorded = MoveOfferRecorded(
                type: "move.offer_recorded", moveId: board.move.id, kind: kind,
                baselineId: baseline, documentId: document, terms: terms)
            review = .offer(
                recorded, anchors, measurement, previous?.value,
                baseline.flatMap { board.measurements[$0]?.value })
            documentID = document
            access = board.bookings.map(\.value).filter { value in
                switch value.kind {
                case .elevatorOrigin, .parkingOrigin: terms.pickup != nil
                case .elevatorDestination, .parkingDestination: terms.delivery != nil
                default: false
                }
            }
            pickup = nil
            delivery = nil
        case .reservation(let terms, let prior, let document, let anchors):
            guard measurement == nil else { throw MoveInputError.invalid }
            let previous = board.reservations.first { $0.id == prior }
            guard previous?.id == prior else { throw MoveInputError.reference }
            receipts = nil
            let recorded = MoveReservationRecorded(
                type: "move.reservation_recorded", moveId: board.move.id,
                supersedesId: prior, documentId: document, terms: terms)
            review = .reservation(recorded, anchors, previous?.value)
            documentID = document
            access = []
            pickup = board.pickup
            delivery = board.delivery
        default: throw MoveInputError.invalid
        }
        if let documentID {
            guard let row = board.documents.first(where: { $0.id == documentID }) else {
                throw MoveInputError.reference
            }
            source = QuoteDraftSource(row)
        } else {
            source = nil
        }
    }

    public func verify(_ action: MoveAction, measurement: ShipmentReading? = nil, on board: MoveBoard) throws {
        guard try TermsReview(action, measurement: measurement, on: board) == self else {
            throw MoveInputError.reference
        }
    }
}
