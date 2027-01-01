import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Synchronization

/// Local details for reviewing a grant. The original file stays in the
/// document store. Neither a title nor a vendor supplied by a model can
/// identify which copy the user is allowing.
public struct AllowedDocument: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let moveID: UUID
    public let pageCount: Int
    public let receivedAt: Date
    public let origin: String?
    public let destination: String?
}

/// A per-installation preference. Never rebuilt from cloud data.
public struct OnlineSettings: Equatable, Sendable {
    public let paused: Bool
    public let householdID: UUID?
    public let documents: [AllowedDocument]
    public let needsReview: Set<UUID>
    public let revision: UUID

    init(db: Database) throws {
        let state = try OnlineState.fetch(db)
        paused = state.paused
        revision = state.revision
        householdID = try HouseholdRow.fetchOne(db)?.toProjection()?.id
        guard !paused, let householdID else {
            documents = []
            needsReview = []
            return
        }
        let rows = try Row.fetchAll(
            db,
            sql: """
                SELECT d.id, d.moveId, d.pageCount, d.receivedAt, p.grantId, p.notice,
                       a.addressJSON AS placeA, b.addressJSON AS placeB
                FROM documentNetworkPermission p
                JOIN documents d ON d.id = p.documentId AND d.householdId = p.householdId
                JOIN moves m ON m.id = d.moveId AND m.householdId = p.householdId
                LEFT JOIN homes a ON a.id = m.originHomeId AND a.householdId = m.householdId
                LEFT JOIN homes b ON b.id = m.destinationHomeId AND b.householdId = m.householdId
                WHERE p.householdId = ?
                ORDER BY d.receivedAt DESC, d.id
                """, arguments: [householdID.uuidString])
        needsReview = Set(rows.compactMap { row -> UUID? in
            guard (row["notice"] as String?) != OnlineDisclosure.documentNotice,
                  let raw: String = row["id"] else { return nil }
            return UUID(uuidString: raw)
        })
        documents = rows.compactMap { row in
            guard (row["notice"] as String?) == OnlineDisclosure.documentNotice,
                let key: String = row["grantId"], UUID(uuidString: key) != nil,
                let id = UUID(uuidString: row["id"]), let moveID = UUID(uuidString: row["moveId"])
            else { return nil }
            func city(_ column: String) -> String? {
                guard let data: Data = row[column],
                    let address = try? HomerJSON.decoder.decode(Address.self, from: data), !address.city.isEmpty
                else { return nil }
                return address.city
            }
            return AllowedDocument(
                id: id, moveID: moveID, pageCount: row["pageCount"], receivedAt: row["receivedAt"],
                origin: city("placeA"), destination: city("placeB"))
        }
    }

    public func allows(_ document: UUID) -> Bool {
        !paused && documents.contains { $0.id == document }
    }
}

/// Which controls can be offered on this installation. A missing client
/// never changes the user's settings. Only a fresh OnlinePermit from
/// HouseholdStore can authorize the actual request.
public struct OnlineToolState: Equatable, Sendable {
    public let configured: Bool
    private let settings: OnlineSettings?

    public init(configured: Bool, settings: OnlineSettings?) {
        self.configured = configured
        self.settings = settings
    }

    public var canRequest: Bool { configured && settings?.paused == false }
    public var canResume: Bool { configured && settings?.paused == true }

    public func canRetry(_ document: UUID) -> Bool {
        configured && settings?.allows(document) == true
    }
}

public enum OnlineAccessError: LocalizedError, Equatable {
    case paused, changed, unavailable, purpose
    public var errorDescription: String? {
        switch self {
        case .paused: "Homer’s online tools are paused on this device. You can continue by hand."
        case .changed: "Your move or permission changed. Check the details before requesting another review."
        case .unavailable: "Couldn’t check this device’s online settings. Use the local tools for now."
        case .purpose: "This permission is for a different task. Return to its review first."
        }
    }
}

/// A scope has local, typed references. None of them become part of the
/// service request. A quote can also trigger a registry check for that
/// estimate. A one-time booking review can never trigger quote processing.
public enum OnlinePurpose: Sendable {
    case quote(document: UUID)
    case booking(document: UUID, sha256: String)
    case registration(FederalQuery)
    case inventory(InventoryScan)
    case guidance(PackingAdviceRequest)
    case plan(PackingRequest)
    case carton(BoxPackingSession)
    case walkthrough(room: RoomProjection, measurement: CaptureProjection?, basis: WalkthroughRoom? = nil)
    /// One paper, one check. Needs no move, so it works before a household is set up.
    case moverCheck(MoverCheckRequest)
}

/// Keep the same authority across preparation, auth, retry and reply.
/// Only HouseholdStore issues a permit. There is no public initializer
/// and the value cannot be encoded or saved between tasks.
public struct OnlinePermit: Sendable {
    public let purpose: OnlinePurpose
    private let current: @Sendable (FmcsaLookupInput?) throws -> OnlineStamp
    private let initial: OnlineStamp

    /// Copies passed to the gateway share a lifetime. Closing a review
    /// between a credentials refresh and a retry stops the retry too.
    private final class Lifetime: Sendable {
        let revoked = Mutex(false)
    }
    private let lifetime = Lifetime()
    func cancel() { lifetime.revoked.withLock { $0 = true } }
    private func checkLifetime() throws {
        try Task.checkCancellation()
        if lifetime.revoked.withLock({ $0 }) { throw CancellationError() }
    }

    init(purpose: OnlinePurpose, current: @escaping @Sendable (FmcsaLookupInput?) throws -> OnlineStamp) throws {
        try Task.checkCancellation()
        self.purpose = purpose
        self.current = current
        initial = try current(nil)
    }

    /// Exact pre-flight choices, attached by openWalkthrough after checking
    /// the selected local file and the consent generation. A generic permit
    /// cannot accept a room name, other room’s measurements or extra priors.
    fileprivate var opening: WalkthroughSession?

    public func requireWalkthrough(_ input: WalkthroughStep.Input) throws {
        try check()
        guard case .walkthrough(_, _, let room) = purpose, room != nil, let opening,
            input.roomKind == opening.roomKind, input.roomLabel == opening.roomLabel,
            input.roomPlanSummary == opening.roomPlanSummary,
            Set(input.knownItems.map(\.ref)).count == input.knownItems.count
        else { throw OnlineAccessError.purpose }
        let priors = input.knownItems.filter { $0.status != .proposed }
        guard opening.seededKnownItems.starts(with: priors),
            !input.knownItems.contains(where: { $0.status == .proposed && $0.ref.hasPrefix("prior-") })
        else { throw OnlineAccessError.purpose }
    }

    /// The same box number can be used in two different exercises. The
    /// local review ID and exact plan selected for this pass stay on the
    /// device. A different permit cannot widen the outgoing scope.
    public func requireCarton(_ request: PreparedBoxStep) throws {
        try check()
        guard case .carton(let opening) = purpose,
              opening.canRequest, request.sessionID == opening.id,
              opening.box.number == request.value.boxNumber, opening.room.kind == request.value.roomKind,
              request.value.planned == opening.sentPlan,
              (opening.stepIndex..<BoxPackingSession.limit).contains(request.value.stepIndex),
              request.value.seenRefs.allSatisfy(Set(opening.sentPlan.map(\.ref)).contains)
        else { throw OnlineAccessError.purpose }
    }

    /// Bind both payload and one-shot review. Even a second request for
    /// identical facts needs its own confirmation in that window.
    public func requireGuidance(_ input: PreparedPackingGuidanceInput) throws {
        try check()
        guard case .guidance(let reviewed) = purpose, input.reviewID == reviewed.id,
              input.value == reviewed.value, input.value.item.photo == nil,
              input.value.item.disassemblyNotes == nil else { throw OnlineAccessError.purpose }
    }

    public func requirePacking(_ input: PackingRequest) throws {
        try check()
        guard case .plan(let reviewed) = purpose, input.id == reviewed.id,
              input.value == reviewed.value else { throw OnlineAccessError.purpose }
    }

    /// Exactly the paper, number and practice choice somebody reviewed.
    public func requireMoverCheck(_ input: MoverCheckRequest) throws {
        try check()
        guard case .moverCheck(let reviewed) = purpose, input.id == reviewed.id, input.input == reviewed.input
        else { throw OnlineAccessError.purpose }
    }

    func permits(_ settings: OnlineSettings, household: UUID) -> Bool {
        !settings.paused && settings.householdID == household && settings.revision == initial.revision
    }

    func requireQuote(_ id: UUID, digest: String) throws {
        guard case .quote(let currentID) = purpose, currentID == id, initial.digest == digest else {
            throw OnlineAccessError.changed
        }
    }

    /// Check a stamp already read under the write transaction. Calling
    /// current() here would attempt a nested read on the same queue.
    func requireCurrent(_ stamp: OnlineStamp) throws {
        try checkLifetime()
        guard stamp == initial else { throw OnlineAccessError.changed }
    }

    public func check(lookup: FmcsaLookupInput? = nil) throws {
        try checkLifetime()
        guard initial == (try current(lookup)) else { throw OnlineAccessError.changed }
        try checkLifetime()
    }
}

public struct WalkthroughOpening: Sendable {
    public let basis: WalkthroughRoom
    public let sharing: WalkthroughRoom.Sharing
    public let initial: WalkthroughSession
    public let permit: OnlinePermit
}

extension HouseholdStore {
    @concurrent public func openWalkthrough(
        _ room: WalkthroughRoom, sharing: WalkthroughRoom.Sharing,
        files: CaptureBlobStore
    ) async throws -> WalkthroughOpening {
        let purpose = OnlinePurpose.walkthrough(
            room: room.room, measurement: sharing.measurement ? room.measured : nil,
            basis: room)
        var permission = try authorizeOnline(purpose, householdID: room.room.householdId, moveID: room.moveID)
        let session = try room.start(sharing, files: files)
        try permission.check()
        permission.opening = session
        return .init(basis: room, sharing: sharing, initial: session, permit: permission)
    }
}

struct OnlineStamp: Equatable, Sendable {
    var revision: UUID
    var grant: UUID?
    var digest: String?
}

/// All checks for one handoff read the same SQLite snapshot. Missing
/// settings, a removed source or a failed query must block the handoff.
struct OnlineState {
    let paused: Bool
    let revision: UUID

    static func fetch(_ db: Database) throws -> Self {
        guard let row = try Row.fetchOne(db, sql: "SELECT paused, revision FROM onlineTools WHERE singleton = 1"),
            let flag: Int = row["paused"], flag == 0 || flag == 1,
            let text: String = row["revision"], let revision = UUID(uuidString: text)
        else { throw OnlineAccessError.unavailable }
        return Self(paused: flag == 1, revision: revision)
    }

    static func liveDocument(_ id: UUID, _ household: UUID, _ db: Database) throws -> DocumentRow? {
        guard try HouseholdRow.fetchOne(db)?.toProjection()?.id == household,
            let document = try DocumentRow.fetchOne(db, key: id.uuidString),
            document.householdId == household.uuidString,
            try MoveRow.fetchOne(db, key: document.moveId)?.householdId == household.uuidString
        else { return nil }
        return document
    }

    static func grant(_ id: UUID, _ household: UUID, _ db: Database) throws -> UUID? {
        let value = try String.fetchOne(
            db,
            sql: """
                SELECT grantId FROM documentNetworkPermission
                WHERE documentId = ? AND householdId = ? AND notice = ?
                """, arguments: [id.uuidString, household.uuidString, OnlineDisclosure.documentNotice])
        return value.flatMap(UUID.init(uuidString:))
    }

    static func check(
        _ purpose: OnlinePurpose, household: UUID, move: UUID, lookup: FmcsaLookupInput?, db: Database,
        load: () throws -> MoveBoard?
    ) throws -> OnlineStamp {
        let state = try fetch(db)
        guard !state.paused else { throw OnlineAccessError.paused }
        guard try HouseholdRow.fetchOne(db)?.toProjection()?.id == household,
            try WipedHouseholdRow.fetchOne(db, key: household.uuidString) == nil,
            let row = try MoveRow.fetchOne(db, key: move.uuidString),
            row.householdId == household.uuidString
        else { throw OnlineAccessError.changed }
        var stamp = OnlineStamp(revision: state.revision)
        switch purpose {
        case .moverCheck: throw OnlineAccessError.purpose  // authorizeMoverCheck is the only way in
        case .quote(let id), .booking(let id, _):
            guard let document = try DocumentRow.fetchOne(db, key: id.uuidString),
                document.householdId == row.householdId, document.moveId == row.id
            else { throw OnlineAccessError.changed }
            stamp.digest = document.sha256
            if case .booking(_, let expected) = purpose {
                guard expected == document.sha256 else { throw OnlineAccessError.changed }
            } else {
                guard let id = try grant(id, household, db) else { throw OnlineAccessError.changed }
                stamp.grant = id
                // A quote may trigger only its own verified interstate
                // identifier. A changed route or a second device's
                // completed lookup stops the pending request.
                if let lookup {
                    guard let current = document.toProjection(), let extraction = current.quoteExtraction,
                        QuoteAnalysisWiring.fmcsaLookupInput(
                            quote: extraction, alreadyVerified: current.vendorRegistration != nil) == lookup,
                        try load()?.route == .interstate
                    else { throw OnlineAccessError.changed }
                }
            }
        case .registration(let query):
            guard let board = try load(), query.snapshot.matches(board), board.route == .interstate
            else { throw OnlineAccessError.changed }
        case .inventory(let scan):
            guard scan.review.moveID == move, scan.review.room.householdId == household
            else { throw OnlineAccessError.changed }
            try scan.check(db: db)
        case .guidance(let request):
            guard request.householdID == household, request.moveID == move, let board = try load(),
                try EventRow.fetchOne(db, key: DeterministicID.derive(from: request.id, index: 0).uuidString) == nil
            else { throw OnlineAccessError.changed }
            try request.validate(against: board)
        case .plan(let plan):
            guard plan.householdID == household, plan.moveID == move, let board = try load(),
                try EventRow.fetchOne(db, key: DeterministicID.derive(from: plan.id, index: 0).uuidString) == nil
            else { throw OnlineAccessError.changed }
            try plan.validate(against: board)
        case .carton(let session):
            guard session.canRequest, let board = try load() else { throw OnlineAccessError.changed }
            try session.validate(board)
        case .walkthrough(let room, let measurement, let basis):
            if let basis {
                guard basis.moveID == move, basis.room == room, measurement == nil || measurement == basis.measured,
                    (try? basis.check(db)) != nil
                else { throw OnlineAccessError.changed }
            }
            guard room.householdId == household, room.homeId.uuidString == row.originHomeId,
                try RoomRow.fetchOne(db, key: room.id.uuidString)?.toProjection() == room
            else { throw OnlineAccessError.changed }
            if let measurement {
                guard measurement.householdId == household, measurement.roomId == room.id,
                    measurement.homeId == room.homeId, measurement.moveId == nil || measurement.moveId == move,
                    try CaptureRow.fetchOne(db, key: measurement.id.uuidString)?.toProjection() == measurement
                else { throw OnlineAccessError.changed }
            }
        }
        return stamp
    }
}
