import CryptoKit
import Foundation
import HomerContracts

/// Fingerprint only what can affect a comparison. Never include a payment,
/// claim, contact, camera frame, live location or post-move possession.
struct CostContext: Sendable {
    private let trip: String
    private let load: String
    private let refs: [UUID: [String]]
    private let move: UUID

    private static func mark(_ fields: [String]) -> String {
        var hash = SHA256()
        // Length prefix to keep separators and Unicode in user text unambiguous.
        for field in fields {
            hash.update(data: Data("\(field.utf8.count):".utf8))
            hash.update(data: Data(field.utf8))
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func endpoint(_ home: HomeProjection?) -> [String] {
        guard let home else { return ["-"] }
        let a = home.address
        return [home.id.uuidString, a.line1, a.line2 ?? "", a.city, a.region, a.postalCode, a.country]
    }

    // A postal review follows the effective dates and places independently
    // of the selected carrier, packing method or unrelated appointments.
    static func mailKey(_ board: MoveBoard, revisions: Set<UUID>) -> String {
        var fields = ["mail/1", siteKey(board), board.routeRevision.window?.uuidString ?? "-"]
        for window in [board.pickup, board.delivery] {
            if let window {
                fields += [window.earliestOn.description, window.latestOn.description, window.flexibility.rawValue]
            } else { fields.append("-") }
        }
        fields += revisions.map(\.uuidString).sorted()
        return mark(fields)
    }

    static func mailChange(context: String, stage: UUID?, versions: [UUID], manual: Bool) -> String {
        let fields = ["mail-edit/1", context, stage?.uuidString ?? "-", manual ? "whole" : "steps"]
        return String(mark(fields + versions.map(\.uuidString).sorted()).prefix(32))
    }

    static func overnightKey(_ board: MoveBoard, revisions: Set<UUID>) -> String {
        var fields = ["essentials/1", siteKey(board), board.routeRevision.window?.uuidString ?? "-",
                      board.plan?.method.rawValue ?? "-", board.plan?.offerId?.uuidString ?? "-"]
        let selected = board.selected?.value.terms
        for window in [board.pickup, board.delivery, selected?.pickup, selected?.delivery] {
            if let window {
                fields.append(contentsOf: [window.earliestOn.description, window.latestOn.description,
                    window.flexibility.rawValue])
            } else { fields.append("-") }
        }
        fields.append(contentsOf: revisions.map(\.uuidString).sorted())
        return String(mark(fields).prefix(32))
    }

    static func siteKey(_ board: MoveBoard) -> String {
        let base = siteKey(household: board.move.householdId, move: board.move.id,
                           origin: board.origin, destination: board.destination)
        let edits = board.routeRevision
        guard edits.origin != nil || edits.destination != nil else { return base }
        return mark(["sites/2", base, edits.origin?.uuidString ?? "-", edits.destination?.uuidString ?? "-"])
    }

    static func siteKey(household: UUID, move: UUID, origin: HomeProjection?, destination: HomeProjection?) -> String {
        mark(["sites/1", household.uuidString, move.uuidString] + endpoint(origin) + endpoint(destination))
    }

    /// A curb check is meaningful at just one home for one plan. Include
    /// the version of each relevant date, without exposing the address.
    static func streetKey(_ board: MoveBoard, home: HomeProjection?, side: StreetStop.Side,
                          windows: [DateWindow?], references: [UUID], container: Bool) -> String {
        var fields = ["street/1", board.move.householdId.uuidString, board.move.id.uuidString,
                      side.rawValue, board.plan?.method.rawValue ?? "-", container ? "yes" : "no"]
        fields += endpoint(home)
        for window in windows {
            fields += [window?.earliestOn.description ?? "-", window?.latestOn.description ?? "-"]
        }
        fields += references.map(\.uuidString).sorted()
        return String(mark(fields).prefix(32))
    }

    /// Keep one household's check at the right home and day. The raw
    /// address is local to this comparison and never put into a task key.
    static func utilityKey(_ board: MoveBoard, home: UtilityHome, window: DateWindow?,
                           service: CalendarDate?, references: [UUID]) -> String {
        var fields = ["services/1", board.move.householdId.uuidString, board.move.id.uuidString, home.rawValue,
                      window?.earliestOn.description ?? "-", window?.latestOn.description ?? "-", service?.description ?? "-"]
        fields += endpoint(home == .old ? board.origin : board.destination)
        fields += references.map(\.uuidString).sorted()
        return String(mark(fields).prefix(32))
    }

    /// Attach task completions to the same date revisions on import and
    /// after replay. An unrelated reservation doesn't answer these checks.
    static func methodKey(source: UUID, sites: String, entries: [EventEnvelope], window: UUID? = nil) -> String {
        let dates = Set(entries.compactMap { entry -> UUID? in
            guard case .moveBookingRecorded(let date) = entry.event,
                  date.kind == .pickup || date.kind == .delivery else { return nil }
            return entry.streamId
        })
        let decisions = entries.compactMap { entry -> UUID? in
            guard case .moveBookingChosen(let chosen) = entry.event, dates.contains(chosen.keepId)
            else { return nil }
            return entry.streamId
        }
        let revisions = dates.union(decisions).union([window].compactMap { $0 }).map(\.uuidString).sorted()
        return "\(source.uuidString)-\(mark(revisions).prefix(16))-\(sites.prefix(12))"
    }

    init(_ board: MoveBoard) {
        let moveID = board.move.id
        move = moveID
        let prefix = ["cost/1", board.move.householdId.uuidString, moveID.uuidString]
        func window(_ w: DateWindow?) -> [String] {
            guard let w else { return ["-"] }
            return [w.earliestOn.description, w.latestOn.description, w.flexibility.rawValue]
        }
        var route = prefix + Self.endpoint(board.origin) + Self.endpoint(board.destination)
        let edits = board.routeRevision
        route += [edits.origin, edits.destination, edits.window].compactMap { $0?.uuidString }
        route += window(board.move.dateWindow) + window(board.pickup) + window(board.delivery)
        route += [board.requirements?.id.uuidString ?? "-", board.plan?.packing.rawValue ?? "-"]
        // A utility handoff is independent of the truck's itinerary.
        route += board.bookings.filter { $0.value.kind.utilityHome == nil }.map(\.id.uuidString).sorted()
        route += board.competingDates.filter { $0.kind.utilityHome == nil }.flatMap(\.ids).map(\.uuidString).sorted()
        // Extend the existing fingerprint only when these answers exist.
        // A spending target and personal priority never alter a quote.
        if let hired = board.plan?.preferences?.hiredLoading { route += ["loading", String(hired)] }
        if let firm = board.plan?.preferences?.firmDays { route += ["days", String(firm)] }
        trip = Self.mark(route)

        var fields = prefix
        for item in board.moving.sorted(by: { $0.id.uuidString < $1.id.uuidString }) {
            // A positive confirmation leaves the effective load unchanged.
            // CostSubtotal checks the unresolved count on every read.
            fields += [item.id.uuidString, item.roomId.uuidString, item.label, item.category.rawValue,
                       ItemDisposition.move.rawValue, String(item.quantity), String(item.rangeQuantity)]
            fields += [String(item.quantityIsEstimate), String(item.fragile), String(item.highValue)]
            fields += [String(item.volumeRange.lowCuFt), String(item.volumeRange.highCuFt),
                       String(item.weightRange.lowLb), String(item.weightRange.highLb)]
            if let side = item.dimensionRange { fields += [String(side.lowIn), String(side.highIn)] }
        }
        for box in board.boxes.sorted(by: { $0.id.uuidString < $1.id.uuidString }) {
            fields += [box.id.uuidString, box.roomId.uuidString, String(box.fragile), box.contentsSummary ?? ""]
            fields.append(box.itemIds.map(\.uuidString).sorted().joined(separator: ","))
        }
        load = Self.mark(fields)

        // A price belongs to one immutable stream. Mark the selected version,
        // the scope used to price it and any alternate leaves of its lineage.
        var related: [UUID: [String]] = [:]
        let offerFamilies = Dictionary(uniqueKeysWithValues: board.latestCostOffers.map {
            ($0.id, board.costOfferFamily($0))
        })
        for (id, path) in offerFamilies {
            var stamp = ["offer", id.uuidString, board.scopes[id]?.id.uuidString ?? "-",
                         board.measurements[id]?.id.uuidString ?? "-"]
            stamp += path.map(\.uuidString).sorted()
            stamp += offerFamilies.compactMap { key, ids in ids.isDisjoint(with: path) ? nil : key.uuidString }.sorted()
            related[id] = stamp
        }
        let families = board.reservations.map { ($0.id, board.costReservationFamily($0)) }
        for (id, family) in families {
            let versions = families.compactMap { candidate, ids in ids.isDisjoint(with: family) ? nil : candidate.uuidString }
            related[id] = ["reservation", id.uuidString] + family.map(\.uuidString).sorted() + versions.sorted()
        }
        refs = related
    }

    func review(_ sheet: MoveCostSheet) -> MoveCostContext {
        var fields = ["references/1", move.uuidString]
        if let offer = sheet.offerId { fields += refs[offer] ?? ["missing-offer", offer.uuidString] }
        for id in sheet.reservationIds.sorted(by: { $0.uuidString < $1.uuidString }) {
            fields += refs[id] ?? ["missing-booking", id.uuidString]
        }
        return .init(trip: trip, load: load, sources: Self.mark(fields))
    }
}

public extension MoveCostContext {
    func differences(_ current: Self) -> [String] {
        if self == .unreviewedCopy { return ["Recheck this imported option against the move and your original prices."] }
        var result = [String]()
        if trip != current.trip { result.append("The route, dates, access or packing plan changed.") }
        if load != current.load { result.append("The inventory or cartons changed.") }
        if sources != current.sources { result.append("Review revised or removed prices, quantities and service terms.") }
        return result
    }
}

public extension MoveBoard {
    var latestCostOffers: [Offer] {
        let earlier = Set(offers.compactMap(\.value.baselineId))
        return offers.filter { !earlier.contains($0.id) }
    }

    internal func costOfferFamily(_ row: Offer) -> Set<UUID> {
        let ids = offerAncestors(row)
        return ids.union(offers.filter { ids.contains($0.id) }.compactMap(\.value.baselineId))
    }

    internal func costReservationFamily(_ row: Reservation) -> Set<UUID> {
        // Include the direct reference of an erased ancestor so two
        // disconnected revisions cannot both contribute a price.
        Set(([row] + earlierReservations(row)).flatMap { [$0.id, $0.value.supersedesId].compactMap { $0 } })
    }

    internal func checkCostSources(_ sheet: MoveCostSheet) throws {
        if let id = sheet.offerId, !latestCostOffers.contains(where: { $0.id == id }) { throw CostError.earlier }
        var seen = Set<UUID>()
        for id in sheet.reservationIds {
            guard let reservation = reservations.first(where: { $0.id == id }) else { throw CostError.earlier }
            let family = costReservationFamily(reservation)
            guard seen.isDisjoint(with: family) else { throw CostError.duplicated }
            seen.formUnion(family)
        }
    }
}
