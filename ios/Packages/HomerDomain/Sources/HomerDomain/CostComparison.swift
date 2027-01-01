import Foundation
import HomerContracts

/// Resolve references from today's board. Never relabel an earlier estimate
/// with a changed scope. Its own unlinked rates remain available for review.
public struct CostReview: Sendable, Identifiable {
    public let id: UUID
    public let title: String
    public let method: MoveCostSheetMethod?
    public let changes: [String]
    public let open: [String]
    public let subtotal: CostSubtotal?
    public let questions: [String]
    public var comparable: ClosedRange<Int>? {
        guard changes.isEmpty, open.isEmpty else { return nil }
        return subtotal?.cents
    }
    public var status: String {
        if !changes.isEmpty { return "Review changes" }
        if !open.isEmpty { return "Check before comparing" }
        return "Based on your review"
    }

    fileprivate init(_ option: CostOption, board: MoveBoard, context: CostContext, now: Date) {
        id = option.id
        title = option.title
        method = option.current?.value.sheet.method
        guard let record = option.current?.value else {
            changes = ["The household has different versions. Review them together before using this price."]
            open = []
            subtotal = nil
            questions = []
            return
        }
        let sheet = record.sheet
        var gaps = [String](), prompts = [String]()
        if let offer = board.offers.first(where: { $0.id == sheet.offerId }) {
            let checks = HandoffCheck(board: board, offer: offer, now: now)
            gaps += checks.concerns + checks.gaps
            let chain = board.billingChain(for: offer.id)
            let extras = board.openIncidents.compactMap { issue -> Charge? in
                guard case .charge(let entry) = issue, let id = entry.value.offerId, chain.contains(id) else { return nil }
                return entry
            }
            if !extras.isEmpty {
                gaps.append("Resolve the extra request in Money & issues. It hasn’t been added to the price.")
            }
            if offer.value.terms.role == .broker {
                prompts.append("This offer comes from a broker. Confirm the final carrier and both sets of terms.")
            }
            prompts.append(checks.firstAction)
        } else if sheet.method == .professional {
            gaps.append("Link the written offer and check who will take custody before comparing.")
        }
        var differences = record.reviewed.differences(context.review(sheet))
        if differences.isEmpty {
            do {
                let estimate = try CostSubtotal(sheet, board: board)
                subtotal = estimate
                gaps += estimate.open
                prompts += estimate.notes
            } catch {
                differences.append(error.localizedDescription)
                subtotal = nil
            }
        } else {
            subtotal = nil
        }
        changes = differences
        open = gaps
        questions = prompts.filter { !gaps.contains($0) }
    }
}

public struct CostComparison: Sendable {
    public let left: CostReview
    public let right: CostReview
    public let explanation: String
    public let difference: ClosedRange<Int>?
    public let lower: UUID?

    /// IDs are resolved together against a single current projection, never
    /// against two independently captured price summaries.
    public init(_ board: MoveBoard, leftID: UUID, rightID: UUID, now: Date) throws {
        let options = board.costOptions
        guard leftID != rightID,
              let a = options.first(where: { $0.id == leftID }),
              let b = options.first(where: { $0.id == rightID })
        else { throw CostError.selection }
        let context = CostContext(board)
        left = .init(a, board: board, context: context, now: now)
        right = .init(b, board: board, context: context, now: now)
        guard let x = left.comparable, let y = right.comparable else {
            difference = nil
            lower = nil
            explanation = "Check the open items first. A partial subtotal can look less expensive."
            return
        }
        if x.overlaps(y) {
            difference = nil
            lower = nil
            explanation = x == y ? "The prices match. Compare labor, coverage and timing."
                : "The ranges overlap. A lower cost is uncertain. Compare labor, coverage and timing."
        } else {
            let first = x.upperBound < y.lowerBound
            let low = first ? x : y
            let high = first ? y : x
            let gap = (high.lowerBound - low.upperBound)...(high.upperBound - low.lowerBound)
            lower = first ? left.id : right.id
            difference = gap
            let name = a.title == b.title ? (first ? "The first option" : "The second option") : (first ? a.title : b.title)
            explanation = "\(name) is lower by \(TransportBudget.Comparison.display(gap)) on your figures. Confirm the work and dates before choosing."
        }
    }
}

public extension MoveBoard {
    func costReviews(now: Date) -> [CostReview] {
        let options = costOptions
        if options.isEmpty { return [] }
        let context = CostContext(self)
        return options.map { CostReview($0, board: self, context: context, now: now) }
    }
}
