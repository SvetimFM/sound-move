import Foundation
import HomerContracts

/// The cost of a method comes only from worksheets the household has
/// checked for the current move. A missing number is never a free service.
public struct MethodPrice: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let method: MovePlanSelectedMethod?
    public let name: String
    public let amount: ClosedRange<Int>?
    public let gap: String?

    init(id: UUID, method: MovePlanSelectedMethod?, name: String, amount: ClosedRange<Int>?, gap: String?) {
        self.id = id
        self.method = method
        self.name = name
        self.amount = amount
        self.gap = gap
    }

    init(_ checked: CostReview) {
        self.init(
            id: checked.id, method: checked.method.map { .init(rawValue: $0.rawValue) }, name: checked.title,
            amount: checked.comparable, gap: checked.changes.first ?? checked.open.first)
    }

    func reopening(_ reason: String) -> Self {
        .init(id: id, method: method, name: name, amount: nil, gap: gap ?? reason)
    }
}

public enum LimitReview: String, Equatable, Sendable {
    case unknown, within, crosses, above
    public var detail: String? {
        switch self {
        case .unknown: nil
        case .within: "Within your limit on the reviewed figures."
        case .crosses: "Some of the reviewed figures go over your limit."
        case .above: "All reviewed figures start above your limit. Check other prices or adjust the plan."
        }
    }
}

public struct MethodAnswers: Equatable, Sendable {
    public var priority: MovePlanSelectedPriority
    public var packing: MovePlanSelectedPacking
    public var canDrive: Bool?
    public var vehicle: Bool?
    public var placement: Bool?
    public var hiredLoading: Bool?
    public var firmDays: Bool?
    public var budgetText: String

    public init(
        priority: MovePlanSelectedPriority = .cost, packing: MovePlanSelectedPacking = .household,
        canDrive: Bool? = nil, vehicle: Bool? = nil, placement: Bool? = nil,
        hiredLoading: Bool? = nil, firmDays: Bool? = nil, budgetText: String = ""
    ) {
        self.priority = priority
        self.packing = packing
        self.canDrive = canDrive
        self.vehicle = vehicle
        self.placement = placement
        self.hiredLoading = hiredLoading
        self.firmDays = firmDays
        self.budgetText = budgetText
    }

    public var budgetIsValid: Bool {
        (try? checkedLimit()) != nil || budgetText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    func checkedLimit() throws -> Money? { try MoveMoney.parse(budgetText) }

    /// These are resident constraints, not judgments about a vendor. A
    /// professional service can transport even if the household cannot.
    func limits(for method: MovePlanSelectedMethod) -> (blocks: [String], prompts: [String]) {
        var blocks = [String]()
        var prompts = [String]()
        func check(_ answer: Bool?, _ blocked: String, _ open: String) {
            if answer == false { blocks.append(blocked) } else if answer == nil { prompts.append(open) }
        }
        switch method {
        case .selfMove, .rental:
            check(canDrive, "No household driver or helper is available.", "Find a suitable driver.")
            if method == .selfMove {
                check(vehicle, "No suitable vehicle is available.", "Confirm a vehicle that can take this load.")
            }
        case .container:
            check(
                placement, "There’s no place for a container at one or both homes.",
                "Confirm space and permission at both homes.")
        case .professional: break
        default: blocks.append("Choose a supported method.")
        }
        return (blocks, prompts)
    }

    func scopeChanged(from old: Self) -> Bool {
        packing != old.packing || hiredLoading != old.hiredLoading || firmDays != old.firmDays
    }
}

public struct MethodOption: Identifiable, Equatable, Sendable {
    public let id: MovePlanSelectedMethod
    public let blocked: [String]
    public let unknown: [String]
    public let work: String
    public let checks: [String]
    public let prices: [MethodPrice]
    public let range: ClosedRange<Int>?
    public let limit: LimitReview
    public var available: Bool { blocked.isEmpty }
    public var display: String? { range.map(TransportBudget.Comparison.display) }

    init(
        _ method: MovePlanSelectedMethod, answers: MethodAnswers, prices: [MethodPrice],
        budget: Int?, accessLimited: Bool, lockTiming: Bool, needsDays: Bool
    ) {
        id = method
        let practical = answers.limits(for: method)
        blocked = practical.blocks
        unknown = practical.prompts
        let lines = prices.filter { $0.method == method }
        self.prices = lines
        let amounts = lines.compactMap(\.amount)
        if lines.allSatisfy({ $0.gap == nil }), amounts.count == lines.count,
            let lower = amounts.map(\.lowerBound).min(), let upper = amounts.map(\.upperBound).max()
        {
            range = lower...upper
            if let budget {
                limit = lower > budget ? .above : upper > budget ? .crosses : .within
            } else {
                limit = .unknown
            }
        } else {
            range = nil
            limit = .unknown
        }

        var actions = [String]()
        switch method {
        case .professional:
            work = "A crew drives and handles the load. You check the company, terms and handoffs."
            actions.append("Check the carrier and any broker independently. Ask for surveyed, written terms.")
        case .container:
            work = "The provider transports the container. You arrange placement, loading and collection at both ends."
            actions.append("Check space for drop-off, storage days, weight limits and the last collection date.")
        case .rental:
            work = "You collect, drive and return the truck. You arrange the people to load and unload."
            actions.append("Check payload, mileage, fuel, pickup hours and the return deadline.")
        default:
            work = "You arrange the vehicle, loading, trips and return of any borrowed gear."
            actions.append("Check the largest piece, payload, number of trips and who can help at each home.")
        }
        if answers.hiredLoading == true {
            actions.append(
                method == .professional
                    ? "Include crew time, loading and unloading in writing."
                    : "Price and schedule loading and unloading help separately.")
        } else if answers.hiredLoading == nil && method != .professional {
            actions.append("Decide who will load and unload.")
        }
        if answers.packing == .mover { actions.append("Include full packing, materials and the packing day.") }
        if answers.packing == .shared { actions.append("List what you pack and what a paid crew packs.") }
        if accessLimited {
            actions.append("Truck access is limited. Check clearance and the last stretch at each address.")
        }
        if lockTiming {
            actions.append(
                needsDays
                    ? "Resolve date conflicts and get specific pickup and delivery days before relying on this method."
                    : "Confirm both days with everyone involved. Check the building’s loading hours.")
        }
        checks = actions
    }
}

public struct MethodComparison: Equatable, Sendable {
    public enum Reason: String, Sendable {
        case only, prices, missing, overlap, effort, control, timing, timingOpen, budget, invalidBudget, changed,
            unresolved, checkLimit, checkTerms
    }
    public let options: [MethodOption]
    public let focus: MovePlanSelectedMethod?
    public let reason: Reason
    public let unresolved: [MethodPrice]
    public let hasOpenDays: Bool
    public let priorWarnings: [String]
    public var title: String {
        switch reason {
        case .prices: "Lowest reviewed range · " + (focus?.label ?? "")
        case .only: "One method fits your answers"
        case .missing: "Get the missing figures"
        case .overlap: "There’s no clear price gap"
        case .effort: "Ask about a crew first"
        case .control: "Check your own vehicle first"
        case .timing: "Start with the dates"
        case .timingOpen: "Settle the dates first"
        case .budget: "Revisit the spending limit"
        case .checkLimit: "Check the cost of this tradeoff"
        case .checkTerms: "Check the open concerns first"
        case .invalidBudget: "Check the amount"
        case .changed: "Recheck prices for this plan"
        case .unresolved: "Resolve the open versions"
        }
    }
    public var explanation: String {
        switch reason {
        case .prices:
            "Its full range is below every other available method on your reviewed figures. Confirm dates and terms before booking."
        case .only: "Ask a professional mover for a written price. Confirm the actual carrier and crew before paying."
        case .missing:
            "Compare the same work for each possible method. Check the open questions, then review the costs."
        case .overlap: "The lowest ranges overlap or meet. Compare how much work and scheduling you’ll take on."
        case .effort:
            "Ask for one written scope covering transport, crew and the packing you want. Verify the company independently."
        case .control:
            "A vehicle and driver are available. Check the number of trips, helpers and access hours for both days."
        case .timing: "Ask what happens if the day or time shifts. Confirm appointments, building access and a backup."
        case .timingOpen:
            "Specific pickup and delivery days remain open or conflicting. A price alone can’t settle those dates."
        case .budget:
            "Every method with a complete review starts above your limit. Check other prices or change the scope."
        case .checkLimit:
            "Your preferred level of help or timing points to a method that can exceed your limit. Check the work covered and look at other options."
        case .checkTerms:
            "Resolve the open questions below before relying on a price. Your current selection stays in place until you save a change."
        case .invalidBudget: "Enter dollars and up to two decimal places, or leave the limit blank."
        case .changed:
            "Packing, loading and dates can affect the price. Save your choices and recheck the work covered on each worksheet."
        case .unresolved: "A cost worksheet has conflicting versions. Choose the right one before comparing prices."
        }
    }

    /// One principle for every branch. Incomplete evidence never wins a
    /// price comparison. Do not assign artificial dollar values to effort.
    init(
        _ answers: MethodAnswers, prices: [MethodPrice], changed: Bool, accessLimited: Bool,
        needsDays: Bool, warnings: [String]
    ) {
        let lockTiming = answers.firmDays == true || answers.priority == .timing
        hasOpenDays = lockTiming && needsDays
        priorWarnings = warnings
        let amount = try? answers.checkedLimit()
        let current =
            changed ? prices.map { $0.reopening("Recheck the work, dates and packing on this worksheet.") } : prices
        unresolved = current.filter { price in
            guard let method = price.method else { return true }
            return !MovePlanSelectedMethod.allKnown.contains(method)
        }
        let rows = MovePlanSelectedMethod.allKnown.map {
            MethodOption(
                $0, answers: answers, prices: current, budget: amount?.amountCents, accessLimited: accessLimited,
                lockTiming: lockTiming, needsDays: needsDays)
        }
        options = rows
        let allowed = rows.filter(\.available)
        let covered = allowed.allSatisfy { $0.range != nil }
        let ready = covered && !allowed.contains { !$0.unknown.isEmpty } && unresolved.isEmpty
        func overLimit(_ id: MovePlanSelectedMethod) -> Bool {
            allowed.contains { $0.id == id && ($0.limit == .above || $0.limit == .crosses) }
        }
        let first: (MovePlanSelectedMethod?, Reason)
        if !answers.budgetIsValid {
            first = (nil, .invalidBudget)
        } else if !unresolved.isEmpty {
            first = (nil, .unresolved)
        } else if changed && !prices.isEmpty {
            first = (nil, .changed)
        } else if ready && allowed.allSatisfy({ $0.limit == .above }) {
            first = (nil, .budget)
        } else if hasOpenDays {
            first = (nil, .timingOpen)
        } else if !warnings.isEmpty {
            first = (nil, .checkTerms)
        } else if allowed.count == 1 {
            first = (.professional, .only)
        } else if answers.priority == .convenience {
            first = overLimit(.professional) ? (nil, .checkLimit) : (.professional, .effort)
        } else if answers.priority == .timing {
            if answers.canDrive == true && answers.vehicle == true && answers.hiredLoading != true
                && answers.packing == .household
            {
                first = overLimit(.selfMove) ? (nil, .checkLimit) : (.selfMove, .control)
            } else {
                first = (nil, .timing)
            }
        } else if !ready {
            first = (nil, .missing)
        } else if let lowest = allowed.first(where: { candidate in
            guard let range = candidate.range else { return false }
            return allowed.allSatisfy { $0.id == candidate.id || ($0.range?.lowerBound ?? 0) > range.upperBound }
        }) {
            first = (lowest.id, .prices)
        } else {
            first = (nil, .overlap)
        }
        focus = first.0
        reason = first.1
    }
}
