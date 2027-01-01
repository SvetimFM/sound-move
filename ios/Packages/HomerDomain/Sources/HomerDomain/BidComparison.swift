import Foundation
import HomerContracts

/// Group apparently overlapping offers without merging the real company
/// records. All versions remain available, including those outside the
/// count of distinct written totals.
public struct BidComparison: Sendable, Equatable {
    public enum Omission: String, Equatable, Sendable {
        case reference, proposed, unwritten, blanks, amount, carrier
        public var detail: String {
            switch self {
            case .reference: "Recheck the earlier version. Its history is incomplete."
            case .proposed: "A proposed change stays with the original comparison."
            case .unwritten: "Ask for a written estimate."
            case .blanks: "Resolve blank fields before relying on this version."
            case .amount: "Check the total. No positive written amount is available."
            case .carrier: "Identify the company and who will transport your goods."
            }
        }
    }
    public enum Overlap: String, Equatable, Sendable {
        case revision, registration, company, carrier, possible
        public var detail: String {
            switch self {
            case .revision: "These are versions of one offer."
            case .registration: "The registration numbers overlap."
            case .company: "The company names overlap."
            case .carrier: "A carrier name appears on both offers."
            case .possible:
                "These offers may be connected through a trading name, a shortlist entry or other paperwork."
            }
        }
    }
    public let groups: [Set<UUID>]
    public let repeated: Int
    public var uncounted: Int { outside.count }
    private let outside: [UUID: Omission]
    private let names: [UUID: Keys]
    private let roots: [UUID: UUID]
    private let connection: [UUID: Int]

    public var summary: String {
        if groups.isEmpty { return "No comparable written totals yet" }
        if groups.count == 1 { return "1 apparent provider with a written total" }
        return "\(groups.count) apparent providers with written totals"
    }

    public func omission(_ id: UUID) -> Omission? { outside[id] }
    public func common(_ a: UUID, _ b: UUID) -> Overlap? {
        guard a != b, let x = names[a], let y = names[b],
            let index = connection[a], index == connection[b]
        else { return nil }
        if let root = roots[a], root == roots[b] { return .revision }
        if let n = x.number, n == y.number { return .registration }
        if !x.company.isDisjoint(with: y.company) { return .company }
        if !x.carrier.isDisjoint(with: y.carrier.union(y.company)) || !y.carrier.isDisjoint(with: x.company) {
            return .carrier
        }
        return .possible
    }

    /// A phone, street, or similar spelling cannot connect offers. Name
    /// suffixes and punctuation can vary between quotes. Preserve number
    /// prefixes and leading zeroes and keep number and name spaces separate.
    private struct Keys: Equatable, Sendable {
        let company: Set<String>
        let carrier: Set<String>
        let number: String?
        let all: Set<String>

        init(_ offer: Offer) {
            let terms = offer.value.terms
            company = MoverProfile.nameKeys(terms.vendor)
            carrier = terms.carrier.map(MoverProfile.nameKeys) ?? []
            number = terms.identifier.flatMap { id in
                let text = id.uppercased().filter { $0.isLetter || $0.isNumber }
                return text.contains(where: \.isNumber) ? "number/" + text : nil
            }
            var combined = company.union(carrier)
            if let number { combined.insert(number) }
            combined.insert(BidComparison.offerKey(offer.id))
            if let parent = offer.value.baselineId { combined.insert(BidComparison.offerKey(parent)) }
            all = combined
        }
    }

    static func offerKey(_ id: UUID) -> String { "offer/" + id.uuidString }

    public init(_ board: MoveBoard) {
        self.init(
            offers: board.offers,
            profiles: board.shortlist.map { lead in
                lead.keys.union(lead.offerIDs.map(Self.offerKey))
            })
    }

    init(offers: [Offer], profiles: [Set<String>]) {
        let facts = Dictionary(offers.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let names = facts.mapValues(Keys.init)
        self.names = names
        let roots = Self.revisionRoots(facts)
        self.roots = roots
        let rows = offers.compactMap { names[$0.id]?.all } + profiles
        let components = Self.components(rows)
        var connection = [UUID: Int]()
        var eligible = [Int: Set<UUID>]()
        var outside = [UUID: Omission]()
        for (index, offer) in offers.enumerated() {
            let group = components[index]
            connection[offer.id] = group
            if roots[offer.id] == nil {
                outside[offer.id] = .reference
            } else if let reason = Self.omit(offer) {
                outside[offer.id] = reason
            } else {
                eligible[group, default: []].insert(offer.id)
            }
        }
        self.connection = connection
        self.outside = outside
        groups = eligible.keys.sorted().compactMap { eligible[$0] }
        repeated = facts.count - outside.count - groups.count
    }
    private static func omit(_ offer: Offer) -> Omission? {
        let t = offer.value.terms
        guard [.estimate, .agreed].contains(offer.value.kind) else { return .proposed }
        guard t.written else { return .unwritten }
        guard !t.blankFields else { return .blanks }
        guard let price = t.total, MoveMoney.isValid(price), price.amountCents > 0 else { return .amount }
        guard t.vendor.contains(where: \.isLetter),
            t.role == .carrier || (t.role == .broker && t.carrier?.contains(where: \.isLetter) == true)
        else { return .carrier }
        return nil
    }

    private static func revisionRoots(_ offers: [UUID: Offer]) -> [UUID: UUID] {
        var roots = [UUID: UUID]()
        var broken = Set<UUID>()
        for id in offers.keys where roots[id] == nil && !broken.contains(id) {
            var path = Set<UUID>()
            var key = id
            while roots[key] == nil, !broken.contains(key), let value = offers[key], path.insert(key).inserted {
                guard let parent = value.value.baselineId else {
                    roots[key] = key
                    break
                }
                key = parent
            }
            if let root = roots[key] {
                for step in path { roots[step] = root }
            } else {
                broken.formUnion(path)
            }
        }
        return roots
    }

    /// Each relationship is visited once, including relationships between
    /// two aliases neither of which is the name on a priced offer.
    private static func components(_ rows: [Set<String>]) -> [Int] {
        var index = [String: [Int]]()
        for (i, row) in rows.enumerated() {
            for key in row { index[key, default: []].append(i) }
        }
        var result = Array(repeating: -1, count: rows.count)
        for i in rows.indices where result[i] < 0 {
            var stack = [i]
            result[i] = i
            while let n = stack.popLast() {
                for key in rows[n] {
                    guard let members = index.removeValue(forKey: key) else { continue }
                    for member in members where result[member] < 0 {
                        result[member] = i
                        stack.append(member)
                    }
                }
            }
        }
        return result
    }
}

extension MoveBoard {
    /// Unlike the payment chain, a substitution is exactly when we need to
    /// keep the earlier questions visible. Never count money across this graph.
    public func offerAncestors(_ offer: Offer) -> Set<UUID> {
        var ids = Set<UUID>()
        var parent: Offer? = offer
        while let next = parent, ids.insert(next.id).inserted {
            parent = next.value.baselineId.flatMap { id in offers.first { $0.id == id } }
        }
        return ids
    }

    public func prospects(for offer: Offer) -> [Prospect] {
        let ids = offerAncestors(offer)
        return shortlist.filter { !$0.offerIDs.isDisjoint(with: ids) }
    }

    internal func association(_ snapshot: LeadSnapshot, offerID: UUID) throws -> MoverLeadLinked {
        let prospect = try snapshot.reviewed(self)
        guard let v = prospect.version, let offer = offers.first(where: { $0.id == offerID }) else {
            throw ProspectError.missing
        }
        guard v.value.profile.role != .labor else { throw ProspectError.source }
        guard !shortlist.contains(where: { $0.offerIDs.contains(offerID) }),
            prospects(for: offer).allSatisfy({ $0.id == prospect.id })
        else { throw ProspectError.linked }
        return .init(type: "mover.lead_linked", moveId: move.id, leadId: prospect.id, profileId: v.id, offerId: offerID)
    }

    public func prospectWarnings(_ offer: Offer, now: Date, includeLeadChecks: Bool = true) -> (
        concerns: [String], gaps: [String]
    ) {
        var concerns: [String] = []
        var gaps: [String] = []
        let related = prospects(for: offer)
        if related.count > 1 { concerns.append("Competing company links. Compare both records with the offer.") }
        let ids = offerAncestors(offer)
        if entries.contains(where: {
            if case .moverLeadLinked(let v) = $0.event { return ids.contains(v.offerId) && prospect(v.leadId) == nil }
            return false
        }) {
            gaps.append("A linked company is still missing. Check sync before relying on this review.")
        }
        for lead in related {
            if includeLeadChecks {
                concerns += LeadAssessment(lead, route: route, now: now).concerns.map { "Earlier review · " + $0 }
            }
            if lead.version == nil || lead.currentChecks.count > 1 {
                gaps += lead.activeQuestions
            }
            guard let p = lead.profile else { continue }
            let terms = offer.value.terms
            if !p.matchesName(terms.vendor) { concerns.append("The name differs from the shortlisted company.") }
            if p.role == .labor || (p.role.offeredRole != .unknown && p.role.offeredRole != terms.role) {
                concerns.append("The company role changed between the shortlist and the offer.")
            }
            if let number = terms.identifier, p.offeredIdentifier(route) != nil {
                let expected =
                    route == .washington ? [p.permit] : [p.usdot.map { "USDOT " + $0 }, p.mc.map { "MC " + $0 }]
                if !expected.compactMap({ $0 }).contains(where: { RegistryAssessment.same($0, number) }) {
                    concerns.append("The registration differs from the shortlist. Confirm the label and number.")
                }
            }
            if lead.requestChanged(on: self) { gaps.append("Confirm the changed request against these terms.") }
        }
        return (concerns, gaps)
    }
}
