import Foundation
import HomerContracts

/// Read-only, bounded descriptions of a validated copy. This step creates no
/// commands, household IDs or model requests. Imported checks remain reports.
public struct SeattlePreview: Sendable {
    public struct Line: Sendable {
        public let title: String
        public let detail: String
        fileprivate init(_ title: String, _ detail: String) {
            self.title = title
            self.detail = detail
        }
    }

    public struct Group: Sendable {
        public let title: String
        public let lines: [Line]
    }

    public let agreements: [Group]
    public let belongings: [Line]
    public let records: [Group]
    public let requestHistory: ExtraRequestHistory
    public let rentals: [Group]
    public let selected: String?
    public let hasCalls: Bool

    public init(_ file: SeattleFile) {
        let index = PreviewIndex(file)
        agreements = index.agreements()
        belongings = index.belongings()
        requestHistory = ExtraRequestHistory(file.book)
        records = index.records(requests: requestHistory)
        let words = RentalWords()
        rentals = file.walks.map { visit in
            let walk = visit.walk
            var lines = [Line(words[.whenCopied], visit.occurredAt.formatted())]
            lines += words.answers(walk).map { Line($0.0, $0.1) }
            lines.append(Line(words[.reviewTitle], words.report(walk, include: true) ?? words[.badRecord]))
            let title = [words.title(walk), walk.observedOn?.description ?? words[.noDay], words.overview(walk)]
            return Group(title: title.joined(separator: " · "), lines: lines)
        }
        selected = file.book.selected.flatMap { index.offers[$0] }
        hasCalls = file.worksheets?.calls.isEmpty == false
    }
}

private struct PreviewIndex {
    typealias Line = SeattlePreview.Line
    typealias Group = SeattlePreview.Group

    let book: SeattleBook
    let sheets: SeattleWorksheets?
    let plan: SeattlePlanning?
    let delivery: SeattleDeliveryReports?
    let logs: [SeattleShift]
    let separate: [SeattleSeparate]
    let mail: [MailReviewStep]
    let arrival: SeattleArrivalPreview
    let counts: [UUID: SeattleCount]
    let offers: [UUID: String]
    let pieces: [UUID: String]
    let sources: [UUID: String]

    init(_ file: SeattleFile) {
        let b = file.book
        book = b
        sheets = file.worksheets
        plan = file.planning
        logs = file.shifts
        separate = file.separate
        mail = file.mail
        delivery = file.deliveryReports
        counts = Dictionary(uniqueKeysWithValues: (file.planning?.counts ?? []).map { ($0.conditionId, $0) })
        arrival = SeattleArrivalPreview(file, counts: counts)
        offers = Dictionary(uniqueKeysWithValues: b.offers.enumerated().map { n, row in
            let kind = MoveOfferRecordedKind(rawValue: row.kind.rawValue).label
            return (row.id, "\(n + 1) · \(kind) · \(row.terms.vendor)")
        })
        let labels = Dictionary(uniqueKeysWithValues: b.items.map { ($0.id, "\($0.tag) · \($0.label)") })
        pieces = labels
        var lookup = offers
        for (i, row) in b.entries.enumerated() {
            let kind = MoveMoneyRecordedKind(rawValue: row.kind.rawValue).label
            lookup[row.id] = "\(kind) \(MoveMoney.display(row.amount)) · Entry \(i + 1)"
        }
        for (i, row) in b.conditions.enumerated() {
            let status = counts[row.id]?.summary ?? (row.status == .withheld ? "Kept off the load" : row.status.rawValue)
            lookup[row.id] = "\(labels[row.subjectId] ?? "Piece") · \(status) · Report \(i + 1)"
        }
        sources = lookup
    }

    func agreements() -> [Group] {
        let checks = Dictionary(grouping: book.checks, by: \.offerId)
        let calls = Dictionary(uniqueKeysWithValues: (sheets?.calls ?? []).map { ($0.checkId, $0.inquiry) })
        let scopes = Dictionary(uniqueKeysWithValues: (sheets?.scopes ?? []).map { ($0.offerId, $0) })
        return book.offers.map { row in
            var lines: [Line] = [.init("Reported", row.occurredAt.formatted())]
            if let from = row.baselineId, let lookup = offers[from] {
                lines.append(.init("Compared with", lookup))
            }
            for (key, value) in row.terms.fields(showYear: true) { lines.append(.init(key, value)) }
            for check in checks[row.id] ?? [] {
                let details = [check.registeredName, check.registration, check.source.rawValue,
                               check.occurredAt.formatted(), calls[check.id]?.summary].compactMap { $0 }
                let label = check.result == .matched ? "reported match · recheck" : check.result.rawValue
                lines.append(.init("\(check.subject.rawValue.capitalized) · \(label)",
                                   details.joined(separator: " · ")))
            }
            if let scope = scopes[row.id] {
                let basis = MoveScopeRecordedBoxBasis(rawValue: scope.boxBasis.rawValue).label
                let planned = scope.plannedBoxes.map { " · \($0) planned" } ?? ""
                let quoted = scope.quotedBoxes.map(String.init) ?? "Unspecified"
                lines.append(.init("Boxes · \(quoted) quoted", basis + planned))
                for count in scope.counts {
                    lines.append(.init(pieces[count.itemId] ?? "Piece", "\(count.quantity) in this bid"))
                }
                for term in scope.terms { lines.append(.init(term.service.label, term.summary)) }
                lines.append(.init("Scope reported", scope.occurredAt.formatted()))
            }
            return .init(title: offers[row.id] ?? "Quote", lines: lines)
        }
    }

    func belongings() -> [Line] {
        let sizes = Dictionary(uniqueKeysWithValues: (sheets?.sizes ?? []).map { ($0.itemId, $0) })
        func band(_ left: Double, _ right: Double, _ unit: String, file: Bool) -> String {
            if right == 0 { return "Measure this group in \(unit) before sizing." }
            let a = ShipmentReading.number(left), b = ShipmentReading.number(right)
            let value = left == right ? a : "\(a)–\(b)"
            return "\(value) \(unit) · " + (file ? "from file" : "rough estimate, 30% confidence")
        }
        return book.items.map { item in
            let tags = [item.room, item.disposition.rawValue, item.fragile ? "fragile" : nil, item.packed ? "packed" : nil]
            var lines = [tags.compactMap { $0 }.joined(separator: " · ")]
            if let sticker = plan?.stickers.first(where: { $0.subjectId == item.id }) {
                lines.append("Stickers · " + sticker.codes.joined(separator: ", "))
            }
            if var line = item.inventoryLine {
                line.quantity = plan?.groups.first(where: { $0.itemId == item.id })?.quantity ?? 1
                if line.quantity > 1 { lines.append("\(line.quantity) pieces · group totals") }
                let size = sizes[item.id]
                lines.append(band(size?.lowCuFt ?? line.importedVolume.lowCuFt, size?.highCuFt ?? line.importedVolume.highCuFt,
                                  "ft³", file: size?.lowCuFt != nil))
                lines.append(band(size?.lowLb ?? line.importedWeight.lowLb, size?.highLb ?? line.importedWeight.highLb,
                                  "lb", file: size?.lowLb != nil))
                if let longest = size?.longestIn {
                    lines.append("Longest side \(ShipmentReading.number(longest)) in · from file")
                }
                if let size { lines.append("Size reported \(size.occurredAt.formatted())") }
            }
            return .init(pieces[item.id] ?? item.tag, lines.joined(separator: "\n"))
        }
    }

    func records(requests: ExtraRequestHistory) -> [Group] {
        var groups: [Group] = []
        func group(_ title: String, _ lines: [Line]) {
            if !lines.isEmpty { groups.append(.init(title: title, lines: lines)) }
        }
        for row in sheets?.needs ?? [] {
            var lines = [Line("Pickup", row.origin.summary ?? "Open"),
                         Line("Delivery", row.destination.summary ?? "Open")]
            if !row.services.isEmpty { lines.append(.init("Services", row.services.map(\.label).joined(separator: ", "))) }
            lines.append(.init("Reported", row.occurredAt.formatted()))
            group("Access and services", lines)
        }
        group("Dates and completed tasks", dates())
        group("Equipment and help", reservations())
        group("Charges and payments", book.entries.map { row in
            let info: [String?] = [row.reason, row.offerId.flatMap { offers[$0] }, row.occurredAt.formatted()]
            let title = [requests[row.id]?.description, sources[row.id]].compactMap { $0 }.joined(separator: " · ")
            return .init(title, info.compactMap { $0 }.joined(separator: " · "))
        })
        group("Reported measurements", (sheets?.measurements ?? []).map { row in
            let v = row.volumeCuFt.map { ShipmentReading.number($0) + " ft³" }
            let w = row.weightLb.map { ShipmentReading.number($0) + " lb" }
            let values = [v, w, row.occurredAt.formatted()].compactMap { $0 }.joined(separator: " · ")
            return .init(sources[row.entryId] ?? "Entry", values)
        })
        for (index, row) in logs.enumerated() {
            var lines = [Line(row.shift.part.label, row.occurredAt.formatted())]
            if let offer = row.shift.offerId.flatMap({ offers[$0] }) { lines.append(Line("Linked version", offer)) }
            if let checked = try? CrewReview(row.shift) {
                lines += checked.privateFields.map { Line($0.title, $0.value) }
            } else {
                lines.append(Line("Check original", "Review this log before comparing."))
            }
            group("Crew log \(index + 1)", lines)
        }
        if let delivery {
            for (index, row) in delivery.reports.enumerated() {
                let version = row.offerId.flatMap { offers[$0] }
                let text = [version, row.report.history, "Recorded " + row.occurredAt.formatted()]
                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
                var lines = [Line("Original report · " + row.report.kind.label, text)]
                for update in delivery.contacts where update.reportId == row.id {
                    lines.append(.init(update.contact.kind.label, update.contact.detail + "\nRecorded " + update.occurredAt.formatted()))
                }
                for update in delivery.outcomes where update.entryId == row.id {
                    let values: [String?] = [update.remedy, update.amount.map { MoveMoney.display($0) }, update.occurredAt.formatted()]
                    lines.append(.init(update.state.rawValue.capitalized, values.compactMap { $0 }.joined(separator: "\n")))
                }
                group("Delivery report \(index + 1)", lines)
            }
        }
        group("Journal", book.journal.map { row in
            .init(MoveJournalRecordedKind(rawValue: row.kind.rawValue).label, row.detail + "\n" + row.occurredAt.formatted())
        })
        group("Pickup and delivery", book.conditions.map { row in
            let info: [String?] = [row.detail, row.offerId.flatMap { offers[$0] }, row.occurredAt.formatted()]
            return .init(sources[row.id] ?? "Handoff", info.compactMap { $0 }.joined(separator: " · "))
        })
        group("Household checks", separate.map { row in
            let status = arrival.disputed.contains(row.subjectId) ? "Review pickup" :
                (arrival.current.contains(row.id) ? "Current" : "Earlier")
            let detail = "\(status) · \(row.expected) · \(row.occurredAt.formatted())\nNo new truck receipt"
            return .init((pieces[row.subjectId] ?? "Piece") + " · " + row.choice.title, detail)
        })
        group("Review pickup", book.items.filter { arrival.disputed.contains($0.id) }.map { piece in
            .init(pieces[piece.id] ?? piece.tag,
                  "This line was kept off the load and has a delivery check. Review the conflict before using the report.")
        })
        group("Loss amounts", (sheets?.losses ?? []).map { row in
            var details = [String]()
            if let cost = row.declaredValue { details.append("Declared \(MoveMoney.display(cost))") }
            if let cost = row.replacementCost { details.append("Replacement \(MoveMoney.display(cost))") }
            if let cost = row.repairEstimate { details.append("Repair \(MoveMoney.display(cost))") }
            details.append(row.occurredAt.formatted())
            return .init(sources[row.entryId] ?? "Loss", details.joined(separator: "\n"))
        })
        group("Issues and requests", book.updates.map { row in
            let amount = row.amount.map { "Requested \(MoveMoney.display($0))" }
            let parts: [String?] = [row.state.rawValue.capitalized, row.remedy, amount, row.occurredAt.formatted()]
            return .init(sources[row.entryId] ?? "Issue", parts.compactMap { $0 }.joined(separator: " · "))
        })
        if let plan {
            for lead in plan.leads {
                let profile = lead.profile
                var lines = [Line(profile.role.label, (profile.names + profile.identifiers + [profile.origin.label]).joined(separator: " · "))]
                for offer in lead.offerIds { lines.append(Line("Linked offer", offers[offer] ?? "Review offer")) }
                for note in plan.contacts where note.leadId == lead.id {
                    let label = MoverLeadUpdateKind(rawValue: note.kind.rawValue).label
                    let details: [String?] = [note.occurredAt.formatted(), note.surveyOn.map { "Survey · \($0)" },
                                              note.followUpOn.map { "Follow up · \($0)" }]
                    lines.append(Line(label, details.compactMap { $0 }.joined(separator: "\n")))
                }
                group("Shortlist · " + profile.name, lines)
            }
            for option in plan.costs {
                let s = option.sheet
                var lines = [Line(s.method.label, "Recheck the prices, move details and cost coverage on this phone.")]
                if let offer = s.offerId { lines.append(.init("Linked offer", offers[offer] ?? "Review offer")) }
                for id in s.reservationIds {
                    if let r = sheets?.reservations.first(where: { $0.id == id }) {
                        lines.append(.init(r.terms.kind.label, r.terms.vendor + " · " + MoveMoney.display(r.terms.total)))
                    }
                }
                for line in s.lines {
                    if let result = try? CostCalculation(line) {
                        lines.append(.init(result.heading, result.display + "\n" + result.method))
                    }
                }
                group("Cost option · " + s.title, lines)
            }
        }
        group("New rooms and care", placements())
        return groups
    }

    private func dates() -> [Line] {
        var lines = (sheets?.earlierDates ?? []).map { row in
            Line("Earlier \(row.kind.rawValue)", "\(row.previousOn) · changed \(row.occurredAt.formatted())")
        }
        let older = Set(book.bookings.compactMap(\.supersedesId))
        var names = offers
        for row in book.bookings {
            let name = (older.contains(row.id) ? "Earlier · " : "Current · ") + row.label
            names[row.id] = name
            let dates = row.startOn == row.endOn ? row.startOn.description : "\(row.startOn) – \(row.endOn)"
            let kind = MoveBookingRecordedKind(rawValue: row.kind.rawValue).label
            lines.append(.init(name, "\(kind) · \(dates)"))
        }
        if !mail.isEmpty {
            let names = MailSection.allCases.filter { mail.contains($0.step) }.map { MailWords()($0.label) }
            lines.append(.init("Mail and address review · \(mail.count) of 3", names.joined(separator: " · ")))
        } else if book.done.contains(MailReminder.task) {
            lines.append(.init("Mail and address review", "Whole reminder checked in the copy. No filing verified."))
        }
        for key in book.done where key != MailReminder.task {
            if let home = UtilityHome.allCases.first(where: { $0.taskID == key }) {
                lines.append(.init("Marked done in the copy", home.taskTitle + ". Confirm directly with each provider."))
                continue
            }
            if key == "utilities" {
                lines.append(.init("Earlier joint utility reminder", "This earlier tick leaves each home to check separately."))
                continue
            }
            var name = key
            if let dash = key.firstIndex(of: "-"),
               let id = UUID(uuidString: String(key[key.index(after: dash)...])), let label = names[id] {
                name = String(key[..<dash]) + " · " + label
            }
            lines.append(.init("Marked done", name.replacingOccurrences(of: "-", with: " ")))
        }
        return lines
    }

    private func reservations() -> [Line] {
        let rows = sheets?.reservations ?? []
        let older = Set(rows.compactMap(\.supersedesId))
        return rows.map { row in
            let t = row.terms
            let state = older.contains(row.id) ? "Earlier" : "Current"
            var facts = t.details(showYear: true).dropFirst(2).map { "\($0.0) · \($0.1)" }
            facts.append("Reported \(row.occurredAt.formatted())")
            return .init("\(state) · \(t.kind.label) · \(t.vendor)", facts.joined(separator: "\n"))
        }
    }

    private func placements() -> [Line] {
        let rows = sheets?.placements ?? []
        var last = [UUID: UUID]()
        for row in rows { last[row.itemId] = row.id }
        return rows.map { row in
            let status: String
            if last[row.itemId] != row.id { status = "Earlier" }
            else if arrival.personal.contains(row.itemId) { status = "Current · Brought home separately" }
            else if arrival.disputed.contains(row.itemId) { status = "History · review pickup" }
            else if arrival.received.contains(row.itemId) { status = "Current" }
            else { status = "History · confirm receipt" }
            let care = row.careOn.map { " · Care \($0)" } ?? ""
            return .init(pieces[row.itemId] ?? "Item", "\(status) · \(row.room)\(care)\n\(row.occurredAt.formatted())")
        }
    }
}
