import Foundation
import HomerContracts

public typealias CostVersion = MoveRecord<MoveCostPlanRecorded>

/// Revisions have their own streams. Never choose between two household
/// edits by the device clock. A replacement names every reviewed head.
public struct CostOption: Sendable, Identifiable {
    public let id: UUID
    public let versions: [CostVersion]
    public let heads: [CostVersion]
    public let moveID: UUID
    public let householdID: UUID
    public var current: CostVersion? { heads.count == 1 ? heads.first : nil }
    public var title: String { current?.value.sheet.title ?? versions.first?.value.sheet.title ?? "Cost option" }

    fileprivate init(id: UUID, versions: [CostVersion], move: MoveProjection) {
        self.id = id
        self.versions = versions
        let replaced = Set(versions.flatMap(\.value.previousIds))
        heads = versions.filter { !replaced.contains($0.id) }
        moveID = move.id
        householdID = move.householdId
    }

    func requireCurrent(_ board: MoveBoard) throws {
        guard moveID == board.move.id, householdID == board.move.householdId,
              let latest = board.costOptions.first(where: { $0.id == id }),
              latest.versions.map(\.id) == versions.map(\.id) else { throw CostError.current }
    }

    public func edit(_ board: MoveBoard, version: CostVersion, copy: Bool = false) throws -> CostDraft {
        try requireCurrent(board)
        guard heads.contains(where: { $0.id == version.id }) else { throw CostError.current }
        return CostDraft(board, source: self, version: version, copy: copy)
    }
}

extension EventEnvelope {
    var costOwner: UUID? {
        guard case .moveCostPlanRecorded(let record) = event else { return nil }
        return record.seriesId ?? streamId
    }
}

public extension MoveBoard {
    var costOptions: [CostOption] {
        var roots = [UUID](), groups = [UUID: [CostVersion]]()
        for event in entries {
            guard case .moveCostPlanRecorded(let v) = event.event else { continue }
            if v.seriesId == nil { roots.append(event.streamId) }
            groups[v.seriesId ?? event.streamId, default: []].append(.init(event, v))
        }
        return roots.map { CostOption(id: $0, versions: groups[$0] ?? [], move: move) }
    }

    func costID(for entry: UUID) -> UUID? { entries.first { $0.streamId == entry }?.costOwner }
}

extension MoveCostSheet {
    func validatePlan() throws -> [CostCalculation] {
        guard lines.count <= 30, reservationIds.count <= 30 else { throw CostError.limit }
        let normalized = title.precomposedStringWithCompatibilityMapping
        let allowed = CharacterSet.letters.union(.nonBaseCharacters).union(.decimalDigits)
            .union(CharacterSet(charactersIn: " &-–—.'’()+/"))
        guard !normalized.isEmpty, normalized.count <= 60, normalized.utf8.count <= 240,
              normalized == normalized.trimmingCharacters(in: .whitespacesAndNewlines),
              normalized.unicodeScalars.allSatisfy(allowed.contains),
              normalized.contains(where: \.isLetter), normalized.filter(\.isNumber).count <= 3,
              MoveTextPrivacy.publicField(normalized),
              ClassERedaction.redactClassE(normalized) == normalized else { throw CostError.name }
        guard Set(reservationIds).count == reservationIds.count else { throw CostError.duplicated }
        guard MoveCostSheetMethod.allKnown.contains(method),
              Set(checked).count == checked.count, Set(checked).isSubset(of: MoveCostCategory.allKnown)
        else { throw CostError.fields }
        guard !aligned || checked.count == MoveCostCategory.allKnown.count else { throw CostError.coverage }
        let result = try lines.map(CostCalculation.init)
        guard (try? validate()) != nil else { throw CostError.fields }
        return result
    }
}

public struct CostDraft: Sendable, Identifiable {
    public let id = UUID()
    public let moveID: UUID
    public let householdID: UUID
    public let source: CostOption?
    public let copy: Bool
    public let versionID: UUID?
    public var reviewedAlternatives = false
    public var title: String
    public var method: MoveCostSheetMethod { didSet { if oldValue != method { reset() } } }
    public var offerID: UUID? { didSet { if oldValue != offerID { reset() } } }
    public var reservations: Set<UUID> { didSet { if oldValue != reservations { reset() } } }
    public var lines: [MoveCostLine] { didSet {
        guard oldValue != lines else { return }
        for row in Set(oldValue).symmetricDifference(Set(lines)) { checked.remove(row.category) }
        if oldValue.count != lines.count && Set(oldValue) == Set(lines) { checked.removeAll() }
        aligned = false
    } }
    public var checked: Set<MoveCostCategory> { didSet { if oldValue != checked { aligned = false } } }
    public var aligned = false
    private var opened: CostContext
    private var changes: [String]

    public init(_ board: MoveBoard, method: MoveCostSheetMethod = .rental) {
        self.init(board, source: nil, version: nil, copy: false, method: method)
    }

    fileprivate init(_ board: MoveBoard, source: CostOption?, version: CostVersion?,
                     copy: Bool, method: MoveCostSheetMethod = .rental) {
        moveID = board.move.id
        householdID = board.move.householdId
        self.source = source
        self.copy = copy
        versionID = version?.id
        let sheet = version?.value.sheet
        title = copy ? "" : sheet?.title ?? ""
        self.method = sheet?.method ?? method
        offerID = sheet?.offerId
        reservations = Set(sheet?.reservationIds ?? [])
        lines = sheet?.lines ?? []
        opened = CostContext(board)
        if let version, let sheet {
            changes = version.value.reviewed.differences(opened.review(sheet))
        } else { changes = [] }
        let reset = copy || (source?.heads.count ?? 0) > 1 || !changes.isEmpty
        checked = reset ? [] : Set(sheet?.checked ?? [])
        aligned = !reset && sheet?.aligned == true
    }

    public var sheet: MoveCostSheet {
        .init(title: title.trimmingCharacters(in: .whitespacesAndNewlines), method: method, offerId: offerID,
              reservationIds: reservations.sorted { $0.uuidString < $1.uuidString }, lines: lines,
              checked: MoveCostCategory.allKnown.filter(checked.contains), aligned: aligned)
    }

    public var allChecked: Bool { checked.count == MoveCostCategory.allKnown.count }
    public var resolving: Bool { !copy && (source?.heads.count ?? 0) > 1 }

    private mutating func reset() { checked.removeAll(); aligned = false }

    public func differences(on board: MoveBoard) -> [String] {
        let fields = opened.review(sheet).differences(CostContext(board).review(sheet))
        return changes + fields.filter { !changes.contains($0) }
    }

    /// Acknowledge a new baseline. Unavailable sources stay selected until
    /// the resident removes or replaces them. All coverage checks reopen.
    public mutating func recheck(_ board: MoveBoard) {
        opened = CostContext(board)
        changes = []
        reset()
    }

    func payload(_ board: MoveBoard) throws -> MoveCostPlanRecorded {
        guard moveID == board.move.id, householdID == board.move.householdId else { throw CostError.current }
        try source?.requireCurrent(board)
        guard !resolving || reviewedAlternatives else { throw CostError.current }
        guard differences(on: board).isEmpty else { throw CostError.changed }
        let terms = sheet
        try board.checkCostSources(terms)
        _ = try CostSubtotal(terms, board: board)
        return .init(type: "move.cost_plan_recorded", moveId: moveID,
                     seriesId: copy ? nil : source?.id, previousIds: copy ? [] : source?.heads.map(\.id) ?? [],
                     sheet: terms, reviewed: opened.review(terms))
    }
}
