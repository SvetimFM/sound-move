import Foundation
import HomerContracts

/// Educational US reference. An exact product name only selects questions to ask.
/// It never establishes purchase, exclusions for this particular move, or a payable claim.
public enum CoverageProduct: String, CaseIterable, Sendable, Identifiable {
    case unknown = "Product not identified"
    case safeMove = "U-Haul Safemove"
    case safeMovePlus = "U-Haul Safemove Plus"
    case safeHaul = "U-Box Safehaul"
    case safeLoad = "Moving Help Safeload"
    case pods = "PODS Contents Protection Option"
    case podsOnly = "PODS Container Only Option"
    case penske = "Penske Cargo Insurance"
    public var id: String { rawValue }

    public struct Reference: Equatable, Sendable {
        public let scope: String
        public let limit: String
        public let deductible: String
        public let exclusions: String
        public let sources: [URL]
        public let checked = "Dec 26, 2026"
        init(_ scope: String, _ limit: String, _ deductible: String, _ exclusions: String, _ urls: [String]) {
            self.scope = scope
            self.limit = limit
            self.deductible = deductible
            self.exclusions = exclusions
            sources = urls.compactMap { URL(string: $0) }
        }
    }
    public var reference: Reference? {
        let uhaul = "https://www.uhaul.com/DamageCoverage/"
        let pods = ["https://www.pods.com/portable-container-sizes/cpo-faqs", "https://www.pods.com/faqs/containers-and-storage"]
        switch self {
        case .unknown: return nil
        case .safeMove, .safeMovePlus:
            return Reference("Cargo at actual cash value after a truck collision, fire, windstorm or rollover.",
                             "$25,000 one-way or $15,000 in town for truck cargo.",
                             self == .safeMove ? "$100 per cargo incident." :
                                "The $0 wording refers to truck damage on the product page. Confirm the cargo deductible in your certificate.",
                             "U-Haul excludes stolen cargo, normal shifting and improper packing.",
                             [uhaul, "https://www.uhaul.com/Tips/what-insurance-options-are-available-for-u-haul-truck-rentals-36966/"])
        case .safeHaul:
            return Reference("Eligible goods in a U-Box during shipping. Check storage separately.",
                             "Published options from $1,000 to $20,000 per container. Find the selected amount.",
                             "Check your certificate for the deductible.",
                             "U-Haul excludes valuables such as art, antiques, jewelry and watches.",
                             [uhaul, "https://www.uhaul.com/Tips/how-to-insure-your-u-box-container-coverage-options-costs-36701/"])
        case .safeLoad:
            return Reference("Eligible personal property handled by a participating Moving Help provider.",
                             "Check the amount on the booking.", "$100 deductible. Check the state certificate.",
                             "Listed exceptions include art, collectibles, normal shifting, theft and glass breakage.",
                             ["https://www.uhaul.com/Tips/what-insurance-options-are-available-for-moving-help-36964/",
                              "https://www.uhaul.com/MovingHelp/SafeLoadExclusions/"])
        case .pods:
            return Reference("Eligible contents during storage and transit. Burglary terms depend on custody.",
                             "Selected declared value across the containers. Check the total for this order.",
                             "The US FAQ lists $100. Check your terms.",
                             "Exclusions include normal shifting, inadequate packing, on-site theft and items prohibited by the agreement.", pods)
        case .podsOnly:
            return Reference("Container damage while in your care.", "Ask for the container limit.",
                             "Check the deductible on the rental agreement.",
                             "This option addresses the container itself. Check separate contents terms.", pods)
        case .penske:
            return Reference("Eligible belongings inside the truck in transit during an accident or natural disaster.",
                             "$15,000 across the rental.", "$100 per occurrence.",
                             "Loading and unloading damage is outside this protection.",
                             ["https://www.pensketruckrental.com/extras-and-supplies/coverage/"])
        }
    }

    public var service: ReservationTermsKind? {
        switch self {
        case .safeMove, .safeMovePlus, .penske: .truck
        case .safeHaul, .pods, .podsOnly: .container
        case .safeLoad: .labor
        default: nil
        }
    }

    /// Never classify "declined", "offered", "not included" or free-form addenda
    /// by a substring match. Ambiguous descriptions stay open for a person.
    public static func identify(_ terms: ReservationTerms) -> Self {
        func canonical(_ s: String) -> String {
            s.lowercased().replacingOccurrences(of: "®", with: "")
                .replacingOccurrences(of: "™", with: "")
                .split(whereSeparator: { $0.isWhitespace || $0 == "-" }).joined(separator: " ")
        }
        guard let text = terms.coverage else { return .unknown }
        let name = canonical(text)
        let vendor = canonical(terms.vendor)
        switch terms.kind {
        case .truck where ["u haul", "uhaul"].contains(vendor):
            if ["safemove", "safe move", "u haul safemove"].contains(name) { return .safeMove }
            if ["safemove plus", "safe move plus", "u haul safemove plus"].contains(name) { return .safeMovePlus }
        case .truck where ["penske", "penske truck rental"].contains(vendor):
            if ["cai", "cargo insurance", "cargo insurance (cai)", "penske cargo insurance"].contains(name) { return .penske }
        case .container where ["u haul", "uhaul", "u box", "ubox"].contains(vendor):
            if ["safehaul", "safe haul", "u box safehaul"].contains(name) { return .safeHaul }
        case .container where vendor == "pods":
            if ["cpo", "contents protection option", "pods contents protection option"].contains(name) { return .pods }
            if ["coo", "container only option", "pods container only option"].contains(name) { return .podsOnly }
        case .labor where ["u haul", "uhaul", "moving help", "movinghelp"].contains(vendor):
            if ["safeload", "safe load", "moving help safeload"].contains(name) { return .safeLoad }
        default: break
        }
        return .unknown
    }
}

public struct CoverageReview: Sendable, Equatable {
    public struct Question: Identifiable, Sendable, Equatable {
        public let id: String
        public let title: String
        public let reason: String
        public let affected: [String]
    }

    public let product: CoverageProduct
    public private(set) var questions: [Question] = []
    public static let note = "Check the actual agreement, state certificate and your own policy with the provider. These US examples can change. A product name does not establish coverage."

    public init(_ product: CoverageProduct, board: MoveBoard) {
        self.product = product
        let items = board.moving
        func matches(_ words: Set<String>) -> [ItemProjection] {
            items.filter { item in
                let tokens = item.label.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
                return !words.isDisjoint(with: tokens)
            }
        }
        func append(_ id: String, _ title: String, _ reason: String, _ lines: [ItemProjection] = []) {
            questions.append(.init(id: id, title: title, reason: reason, affected: lines.map(\.label)))
        }
        let excluded: Set<String>
        let valuables: Set<String> = ["jewelry", "jewellery", "ring", "rings", "necklace", "necklaces",
                                       "antique", "antiques", "fur", "furs", "cash", "money"]
        let art: Set<String> = ["art", "artwork", "painting", "paintings", "sculpture", "sculptures", "watch", "watches", "stamps"]
        switch product {
        case .safeHaul: excluded = valuables.union(art)
        case .safeLoad: excluded = valuables.union(art).union(["glass", "collectibles", "plants", "firearms", "photographs"])
        case .pods: excluded = valuables.union(["software", "collectibles", "firearms"])
        default: excluded = []
        }
        let possible = matches(excluded)
        if !possible.isEmpty {
            append("excluded", "Check possible exclusions first",
                   "These names may match a listed exception. Ask about each piece before handing it over. Decide what to carry separately.", possible)
        }
        let valuable = items.filter(\.highValue)
        if !valuable.isEmpty {
            append("valuable", "Confirm limits for valuables",
                   "Ask about per-item limits, exclusions and valuation. Keep dated photos and proof of value.", valuable)
        }
        let fragile = items.filter(\.fragile)
        if !fragile.isEmpty {
            append("fragile", "Ask about breakage and who packs",
                   "Check what happens if a fragile piece shifts or breaks during loading, transit or unloading. Photograph how it is packed.", fragile)
        }
        switch product {
        case .unknown:
            questions.insert(.init(id: "unknown", title: "Find the protection terms",
                                   reason: "Confirm the product, what was purchased, cargo limit, deductible and exclusions. Ask separately about storage and hired help.", affected: []), at: 0)
        case .safeMove, .safeMovePlus:
            append("theft", "Check cargo theft and shifting", "The published exceptions include theft, normal shifting and improper packing. Ask about overnight stops.")
            append("cashValue", "Confirm the cargo amount", "Check the one-way or in-town limit, actual cash value and cargo deductible on your certificate.")
        case .safeHaul: append("storage", "Check each handoff", "Ask when shipping protection begins and ends. Confirm the limit per container and separate storage terms.")
        case .safeLoad: append("labor", "Check each crew and date", "Confirm which crew and handling services are listed. Check glass breakage and loss in transit separately.")
        case .pods: append("custody", "Confirm who has custody", "Ask about on-site theft, shifting and the one limit across all containers.")
        case .podsOnly: questions.insert(.init(id: "container", title: "Check protection for belongings",
                                             reason: "This name refers to the container. Ask for separate contents terms.", affected: []), at: 0)
        case .penske: append("handling", "Review loading and unloading", "Penske lists a gap for damage during handling. Confirm who is responsible on each side.")
        }
    }
}
