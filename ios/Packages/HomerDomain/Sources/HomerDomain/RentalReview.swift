import Foundation
import HomerContracts

/// No placard, signature, photograph or access information is needed to
/// write a personal account. Typed location text only describes a defect.
public enum RentalIssue: String, Error, Equatable, Sendable {
    case badRecord, privateText, pickConcern, describe, badDate, pickArea, pickStatus, stale
}

extension RentalArea {
    private static let contact = try! NSRegularExpression(
        pattern: AccessPatterns.walkContact, options: .caseInsensitive)
    private static func isLetter(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .lowercaseLetter, .uppercaseLetter, .modifierLetter, .otherLetter, .titlecaseLetter: true
        default: false
        }
    }

    public static func acceptsDescription(_ value: String) -> Bool {
        guard !value.isEmpty, value.utf16.count <= 140,
            value == value.trimmingCharacters(in: .whitespacesAndNewlines),
            value.unicodeScalars.contains(where: isLetter)
        else { return false }
        let normalized = value.precomposedStringWithCompatibilityMapping
        var digits = 0
        for scalar in normalized.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator: return false
            case .decimalNumber: digits += 1
            default: break
            }
            if scalar.value == 0xfffd || scalar.properties.isVariationSelector
            {
                return false
            }
        }
        return digits <= 3 && MoveTextPrivacy.publicField(normalized)
            && contact.firstMatch(in: normalized, range: NSRange(normalized.startIndex..., in: normalized)) == nil
            && ClassERedaction.redactClassE(normalized) == normalized
    }

    public var issue: RentalIssue? {
        if let detail, !Self.acceptsDescription(detail) { return .privateText }
        guard (try? validate()) != nil else { return .badRecord }
        if condition == .concern && concerns.isEmpty { return .pickConcern }
        if condition != .concern && !concerns.isEmpty { return .badRecord }
        if concerns.contains(.other) && detail == nil { return .describe }
        if detail != nil && condition != .concern && condition != .blocked { return .badRecord }
        if condition == .absent && hasPhoto { return .badRecord }
        return nil
    }
}

extension RentalWalk {
    public var issue: RentalIssue? {
        guard !areas.isEmpty else { return .pickArea }
        if let day = observedOn {
            guard (1900...2199).contains(day.year), (1...12).contains(day.month), (1...31).contains(day.day),
                CalendarDate.civil(day.noon(zone: .gmt), zone: .gmt) == day
            else { return .badDate }
        }
        guard areas.count <= RentalAreaPart.allKnown.count else { return .badRecord }
        var seen = Set<RentalAreaPart>()
        for area in areas {
            if let issue = area.issue { return issue }
            guard seen.insert(area.part).inserted else { return .badRecord }
        }
        guard (try? validate()) != nil else { return .badRecord }
        return nil
    }
    public struct Summary: Sendable, Equatable {
        public let observed: Int
        public let concerns: Int
        public let blocked: Int
        public let absent: Int
        public let photos: Int
        public let open: [RentalAreaPart]
    }
    public var summary: Summary {
        func count(_ status: RentalAreaCondition) -> Int { areas.filter { $0.condition == status }.count }
        let recorded = Set(areas.map(\.part))
        return Summary(
            observed: count(.clear) + count(.concern), concerns: count(.concern),
            blocked: count(.blocked), absent: count(.absent), photos: areas.filter(\.hasPhoto).count,
            open: RentalAreaPart.allKnown.filter { !recorded.contains($0) })
    }
}

public typealias RentalRecord = MoveRecord<MoveRentalRecorded>

/// Fix the identity of both homes when the person starts, before entering
/// private text. A changed address cannot redirect a reviewed inspection.
/// Independent room visits and new inventory can coexist.
public struct RentalHomes: Sendable, Equatable {
    public let householdID: UUID
    public let moveID: UUID
    private let origin: UUID
    private let destination: UUID
    private let hasOrigin: Bool
    private let hasDestination: Bool
    private let oldRevision: UUID?
    private let newRevision: UUID?

    public init(_ board: MoveBoard) {
        householdID = board.move.householdId
        moveID = board.move.id
        origin = board.move.originHomeId
        destination = board.move.destinationHomeId
        hasOrigin = board.origin != nil
        hasDestination = board.destination != nil
        oldRevision = board.routeRevision.origin
        newRevision = board.routeRevision.destination
    }
}

public struct RentalReview: Identifiable, Sendable {
    public let id: UUID
    public let homes: RentalHomes
    public let walk: RentalWalk

    public init(_ walk: RentalWalk, homes: RentalHomes) throws {
        if let issue = walk.issue { throw issue }
        self.homes = homes
        self.walk = walk
        id = UUID()
    }

    var recordID: UUID { DeterministicID.derive(from: id, index: 0) }

    public func event(on board: MoveBoard, context: CommandContext) throws -> EventEnvelope {
        guard homes == RentalHomes(board) else { throw RentalIssue.stale }
        if let issue = walk.issue { throw issue }
        let ctx = context.retrying(id)
        let row = MoveRentalRecorded(type: "move.rental_recorded", moveId: homes.moveID, walk: walk)
        let (actor, human) = EventEnvelopeBuilder.userActionProvenance(context: ctx)
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 1, householdId: homes.householdID, streamType: .moveEntry,
            streamId: recordID, event: .moveRentalRecorded(row),
            actor: actor, provenance: human, proposalId: nil, context: ctx)
    }
}
