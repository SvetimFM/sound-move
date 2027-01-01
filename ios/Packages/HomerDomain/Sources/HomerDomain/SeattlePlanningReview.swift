import Foundation
import HomerContracts

extension SeattlePlanning {
    /// The move and v2 worksheets have already passed their checks. Share the
    /// identity table with them so a business, booking or sticker cannot use
    /// the identity of a payment, a box, another version or itself.
    func check(_ book: SeattleBook, sheets: SeattleWorksheets, personal: Set<UUID>,
               add: (UUID, Date) throws -> Void,
               order: (CalendarDate?, CalendarDate?) throws -> Void) throws {
        let loose = Set(book.items.filter { $0.type == .item }.map(\.id))
        let moving = Set(book.items.filter { $0.disposition == .move }.map(\.id))
        let quotes = Set(book.offers.map(\.id))
        let earlier = Set(book.offers.compactMap(\.baselineId) + sheets.reservations.compactMap(\.supersedesId))
        let rentals = Set(sheets.reservations.map(\.id))

        for row in costs {
            try add(row.id, row.occurredAt)
            let sheet = row.sheet
            let linked = Set(sheet.reservationIds + [sheet.offerId].compactMap { $0 })
            guard sheet.offerId.map(quotes.contains) ?? true, Set(sheet.reservationIds).isSubset(of: rentals),
                  earlier.isDisjoint(with: linked) || row.changed.contains(.sources)
            else { throw SeattleFileError.reference }
            do {
                let items = try sheet.validatePlan()
                _ = try CostCalculation.total(items)
            } catch { throw SeattleFileError.value }
        }

        var amounts = [UUID: Int]()
        for group in groups {
            guard loose.contains(group.itemId), amounts[group.itemId] == nil else { throw SeattleFileError.reference }
            amounts[group.itemId] = group.quantity
        }
        var seen = Set<UUID>(), codes = Set<String>()
        for row in stickers {
            try add(row.id, row.occurredAt)
            guard moving.contains(row.subjectId), seen.insert(row.subjectId).inserted,
                  row.codes.count <= amounts[row.subjectId, default: 1] else { throw SeattleFileError.reference }
            for code in row.codes {
                guard (try? MoverSticker.read(code)) == code, codes.insert(code).inserted
                else { throw SeattleFileError.value }
            }
        }
        var counted = [UUID: SeattleCount]()
        for row in counts {
            guard counted[row.conditionId] == nil else { throw SeattleFileError.reference }
            counted[row.conditionId] = row
        }
        var arrived = personal
        for observation in book.conditions {
            let subject = observation.subjectId
            let count = counted.removeValue(forKey: observation.id)
            if let qty = amounts[subject], observation.status != .withheld {
                guard let count, count.tally.expected == qty else { throw SeattleFileError.reference }
                let tally = count.tally
                guard (try? tally.check(delivery: count.point == .delivery)) != nil,
                      count.status == observation.status else { throw SeattleFileError.value }
                if count.point == .delivery && tally.present == qty { arrived.insert(subject) }
            } else {
                guard count == nil else { throw SeattleFileError.reference }
                if observation.status == .received || observation.status == .damaged { arrived.insert(subject) }
            }
        }
        guard counted.isEmpty && sheets.placements.allSatisfy({ arrived.contains($0.itemId) })
        else { throw SeattleFileError.reference }

        var businesses = Set<UUID>(), associated = Set<UUID>()
        for lead in leads {
            try add(lead.id, lead.occurredAt)
            guard (try? BusinessFields(lead.profile).profile()) == lead.profile,
                  lead.profile.role != .labor || lead.offerIds.isEmpty else { throw SeattleFileError.value }
            for id in lead.offerIds {
                guard quotes.contains(id), associated.insert(id).inserted else { throw SeattleFileError.reference }
            }
            businesses.insert(lead.id)
        }
        for note in contacts {
            try add(note.id, note.occurredAt)
            guard businesses.contains(note.leadId) else { throw SeattleFileError.reference }
            guard (note.kind == .survey) == (note.surveyOn != nil),
                  ![.declined, .unavailable].contains(note.kind) || note.followUpOn == nil else { throw SeattleFileError.value }
            try order(note.surveyOn, note.followUpOn)
        }
    }
}

extension SeattleCount {
    var status: SeattleObservationStatus {
        if point == .pickup { return tally.present == tally.expected ? .loaded : .unchecked }
        if tally.missing > 0 { return .missing }
        if tally.damaged > 0 { return .damaged }
        return tally.present == tally.expected ? .received : .unchecked
    }

    var summary: String { point == .pickup ? tally.loadingLabel : tally.arrivalLabel }
}

extension InventoryLine {
    // The portable file permits up to 500 identical pieces. Decline a
    // category guess that would exceed the native reviewed range. Zero here
    // is an explicit unsized line. Never clip it to a misleading maximum.
    var importedVolume: VolumeRange {
        if volume.highCuFt <= 2_000 { return volume }
        return .init(lowCuFt: 0, highCuFt: 0, confidence: nil, method: "unmeasured_group")
    }

    var importedWeight: WeightRange {
        if weight.highLb <= 5_000 { return weight }
        return .init(lowLb: 0, highLb: 0, confidence: nil, method: "unmeasured_group")
    }
}

extension MoveCostContext {
    /// A portable file has no authenticated snapshot of the native inventory.
    /// Keep its entered rates, withhold any price comparison and ask for a new
    /// review. Locally revised versions carry real context digests.
    static var unreviewedCopy: Self {
        let none = String(repeating: "0", count: 64)
        return .init(trip: none, load: none, sources: none)
    }
}
