import Foundation
import HomerContracts

/// A momentary comparison. A matching label has no effect on a company's
/// authority, the move, its checks, the status of a payment or a load scan.
public struct TruckCheck: Sendable {
    public typealias Word = TruckWords.Phrase
    public struct Reference: Equatable, Sendable {
        public let sellerName: String
        public let carrierName: String
        public let paperName: String
        public let paperRegistration: String
        public let hint: Word?
        public let role: VendorRole?

        public init(vendor: String = "", role: VendorRole? = nil, carrier: String? = nil, identifier: String? = nil) {
            self.role = role
            let seller = role == .carrier
            let normalized = TruckCheck.name(vendor) ?? ""
            sellerName = normalized.isEmpty ? "" : vendor
            let declared = carrier ?? ""
            carrierName = (TruckCheck.name(declared) ?? "").isEmpty ? "" : declared
            let sole =
                seller && (carrier == nil || (!normalized.isEmpty && normalized == TruckCheck.name(carrier ?? "")))
            let who = sole ? vendor : (seller ? "" : carrier ?? "")
            paperName = (TruckCheck.name(who) ?? "").isEmpty ? "" : who
            let number = identifier ?? ""
            paperRegistration = sole && !(TruckCheck.registration(number) ?? "").isEmpty ? number : ""
            if role == nil {
                hint = nil
            } else if seller {
                hint = sole ? nil : .twoNames
            } else if carrier?.isEmpty != false {
                hint = .roleGap
            } else {
                hint = role == .broker ? .brokerHint : .unsureRole
            }
        }
    }

    public struct Input: Sendable, Equatable {
        public var vehicle = Word.notSeen
        public var route = Word.unknown
        public var changes: Set<Word> = []
        private var values: [Word: String] = [:]
        public subscript(_ field: Word) -> String {
            get { values[field] ?? "" }
            set {
                if TruckWords.fields.contains(field) { values[field] = newValue.isEmpty ? nil : newValue }
            }
        }
        public init() {}
    }

    public struct Result: Equatable, Sendable {
        public let pairs: [Word]
        public let issues: [Word]
        public let earlier: Bool
        public let previous: [Word]
        public let denied: Bool
        public let earlierDenial: Bool
        public let answered: Bool
        public let call: Word?
        public let script: Word
        public let concerns: Bool
        public let gaps: Bool
        public let actions: [Word]
        public let remaining: [Word]
        public let canNote: Bool
    }

    public let reference: Reference
    private let basis: TruckBasis?
    private let initial: Input
    public private(set) var input: Input
    public private(set) var office = Word.pending
    public private(set) var independent = false
    public private(set) var checked = false
    private var earlier = Set<Word>()
    private var sawDenial = false
    private var changed = false
    private var session = UUID()
    public var privateMove: Bool { basis != nil }

    public init(board: MoveBoard? = nil, now: Date = Date()) {
        basis = board.map { TruckBasis($0, now: now) }
        let terms = board?.selected?.value.terms
        let ref = Reference(
            vendor: terms?.vendor ?? "", role: terms?.role, carrier: terms?.carrier, identifier: terms?.identifier)
        reference = ref
        var form = Input()
        switch board?.route {
        case .washington: form.route = .washington
        case .interstate: form.route = .interstate
        case .otherState: form.route = .otherState
        default: break
        }
        form[.paperName] = ref.paperName
        form[.paperRegistration] = ref.paperRegistration
        input = form
        initial = form
    }

    public func isCurrent(_ board: MoveBoard, now: Date) -> Bool {
        basis == TruckBasis(board, now: now)
    }

    @discardableResult
    public mutating func update(_ next: Input) -> Bool {
        guard TruckWords.route.contains(next.route), TruckWords.vehicle.contains(next.vehicle),
            next.changes.isSubset(of: Set(TruckWords.changes)),
            TruckWords.fields.allSatisfy({ next[$0].utf16.count <= 256 })
        else { return false }
        if checked && next != input {
            let previous = details()
            earlier.formUnion(findings(previous.pairs, previous.issues))
            if office == .denied { sawDenial = true }
            changed = changed || independent || office != .pending
            office = .pending
            independent = false
        }
        input = next
        checked = true
        return true
    }

    public mutating func confirmSource(_ on: Bool) {
        guard checked && on != independent else { return }
        independent = on
        if office == .confirmed {
            office = .pending
            changed = true
        }
    }

    public mutating func answer(_ newValue: Word) {
        guard checked && TruckWords.office.contains(newValue) else { return }
        if office == .denied { sawDenial = true }
        office = newValue
        changed = false
    }

    public mutating func reset() {
        earlier = []
        sawDenial = false
        independent = false
        office = .pending
        checked = false
        changed = false
        session = UUID()
        input = initial
    }

    private struct Comparison {
        var pairs = [Word]()
        var issues = [Word]()
        var alerts = [Word]()
        var offerChanged = false
    }
    private func details() -> Comparison {
        let f = input
        var d = Comparison()
        if f.vehicle != .ownRental {
            let a = Self.registration(f[.paperRegistration])
            let b = Self.registration(f[.truckRegistration])
            let left = Self.name(f[.paperName])
            d.pairs = [
                Self.compare(left, Self.name(f[.truckName])),
                Self.compare(a, b, number: true),
                Self.compare(Self.unit(f[.paperUnit], [a, b]), Self.unit(f[.truckUnit], [a, b])),
            ]
            d.offerChanged =
                (!reference.paperName.isEmpty && Self.name(reference.paperName) != left)
                || (!reference.paperRegistration.isEmpty && Self.registration(reference.paperRegistration) != a)
            if d.offerChanged { d.issues.append(.changedFromOffer) }
            if f.route == .interstate && [a, b].contains(where: { $0?.hasPrefix("wa-") == true }) {
                d.issues.append(.stateOnly)
            }
            if f.route == .washington && [a, b].contains(where: { $0?.hasPrefix("us-") == true }) {
                d.issues.append(.needPermit)
            }
        }
        let flags = f.changes
        if flags.contains(.pressure) || flags.contains(.newPayee) { d.alerts.append(.payment) }
        if flags.contains(.alreadyLoaded) { d.alerts.append(.loaded) }
        if flags.contains(.importantBlank) || flags.contains(.noCopy) { d.alerts.append(.documents) }
        if d.offerChanged || d.pairs.contains(.different) || d.pairs.contains(.mixed) { d.alerts.append(.resolve) }
        if [.rented, .unclear, .differentTruck].contains(f.vehicle) { d.alerts.append(.inspect) }
        if flags.contains(.newPrice) { d.alerts.append(.money) }
        return d
    }

    public var result: Result {
        let d = details()
        let own = input.vehicle == .ownRental
        let confirmed = office == .confirmed && independent
        let denial = office == .denied
        let previousDenial = sawDenial && !denial
        let prior = basis?.prior ?? false
        let followUp = basis?.gaps ?? false
        let call: Word?
        if changed {
            call = .newCall
        } else if office == .confirmed && !confirmed {
            call = .notIndependent
        } else if office == .partial || office == .unreachable {
            call = .noAnswer
        } else {
            call = nil
        }

        var actions = [Word]()
        if denial { actions.append(.denial) } else if previousDenial { actions.append(.earlierDenial) }
        if prior { actions.append(.older) }
        actions += d.alerts
        if !earlier.isEmpty { actions.append(.earlier) }
        if let call { actions.append(call) }
        if own { actions.append(.helpers) }
        if !own && !confirmed && !denial { actions.append(.checkCompany) }
        if d.pairs.contains(.missing) || d.pairs.contains(.unreadable)
            || d.issues.contains(where: { $0 != .changedFromOffer })
        {
            actions.append(.checkGaps)
        }
        if actions.isEmpty { actions.append(.checkDocs) }

        let script: Word = input.changes.contains(.alreadyLoaded) ? .busyScript : own ? .hireScript : .script
        let observed =
            !input.changes.isEmpty || input.vehicle != .notSeen || office != .pending || sawDenial || !earlier.isEmpty
            || d.offerChanged || d.pairs.contains { [.different, .looksSame, .mixed].contains($0) }
        let active = Set(findings(d.pairs, d.issues) + findings(d.pairs, d.issues, inNote: true))
        let previous = TruckWords.history.filter { earlier.contains($0) && !active.contains($0) }
        return Result(
            pairs: d.pairs, issues: d.issues, earlier: !earlier.isEmpty, previous: previous, denied: denial,
            earlierDenial: previousDenial, answered: confirmed, call: call, script: script,
            concerns: prior, gaps: followUp, actions: Array(actions.prefix(3)),
            remaining: Array(actions.dropFirst(3)), canNote: privateMove && checked && observed)
    }

    private func findings(_ pairs: [Word], _ issues: [Word], inNote: Bool = false) -> [Word] {
        var keys: [Word] = []
        let differences: [Word] = [.logName, .logRegistration, .logUnit]
        for (kind, message) in zip(pairs, differences) where kind == .different || kind == .mixed {
            keys.append(message)
        }
        if (inNote && pairs.contains(where: { [.missing, .unreadable, .mixed].contains($0) }))
            || issues.contains(where: { $0 != .changedFromOffer })
        {
            keys.append(.logOpen)
        }
        if issues.contains(.changedFromOffer) { keys.append(.logOffer) }
        let changes: [Word: Word] = [
            .newPrice: .logCost, .newPayee: .logPayee, .pressure: .logPressure, .importantBlank: .logBlank,
            .noCopy: .logCopy, .alreadyLoaded: .logLoaded,
        ]
        for key in TruckWords.changes where input.changes.contains(key) {
            if let label = changes[key] { keys.append(label) }
        }
        if !inNote && [.rented, .unclear, .differentTruck].contains(input.vehicle) { keys.append(.logVehicle) }
        return keys
    }

    /// No entered text is used. A note records the person's account, never a
    /// registry check. Keep the wording short enough for the existing note format.
    public func note(spanish: Bool) -> TruckNote? {
        let r = result
        guard let basis, r.canNote else { return nil }
        let text = TruckWords(spanish: spanish)
        var keys: [Word] = [.journal]
        let vehicle: [Word: Word] = [
            .marked: .logMarked, .rented: .logRented, .unclear: .logPlain, .differentTruck: .logOther,
            .ownRental: .logOwn,
        ]
        if let label = vehicle[input.vehicle] { keys.append(label) }
        keys += findings(r.pairs, r.issues, inNote: true)
        if r.concerns { keys.append(.logIssue) }
        if r.earlier { keys.append(.logPrevious) }
        if r.denied || r.earlierDenial { keys.append(.logDenied) }
        if !r.denied {
            if r.answered {
                keys.append(.logAnswered)
            } else if office == .unreachable {
                keys.append(.logNoAnswer)
            } else if office == .partial {
                keys.append(.logPartial)
            } else {
                keys.append(.logWaiting)
            }
        }
        keys.append(.logSame)
        if !r.previous.isEmpty {
            keys.append(.logBefore)
            keys += r.previous
        }
        let detail = keys.map { text[$0] }.joined(separator: " ")
        guard detail.utf16.count <= 500 else { return nil }
        return TruckNote(basis: basis, id: session, detail: detail)
    }

    private static func name(_ raw: String) -> String? {
        guard raw.utf16.count <= 100, QuickMoverCheck.matches(#"[0-9]{5}"#, raw) == nil else { return nil }
        return QuickMoverCheck.normalized(.name, raw)
    }
    private static func registration(_ raw: String) -> String? {
        guard raw.utf8.count <= 64, raw.utf8.allSatisfy({ (32...126).contains($0) }) else { return nil }
        let s = raw.trimmingCharacters(in: .whitespaces).uppercased()
        if s.isEmpty { return "" }
        if s.hasPrefix("HG") || s.hasPrefix("THG") {
            guard let value = QuickMoverCheck.normalized(.permit, s), !value.isEmpty else { return nil }
            return "wa-" + value
        }
        guard s.hasPrefix("USDOT") || s.hasPrefix("US DOT"),
            let digits = QuickMoverCheck.normalized(.dot, s), !digits.isEmpty, digits.count <= 8
        else { return nil }
        return "us-" + digits
    }
    private static func unit(_ raw: String, _ numbers: [String?]) -> String? {
        guard raw.utf8.count <= 24, raw.utf8.allSatisfy({ (32...126).contains($0) }) else { return nil }
        let s = raw.trimmingCharacters(in: .whitespaces).uppercased()
        if s.isEmpty { return "" }
        guard s.count <= 12, QuickMoverCheck.matches(#"^[A-Z0-9]{1,8}(?:-[A-Z0-9]{1,6})?$"#, s) != nil,
            s.contains(where: { ("1"..."9").contains($0) }), s.filter(\.isNumber).count <= 6,
            !["US", "DOT", "HG", "THG", "MC", "VIN", "ICC", "PIN", "CODE"].contains(where: s.hasPrefix),
            !numbers.compactMap({ $0 }).contains(where: { $0.filter(\.isNumber) == s })
        else { return nil }
        return s
    }
    private static func compare(_ a: String?, _ b: String?, number: Bool = false) -> Word {
        guard let a, let b else { return .unreadable }
        guard !a.isEmpty && !b.isEmpty else { return .missing }
        if number && a.prefix(2) != b.prefix(2) { return .mixed }
        return a == b ? .looksSame : .different
    }
}

/// Keep references only while this review is open. Changes to unrelated
/// inventory, a new reminder or an upload acknowledgement don't alter it.
private struct TruckBasis: Sendable, Equatable {
    let moveID: UUID
    let householdID: UUID
    let route: MoveRoute
    let revision: RouteRevision
    let stage: MoveStageChangedStage
    let selectedID: UUID?
    let terms: MoveTerms?
    let plan: MovePlanSelected?
    let history: Set<UUID>
    let handoff: HandoffCheck?
    var prior: Bool { handoff?.concerns.isEmpty == false }
    var gaps: Bool { handoff?.gaps.isEmpty == false }

    init(_ board: MoveBoard, now: Date) {
        moveID = board.move.id
        householdID = board.move.householdId
        route = board.route
        revision = board.routeRevision
        stage = board.stage
        selectedID = board.selected?.id
        plan = board.plan
        terms = board.selected?.value.terms
        history = Set(board.offerChecks.values.flatMap { $0.map(\.id) })
        handoff = board.selected.map { HandoffCheck(board: board, offer: $0, now: now) }
    }
}

public struct TruckNote: Identifiable, Sendable {
    fileprivate let basis: TruckBasis
    public let id: UUID
    public let detail: String
    public var moveID: UUID { basis.moveID }
    public var householdID: UUID { basis.householdID }

    /// Bind a single confirmation to a single command, including a retry with
    /// a fresh device context. Only the reviewed category text is serialized.
    public func event(on board: MoveBoard, context: CommandContext) throws -> EventEnvelope {
        guard TruckBasis(board, now: context.occurredAt) == basis else { throw MoveInputError.reference }
        return try board.record(.journal(.crew, detail, capture: nil), context: context.retrying(id))
    }
}
