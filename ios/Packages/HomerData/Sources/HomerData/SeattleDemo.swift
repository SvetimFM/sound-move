#if DEBUG
import Foundation
import HomerContracts
import HomerDomain

/// Synthetic, isolated command sequences for screenshots and native smoke tests.
/// The caller supplies an empty store and a fake transport. Never mutate a user's move.
public enum SeattleDemo {
    public enum Route { case keptPickup, keptHome, transport, dispute, partialShipment, handoff, large, shortlist, home, comparison, crew, rates, counts, bids, figures, weekday, labels, fourDays, carton, packing, letter }

    @discardableResult
    public static func seed(_ route: Route, store: HouseholdStore, today: CalendarDate,
                            context: () -> CommandContext) throws -> UUID {
        guard let householdID = try store.household()?.id, try store.moves().isEmpty else { throw MoveInputError.reference }
        let day: CalendarDate = switch route {
        case .fourDays, .packing: today.shifted(4)
        case .weekday: CalendarDate(year: 2028, month: 2, day: 29)
        case .transport, .shortlist, .counts, .bids, .figures: today.shifted(21)
        case .crew, .rates: today.shifted(-1)
        default: today
        }
        let outOfState = route == .dispute || route == .partialShipment
        let start = try MoveOpening(household: householdID,
            origin: MoveAddress.locality(city: "Seattle", state: "WA"),
            destination: MoveAddress.locality(city: outOfState ? "Chicago" : (route == .shortlist || route == .bids) ? "Portland" : route == .fourDays ? "Seattle" : "Bellevue",
                                              state: outOfState ? "IL" : (route == .shortlist || route == .bids) ? "OR" : "WA"),
            date: .init(earliestOn: day, latestOn: day, flexibility: .exact),
            start: .inventory(.quickEstimate), context: context())
        try store.appendNative(start.events)
        func board() throws -> MoveBoard {
            guard let move = try store.moveBoard(id: start.id) else { throw MoveInputError.reference }
            return move
        }
        @discardableResult func save(_ action: MoveAction, volume: String = "") throws -> UUID {
            let rows = try board().batch(action, context: context(), custody: context(),
                                        measurement: ShipmentReading.parse(volume: volume, weight: ""))
            try store.appendNative(rows)
            return rows[0].streamId
        }
        let room = try Commands.addRoom(householdId: householdID, homeId: board().move.originHomeId, name: "Living room",
                                        kind: .living, context: context())
        try store.appendNative(room)
        guard case .roomAdded(let payload) = room.first?.event else { throw MoveInputError.reference }
        func add(_ group: [InventoryLine]) throws {
            try store.appendNative(board().addList(group, roomID: payload.roomId, acceptDuplicates: false, context: context()))
        }
        func size(_ name: String, _ low: String, _ high: String, _ weightLow: String, _ weightHigh: String) throws {
            let b = try board()
            guard let line = b.items.first(where: { $0.label == name }) else { throw MoveInputError.reference }
            var edit = InventoryCorrection(line)
            edit.basis = .totals
            edit.smallVolume = low
            edit.largeVolume = high
            edit.lowWeight = weightLow
            edit.highWeight = weightHigh
            try store.appendNative(edit.review(in: b, context: context()))
        }

        // Build only the selected exercise. In a debug build the compiler
        // can reserve temporary space for each command in a large switch,
        // even when it takes the short branch into the large-move exercise.
        func keptBelongings() throws {
            try add([.init("Camera", size: .small, fragile: true),
                     .init("Reading lamps", quantity: 2, size: .small, fragile: true),
                     .init("Wood desk", size: .large), .init("Wool rug", size: .small)])
            let state = try board()
            guard let lamps = state.items.first(where: { $0.label == "Reading lamps" }),
                  let rug = state.items.first(where: { $0.label == "Wool rug" }),
                  let camera = state.items.first(where: { $0.label == "Camera" }),
                  let desk = state.items.first(where: { $0.label == "Wood desk" })
            else { throw MoveInputError.reference }
            let index = StickerIndex(state)
            guard let line = index.lines.first(where: { $0.id.id == lamps.id }) else { throw StickerError.stale }
            var stickers = StickerReview(line, index: index)
            stickers.text = "B-003, B-004"
            stickers.checked = true
            try save(.stickers(stickers))
            try save(.plan(.professional, .shared, .timing, offer: nil))
            try save(.stage(.pickup))
            try save(.condition(desk.id, .item, .loaded, detail: nil, capture: nil))
            for item in [camera, lamps, rug] {
                try save(.condition(item.id, .item, .withheld, detail: nil, capture: nil))
            }
            if route == .keptHome {
                try save(.stage(.delivery))
                // Earlier clients could record a delivery for a withheld line.
                // Only this isolated demo projects such an old command.
                let early = try state.record(.condition(rug.id, .item, .damaged,
                                                detail: "Original frayed edge report", capture: nil), context: context())
                try store.appendNative([early])
                try save(.stage(.closed))
            }
        }

        func arrivalAtHome() throws {
            try add([.init("Refrigerator", size: .appliance), .init("Café plates", quantity: 6, size: .dish, fragile: true)])
            guard let fridge = try board().items.first(where: { $0.label == "Refrigerator" }),
                  let plates = try board().items.first(where: { $0.label == "Café plates" }) else { throw MoveInputError.reference }
            try save(.plan(.selfMove, .household, .cost, offer: nil))
            try save(.stage(.pickup))
            try save(.condition(fridge.id, .item, .loaded, detail: nil, capture: nil))
            try save(.condition(plates.id, .item, .countedPickup, detail: nil, capture: nil,
                                tally: .init(expected: 6, present: 6, damaged: 0, missing: 0)))
            try save(.stage(.delivery))
            try save(.condition(fridge.id, .item, .received, detail: nil, capture: nil))
            try save(.condition(plates.id, .item, .countedDelivery, detail: "Private damage list", capture: nil,
                                tally: .init(expected: 6, present: 6, damaged: 1, missing: 0)))
            try save(.stage(.closed))
            guard let snapshot = try board().homeSnapshot(fridge.id) else { throw MoveInputError.reference }
            var detail = HomeCardEdit(snapshot)
            detail.fields.room = "Kitchen"
            detail.fields.model = "Rainier 320"
            detail.fields.manufacturer = "Example Works"
            detail.fields.serial = "DEMO-R-013"
            detail.fields.price = "1338.56"
            detail.fields.purchased = today.shifted(-350)
            detail.fields.warranty = today.shifted(15)
            detail.fields.care = today.shifted(-2)
            detail.fields.intervalMonths = 6
            detail.fields.note = "Private maintenance instructions"
            detail.fields.receipt = "Private kitchen drawer"
            try store.saveHomeChange(.edit(detail), context: context())
            guard let set = try board().homeSnapshot(plates.id) else { throw MoveInputError.reference }
            var placement = HomeCardEdit(set)
            placement.fields.room = "Kitchen"
            try store.saveHomeChange(.edit(placement), context: context())
            var add = try HomeAcquisition(board())
            add.line = .init("Washer", size: .appliance)
            add.fields.room = "Laundry"
            add.fields.model = "Cascade 21"
            add.fields.purchased = today
            add.fields.price = "750"
            add.fields.warranty = today.shifted(365)
            add.fields.serial = "DEMO-W-033"
            add.confirmed = true
            try store.saveHomeChange(.acquire(add), context: context())
        }

        func contactList() throws {
            try add([.init("Reading chair", quantity: 4, size: .chair), .init("Personal papers", size: .small)])
            var needs = try RequirementsDraft(board())
            needs.pickup.stairs = "2"
            needs.delivery.elevator = true
            needs.selected = [.packing, .assembly]
            try save(.requirements(needs))
            for (i, name) in ["Practice Cedar Movers", "Sample Green Dispatch", "Sample Blue Transport"].enumerated() {
                var entry = try MoverProfileReview(board())
                entry.fields.role = i == 1 ? .broker : .carrier
                entry.fields.name = name
                entry.fields.usdot = ["99000002", "99000005", "99000003"][i]
                entry.fields.origin = i == 1 ? .incoming : .referral
                entry.confirmed = true
                let id = try save(.prospect(.record(entry)))
                let b = try board()
                guard let p = b.prospect(id) else { throw MoveInputError.reference }
                if i == 1 {
                    var review = LeadCheckReview(b, p)
                    review.phone = .different
                    review.confirmed = true
                    try save(.prospect(.check(review)))
                } else if i == 2 {
                    var note = ContactReview(b, p, request: .init(b, lead: p, include: [.cities, .access]))
                    note.followUpOn = today.shifted(2)
                    note.confirmed = true
                    try save(.prospect(.update(note)))
                }
            }
        }

        func packingPractice() throws {
            try add([.init("Oak mirror", size: .small, fragile: true), .init("Table lamp", size: .small)])
            let kitchen = try Commands.addRoom(householdId: householdID, homeId: board().move.originHomeId,
                                               name: "Blue kitchen", kind: .kitchen, context: context())
            try store.appendNative(kitchen)
            guard case .roomAdded(let place) = kitchen.first?.event else { throw MoveInputError.reference }
            try store.appendNative(board().addList(
                [.init("Blue bowls", quantity: 6, size: .dish, fragile: true), .init("Wallet", size: .small)],
                roomID: place.roomId, acceptDuplicates: false, context: context()))
            guard let lamp = try board().items.first(where: { $0.label == "Table lamp" }) else {
                throw MoveInputError.reference
            }
            try store.appendNative([ItemCommands.correctItem(householdId: householdID, itemId: lamp.id,
                field: .disassemblyNotes, value: "Building contact Jo, 206-555-0142", previousValue: nil, context: context())])
            try save(.plan(.professional, .shared, .timing, offer: nil))
            try save(.book(.pickup, "Example apartment", day, day.shifted(1)))
        }

        func cartonCheck() throws {
            try add([.init("Blue mug", quantity: 6, size: .dish, fragile: true)])
            let state = try board()
            guard let set = state.items.first else { throw MoveInputError.reference }
            let carton = try BoxCommands.addBox(
                householdId: householdID, homeId: state.move.originHomeId, roomId: payload.roomId,
                number: 8, contentsSummary: "6 × Blue mug", fragile: true, captureIds: [],
                itemIds: [set.id], context: context())
            try store.appendNative([carton.envelope])
            try save(.plan(.selfMove, .household, .cost, offer: nil))
        }

        func labelChecks() throws {
            try add([.init("Mug", quantity: 6, size: .dish, fragile: true),
                     .init("Kettle", size: .small), .init("Coffee filter", size: .small)])
            let state = try board()
            guard let mugs = state.items.first(where: { $0.label == "Mug" }),
                  let kettle = state.items.first(where: { $0.label == "Kettle" }),
                  let filter = state.items.first(where: { $0.label == "Coffee filter" })
            else { throw MoveInputError.reference }
            for (mark, item) in [("Blue tape", kettle), ("Green tape", filter)] {
                let carton = try BoxCommands.addBox(householdId: householdID, homeId: state.move.originHomeId,
                    roomId: payload.roomId, number: 7, contentsSummary: mark, fragile: true, captureIds: [],
                    itemIds: [mugs.id, item.id], context: context())
                try store.appendNative([carton.envelope])
            }
            try save(.stage(.delivery))
        }

        func transportOptions() throws {
            try add([.init("Paintings", quantity: 2, size: .large, fragile: true), .init("Sofa"),
                     .init("Packed books", quantity: 13, size: .carton), .init("Table"), .init("Chair", quantity: 4)])
            try save(.plan(.container, .household, .cost, offer: nil))
            let confirmation = try ReservationReading(pasted: """
                Vendor: U-Haul
                Service: Container
                Equipment: U-Box
                Pickup city: Seattle
                Return city: Bellevue
                Start date: \(day.shifted(-2))
                Collection date: \(day.shifted(1))
                Coverage: Safehaul
                Total: $720.00
                """)
            try save(.reservation(confirmation.terms, supersedes: nil, document: nil, anchors: confirmation.anchors(for: confirmation.terms)))
        }

        func compareBids() throws {
            try add([.init("Dining chair", quantity: 5, size: .chair), .init("Upright piano", size: .large),
                     .init("Round table", size: .large), .init("Table lamp", size: .small)])
            let arrives = day.shifted(2)
            try save(.book(.elevatorDestination, "Freight elevator", arrives, arrives))
            var needs = RequirementsDraft(try board())
            needs.pickup.truck = .limited
            needs.delivery.elevator = true
            needs.selected = [.assembly]
            try save(.requirements(needs))
            func terms(_ vendor: String, _ number: String, _ amount: Int, carrier: String? = nil) -> MoveTerms {
                let broker = carrier != nil
                return .init(vendor: vendor, role: broker ? .broker : .carrier, carrier: carrier, identifier: number,
                             quoteType: broker ? .nonbinding : .binding, total: .init(amountCents: amount, currency: "USD"),
                             deposit: .init(amountCents: broker ? 90000 : 0, currency: "USD"),
                             pickup: .init(earliestOn: day, latestOn: day, flexibility: .unknown),
                             delivery: .init(earliestOn: arrives, latestOn: broker ? arrives.shifted(2) : arrives,
                                             flexibility: .unknown),
                             valuation: broker ? .releasedValue : .fullValue, cancellationOn: broker ? nil : day.shifted(-6),
                             terms: broker ? "Sample note about payment" : nil, written: true, surveyed: true,
                             cashOnly: false, blankFields: false)
            }
            let cedar = terms("Fictional Cedar", "USDOT 0000002", 485000)
            let juniper = terms("Fictional Juniper", "MC 0000001", 428000, carrier: "Fictional Ferry")
            let maple = terms("Fictional Maple", "MC 0000003", 402000, carrier: "Fictional Ferry LLC")
            let proposed = terms("Fictional Juniper", "MC 0000001", 547500, carrier: "Fictional Bay")
            let first = try save(.offer(cedar, kind: .estimate, baseline: nil, document: nil))
            let broker = try save(.offer(juniper, kind: .estimate, baseline: nil, document: nil))
            try save(.offer(maple, kind: .estimate, baseline: nil, document: nil))
            try save(.offer(proposed, kind: .proposed, baseline: broker, document: nil))
            try save(.check(broker, .matched, name: juniper.vendor, number: juniper.identifier,
                            inquiry: .init(authority: .brokerActive, phone: .same, callback: .confirmed)))
            try save(.check(broker, .discrepancy, name: juniper.carrier, number: "USDOT 0000004", subject: .carrier,
                            inquiry: .init(authority: .carrierActive, phone: .same, callback: .denied)))
            for id in [first, broker] {
                let current = try board()
                guard let offer = current.offers.first(where: { $0.id == id }) else { throw MoveInputError.reference }
                var answer = OfferScopeDraft(current, offer: offer)
                answer.basis = .manual
                answer.planned = id == first ? "40" : "50"
                answer.quotedBoxes = id == first ? "40" : "30"
                if id == first { answer.markUncheckedLinesListed() }
                else {
                    let values = ["Dining chair": "3", "Upright piano": "0", "Round table": "2"]
                    for piece in answer.inventory.loose { answer.counts[piece.id] = values[piece.label] }
                }
                for index in answer.answers.indices {
                    if id == first { answer.answers[index].treatment = .included }
                    else if answer.answers[index].id == .shuttle {
                        answer.answers[index].treatment = .extra
                        answer.answers[index].low = "650"
                        answer.answers[index].high = "1100"
                    } else if answer.answers[index].id == .assembly { answer.answers[index].treatment = .excluded }
                }
                try save(.scope(answer))
            }
            try save(.plan(.professional, .household, .cost, offer: first))
        }

        func countCorrections() throws {
            try add([.init("Dining chair", quantity: 6, size: .chair), .init("Sectional", size: .large),
                     .init("Boxes", quantity: 34, size: .carton), .init("Lamp", size: .small)])
            let second = try Commands.addRoom(householdId: householdID, homeId: board().move.originHomeId, name: "Office",
                                               kind: .office, context: context())
            try store.appendNative(second)
            guard case .roomAdded(let place) = second.first?.event else { throw MoveInputError.reference }
            try store.appendNative(board().addList([.init("Lamp", size: .small)], roomID: place.roomId,
                                                    acceptDuplicates: true, context: context()))
        }

        func hourlyRate() throws {
            var plan = CostDraft(try board(), method: .rental)
            plan.title = "Rental with help"
            var price = CostLineInput()
            price.part = .pickup
            price.category = .labor
            price.basis = .workerTime
            price.recording = .nearest
            price.values = [.count: "2", .low: "61", .travelLow: "0", .minimum: "65"]
            price.rate = .init(low: "55.37")
            plan.lines = [try price.calculate().line]
            try save(.saveCost(plan))
            let first = try CrewMoment(local: "\(day) 09:00", zone: "seattle")
            let last = try CrewMoment(local: "\(day) 10:01", zone: "seattle")
            let now = Date(timeIntervalSince1970: Double(last.minute * 60))
            try save(.crew(.start(first.mark(.work, source: .entered, now: now), part: .pickup)))
            guard let series = try board().crewLogs.first else { throw CrewError.incomplete }
            try save(.crew(.edit(series, .mark(last.mark(.end, source: .entered, now: now)))))
        }

        func lossLetter() throws {
            try add([.init("Dining chair", quantity: 6, size: .chair), .init("Oak table", size: .table)])
            let current = try board()
            guard let chairs = current.items.first(where: { $0.label == "Dining chair" }),
                  let table = current.items.first(where: { $0.label == "Oak table" }) else { throw MoveInputError.reference }
            let terms = try OfferReading(pasted: """
                Company: Sample Movers
                Role: Carrier
                Total: $4,850.00
                Pickup date: \(day)
                """)
            let offer = try save(.offer(terms.terms, kind: .agreed, baseline: nil, document: nil,
                                        anchors: terms.anchors(for: terms.terms)))
            try save(.plan(.professional, .household, .timing, offer: offer))
            try save(.stage(.pickup))
            try save(.condition(chairs.id, .item, .countedPickup, detail: nil, capture: nil,
                                tally: .init(expected: 6, present: 6, damaged: 0, missing: 0)))
            try save(.condition(table.id, .item, .loaded, detail: nil, capture: nil))
            try save(.stage(.delivery))
            let grouped = try save(.condition(chairs.id, .item, .countedDelivery, detail: "Private condition note",
                                              capture: nil, tally: .init(expected: 6, present: 3, damaged: 1, missing: 2)))
            try save(.issue(grouped, .open, remedy: "One group request", amount: .init(amountCents: 4213, currency: "USD")))
            try save(.lossValues(grouped, declared: .init(amountCents: 15000, currency: "USD"),
                                 replacement: .init(amountCents: 22500, currency: "USD"),
                                 repair: .init(amountCents: 2075, currency: "USD")))
            let single = try save(.condition(table.id, .item, .missing, detail: nil, capture: nil))
            try save(.issue(single, .open, remedy: "Table", amount: .init(amountCents: 10004, currency: "USD")))
            try save(.money(.extraRequested, .init(amountCents: 25000, currency: "USD"), reason: "Shuttle"))
        }

        func disputedDelivery() throws {
            try add([.init("Household survey", size: .large)])
            try size("Household survey", "1190", "1310", "4150", "4590")
            let agreement = try OfferReading(pasted: """
                Company: Sample Movers
                Role: Carrier
                Total: $4,850.00
                Estimate type: Nonbinding
                Pickup date: \(day)
                Delivery: \(day.shifted(6)) to \(day.shifted(9))
                """)
            let id = try save(.offer(agreement.terms, kind: .agreed, baseline: nil, document: nil,
                                     anchors: agreement.anchors(for: agreement.terms)), volume: "1,240")
            try save(.plan(.professional, .household, .timing, offer: id))
            try save(.money(.payment, .init(amountCents: 25_000, currency: "USD"), reason: "Deposit"))
            try add([.init("Additional table", size: .table)])
            try size("Additional table", "85", "85", "95", "105")
            if route == .partialShipment {
                guard let original = try ShipmentReading.parse(volume: "1,240", weight: "4,200.29")
                else { throw MoveInputError.reference }
                try save(.measurement(id, original))
                let privateGroup = try ItemCommands.confirmItem(
                    householdId: householdID, homeId: board().move.originHomeId, roomId: payload.roomId,
                    label: "Three private bags", category: .clothing, quantity: 3, quantityIsEstimate: true,
                    volume: .init(lowCuFt: 10, highCuFt: 12, confidence: 0.6, method: "survey"),
                    weight: .init(lowLb: 0, highLb: 0, confidence: nil, method: "unmeasured_group"),
                    dimensionRange: nil, fragile: false, disassemblyNotes: nil, modelProvenance: [],
                    proposalId: UUID(), context: context())
                try store.appendNative([privateGroup.envelope])
            }
            try save(.stage(.pickup))
            try save(.money(.extraRequested, .init(amountCents: 240_000, currency: "USD"), reason: "Crew reported additional volume"), volume: "1,700")
        }

        switch route {
        case .fourDays:
            try add([.init("Blue mug", size: .dish, fragile: true), .init("Reading chair", size: .chair)])
            try save(.plan(.rental, .household, .timing, offer: nil))
            try save(.book(.delivery, "Practice drop-off", day, day))
        case .weekday:
            try save(.book(.delivery, "Practice delivery", day, day))
            try save(.book(.elevatorOrigin, "Practice elevator", day, day))
            try save(.book(.parkingOrigin, "Practice curb", day.shifted(-1), day.shifted(-1)))
        case .keptPickup, .keptHome:
            try keptBelongings()
        case .home:
            try arrivalAtHome()
        case .shortlist:
            try contactList()
        case .packing:
            try packingPractice()
        case .carton:
            try cartonCheck()
        case .labels:
            try labelChecks()
        case .large:
            try largeMove(room: payload.roomId, store: store, board: board, context: context)
        case .handoff:
            try add([.init("Blue mug", size: .dish, fragile: true), .init("Reading chair", size: .chair)])
            try save(.plan(.selfMove, .household, .cost, offer: nil))
        case .transport:
            try transportOptions()
        case .bids:
            try compareBids()
        case .figures:
            try add([.init("Sofa", size: .large), .init("Kitchen cartons", quantity: 12, size: .carton)])
        case .counts:
            try countCorrections()
        case .rates:
            try hourlyRate()
        case .crew:
            try save(.stage(.pickup))
            try crewConflict(on: day, store: store, board: board, context: context)
        case .comparison:
            try add([.init("Wooden table", size: .table)])
            try save(.stage(.pickup))
        case .letter:
            try lossLetter()
        case .dispute, .partialShipment:
            try disputedDelivery()
        }
        return start.id
    }

    /// Two changes against the same earlier log. The first corrects a
    /// finish. The other includes waiting at the original finish time.
    public static let offerPages = [
        """
        Company: Practice Movers
        Role: Carrier
        Total: $4850
        Inventory:
        4 x Dining chairs
        1 x Loveseat
        """,
        """
        Inventory:
        18 boxes
        1 x Lamp
        Excluded items:
        1 x Sectional
        """
    ]

    /// Two household members use the same original while offline. Each
    /// contributes a price and adds a line at the same time. The apparent
    /// duplicates need to be checked against the original, which has no
    /// parking line in this example.
    public static func offlinePrices(document: UUID, store: HouseholdStore,
                                     context: () -> CommandContext) throws {
        let reading = try store.quoteReview(document)
        guard reading.document.quoteExtraction?.vendor.name?.value == "Orchard Example Transport",
              reading.figures.charges.count == 3 else { throw MoveInputError.reference }
        let lines = ["Moving service: $5,000.00", "Credit: packing: -$300.00", "Fuel: $150.00"]
        for (n,line) in reading.figures.charges.enumerated() where line.needsReview {
            let step = try store.quoteReview(document)
            try store.saveQuoteReview(step, edit:.figure(path:line.id,value:lines[n]),context:context())
        }
        let source = try store.quoteReview(document)
        guard let extra = source.figures.addition else { throw MoveInputError.reference }
        let otherDevice = UUID()
        func secondPhone() -> CommandContext {
            let seed = context()
            return CommandContext(commandId: seed.commandId,deviceId: otherDevice, hlc: seed.nextHLC())
        }
        let first = try source.event(.figure(path:"total",value:"4,850"),context:context())
        let second = try source.event(.figure(path:"total",value:"5,850"),context:secondPhone())
        let fee = try source.event(.figure(path:extra.id,value:"Parking: $95"),context:context())
        let other = try source.event(.figure(path:extra.id,value:"Parking: $95"),context:secondPhone())
        try store.appendNative([first,second,fee,other])
    }

    /// The same estimate on two offline devices. Only the second
    /// reader sees the revised pickup in the picture on page two.
    /// Use the exact fixture bytes. The vendor name is intentionally
    /// absent from the committed reading if the OCR pass is unavailable.
    public static func offlineDates(document: UUID, sample: Data, store: HouseholdStore,
                                    context: () -> CommandContext) throws {
        let reading = try store.quoteReview(document)
        guard reading.document.sha256 == DocumentBlobStore.sha256Hex(sample),
              reading.document.byteCount == sample.count, reading.document.pageCount == 2
        else { throw MoveInputError.reference }
        func day(_ month: Int, _ day: Int, on page: Int) -> QuoteStopChange {
            let date = CalendarDate(year: 2028, month: month, day: day)
            return .record(.init(earliestOn: date, latestOn: date, flexibility: .exact), page: page)
        }
        let first = try reading.event(.schedule(.init(pickup: day(2, 29, on: 1),
                                                     delivery: day(3, 4, on: 1))), context: context())
        let seed = context()
        let second = try reading.event(.schedule(.init(pickup: day(3, 1, on: 2))),
                                       context: .init(commandId: seed.commandId, deviceId: UUID(), hlc: seed.nextHLC()))
        try store.appendNative([first, second])
    }

    public static func attachCountOffer(to move: UUID, document: UUID, store: HouseholdStore,
                                        context: () -> CommandContext) throws {
        guard let board = try store.moveBoard(id: move), board.offers.isEmpty,
              board.documents.contains(where: { $0.id == document }) else { throw MoveInputError.reference }
        let reading = try OfferReading(pasted: offerPages[0])
        try store.saveMoveAction(.offer(reading.terms, kind: .estimate, baseline: nil, document: document),
                                 moveID: move, householdID: board.move.householdId,
                                 context: context(), custody: context())
    }

    private static func crewConflict(on day: CalendarDate, store: HouseholdStore,
                                     board: () throws -> MoveBoard, context: () throws -> CommandContext) throws {
        let saved = try CrewMoment(local: "\(day) 12:45", zone: "seattle")
        func mark(_ activity: CrewStampActivity, _ local: String, correcting: Bool = false) throws -> CrewStamp {
            try CrewMoment(local: "\(day) \(local)", zone: "seattle").mark(
                activity, source: correcting ? .corrected : .entered,
                now: Date(timeIntervalSince1970: Double(saved.minute * 60)))
        }
        func active(_ current: MoveBoard) throws -> CrewSeries {
            guard let log = current.crewLogs.first else { throw CrewError.incomplete }
            return log
        }
        func write(_ value: CrewCommand) throws {
            try store.appendNative([board().record(.crew(value), context: context())])
        }
        try write(.start(mark(.work, "09:05")))
        let end = try mark(.end, "12:28")
        for stamp in try [mark(.pause, "10:22"), mark(.drive, "11:07"), mark(.work, "10:37"),
                          mark(.wait, "11:32"), mark(.work, "11:44"), end] {
            try write(.edit(active(board()), .mark(stamp)))
        }
        var bill = CrewBillInput()
        bill.recording = .nearest
        bill.minimum = "1h"
        bill.outside = "0"
        bill.drive = .include
        bill.basis = .crew
        bill.rate = "180"
        bill.chargedMinutes = "3:30"
        bill.chargedAmount = "630"
        try write(.edit(active(board()), .details(.wholeMove, offer: nil, terms: bill.terms())))
        let original = try board()
        let snapshot = try active(original)
        let corrected = try original.record(.crew(.edit(snapshot, .correct(end, with: mark(.end, "12:30", correcting: true)))), context: context())
        bill.wait = .include
        let other = try original.record(.crew(.edit(snapshot, .details(.wholeMove, offer: nil, terms: bill.terms()))), context: context())
        try store.appendNative([corrected, other])
    }

    /// 201 individually catalogued volumes across 21 cartons plus four
    /// groups of loose belongings. Batched for startup, using the same
    /// commands, box inspections and projections as ordinary households.
    private static func largeMove(room: UUID, store: HouseholdStore, board: () throws -> MoveBoard,
                                  context: () -> CommandContext) throws {
        let start = try board()
        let volumes = (1...201).map { InventoryLine(String(format: "Archive volume %03d", $0), size: .book) }
        let groups = [InventoryLine("Dining chair", quantity: 6, size: .chair),
                      InventoryLine("Lamp", quantity: 12, size: .small, fragile: true),
                      InventoryLine("Framed print", quantity: 24, size: .small, fragile: true),
                      InventoryLine("Stool", quantity: 4, size: .chair)]
        try store.appendNative(start.addList(volumes + groups, roomID: room, acceptDuplicates: false, context: context()))
        let catalog = try board()
        let books = catalog.items.filter { $0.label.hasPrefix("Archive volume") }
        guard books.count == volumes.count, let chairs = catalog.items.first(where: { $0.quantity == 6 }) else {
            throw MoveInputError.reference
        }
        var cartons = [EventEnvelope]()
        for first in stride(from: 0, to: books.count, by: 10) {
            let group = books[first...].prefix(10)
            let box = try BoxCommands.addBox(householdId: catalog.move.householdId, homeId: catalog.move.originHomeId,
                roomId: room, number: first / 10 + 1, contentsSummary: "Archive", fragile: false, captureIds: [],
                itemIds: group.map(\.id), context: context())
            cartons.append(box.envelope)
        }
        try store.appendNative(cartons)
        let ready = try board()
        let index = StickerIndex(ready)
        guard let row = index.lines.first(where: { $0.id.id == chairs.id }) else { throw StickerError.stale }
        var stickers = StickerReview(row, index: index)
        stickers.text = "B-001, B-002, B-003, B-004, B-005, B-006"
        stickers.checked = true
        try store.appendNative([ready.record(.stickers(stickers), context: context()),
                          ready.record(.condition(chairs.id, .item, .beforeLoading,
                                                  detail: "All six backs intact", capture: nil), context: context()),
                          ready.record(.stage(.pickup), context: context())])
        func check(_ current: MoveBoard, arriving: Bool) throws {
            var records = [EventEnvelope]()
            for box in current.boxes {
                if arriving && box.number == 21 { continue }
                let inspection = try BoxInspection(current, boxID: box.id)
                let checked = inspection.eligible.dropFirst(arriving && box.number == 1 ? 3 : 0)
                records += try inspection.checked(Set(checked.map(\.id)), in: current, context: context())
                let handoff: MoveAction = .condition(box.id, .box, arriving ? .received : .loaded, detail: nil, capture: nil)
                records += try current.batch(handoff, context: context(), custody: context())
            }
            for item in current.items where item.quantity > 1 {
                if item.id == chairs.id && arriving {
                    let tally = PieceTally(expected: 6, present: 4, damaged: 1, missing: 1)
                    records.append(try current.record(.condition(item.id, .item, .countedDelivery, detail: "One cracked back",
                                                                capture: nil, tally: tally), context: context()))
                } else {
                    records.append(try current.record(.condition(item.id, .item, arriving ? .received : .loaded,
                                                                 detail: nil, capture: nil), context: context()))
                }
            }
            try store.appendNative(records)
        }
        try check(board(), arriving: false)
        try store.appendNative([board().record(.stage(.delivery), context: context())])
        try check(board(), arriving: true)
        let end = try board()
        try store.appendNative([end.record(.condition(books[0].id, .item, .damaged, detail: "Cover bent", capture: nil), context: context()),
                          end.record(.condition(books[1].id, .item, .missing, detail: nil, capture: nil), context: context())])
    }
}
#endif
