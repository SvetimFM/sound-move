import Foundation
import HomerContracts

extension BidTrio {
    /// Known differences take priority. A second unanswered count must
    /// not hide a recorded omission, or count the same line twice.
    public struct Coverage: Equatable, Sendable {
        public private(set) var same = 0
        public private(set) var different = 0
        public private(set) var unchecked = 0
        public var total: Int { same + different + unchecked }

        init(_ lines: [(expected: Int, answers: [Int?])]) {
            for (expected, answers) in lines {
                let stated = answers.compactMap { $0 }
                if stated.contains(where: { $0 != expected }) {
                    different += 1
                } else if stated.count != 3 {
                    unchecked += 1
                } else {
                    same += 1
                }
            }
        }

        public var summary: String {
            guard total > 0 else { return "No loose items to compare yet." }
            return
                "Loose item lines matching all three · \(same) of \(total). Different on at least one · \(different). Still unchecked · \(unchecked)."
        }
    }

    public enum Cartons: String, Sendable {
        case differentPlans, differentCounts, missingPlan, missingQuote, checkSource, sameCounts

        static func check(_ figures: [(plan: Int?, quoted: Int?)], caution: Bool) -> Self {
            if Set(figures.compactMap { $0.plan }).count > 1 { return .differentPlans }
            if figures.contains(where: { $0.plan != nil && $0.quoted != nil && $0.quoted != $0.plan }) {
                return .differentCounts
            }
            if figures.contains(where: { $0.plan == nil }) { return .missingPlan }
            if figures.contains(where: { $0.quoted == nil }) { return .missingQuote }
            return caution ? .checkSource : .sameCounts
        }

        public var summary: String {
            switch self {
            case .differentPlans: "The planned box counts differ. Ask all three to price the same load."
            case .differentCounts: "At least one quoted box count differs from the plan."
            case .missingPlan: "Confirm one planned box count for all three."
            case .missingQuote: "At least one offer is missing its box count."
            case .checkSource: "Check the plan against your numbered boxes before relying on these counts."
            case .sameCounts: "The recorded box counts match the same plan."
            }
        }
    }

    public struct Comparison: Identifiable, Sendable {
        public let first: Position
        public let second: Position
        public let pair: BidPair.Selection
        public let common: BidComparison.Overlap?
        public let difference: BidDifference
        public var id: String { first.letter + second.letter }
        public var title: String { first.letter + " and " + second.letter }

        static func all(_ sides: [BidSide], providers: BidComparison) -> [Self] {
            let order: [(Position, Position)] = [(.a, .b), (.a, .c), (.b, .c)]
            return order.map { first, second in
                let a = sides[first.rawValue]
                let b = sides[second.rawValue]
                return Self(
                    first: first, second: second, pair: .init(a.id, b.id),
                    common: providers.common(a.id, b.id), difference: BidDifference(a.price, b.price))
            }
        }

        /// Letters ordered by the lower *written* amount. Touching or
        /// overlapping subtotals never establish a reversal.
        public var reversal: String? {
            guard difference.reverses, let quoted = difference.quoted else { return nil }
            return quoted < 0 ? second.letter + first.letter : first.letter + second.letter
        }

        public var message: String? {
            guard let reversal, let lower = reversal.first, let other = reversal.last,
                let amount = difference.quoted, let known = difference.known
            else { return nil }
            let a = abs(known.lowerBound)
            let b = abs(known.upperBound)
            let gap = BidPrice.display(min(a, b)...max(a, b))
            return
                "\(lower) quotes \(MoveMoney.usd(abs(amount))) less than \(other). With the listed extras, \(lower)’s subtotal is \(gap) higher."
        }
    }

    /// This summary has no room, item, address, note or booking labels.
    /// The full record and the question draft follow their own privacy rules.
    public struct Version: Identifiable, Sendable, Equatable {
        public let id: UUID
        public let letter: String
        public let number: Int
        public let selected: Bool
        public let kind: String
        public let vendor: String
        public let company: String
        public let carrier: String?
        public let checks: [String]
        public let watch: [String]
        public let price: BidPrice
        public let quote: String
        public let deposit: String
        public let estimate: String
        public let additions: String
        public let missing: [String]
        public let counts: String
        public let boxes: String
        public let pickup: String
        public let delivery: String
        public let checkAccess: Bool

        public var label: String { "\(letter) · #\(number)" }
        public var subtotal: String {
            price.base == 0 ? "Check the zero total" : price.base == nil ? "Base price missing" : price.subtotalLabel
        }
        public var openLabel: String { "Open \(letter) · offer #\(number)" }

        init(_ board: MoveBoard, side: BidSide) {
            id = side.id
            letter = side.letter
            number = side.number
            selected = board.selected?.id == side.id
            kind = side.offer.value.kind.label
            let terms = side.offer.value.terms
            vendor = terms.vendor
            company =
                (terms.role == .unknown ? "Role unknown" : terms.role.labelText)
                + (terms.identifier.map { " · " + $0 } ?? "")
            if let name = terms.carrier {
                let label = terms.role == .carrier && terms.needsSeparateCarrierCheck ? "Also names" : "Named carrier"
                carrier = label + " · " + name
            } else {
                carrier = terms.role == .carrier ? nil : "Carrier not named"
            }
            checks = side.handoff.parties.enumerated().map { index, party in
                (index == 0 ? "Company check · " : "Carrier check · ") + party.label
            }
            var flags = side.prompts.filter { p in
                p.kind == .payment
                    || (p.kind == .document && p.detail != side.omission?.detail && side.omission != .blanks)
            }.map(\.detail)
            if let reason = side.omission { flags.append("Outside the count · " + reason.detail) }
            if let warning = ReceiptSummary(board, for: side.id).warning { flags.append(warning) }
            watch = flags
            price = side.price
            quote = MoveMoney.display(terms.total)
            deposit = MoveMoney.display(terms.deposit)
            estimate = terms.quoteType.labelText
            let priced = side.scope.terms.filter { $0.value?.treatment == .extra && !$0.open }
            let label = priced.count == 1 ? priced[0].id.label : "Extras"
            additions = label + " · " + side.price.additionsLabel
            missing = Self.gaps(side)
            counts = side.counts
            boxes = side.boxes
            pickup = terms.pickup?.dates(showYear: true) ?? "Not stated"
            delivery = terms.delivery?.dates(showYear: true) ?? "Not stated"
            checkAccess = !side.access.isEmpty
        }

        private static func gaps(_ side: BidSide) -> [String] {
            func detail(_ rows: [ScopeReview.Term], _ label: String) -> String? {
                guard !rows.isEmpty else { return nil }
                let names = rows.prefix(2).map { $0.id.label }.joined(separator: ", ")
                let more = rows.count > 2 ? " and \(rows.count-2) more" : ""
                return "\(rows.count) \(label) · \(names)\(more)"
            }
            let issues = side.scope.openServices
            var results = [
                detail(issues.filter { $0.value?.treatment == .excluded }, "excluded"),
                detail(issues.filter { $0.value?.treatment != .excluded }, "unpriced or unclear"),
            ].compactMap { $0 }
            if side.scope.terms.isEmpty { results.append(side.serviceStatus) }
            if !side.scope.outsideServices.isEmpty { results.append("Some service terms are outside the subtotal.") }
            return results
        }
    }

    public struct Service: Identifiable, Equatable, Sendable {
        public let title: String
        public let values: [String]
        public var id: String { title }

        static func rows(_ sides: [BidSide]) -> [Self] {
            guard let first = sides.first else { return [] }
            var rows = first.scope.terms.map { term in
                Self(
                    title: term.id.label,
                    values: sides.map { side in
                        side.scope.terms.first { $0.id == term.id }?.summary ?? "Unchecked"
                    })
            }
            if sides.contains(where: { !$0.scope.outsideServices.isEmpty }) {
                let values = sides.map { side in
                    let names = side.scope.outsideServices.map { $0.service.label }
                    return names.isEmpty ? "None recorded" : names.joined(separator: ", ")
                }
                rows.append(.init(title: "Outside your current needs and subtotal", values: values))
            }
            return rows
        }
    }
}
