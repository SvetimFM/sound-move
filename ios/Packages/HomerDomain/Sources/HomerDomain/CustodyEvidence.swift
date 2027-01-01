import CryptoKit
import Foundation
import HomerContracts

/// Identity comes from the native event and its surviving subject. A link
/// alone cannot associate an event with this move or expand the scope.
public struct CustodyScope: Equatable, Sendable {
    public let household: UUID
    public let move: UUID
    public let boxes: Set<UUID>
    public init(household: UUID, move: UUID, boxes: Set<UUID> = []) {
        self.household = household
        self.move = move
        self.boxes = boxes
    }

    public func includes(_ row: EventEnvelope) -> Bool {
        guard row.householdId == household else { return false }
        switch row.custodySubject {
        case .move(let id): return id == move
        case .box(let id): return boxes.contains(id)
        case nil: return false
        }
    }
}

public enum CustodySubject: Equatable, Sendable {
    case move(UUID)
    case box(UUID)
}

extension EventEnvelope {
    /// The supported list also sets the receipt boundary. Adding a new
    /// covered event type requires a receipt version decision.
    public var custodySubject: CustodySubject? {
        switch event {
        case .documentReceived(let x) where streamType == .document && x.documentId == streamId:
            return .move(x.moveId)
        case .captureAdded(let x) where streamType == .capture && x.captureId == streamId:
            return x.moveId.map(CustodySubject.move)
        case .boxCustodyRecorded(let x) where streamType == .box && x.boxId == streamId:
            return .box(x.boxId)
        case .moveOfferRecorded, .moverCheckRecorded, .moveScopeRecorded, .moveRequirementsSet,
            .moveStageChanged, .moveMoneyRecorded, .moveConditionRecorded, .moveJournalRecorded,
            .moveShiftRecorded, .moveReleaseRecorded, .moveReleaseContactRecorded,
            .moveIssueUpdated, .moveLossValueRecorded, .moveMeasurementRecorded, .moveTagsRecorded,
            .moveBookingRecorded, .moveBookingChosen, .moveReservationRecorded:
            guard streamType == .moveEntry else { return nil }
            return event.boardMoveId.map(CustodySubject.move)
        default: return nil
        }
    }

    /// No labels, company identities or notes need to leave the log here.
    var evidenceTitle: String {
        switch event {
        case .documentReceived: return "Document saved"
        case .captureAdded(let x): return x.mediaType == .roomplanSummary ? "Room measurement saved" : "Photo saved"
        case .boxCustodyRecorded(let x):
            switch x.custodyPoint {
            case .packed: return "Box packed"
            case .loaded: return "Box loaded"
            case .unloaded: return "Box unloaded"
            case .delivered: return "Box delivered"
            case .opened: return "Box opened"
            case .unrecognized: return "Box check"
            }
        case .moveOfferRecorded: return "Offer or agreement"
        case .moverCheckRecorded: return "Company check"
        case .moveScopeRecorded: return "Offer scope"
        case .moveRequirementsSet: return "Move requirements"
        case .moveStageChanged(let x): return x.stage.label
        case .moveMoneyRecorded(let x): return x.kind.label
        case .moveConditionRecorded(let x): return x.status.label
        case .moveSeparateRecorded(let x): return x.choice.title
        case .moveJournalRecorded(let x): return x.kind.label
        case .moveShiftRecorded: return "Crew log"
        case .moveReleaseRecorded: return "Delivery problem recorded"
        case .moveReleaseContactRecorded: return "Delivery follow-up"
        case .moveIssueUpdated: return "Issue updated"
        case .moveLossValueRecorded: return "Loss values"
        case .moveMeasurementRecorded: return "Shipment comparison"
        case .moveTagsRecorded: return "Mover tags"
        case .moveBookingRecorded, .moveBookingChosen: return "Date commitment"
        case .moveReservationRecorded: return "Reservation"
        default: return "Other entry"
        }
    }
}

/// Locally saved bytes. Rechecking file contents is a separate user action.
public struct CustodyFile: Hashable, Sendable {
    public enum Kind: Sendable { case photo, document, roomMeasurement }
    public let kind: Kind
    public let household: UUID
    public let subject: UUID
    public let eventID: UUID
    public let bytes: Int
    public let digest: String

    init?(_ row: EventEnvelope) {
        switch row.event {
        case .captureAdded(let x) where row.streamType == .capture && x.captureId == row.streamId:
            kind = x.mediaType == .roomplanSummary ? .roomMeasurement : .photo
            bytes = x.byteCount
            digest = x.sha256
        case .documentReceived(let x) where row.streamType == .document && x.documentId == row.streamId:
            kind = .document
            bytes = x.byteCount
            digest = x.sha256
        default: return nil
        }
        household = row.householdId
        eventID = row.id
        subject = row.streamId
    }
}

/// Checks consistency only. This is not a signature or a third-party time.
/// See ADR 0011 for exact bytes and the limits of this check.
public enum CustodyEvidence {
    public static let maxPosition = 2_147_483_647
    private static let blank = String(repeating: "0", count: 64)
    private static func hex(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }
    private static func digest(_ domain: String, _ row: EventEnvelope) throws -> String {
        var bytes = Data((domain + "\n").utf8)
        try bytes.append(HomerJSON.encoder.encode(row.withRecordedAt(nil)))
        return hex(bytes)
    }
    private static func expected(_ row: EventEnvelope, _ move: UUID, _ position: Int, _ parent: String?) throws
        -> CustodyLink
    {
        let template = CustodyLink(version: 1, moveId: move, position: position, previousSha256: parent, sha256: blank)
        let value = try digest("homer.custody/1", row.replacingTiming(nil, custodyLink: template))
        return CustodyLink(version: 1, moveId: move, position: position, previousSha256: parent, sha256: value)
    }

    /// A single writer can progress offline. Call inside the transaction
    /// that read the last position. Never add a link during import or sync.
    public static func preparing(_ row: EventEnvelope, in scope: CustodyScope, after previous: EventEnvelope?) throws
        -> EventEnvelope
    {
        guard row.recordedAt == nil, row.custodyLink == nil, scope.includes(row) else { return row }
        var position = 1
        var parent: String?
        if let previous {
            guard scope.includes(previous), previous.deviceId == row.deviceId,
                previous.id != row.id, let link = previous.custodyLink, link.moveId == scope.move,
                (1..<maxPosition).contains(link.position), isDigest(link.sha256)
            else { return row }
            // An unavailable older predecessor can leave a visible gap.
            // Never repair, replace or silently recompute the previous link.
            position = link.position + 1
            parent = link.sha256
        }
        let link = try expected(row, scope.move, position, parent)
        return row.replacingTiming(nil, custodyLink: link)
    }

    static func isDigest(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
    static func check(_ row: EventEnvelope, move: UUID) throws -> CustodyStatus {
        guard let link = row.custodyLink else { return .unlinked }
        guard link.version == 1 && row.schemaVersion == 1 else { return .unsupported }
        guard link.moveId == move else { return .misplaced }
        guard (1...maxPosition).contains(link.position),
            (link.position == 1) == (link.previousSha256 == nil),
            link.previousSha256.map(isDigest) ?? true, isDigest(link.sha256)
        else { return .malformed }
        guard try expected(row, move, link.position, link.previousSha256) == link else { return .different }
        return .matches
    }

    /// Includes legacy contents as read by this revision, without adding a
    /// link to them. The later CloudKit confirmation must never change it.
    static func reference(_ events: [EventEnvelope]) throws -> String? {
        guard !events.isEmpty else { return nil }
        let entries = try events.map { try digest("homer.entry/1", $0) }.sorted()
        let body = "homer.receipt/1\n" + entries.joined(separator: "\n")
        return "H1-" + hex(Data(body.utf8))
    }
}
