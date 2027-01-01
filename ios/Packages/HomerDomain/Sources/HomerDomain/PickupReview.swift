import Foundation

/// A resident may seek help before creating a move or above an unfinished
/// task. Nothing here accepts a household, contact, booking, clock or date.
public struct PickupReview: Sendable {
    public typealias Key = PickupWords.Phrase

    public enum Action: Sendable {
        case choose(Key)
        case back, restart, switchLanguage
        case calculate(UUID)
        case issue(TruckGuide.Phrase)
        case leave
    }

    public struct Page: Equatable, Sendable {
        public let title, note: Key
        public fileprivate(set) var options: [Key] = []
        public fileprivate(set) var script: Key?
        public fileprivate(set) var issues: [TruckGuide.Phrase] = []
        public fileprivate(set) var access = false
        public fileprivate(set) var sheet = false
    }

    public enum Field: String, CaseIterable, Sendable {
        case left, wait, need

        public var label: Key {
            switch self {
            case .left: .left
            case .wait: .wait
            case .need: .need
            }
        }

        public var hint: Key {
            switch self {
            case .left: .leftHint
            case .wait: .waitHint
            case .need: .needHint
            }
        }

        public func matches(_ issue: Key) -> Bool {
            switch self {
            case .left: issue == .badLeft
            case .wait: issue == .badWait || issue == .missingPair
            case .need: issue == .badNeed || issue == .missingPair
            }
        }
    }

    public private(set) var spanish: Bool
    public private(set) var path: [Key] = []
    public private(set) var page: Page?
    public private(set) var revision = UUID()
    public private(set) var entry = UUID()
    public private(set) var check: Check?
    private var input: [Field: String] = [:]

    public init(spanish: Bool = false) {
        self.spanish = spanish
        page = Self.review([])
    }

    public func text(_ field: Field) -> String { input[field, default: ""] }

    /// Preserve focus while typing. The calculate button also has to belong
    /// to these exact entries, even after editing back to the original text.
    @discardableResult
    public mutating func edit(_ field: Field, _ value: String, from id: UUID) -> Bool {
        guard id == revision, page?.sheet == true, value != text(field) else { return false }
        input[field] = value
        entry = UUID()
        check = nil
        return true
    }

    private mutating func clear() {
        input.removeAll()
        check = nil
        entry = UUID()
    }

    public mutating func hide() {
        guard page != nil else { return }
        clear()
        revision = UUID()
    }

    @discardableResult
    public mutating func apply(_ action: Action, from id: UUID) -> Bool {
        guard revision == id, let current = page else { return false }
        switch action {
        case .choose(let key):
            guard current.options.contains(key), let next = Self.review(path + [key]) else { return false }
            path.append(key)
            page = next
        case .back:
            guard !path.isEmpty, let prior = Self.review(Array(path.dropLast())) else { return false }
            path.removeLast()
            page = prior
        case .restart:
            guard !path.isEmpty else { return false }
            path = []
            page = Self.review([])
        case .switchLanguage:
            spanish.toggle()
        case .calculate(let snapshot):
            guard current.sheet, entry == snapshot else { return false }
            check = Self.calculate(left: text(.left), wait: text(.wait), need: text(.need))
        case .issue(let key):
            guard current.issues.contains(key) else { return false }
            path = []
            page = nil
        case .leave:
            path = []
            page = nil
        }
        if page?.sheet != true { clear() }
        revision = UUID()
        return true
    }

    /// A partial or unconfirmed handoff must never lead to scheduling a new pickup.
    static func review(_ path: [Key]) -> Page? {
        func response(_ title: Key, _ note: Key, _ script: Key, access: Bool = true) -> Page {
            Page(
                title: title, note: note, options: access ? [.timing] : [], script: script,
                issues: [access ? .crew : .held, .pressure, .sent], access: access)
        }
        guard path.count <= 3 else { return nil }
        guard let first = path.first else {
            return Page(title: .custody, note: .custodyHint, options: [.keepCare, .tookSome, .unclear])
        }
        if path.count == 1 {
            switch first {
            case .tookSome: return response(.findItems, .trace, .findAsk, access: false)
            case .unclear: return response(.checkFirst, .traceUnknown, .checkAsk, access: false)
            case .keepCare:
                return Page(
                    title: .office, note: .officeHint,
                    options: [.waiting, .newWindow, .canceled, .substitute])
            default: return nil
            }
        }
        guard first == .keepCare else { return nil }
        let answer: Page
        switch path[1] {
        case .waiting: answer = response(.checkStatus, .waitNote, .waitAsk)
        case .newWindow: answer = response(.confirmTime, .laterNote, .laterAsk)
        case .canceled: answer = response(.getStatus, .cancelNote, .cancelAsk)
        case .substitute: answer = response(.verifyCrew, .crewNote, .crewAsk)
        default: return nil
        }
        if path.count == 2 { return answer }
        guard path.last == .timing else { return nil }
        return Page(title: .timing, note: .minutesHint, sheet: true)
    }
}
