import Foundation
import HomerContracts

public enum SeattleFileError: LocalizedError, Equatable {
    case size, format, demo, value, reference, sensitive, account, incomplete
    public var errorDescription: String? {
        switch self {
        case .size: "Choose a Seattle guide JSON copy no larger than 3 MB."
        case .format: "Open a complete JSON copy saved by Homer Seattle. HTML and calendar files aren’t move records."
        case .demo: "This is a fictional example. Exit the example in the guide and save a copy of your own move."
        case .value: "Check names, dates, amounts and numbered pieces in the guide and save a new copy."
        case .reference: "Two records share an ID or a link no longer points to the right kind of record. Save a fresh copy from the guide."
        case .sensitive: "Check cities, business details and room notes for addresses or contact details. Remove hidden characters and access codes."
        case .incomplete: "Some records could not be saved. The import was canceled. Reopen the copy and review it again."
        case .account: "Your active household changed. Close the preview and choose the file again."
        }
    }
}

/// A decoded, bounded suggestion. A file has no rights to household IDs, history order,
/// server timestamps, deletion, media, provider calls or previously granted permissions.
public struct SeattleFile: Sendable {
    public static let limit = 3 * 1024 * 1024
    public let book: SeattleBook
    public let worksheets: SeattleWorksheets?
    public let planning: SeattlePlanning?
    public let choices: SeattleChoices?
    public let deliveryReports: SeattleDeliveryReports?
    public let shifts: [SeattleShift]
    public let walks: [SeattleRental]
    public let separate: [SeattleSeparate]
    public let mail: [MailReviewStep]
    public var version: String {
        if !mail.isEmpty { return "10" }
        if !separate.isEmpty { return "9" }
        if !walks.isEmpty { return "8" }
        if book.hasUtilityPlan { return "7" }
        if !shifts.isEmpty { return "6" }
        if deliveryReports != nil { return "5" }
        return choices != nil ? "4" : planning != nil ? "3" : worksheets == nil ? "1" : "2"
    }
    public let origin: Address
    public let destination: Address

    public init(data: Data) throws {
        guard !data.isEmpty, data.count <= Self.limit else { throw SeattleFileError.size }
        let parsed: SeattleBook
        let extra: SeattleWorksheets?
        var plans: SeattlePlanning?
        var answers: SeattleChoices?
        var reports: SeattleDeliveryReports?
        var logs = [SeattleShift]()
        var rooms = [SeattleRental]()
        var personal = [SeattleSeparate]()
        var mailSteps = [MailReviewStep]()
        var utilities = false
        do {
            try Self.checkKeys(data)
            guard let supplied = try JSONSerialization.jsonObject(with: data) as? NSDictionary else {
                throw SeattleFileError.format
            }
            let normalized: Data
            switch supplied["format"] as? String {
            case "homer.seattle/1":
                parsed = try HomerJSON.decoder.decode(SeattleBook.self, from: data)
                try parsed.validate()
                extra = nil
                normalized = try HomerJSON.encoder.encode(parsed)
            case "homer.seattle/2":
                let guide = try HomerJSON.decoder.decode(SeattleGuide.self, from: data)
                try guide.validate()
                parsed = guide.move
                extra = guide.worksheets
                normalized = try HomerJSON.encoder.encode(guide)
            case "homer.seattle/3":
                let guide = try HomerJSON.decoder.decode(SeattlePlanner.self, from: data)
                try guide.validate()
                parsed = guide.move
                extra = guide.worksheets
                plans = guide.planning
                normalized = try HomerJSON.encoder.encode(guide)
            case "homer.seattle/4":
                let guide = try HomerJSON.decoder.decode(SeattleDecisionFile.self, from: data)
                try guide.validate()
                parsed = guide.move
                extra = guide.worksheets
                plans = guide.planning
                answers = guide.choices
                normalized = try HomerJSON.encoder.encode(guide)
            case "homer.seattle/5":
                let guide = try HomerJSON.decoder.decode(SeattleReleaseFile.self, from: data)
                try guide.validate()
                guard guide.planning == nil || guide.worksheets != nil,
                      guide.choices == nil || guide.planning != nil else { throw SeattleFileError.format }
                parsed = guide.move
                extra = guide.worksheets
                plans = guide.planning
                answers = guide.choices
                reports = .init(reports: guide.reports, contacts: guide.contacts, outcomes: guide.outcomes)
                normalized = try HomerJSON.encoder.encode(guide)
            case "homer.seattle/6":
                let guide = try HomerJSON.decoder.decode(SeattleShiftFile.self, from: data)
                try guide.validate()
                guard guide.planning == nil || guide.worksheets != nil,
                      guide.choices == nil || guide.planning != nil else { throw SeattleFileError.format }
                parsed = guide.move
                extra = guide.worksheets
                plans = guide.planning
                answers = guide.choices
                reports = guide.deliveryReports
                logs = guide.shifts
                normalized = try HomerJSON.encoder.encode(guide)
            case "homer.seattle/7":
                let guide = try HomerJSON.decoder.decode(SeattleServiceFile.self, from: data)
                try guide.validate()
                guard guide.planning == nil || guide.worksheets != nil,
                      guide.choices == nil || guide.planning != nil else { throw SeattleFileError.format }
                parsed = guide.move
                extra = guide.worksheets
                plans = guide.planning
                answers = guide.choices
                reports = guide.deliveryReports
                logs = guide.shifts
                utilities = true
                normalized = try HomerJSON.encoder.encode(guide)
            case "homer.seattle/8":
                let guide = try HomerJSON.decoder.decode(SeattleRentalFile.self, from: data)
                try guide.validate()
                guard guide.planning == nil || guide.worksheets != nil,
                      guide.choices == nil || guide.planning != nil else { throw SeattleFileError.format }
                parsed = guide.move
                extra = guide.worksheets
                plans = guide.planning
                answers = guide.choices
                reports = guide.deliveryReports
                logs = guide.shifts
                rooms = guide.walks
                utilities = parsed.hasUtilityPlan
                normalized = try HomerJSON.encoder.encode(guide)
            case "homer.seattle/10":
                let guide = try HomerJSON.decoder.decode(SeattleMailFile.self, from: data)
                try guide.validate()
                guard guide.planning == nil || guide.worksheets != nil,
                      guide.choices == nil || guide.planning != nil,
                      guide.mail == MailReminder.ordered(guide.mail),
                      guide.move.done.contains(MailReminder.task) == (guide.mail == MailReminder.all)
                else { throw SeattleFileError.format }
                parsed = guide.move
                extra = guide.worksheets
                plans = guide.planning
                answers = guide.choices
                reports = guide.deliveryReports
                logs = guide.shifts
                rooms = guide.walks
                personal = guide.separate
                mailSteps = guide.mail
                utilities = parsed.hasUtilityPlan
                normalized = try HomerJSON.encoder.encode(guide)
            case "homer.seattle/9":
                let guide = try HomerJSON.decoder.decode(SeattleSeparateFile.self, from: data)
                try guide.validate()
                guard guide.planning == nil || guide.worksheets != nil,
                      guide.choices == nil || guide.planning != nil else { throw SeattleFileError.format }
                parsed = guide.move
                extra = guide.worksheets
                plans = guide.planning
                answers = guide.choices
                reports = guide.deliveryReports
                logs = guide.shifts
                rooms = guide.walks
                personal = guide.separate
                utilities = parsed.hasUtilityPlan
                normalized = try HomerJSON.encoder.encode(guide)
            default: throw SeattleFileError.format
            }
            // Codable normally ignores extra properties and treats missing nullable fields
            // as nil. Only the exact fields and representations emitted by the guide qualify.
            guard let expected = try JSONSerialization.jsonObject(with: normalized) as? NSDictionary,
                  expected.isEqual(supplied) else { throw SeattleFileError.format }
        } catch {
            throw SeattleFileError.format
        }
        guard parsed.format == "homer.seattle/1", parsed.hasUtilityPlan == utilities else { throw SeattleFileError.format }
        guard !parsed.demo else { throw SeattleFileError.demo }
        try parsed.checkFile(extra, planning: plans, choices: answers, reports: reports,
                             shifts: logs, walks: rooms, separate: personal)
        mail = mailSteps
        separate = personal
        walks = rooms
        shifts = logs
        deliveryReports = reports
        choices = answers
        planning = plans
        book = parsed
        worksheets = extra
        let p = parsed.profile
        origin = try Self.address(city: p.fromCity, state: p.fromState)
        destination = try Self.address(city: p.toCity, state: p.toState)
    }

    /// The JSON decoders used in browsers and Swift may choose different fields when
    /// there are duplicate names. Check names and depth before decoding, then leave
    /// full grammar, types and references to Foundation and the generated contracts.
    static func checkKeys(_ data: Data) throws {
        let bytes = Array(data)
        var levels = [Set<String>]()
        var i = 0
        var last: UInt8 = 0
        func space(_ c: UInt8) -> Bool { c == 32 || c == 9 || c == 10 || c == 13 }
        while i < bytes.count {
            let c = bytes[i]
            if space(c) { i += 1; continue }
            guard c != 0 else { throw SeattleFileError.format }
            switch c {
            case 91, 123:
                guard levels.count < 32 else { throw SeattleFileError.format }
                levels.append([])
            case 93, 125:
                guard !levels.isEmpty, last != 44 else { throw SeattleFileError.format }
                levels.removeLast()
            case 34:
                let start = i
                var escapes = false
                i += 1
                while i < bytes.count && bytes[i] != 34 {
                    if bytes[i] == 92 { escapes = true; i += 1 }
                    i += 1
                }
                guard i < bytes.count else { throw SeattleFileError.format }
                var j = i + 1
                while j < bytes.count && space(bytes[j]) { j += 1 }
                if j < bytes.count && bytes[j] == 58 {
                    guard !levels.isEmpty, i - start <= 256 else { throw SeattleFileError.format }
                    let name = escapes
                        ? try JSONDecoder().decode(String.self, from: Data(bytes[start...i]))
                        : String(decoding: bytes[(start + 1)..<i], as: UTF8.self)
                    let level = levels.count - 1
                    guard levels[level].insert(name).inserted else { throw SeattleFileError.format }
                }
            default: break
            }
            last = c
            i += 1
        }
        guard levels.isEmpty else { throw SeattleFileError.format }
    }

    private static func address(city: String, state: String) throws -> Address {
        if !city.isEmpty { try fileText(city, limit: 80) }
        guard city.isEmpty || MoveTextPrivacy.city(city) else { throw SeattleFileError.sensitive }
        // ZZ (user-assigned unknown region) keeps international or undecided routes open.
        let address = Address(line1: "", line2: nil, city: city, region: state, postalCode: "",
                              country: state.isEmpty ? "ZZ" : "US", latitude: nil, longitude: nil)
        if !state.isEmpty {
            guard state == state.uppercased(), MoveRoute(from: address, to: address) != .unknown else {
                throw SeattleFileError.value
            }
        }
        return address
    }

    public var route: MoveRoute { .init(from: origin, to: destination) }
    public var selected: SeattleOffer? { book.offers.first { $0.id == book.selected } }
    public var moving: [SeattlePiece] { book.items.filter { $0.disposition == .move } }
    public var movingUnits: Int { moving.reduce(0) { $0 + quantity($1.id) } }
    public var totalUnits: Int { book.items.reduce(0) { $0 + quantity($1.id) } }
    public func quantity(_ piece: UUID) -> Int { planning?.groups.first { $0.itemId == piece }?.quantity ?? 1 }
    public var rooms: [String] {
        var seen = Set<String>()
        return book.items.compactMap { seen.insert($0.room).inserted ? $0.room : nil }
    }
    public var requestedCents: Int {
        book.entries.filter { $0.kind == .extraRequested }.reduce(0) { $0 + $1.amount.amountCents }
    }
    public var paidCents: Int {
        book.entries.reduce(0) { total, row in
            switch row.kind {
            case .payment: total + row.amount.amountCents
            case .refund: total - row.amount.amountCents
            default: total
            }
        }
    }
}

public extension SeattlePiece {
    var tag: String {
        (type == .box ? "Box " : "Item ") + String(format: "%02d", number)
    }

    /// Boxes that aren't moving have no truck or QR identity. Keep them in the
    /// inventory with their disposition so planning and delivery won't include them.
    var isMovingBox: Bool { type == .box && disposition == .move }

    var inventoryLine: InventoryLine? {
        guard !isMovingBox else { return nil }
        return InventoryLine(tag + " · " + label, size: type == .box ? .carton : .suggested(label), fragile: fragile)
    }
}

private func fileText(_ values: String?..., limit: Int) throws {
    for text in values.compactMap({ $0 }) {
        guard !text.isEmpty, text.trimmingCharacters(in: .whitespacesAndNewlines) == text,
              text.unicodeScalars.count <= limit else { throw SeattleFileError.value }
        for scalar in text.unicodeScalars {
            if (scalar.properties.generalCategory == .control && scalar.value != 10) ||
                (0x202a...0x202e).contains(scalar.value) || (0x2066...0x2069).contains(scalar.value) {
                throw SeattleFileError.sensitive
            }
        }
        let normalized = text.precomposedStringWithCompatibilityMapping
        guard ClassERedaction.redactClassE(normalized) == normalized else { throw SeattleFileError.sensitive }
    }
}

extension SeattleBook {
    var hasUtilityPlan: Bool {
        done.contains { $0 == "services-old" || $0 == "services-new" }
            || bookings.contains { $0.kind == .servicesOld || $0.kind == .servicesNew }
    }

}

private extension SeattleBook {
    func checkFile(_ worksheets: SeattleWorksheets?, planning: SeattlePlanning?, choices: SeattleChoices?,
                   reports: SeattleDeliveryReports?, shifts: [SeattleShift], walks: [SeattleRental],
                   separate: [SeattleSeparate]) throws {
        let p = profile
        func order(_ start: CalendarDate?, _ end: CalendarDate?) throws {
            for date in [start, end].compactMap({ $0 }) where !(1900...2199).contains(date.year) {
                throw SeattleFileError.value
            }
            if let start, let end, CalendarDateMath.daysBetween(start,end) < 0 { throw SeattleFileError.value }
        }
        func usd(_ money: Money?) throws {
            if let money, !MoveMoney.isValid(money) { throw SeattleFileError.value }
        }
        try order(p.pickupOn,p.deliveryOn)

        var ids = Set<UUID>()
        func add(_ id: UUID, _ date: Date) throws {
            let raw = id.uuid
            guard raw.6 >> 4 == 4, raw.8 >> 6 == 2, ids.insert(id).inserted else { throw SeattleFileError.reference }
            guard (1900...2199).contains(CalendarDate.civil(date, zone: .gmt).year) else { throw SeattleFileError.value }
        }
        var quotes = [UUID: SeattleOffer]()
        func usable(_ id: UUID?) throws {
            guard let id else { return }
            guard let row = quotes[id], row.kind != .proposed else { throw SeattleFileError.reference }
        }
        for row in offers {
            try add(row.id, row.occurredAt)
            if let earlier = row.baselineId, quotes[earlier] == nil { throw SeattleFileError.reference }
            let t = row.terms
            try fileText(t.vendor, t.carrier, limit: 160)
            try fileText(t.identifier, limit: 64)
            guard MoveTextPrivacy.publicField(t.vendor), MoveTextPrivacy.publicField(t.carrier),
                  MoveTextPrivacy.publicField(t.identifier, registration: true) else { throw SeattleFileError.sensitive }
            try fileText(t.terms, limit: 600)
            try usd(t.total)
            try usd(t.deposit)
            for window in [t.pickup,t.delivery].compactMap({ $0 }) {
                guard window.flexibility == .unknown else { throw SeattleFileError.value }
                try order(window.earliestOn,window.latestOn)
            }
            try order(t.pickup?.earliestOn,t.delivery?.latestOn)
            try order(t.cancellationOn,nil)
            quotes[row.id] = row
        }
        try usable(selected)
        guard selected == nil || p.method == .professional else { throw SeattleFileError.reference }
        for row in checks {
            try add(row.id, row.occurredAt)
            guard let t = quotes[row.offerId]?.terms, row.subject == .company || t.carrier != nil else {
                throw SeattleFileError.reference
            }
            try fileText(row.registeredName, limit: 160)
            try fileText(row.registration, limit: 64)
            guard MoveTextPrivacy.publicField(row.registeredName),
                  MoveTextPrivacy.publicField(row.registration, registration: true) else { throw SeattleFileError.sensitive }
            if row.result == .matched {
                let subject = MoverCheckRecordedSubject(rawValue: row.subject.rawValue)
                guard t.acceptsHistoricalNote(name: row.registeredName, number: row.registration, subject: subject)
                else { throw SeattleFileError.reference }
            }
        }
        var current = [UUID: SeattleBookingKind]()
        for row in bookings {
            try add(row.id, row.occurredAt)
            try order(row.startOn,row.endOn)
            try fileText(row.label, limit: 120)
            if let old = row.supersedesId, current.removeValue(forKey: old) != row.kind { throw SeattleFileError.reference }
            let kind = MoveBookingRecordedKind(rawValue: row.kind.rawValue)
            if kind.utilityHome != nil {
                guard !current.values.contains(row.kind), row.label == kind.label, row.startOn == row.endOn,
                      CalendarDateMath.isReal(row.startOn) else { throw SeattleFileError.value }
            }
            current[row.id] = row.kind
        }
        var allowed = allowedTaskKeys()
        for row in bookings where current[row.id] == nil &&
            MoveBookingRecordedKind(rawValue: row.kind.rawValue).utilityHome != nil {
            allowed.remove("booking-" + row.id.uuidString.lowercased())
        }
        allowed.formUnion(UtilityHome.allCases.map(\.taskID))
        if let choices {
            guard planning != nil, choices.budget.map(MoveMoney.isValid) ?? true else { throw SeattleFileError.value }
            let answers = choices.answers
            let method = MovePlanSelectedMethod(rawValue: profile.method.rawValue)
            guard MovePlanSelectedPacking.allKnown.contains(answers.packing),
                  MovePlanSelectedPriority.allKnown.contains(answers.priority),
                  answers.limits(for: method).blocks.isEmpty else { throw SeattleFileError.value }
            allowed.formUnion(answers.taskNames(for: method))
        }
        guard Set(done).isSubset(of: allowed) else { throw SeattleFileError.reference }
        var tags = Set<Int>(), moving = Set<UUID>()
        for item in items {
            try add(item.id,item.occurredAt)
            guard tags.insert(item.number).inserted, !item.packed || item.disposition == .move else { throw SeattleFileError.value }
            try fileText(item.label, limit: 120)
            try fileText(item.room, limit: 60)
            if item.disposition == .move { moving.insert(item.id) }
        }
        for row in journal {
            try add(row.id,row.occurredAt)
            try fileText(row.detail, limit: 500)
        }
        var incidents = Set<UUID>()
        for row in entries {
            try add(row.id,row.occurredAt)
            try fileText(row.reason, limit: 300)
            try usable(row.offerId)
            try usd(row.amount)
            guard row.amount.amountCents > 0, row.kind != .expense || row.offerId == nil else { throw SeattleFileError.value }
            if row.kind == .extraRequested { incidents.insert(row.id) }
        }
        for row in conditions {
            try add(row.id,row.occurredAt)
            try fileText(row.detail, limit: 400)
            try usable(row.offerId)
            guard moving.contains(row.subjectId) else { throw SeattleFileError.reference }
            if [.missing,.damaged].contains(row.status) { incidents.insert(row.id) }
        }
        for row in updates {
            try add(row.id,row.occurredAt)
            try fileText(row.remedy, limit: 300)
            try usd(row.amount)
            guard incidents.contains(row.entryId) else { throw SeattleFileError.reference }
        }
        for row in walks {
            try add(row.id, row.occurredAt)
            if let issue = row.walk.issue {
                throw issue == .privateText ? SeattleFileError.sensitive : SeattleFileError.value
            }
        }
        for row in shifts {
            try add(row.id, row.occurredAt)
            try usable(row.shift.offerId)
            do { try row.shift.checkLog() }
            catch { throw SeattleFileError.value }
        }
        if let reports {
            var owners = Set<UUID>()
            for row in reports.reports {
                try add(row.id, row.occurredAt)
                try usable(row.offerId)
                try fileText(row.report.company, limit: 120)
                try fileText(row.report.note, limit: 500)
                do { try row.report.checkRelease() }
                catch MoveInputError.businessOnly { throw SeattleFileError.sensitive }
                catch { throw SeattleFileError.value }
                owners.insert(row.id)
            }
            for row in reports.contacts {
                try add(row.id, row.occurredAt)
                guard owners.contains(row.reportId) else { throw SeattleFileError.reference }
                try fileText(row.contact.detail, limit: 500)
                do { try row.contact.checkRelease() } catch { throw SeattleFileError.value }
            }
            for row in reports.outcomes {
                try add(row.id, row.occurredAt)
                guard owners.contains(row.entryId) else { throw SeattleFileError.reference }
                try fileText(row.remedy, limit: 300)
                try usd(row.amount)
            }
        }
        let confirmed = try checkSeparate(separate, planning: planning, add: add)
        guard let s = worksheets else { return }
        let loose = Set(items.filter { $0.type == .item }.map(\.id))
        let received = Set(conditions.filter { $0.status == .damaged || $0.status == .received }.map(\.subjectId))
        let reports = Set(conditions.filter { $0.status == .damaged || $0.status == .missing }.map(\.id))
        let requests = Set(entries.filter { $0.kind == .extraRequested }.map(\.id))
        let savedChecks = Set(checks.map(\.id))
        func distinct(_ list: [UUID]) throws {
            guard Set(list).count == list.count else { throw SeattleFileError.reference }
        }
        func precision(_ values: Double?...) throws {
            for number in values.compactMap({ $0 }) {
                guard number.isFinite, (number * 100).rounded() / 100 == number else { throw SeattleFileError.value }
            }
        }
        func paired(_ a: Double?, _ b: Double?) throws {
            if a == nil && b == nil { return }
            guard let a, let b, a <= b else { throw SeattleFileError.value }
            try precision(a, b)
        }
        try distinct(s.calls.map(\.checkId))
        for row in s.calls where !savedChecks.contains(row.checkId) { throw SeattleFileError.reference }
        try distinct(s.measurements.map(\.entryId))
        for row in s.measurements {
            try add(row.id, row.occurredAt)
            guard quotes[row.entryId] != nil || requests.contains(row.entryId) else { throw SeattleFileError.reference }
            guard row.volumeCuFt != nil || row.weightLb != nil else { throw SeattleFileError.value }
            try precision(row.volumeCuFt, row.weightLb)
        }
        try distinct(s.sizes.map(\.itemId))
        for row in s.sizes {
            try add(row.id, row.occurredAt)
            guard loose.contains(row.itemId) else { throw SeattleFileError.reference }
            try paired(row.lowCuFt, row.highCuFt)
            try paired(row.lowLb, row.highLb)
            try precision(row.longestIn)
            guard row.lowCuFt != nil || row.lowLb != nil || row.longestIn != nil else { throw SeattleFileError.value }
        }
        for row in s.needs {
            try add(row.id, row.occurredAt)
            guard Set(row.services).count == row.services.count else { throw SeattleFileError.value }
        }
        try distinct(s.scopes.map(\.offerId))
        for row in s.scopes {
            try add(row.id, row.occurredAt)
            try distinct(row.counts.map(\.itemId))
            guard quotes[row.offerId] != nil, row.counts.allSatisfy({ loose.contains($0.itemId) })
            else { throw SeattleFileError.reference }
            guard (row.plannedBoxes != nil) == (row.boxBasis == .manual),
                  Set(row.terms.map(\.service)).count == row.terms.count,
                  row.terms.allSatisfy(\.consistent) else { throw SeattleFileError.value }
        }
        var live = Set<UUID>()
        for row in s.reservations {
            try add(row.id, row.occurredAt)
            if let old = row.supersedesId, live.remove(old) == nil { throw SeattleFileError.reference }
            live.insert(row.id)
            let t = row.terms
            try fileText(t.vendor, limit: 160)
            guard MoveTextPrivacy.publicField(t.vendor) else { throw SeattleFileError.sensitive }
            try fileText(t.equipment, limit: 120)
            try fileText(t.coverage, limit: 350)
            try fileText(t.fromCity, t.toCity, limit: 80)
            for city in [t.fromCity,t.toCity].compactMap({ $0 }) {
                guard (try? ReservationInput.city(city)) == city else { throw SeattleFileError.sensitive }
            }
            try usd(t.total)
            try precision(t.hours)
            for w in [t.startWindow, t.endWindow].compactMap({ $0 }) {
                guard w.flexibility == .unknown || (w.flexibility == .exact && w.earliestOn == w.latestOn)
                else { throw SeattleFileError.value }
                try order(w.earliestOn, w.latestOn)
            }
            try order(t.startWindow?.earliestOn, t.endWindow?.latestOn)
        }
        var previous = [SeattlePriorDateKind: CalendarDate]()
        for row in s.earlierDates {
            try add(row.id, row.occurredAt)
            try order(row.previousOn, nil)
            guard previous[row.kind] != row.previousOn else { throw SeattleFileError.value }
            previous[row.kind] = row.previousOn
        }
        for (kind, last) in previous {
            guard let day = kind == .pickup ? p.pickupOn : p.deliveryOn, day != last else { throw SeattleFileError.reference }
        }
        try distinct(s.losses.map(\.entryId))
        for row in s.losses {
            try add(row.id, row.occurredAt)
            guard reports.contains(row.entryId) else { throw SeattleFileError.reference }
            let amounts = [row.declaredValue, row.replacementCost, row.repairEstimate].compactMap { $0 }
            guard !amounts.isEmpty else { throw SeattleFileError.value }
            for amount in amounts { try usd(amount) }
        }
        for row in s.placements {
            try add(row.id, row.occurredAt)
            guard loose.contains(row.itemId), received.contains(row.itemId) || confirmed.contains(row.itemId)
                else { throw SeattleFileError.reference }
            try fileText(row.room, limit: 80)
            try order(row.careOn, nil)
        }
        try planning?.check(self, sheets: s, personal: confirmed, add: add, order: order)
    }

    func allowedTaskKeys() -> Set<String> {
        var keys: Set<String> = ["check-shortlist", "agreement-shortlist", "transport", "compare", "access", "utilities",
            "address", "curb-pickup", "curb-delivery", "post-pickup", "post-delivery", "container-pickup", "container-delivery",
            "reuse", "supplies", "essentials", "before", "pickup", "delivery", "receipts", "unpack", "warranties"]
        for offer in offers where offer.kind != .proposed {
            let suffix = offer.id.uuidString.lowercased()
            keys.formUnion(["check-" + suffix, "agreement-" + suffix, "cancel-" + suffix])
        }
        for row in bookings { keys.insert("booking-" + row.id.uuidString.lowercased()) }
        return keys
    }
}

/// The browser can wrap the same portable records for storage. Inspect only a
/// bounded object with exact keys. The ordinary reader still owns the inner file.
public extension SeattleFile {
    static let protectedFormat = "homer.seattle/locked/1"
    static let wrappedLimit = 4 * 1024 * 1024 + 1024

    static func protectedCopy(in data: Data) throws -> SeattleProtectedCopy? {
        guard !data.isEmpty, data.count <= wrappedLimit else { throw SeattleFileError.size }
        do {
            try checkKeys(data)
            guard let object = try JSONSerialization.jsonObject(with: data) as? NSDictionary else {
                throw SeattleFileError.format
            }
            if object["format"] as? String == PhoneListFile.format { throw PhoneListError.listFile }
            guard object["format"] as? String == protectedFormat else { return nil }
            guard object.count == 4 else { throw SeattleFileError.format }
            let copy = try HomerJSON.decoder.decode(SeattleProtectedCopy.self, from: data)
            guard copy.format == protectedFormat else { throw SeattleFileError.format }
            try copy.validate()
            return copy
        } catch PhoneListError.listFile {
            throw PhoneListError.listFile
        } catch {
            throw SeattleFileError.format
        }
    }
}
