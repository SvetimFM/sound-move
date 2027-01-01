import Foundation
import HomerContracts

/// An ordinary sync receipt adds a server timestamp to an existing
/// event. It changes no wording or choice in this worksheet. Keep the
/// ordered identity, original timing, source and full value instead.
struct LossFact<Value: Sendable & Hashable>: Hashable, Sendable {
    let id: UUID
    let occurredAt: Date
    let fromGuide: Bool
    let value: Value

    init(_ row: MoveRecord<Value>) {
        id = row.id
        occurredAt = row.occurredAt
        fromGuide = row.fromGuide
        value = row.value
    }
}

/// The move itself remains outside this feature. Bind the working letter to
/// its owner, route, property, observations, requests and evidence. No
/// address text, item note, private ID or photo caption enters the letter.
struct LossBasis: Hashable, Sendable {
    let move: MoveProjection
    let route: RouteRevision
    let service: LossService
    let plan: MovePlanSelected?
    let stage: MoveStageChangedStage
    let rooms: [RoomProjection]
    let items: [ItemProjection]
    let boxes: [BoxProjection]
    let offers: [LossFact<MoveOfferRecorded>]
    let observations: [LossFact<MoveConditionRecorded>]
    let separate: [LossFact<MoveSeparateRecorded>]
    let issues: [UUID: LossFact<MoveIssueUpdated>]
    let amounts: [UUID: LossFact<MoveLossValueRecorded>]
    let documents: [ClaimPaper]
    let captures: [CaptureProjection]

    init(_ board: MoveBoard) {
        move = board.move
        route = board.routeRevision
        if !board.usesMover {
            service = .selfMove
        } else {
            service =
                switch board.route {
                case .washington: .washington
                case .interstate: .interstate
                case .otherState, .unknown: .other
                }
        }
        plan = board.plan
        stage = board.stage
        rooms = board.rooms
        items = board.items
        boxes = board.boxes
        offers = board.offers.map(LossFact.init)
        observations = board.observations.map(LossFact.init)
        separate = board.separateRecords.map(LossFact.init)
        issues = board.issues.mapValues(LossFact.init)
        amounts = board.lossValues.mapValues(LossFact.init)
        documents = board.documents.map { ClaimPaper($0, linked: false) }
        captures = board.captures
    }
}

public struct LossReport: Hashable, Sendable, Identifiable {
    public let id: UUID
    public let subjectID: UUID
    public let offerID: UUID?
    public let name: String
    public let boxNumber: Int?
    public let suggestedName: String?
    public let carrier: String?
    public let requested: String?
    public let missing: Int
    public let damaged: Int
    public let blocked: Bool
    private let containedIDs: Set<UUID>
    private let containedNames: Set<String>
    let proof: [ConditionMoment: UUID]

    public func title(_ w: LossWords) -> String {
        if let boxNumber { return w[.box] + " \(boxNumber)" }
        return name
    }
    private static func phrases(_ value: String?) -> Set<String> {
        guard let value else { return [] }
        let parts = value.components(separatedBy: CharacterSet(charactersIn: ",;·\n"))
        return Set(
            ([value] + parts).map { phrase in
                LossField.key(
                    phrase.trimmingCharacters(in: .whitespacesAndNewlines)
                        .replacingOccurrences(
                            of: #"(?i)^(?:\d{1,3}\s*[x×]\s*)|(?:\s+[x×]\s*\d{1,3})$"#, with: "",
                            options: .regularExpression))
            }.filter { !$0.isEmpty })
    }
    /// Direct associations and the names recorded in an unstructured box
    /// summary are separate checks. Absence of either is not proof.
    func overlaps(_ other: LossReport) -> Bool {
        if boxNumber == nil && other.boxNumber == nil { return false }
        if boxNumber != nil && other.boxNumber != nil {
            return !containedIDs.isDisjoint(with: other.containedIDs)
        }
        let (box, item) = boxNumber == nil ? (other, self) : (self, other)
        return box.containedIDs.contains(item.subjectID) || box.containedNames.contains(LossField.key(item.name))
    }

    static func reports(_ board: MoveBoard) -> [LossReport] {
        let items = Dictionary(grouping: board.items, by: \.id)
        let boxes = Dictionary(grouping: board.boxes, by: \.id)
        let offers = Dictionary(grouping: board.offers, by: \.id)
        let all = board.incidents
        let ids = Dictionary(grouping: all, by: \.id)
        return all.compactMap { incident -> LossReport? in
            guard case .condition(let line, let report) = incident,
                board.issues[incident.id]?.value.state ?? .open == .open
            else { return nil }
            let offer = report.value.offerId.flatMap { offers[$0]?.first }
            let terms = offer?.value.terms
            let named = terms?.carrier ?? (terms?.role == .carrier ? terms?.vendor : nil)
            let container = boxes[line.id]?.first
            let inventory = items[line.id]?.first
            let unique = ids[report.id]?.count == 1 && (boxes[line.id]?.count ?? 0) + (items[line.id]?.count ?? 0) == 1
            let matches: Bool
            switch line.subject {
            case .box:
                matches = container?.number ?? 0 > 0 && line.collision == nil
            case .item:
                matches = inventory?.quantity == line.quantity && !line.approximate
            default: matches = false
            }
            let activeOffer = report.value.offerId.map { offers[$0]?.count == 1 } ?? true
            let valid =
                !line.reviewSeparate && unique && matches && activeOffer && line.deliveryNote?.value.offerId == report.value.offerId
                && line.deliveryNote != nil && !line.deliveryRecount && line.missingUnits + line.damagedUnits > 0
                && line.missingUnits + line.arrivedUnits <= line.quantity && line.damagedUnits <= line.arrivedUnits
                && line.uncheckedUnits >= 0
            var proof: [ConditionMoment: UUID] = [:]
            proof[.before] = line.beforePhotoID
            if !line.restored { proof[.pickup] = line.loadingPhotoID }
            proof[.delivery] = line.deliveryPhotoID
            let amount = board.issues[report.id]?.value.amount
            let requested = amount.flatMap { MoveMoney.isValid($0) && $0.amountCents > 0 ? MoveMoney.input($0) : nil }
            let name = inventory?.label ?? line.label
            return LossReport(
                id: report.id, subjectID: line.id, offerID: report.value.offerId, name: name,
                boxNumber: container?.number, suggestedName: LossField.clean(.piece, name),
                carrier: LossField.clean(.to, named), requested: requested,
                missing: line.missingUnits, damaged: line.damagedUnits, blocked: !valid,
                containedIDs: Set(container?.itemIds ?? []), containedNames: phrases(container?.contentsSummary),
                proof: proof)
        }
    }
}
