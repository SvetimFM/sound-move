#if DEBUG
import CoreGraphics
import CoreText
import Foundation
import HomerContracts
import HomerData
import HomerDomain
import HomerGateway
import ImageIO
import UniformTypeIdentifiers

/// DEBUG-only: seeds demo data so screens can be screenshotted without going through their
/// normal flow by hand (docs/briefs/phase-1a-household-log-and-sync.md "Practical notes";
/// extended for docs/briefs/phase-1c-capture-and-encrypted-blobs.md). `--homer-fake-sync`
/// (checked in `AppEnvironment`) similarly gives the sync-status indicator something other than
/// "no iCloud account" to show, which is all a simulator ever has.
///
/// - `--homer-seed-demo-move`: a move between two homes, so "Move home" can be screenshotted.
/// - `--homer-seed-demo-fit`: the same move, a sized (studio) destination, and a confirmed
///   inventory that exceeds its comfortable capacity, so "Will it fit?" and "Make everything
///   fit" (docs/briefs/phase-2b-make-everything-fit.md) are both screenshottable - the latter via
///   `--homer-screenshot-make-everything-fit` (`MoveHomeView`'s own DEBUG branch).
/// - `--homer-seed-demo-capture`: the same move, plus one room and one photographed capture (a
///   generated test image - the simulator has no camera - fed through the exact same
///   `AppEnvironment.addCapture` pipeline the PhotosPicker import path uses, tagged
///   `source: .photoLibrary` accordingly), so the rooms list and a room's capture grid can be
///   screenshotted. `RootView` reads this seeded state back to decide which screen to show -
///   see its `--homer-screenshot-rooms`/`--homer-screenshot-captures` handling.
///
/// `--homer-seed-demo-capture` needs a *signed* build (`pnpm ios:build`'s unsigned one is enough
/// for `--homer-seed-demo-move`, but not this): `HouseholdKeyStore` touches the Keychain, which
/// fails with `errSecMissingEntitlement` without a real code signature, even in the simulator.
/// This is a property of the Keychain, not of `HOMER_CLOUDKIT_ENTITLED` - unlike CloudKit, an
/// unsigned build can't paper over it with a null implementation, since the key genuinely has
/// nowhere else to live. `CODE_SIGN_STYLE: Automatic` already in this project signs
/// locally ("Sign to Run Locally") whenever `xcodebuild`/Xcode is left to do it, so leaving off
/// `CODE_SIGNING_ALLOWED=NO` is all a local run needs.
enum DebugLaunchSupport {
    @MainActor
    static func applyIfRequested(environment: AppEnvironment) async {
        let arguments = ProcessInfo.processInfo.arguments
        #if HOMER_REHEARSAL
        if arguments.contains("--homer-seed-inbox") {
            try? Rehearsal.prepareSharedItems()
            environment.refreshInbox()
        } else if arguments.contains("--homer-seed-inbox-pdfs") {
            try? Rehearsal.prepareSharedPDFs()
            environment.refreshInbox()
        }
        #endif
        if arguments.contains("--homer-seed-seattle-weekday") || arguments.contains("--homer-seed-seattle-labels")
            || arguments.contains("--homer-seed-seattle-kept-home") || arguments.contains("--homer-seed-seattle-kept-pickup")
            || arguments.contains("--homer-seed-seattle-packing") || arguments.contains("--homer-seed-seattle-letter")
            || arguments.contains("--homer-seed-seattle-four-days") || arguments.contains("--homer-seed-seattle-carton")
            || arguments.contains("--homer-seed-seattle-transport") || arguments.contains("--homer-seed-seattle-dispute")
            || arguments.contains("--homer-seed-seattle-partial")
            || arguments.contains("--homer-seed-seattle-handoff") || arguments.contains("--homer-seed-seattle-247")
            || arguments.contains("--homer-seed-seattle-shortlist") || arguments.contains("--homer-seed-seattle-home")
            || arguments.contains("--homer-seed-seattle-comparison") || arguments.contains("--homer-seed-seattle-crew")
            || arguments.contains("--homer-seed-seattle-hours") || arguments.contains("--homer-seed-seattle-counts")
            || arguments.contains("--homer-seed-seattle-bids") || arguments.contains("--homer-seed-seattle-figures") {
            guard arguments.contains("--homer-fake-sync") else { return }
            let example: SeattleDemo.Route
            if arguments.contains("--homer-seed-seattle-weekday") { example = .weekday }
            else if arguments.contains("--homer-seed-seattle-kept-home") { example = .keptHome }
            else if arguments.contains("--homer-seed-seattle-kept-pickup") { example = .keptPickup }
            else if arguments.contains("--homer-seed-seattle-four-days") { example = .fourDays }
            else if arguments.contains("--homer-seed-seattle-labels") { example = .labels }
            else if arguments.contains("--homer-seed-seattle-letter") { example = .letter }
            else if arguments.contains("--homer-seed-seattle-packing") { example = .packing }
            else if arguments.contains("--homer-seed-seattle-carton") { example = .carton }
            else if arguments.contains("--homer-seed-seattle-partial") { example = .partialShipment }
            else if arguments.contains("--homer-seed-seattle-figures") { example = .figures }
            else if arguments.contains("--homer-seed-seattle-bids") { example = .bids }
            else if arguments.contains("--homer-seed-seattle-counts") { example = .counts }
            else if arguments.contains("--homer-seed-seattle-hours") { example = .rates }
            else if arguments.contains("--homer-seed-seattle-crew") { example = .crew }
            else if arguments.contains("--homer-seed-seattle-comparison") { example = .comparison }
            else if arguments.contains("--homer-seed-seattle-home") { example = .home }
            else if arguments.contains("--homer-seed-seattle-shortlist") { example = .shortlist }
            else if arguments.contains("--homer-seed-seattle-247") { example = .large }
            else if arguments.contains("--homer-seed-seattle-handoff") { example = .handoff }
            else { example = arguments.contains("--homer-seed-seattle-transport") ? .transport : .dispute }
            let today = CalendarDate.civil(Date())
            guard let move = try? SeattleDemo.seed(example, store: environment.store, today: today,
                                                   context: { environment.context() }) else { return }
            if example == .letter && arguments.contains("--homer-fake-gateway") {
                let bytes = renderPDF(pages: ["Practice only. Private notes. Keep out of the packet.",
                                              "Practice only. Furniture repair estimate for one chair.",
                                              "Practice only. Other customer. Keep out of the packet."])
                _ = try? await environment.importDocument(data: bytes, moveId: move, channel: .fileImport)
            }
            if example == .figures && arguments.contains("--homer-fake-gateway") {
                let bytes: Data
                if arguments.contains("--homer-seed-offline-dates") {
                    guard let revision = try? TwoPageQuote.datePDF() else { return }
                    bytes = revision
                } else if arguments.contains("--homer-seed-printed-revision") {
                    guard let revision = try? TwoPageQuote.pdf() else { return }
                    bytes = revision
                } else {
                    bytes = renderPDF(pages: FakeGatewayClient.figurePages)
                }
                if let id = try? await environment.importDemoDocument(data: bytes, moveId: move, channel: .fileImport) {
                    if arguments.contains("--homer-seed-offline-dates") {
                        try? SeattleDemo.offlineDates(document: id, sample: bytes, store: environment.store, context: { environment.context() })
                    } else if arguments.contains("--homer-seed-offline-prices") {
                        try? SeattleDemo.offlinePrices(document:id,store:environment.store,context:{ environment.context() })
                    }
                }
            }
            if example == .counts && arguments.contains("--homer-fake-gateway") {
                let bytes = renderPDF(pages: SeattleDemo.offerPages)
                if let id = try? await environment.importDocument(data: bytes, moveId: move, channel: .fileImport) {
                    try? SeattleDemo.attachCountOffer(to: move, document: id, store: environment.store, context: { environment.context() })
                }
            }
            if example == .comparison {
                try? SeattleDemo.addComparisonPhotos(
                    move: move, store: environment.store, storage: environment.captureBlobStore, context: { environment.context() })
                #if HOMER_REHEARSAL
                if arguments.contains("--homer-seed-offline-files") {
                    try? await Rehearsal.prepareOfflineFile(move, in: environment)
                }
                #endif
            }
            // Signed builds can also exercise the actual PDF import, one-time
            // line selection and field-by-field source pages using fictional data.
            if example == .transport && arguments.contains("--homer-fake-gateway") {
                let bytes = TextPDFRenderer.render(title: "Moving Help booking", bodyText: """
                Service: loading
                Service date: \(today.shifted(21))
                Service city: Seattle
                3 movers for 4 hours
                Service address: 725 Example Street
                Reservation ID: SAMPLE38943
                Total: $392.00
                """)
                if let id = try? await environment.importDocument(data: bytes, moveId: move, channel: .fileImport) {
                    try? await environment.answerDocumentClassification(documentId: id, kind: .laborBooking)
                }
            }
        } else if arguments.contains("--homer-seed-demo-quote-and-inventory") {
            // docs/briefs/phase-1d-wiring.md exit criteria: "a seeded quote" and "seeded items" in
            // the same run, so the quote card's "Differences from your inventory" section and
            // move home's attention cards both have something real to show. Confirms a few items
            // in the origin home first (reusing the inventory-review seed's own fake-gateway
            // batch), then imports the demo quote - whose listed inventory (a sofa, 12 boxes of
            // books) deliberately doesn't match that batch (a blue sofa, 6 boxes, a floor lamp),
            // so the comparison finds a genuine gap ("Floor lamp" missing) rather than a clean
            // match. Importing the quote last also means `AppEnvironment.verifyVendorIfNeeded`/
            // `recomputeQuoteAnalysis` run with the household's items already in place.
            await seedDemoInventoryReviewIfNeeded(environment: environment, confirmAll: true, captureCount: 2, rescanAfterConfirming: false)
            await seedDemoQuoteIfNeeded(environment: environment)
        } else if arguments.contains("--homer-seed-demo-quote") {
            await seedDemoQuoteIfNeeded(environment: environment)
        } else if arguments.contains("--homer-seed-demo-quote-confirmed") {
            // Fix round 1 exit criteria screenshot ("the same card after confirming, badge
            // gone"): seeds the same demo quote, then confirms its quoteType review item exactly
            // the way `QuoteSourceSheetView`'s "Confirm" button does - there is no UI automation
            // in this environment to tap through to that sheet by hand.
            await seedDemoQuoteConfirmedIfNeeded(environment: environment)
        } else if arguments.contains("--homer-seed-demo-inventory-review") {
            await seedDemoInventoryReviewIfNeeded(
                environment: environment,
                confirmAll: arguments.contains("--homer-screenshot-room-total"),
                // Fix round 1 item 8: 14 captures instead of 2, so "Find items" (capped at 10)
                // leaves 4 unscanned and the review screen's "Scanned 10 of 14 photos... Scan
                // the rest" is actually screenshottable.
                captureCount: arguments.contains("--homer-screenshot-scan-progress") ? 14 : 2,
                // Fix round 1 item 7: confirms the first run's items, then runs "Find items"
                // again on the same photos (the fake gateway always returns the same three
                // canned items) so the second, still-pending batch is flagged "Already in your
                // inventory".
                rescanAfterConfirming: arguments.contains("--homer-screenshot-already-scanned"),
            )
        } else if arguments.contains("--homer-seed-demo-roomplan") {
            // RoomPlan 1 (docs/briefs/roomplan-1-capture-per-room.md exit criteria: "review
            // showing a measured candidate from seeded synthetic data"). The simulator has no
            // LiDAR, so this builds a `CapturedRoomMirror` directly (RoomPlan-free, the same
            // mirror `RoomPlanSummaryMapperTests` feeds fixtures) rather than a real scan, then
            // runs it through the real `AppEnvironment.scanRoomPlan` pipeline - storage,
            // mapping, measured-candidate building - exactly as a real scan would.
            await seedDemoRoomPlanIfNeeded(environment: environment)
        } else if arguments.contains("--homer-seed-demo-capture") {
            await seedDemoCaptureIfNeeded(environment: environment)
        } else if arguments.contains("--homer-screenshot-document-downloading") {
            // docs/briefs/testflight-document-sync-and-household-setup.md: seeds the same demo
            // quote `--homer-seed-demo-quote` does (needs `--homer-fake-gateway` too), then
            // removes just the local blob file - simulating a second device that has this
            // document's events (so the quote card renders fully) but hasn't downloaded its PDF
            // yet. `QuoteCardView`'s own screenshot flag handling opens the source sheet.
            await seedDemoQuoteIfNeeded(environment: environment)
            // `importDocument`'s own commits each fire `triggerSync()` fire-and-forget
            // (`AppEnvironment.triggerSync`'s own doc comment: "without waiting for it"), which
            // uploads this device's own blob into its own `--homer-fake-sync` cloud - a brief
            // pause lets every one of those in-flight passes actually finish uploading *before*
            // the purge below, so a later one doesn't turn around and redownload the very blob
            // this seed just removed (this device is both the uploader and, for this scenario,
            // standing in for the device that hasn't downloaded it yet).
            try? await Task.sleep(nanoseconds: 800_000_000)
            if let move = try? environment.store.moves().first, let document = environment.documents(moveId: move.id).first {
                try? environment.documentBlobStore.purgeLocalFile(documentId: document.id)
            }
        } else if arguments.contains("--homer-screenshot-document-could-not-open") {
            // Fix round 1 items M1/L3 (security review): "Couldn't open this document" -
            // tampers the local blob after a normal import, the same corruption
            // `DocumentBlobStoreTests` simulates at the unit level, so `QuoteSourceSheetView`'s
            // own screenshot flag (`QuoteCardView`'s handling) opens the source sheet onto a
            // genuine `DocumentDisplayOutcome.couldNotOpen`, not a hand-built state.
            await seedDemoQuoteIfNeeded(environment: environment)
            try? await Task.sleep(nanoseconds: 800_000_000)  // let the same in-flight sync passes `--homer-screenshot-document-downloading` waits out finish first.
            if let move = try? environment.store.moves().first, let document = environment.documents(moveId: move.id).first,
                var ciphertext = try? environment.documentBlobStore.loadCiphertext(documentId: document.id)
            {
                ciphertext[ciphertext.count - 1] ^= 0xFF
                try? environment.documentBlobStore.saveDownloadedCiphertext(ciphertext, documentId: document.id)
            }
        } else if arguments.contains("--homer-seed-demo-local-only-household") {
            // docs/briefs/testflight-document-sync-and-household-setup.md: the "quiet notice"
            // screenshot - a household started fresh on this device and still unconfirmed, with
            // a move seeded so `MoveHomeView` (where the notice shows) has something to render.
            seedDemoMoveIfNeeded(environment: environment)
            if let householdId = try? environment.store.household()?.id {
                try? environment.store.markHouseholdLocalOnlyUnconfirmed(householdId: householdId)
            }
        } else if arguments.contains("--homer-screenshot-household-chooser-this-device") {
            // Fix round 1 (M3): the chooser's "This device" row, and (combined with
            // `--homer-screenshot-household-switch-confirm`, checked by `HouseholdChooserView`
            // itself) the "use the household from iCloud" confirmation - see
            // `AppEnvironment.seedHouseholdChooserThisDeviceScreenshot`'s own doc comment for why
            // this seeds state directly rather than waiting out the real timing.
            seedDemoMoveIfNeeded(environment: environment)
            environment.seedHouseholdChooserThisDeviceScreenshot()
        } else if arguments.contains("--homer-seed-demo-move") {
            seedDemoMoveIfNeeded(environment: environment)
        } else if arguments.contains("--homer-seed-demo-quarantined-import") {
            await seedDemoQuarantinedImportIfNeeded(environment: environment)
        } else if arguments.contains("--homer-seed-demo-fit") {
            await seedDemoFitIfNeeded(environment: environment)
        } else if arguments.contains("--homer-seed-demo-compare-quotes") {
            // Phase 2a (docs/briefs/phase-2a-compare-quotes.md "DEBUG seed: three synthetic
            // quotes for one move... so the lead can take screenshots").
            await seedDemoCompareQuotesIfNeeded(environment: environment)
        } else if arguments.contains("--homer-seed-demo-packing") {
            // Core 3 (docs/briefs/core-2-3-packing.md): a move with its date window already set
            // (`makeDemoMove`'s own, three weeks ahead), a garage and a living room each with a moving
            // item, and one fragile item with disassembly notes - so the packing timeline card
            // (two rooms to order and date), the tricky-items section on the living room's
            // screen, and "How to pack this" all have something real to show.
            await seedDemoPackingIfNeeded(environment: environment)
        } else if arguments.contains("--homer-seed-demo-boxes") {
            // Phase 2d-2 (docs/briefs/phase-2d-diy-and-container-moves.md part 2d-2 "DEBUG seeds
            // and flags for the box manifest, the label PDF preview and the briefing").
            await seedDemoBoxesIfNeeded(environment: environment)
        }
    }

    /// `--homer-seed-demo-fit` (docs/briefs/phase-2b-make-everything-fit.md "DEBUG seed": "a demo
    /// inventory over capacity, plus destination size, for screenshots"). Gives the destination a
    /// studio-sized `home.size_set` (comfortable capacity ~150-250 ft³, `HomeCapacityEstimator`),
    /// then confirms a handful of items directly (`ItemCommands.confirmItem`, not the
    /// fake-gateway review flow - this needs specific, deterministic volumes the canned gateway
    /// response doesn't have) that sum to roughly 270-360 ft³, comfortably past that capacity -
    /// "Will it fit?" shows `over`. One item sits in a garage room and one is labeled "Guest
    /// mattress", so "Make everything fit"'s own ranking boosts (garage/storage, guest-or-spare)
    /// are visible on the resulting screenshot too.
    @MainActor
    private static func seedDemoFitIfNeeded(environment: AppEnvironment) async {
        guard let householdId = try? environment.store.household()?.id else { return }
        do {
            let existingMove = try environment.store.moves().first
            let move = try existingMove ?? makeDemoMove(householdId: householdId, environment: environment)

            if try environment.store.homes().first(where: { $0.id == move.destinationHomeId })?.size == nil {
                let sizeEnvelopes = try Commands.setHomeSize(
                    householdId: householdId, homeId: move.destinationHomeId, bedrooms: 0,
                    floorArea: AreaRange(lowSqFt: 450, highSqFt: 600, confidence: 0.4, method: "size_band"),
                    hasGarage: false, hasBasement: false, hasStorageUnit: false, context: environment.context(),
                )
                try environment.commit(sizeEnvelopes)
            }

            let existingRooms = try environment.store.rooms(homeId: move.originHomeId)
            let livingRoom = try existingRooms.first { $0.kind == .living } ?? environment.addRoom(homeId: move.originHomeId, name: "Living room", kind: .living)
            let garage = try existingRooms.first { $0.kind == .garage } ?? environment.addRoom(homeId: move.originHomeId, name: "Garage", kind: .garage)

            if try environment.store.items(homeId: move.originHomeId).isEmpty {
                try confirmDemoFitItem(
                    environment: environment, householdId: householdId, homeId: move.originHomeId, roomId: livingRoom.id,
                    label: "Sectional sofa", category: .furniture, lowCuFt: 90, highCuFt: 110, lowLb: 250, highLb: 320,
                )
                try confirmDemoFitItem(
                    environment: environment, householdId: householdId, homeId: move.originHomeId, roomId: garage.id,
                    label: "Garage shelving", category: .furniture, lowCuFt: 50, highCuFt: 70, lowLb: 80, highLb: 120,
                )
                try confirmDemoFitItem(
                    environment: environment, householdId: householdId, homeId: move.originHomeId, roomId: livingRoom.id,
                    label: "Guest mattress", category: .furniture, lowCuFt: 45, highCuFt: 60, lowLb: 60, highLb: 90,
                )
                try confirmDemoFitItem(
                    environment: environment, householdId: householdId, homeId: move.originHomeId, roomId: livingRoom.id,
                    label: "Dining table", category: .furniture, lowCuFt: 45, highCuFt: 60, lowLb: 100, highLb: 150,
                )
                try confirmDemoFitItem(
                    environment: environment, householdId: householdId, homeId: move.originHomeId, roomId: livingRoom.id,
                    label: "Moving boxes, medium", category: .boxes, quantity: 10, lowCuFt: 40, highCuFt: 60, lowLb: 150, highLb: 250,
                )
            }
        } catch {
            // Screenshots just show whatever state resulted; never crash a DEBUG build over it.
        }
    }

    /// Confirms one item directly, the same shape `ItemCommands.confirmItem` always produces, but
    /// with hand-picked volumes rather than a (fake-)gateway proposal's candidates - this seed
    /// needs specific numbers to land the demo home reliably over capacity, not whatever the
    /// canned review response happens to return. `modelProvenance` is empty (there is no real
    /// model run behind this DEBUG-only data) - the envelope still validates, since `confirmItem`
    /// always appends the user's own confirmation provenance too, so `provenance` is never empty.
    @MainActor
    private static func confirmDemoFitItem(
        environment: AppEnvironment, householdId: UUID, homeId: UUID, roomId: UUID, label: String, category: ItemCategory,
        quantity: Int = 1, lowCuFt: Double, highCuFt: Double, lowLb: Double, highLb: Double,
    ) throws {
        let (_, envelope) = try ItemCommands.confirmItem(
            householdId: householdId, homeId: homeId, roomId: roomId, label: label, category: category,
            quantity: quantity, quantityIsEstimate: quantity > 1,
            volume: VolumeRange(lowCuFt: lowCuFt, highCuFt: highCuFt, confidence: 0.6, method: "category_prior"),
            weight: WeightRange(lowLb: lowLb, highLb: highLb, confidence: 0.6, method: "category_prior"),
            dimensionRange: nil, fragile: false, disassemblyNotes: nil, modelProvenance: [], proposalId: UUID(),
            context: environment.context(),
        )
        try environment.commit([envelope])
    }

    /// `--homer-seed-demo-packing` (docs/briefs/core-2-3-packing.md Core 3): a garage (rarely
    /// used - packs first) and a living room (packs later), each with a moving item, plus a
    /// fragile item with disassembly notes in the living room - so the packing timeline orders
    /// and dates two real rooms, and the living room's own "Needs a little extra care" section
    /// and "How to pack this" have a genuine tricky item to show.
    @MainActor
    private static func seedDemoPackingIfNeeded(environment: AppEnvironment) async {
        guard let householdId = try? environment.store.household()?.id else { return }
        do {
            let existingMove = try environment.store.moves().first
            let move = try existingMove ?? makeDemoMove(householdId: householdId, environment: environment)

            let existingRooms = try environment.store.rooms(homeId: move.originHomeId)
            let livingRoom = try existingRooms.first { $0.kind == .living } ?? environment.addRoom(homeId: move.originHomeId, name: "Living room", kind: .living)
            let garage = try existingRooms.first { $0.kind == .garage } ?? environment.addRoom(homeId: move.originHomeId, name: "Garage", kind: .garage)

            guard try environment.store.items(homeId: move.originHomeId).isEmpty else { return }
            try confirmDemoFitItem(
                environment: environment, householdId: householdId, homeId: move.originHomeId, roomId: garage.id,
                label: "Garage shelving", category: .furniture, lowCuFt: 20, highCuFt: 30, lowLb: 40, highLb: 60,
            )
            try confirmDemoPackingItem(
                environment: environment, householdId: householdId, homeId: move.originHomeId, roomId: livingRoom.id,
                label: "Framed mirror", category: .decor, lowCuFt: 2, highCuFt: 4, lowLb: 10, highLb: 25,
                fragile: true, disassemblyNotes: nil,
            )
            try confirmDemoPackingItem(
                environment: environment, householdId: householdId, homeId: move.originHomeId, roomId: livingRoom.id,
                label: "Tall bookshelf", category: .furniture, lowCuFt: 15, highCuFt: 25, lowLb: 60, highLb: 110,
                fragile: false, disassemblyNotes: "Shelves and back panel detach; keep the screws in a labeled bag.",
            )
        } catch {
            // Screenshots just show whatever state resulted; never crash a DEBUG build over it.
        }
    }

    /// `confirmDemoFitItem`'s own shape, with `fragile`/`disassemblyNotes` actually set - kept as
    /// its own function rather than widening every existing call site's argument list.
    @MainActor
    private static func confirmDemoPackingItem(
        environment: AppEnvironment, householdId: UUID, homeId: UUID, roomId: UUID, label: String, category: ItemCategory,
        lowCuFt: Double, highCuFt: Double, lowLb: Double, highLb: Double, fragile: Bool, disassemblyNotes: String?,
    ) throws {
        let (_, envelope) = try ItemCommands.confirmItem(
            householdId: householdId, homeId: homeId, roomId: roomId, label: label, category: category,
            quantity: 1, quantityIsEstimate: false,
            volume: VolumeRange(lowCuFt: lowCuFt, highCuFt: highCuFt, confidence: 0.6, method: "category_prior"),
            weight: WeightRange(lowLb: lowLb, highLb: highLb, confidence: 0.6, method: "category_prior"),
            dimensionRange: nil, fragile: fragile, disassemblyNotes: disassemblyNotes, modelProvenance: [], proposalId: UUID(),
            context: environment.context(),
        )
        try environment.commit([envelope])
    }

    /// A damaged PDF has a precise warning on the first failed read.
    /// Exercise the real local importer with fictional bytes.
    @MainActor
    private static func seedDemoQuarantinedImportIfNeeded(environment: AppEnvironment) async {
        guard let householdId = try? environment.store.household()?.id else { return }
        do {
            let existingMove = try environment.store.moves().first
            let move = try existingMove ?? makeDemoMove(householdId: householdId, environment: environment)
            guard try environment.store.undeliverableImports(householdId: householdId).isEmpty else { return }

            let corruptData = Data("not actually a pdf".utf8)
            _ = try? await environment.importDocument(data: corruptData, moveId: move.id, channel: .fileImport)
        } catch {
            // Screenshots just show whatever state resulted; never crash a DEBUG build over it.
        }
    }

    /// `--homer-screenshot-multiple-households` (docs/briefs/testflight-document-sync-and-
    /// household-setup.md): a discovery backed by an `InMemoryCloud` seeded with two distinct,
    /// already-"synced" households, each with a different amount of content - so the chooser has
    /// two genuinely different rows to show, with no real iCloud account needed. Built with the
    /// real `Commands`/`DocumentCommands`, the same way every other seed in this file goes
    /// through the real pipeline rather than hand-built projections.
    static func makeFakeMultipleHouseholdsDiscovery() -> any HouseholdDiscovery {
        let cloud = InMemoryCloud()

        func context(deviceId: UUID = UUID(), millis: Int64) -> CommandContext {
            CommandContext(deviceId: deviceId, hlc: HLC(millis: millis, counter: 0))
        }

        // Household A: created earlier, moving to Chicago, two rooms, one quote.
        let seattle = Address(line1: "1200 2nd Ave", line2: nil, city: "Seattle", region: "WA", postalCode: "98101", country: "US", latitude: nil, longitude: nil)
        let chicago = Address(line1: "233 S Wacker Dr", line2: nil, city: "Chicago", region: "IL", postalCode: "60606", country: "US", latitude: nil, longitude: nil)
        let createdA = try? Commands.createHousehold(context: context(millis: 1_700_000_000_000))
        if let createdA {
            let householdIdA = createdA[0].householdId
            var envelopes = createdA
            if let homeA = try? Commands.addHome(householdId: householdIdA, address: seattle, kind: .house, context: context(millis: 1_700_000_000_100)),
                let homeB = try? Commands.addHome(householdId: householdIdA, address: chicago, kind: .apartment, context: context(millis: 1_700_000_000_200)),
                case .homeAdded(let originPayload) = homeA[0].event, case .homeAdded(let destinationPayload) = homeB[0].event
            {
                envelopes += homeA + homeB
                if let move = try? Commands.createMove(
                    householdId: householdIdA, originHomeId: originPayload.homeId, destinationHomeId: destinationPayload.homeId,
                    dateWindow: nil, captureIntent: nil, context: context(millis: 1_700_000_000_300),
                ) {
                    envelopes += move
                }
                if let room = try? Commands.addRoom(householdId: householdIdA, homeId: originPayload.homeId, name: "Living room", kind: .living, context: context(millis: 1_700_000_000_400)) {
                    envelopes += room
                }
                if let room = try? Commands.addRoom(householdId: householdIdA, homeId: originPayload.homeId, name: "Kitchen", kind: .kitchen, context: context(millis: 1_700_000_000_500)) {
                    envelopes += room
                }
                if let document = try? DocumentCommands.recordDocumentReceived(
                    householdId: householdIdA, moveId: UUID(), sha256: String(repeating: "a", count: 64), pageCount: 1, byteCount: 100,
                    channel: .fileImport, receivedAt: Date(), context: context(millis: 1_700_000_000_600),
                ) {
                    envelopes.append(document)
                }
            }
            cloud.seedForTesting(envelopes)
        }

        // Household B: created more recently, no move yet - a plainer row to tell them apart by.
        if let createdB = try? Commands.createHousehold(context: context(millis: 1_750_000_000_000)) {
            cloud.seedForTesting(createdB)
        }

        return InMemoryHouseholdDiscovery(cloud: cloud)
    }

    /// `--homer-seed-demo-inventory-review` (combine with `--homer-fake-gateway`, docs/briefs/
    /// phase-1c-inventory-review.md Environment): seeds a move, a room and two photographed
    /// captures, then runs "Find items" for real through `FakeGatewayClient`'s canned
    /// three-item response, so the review screen is screenshottable
    /// (`--homer-screenshot-inventory-review`). Combined with `--homer-screenshot-room-total`,
    /// also confirms every eligible candidate, so the room's own total card has something to
    /// show.
    @MainActor
    private static func seedDemoInventoryReviewIfNeeded(environment: AppEnvironment, confirmAll: Bool, captureCount: Int, rescanAfterConfirming: Bool) async {
        guard let householdId = try? environment.store.household()?.id else { return }
        do {
            let existingMove = try environment.store.moves().first
            let move = try existingMove ?? makeDemoMove(householdId: householdId, environment: environment)

            let existingRooms = try environment.store.rooms(homeId: move.originHomeId)
            let room = try existingRooms.first ?? environment.addRoom(homeId: move.originHomeId, name: "Living room", kind: .living)

            let existingCaptures = try environment.store.captures(roomId: room.id)
            if existingCaptures.count < captureCount {
                for _ in existingCaptures.count..<captureCount {
                    _ = try await environment.addCapture(
                        rawImageData: makeTestImageData(), homeId: move.originHomeId, roomId: room.id,
                        moveId: move.id, custodyPoint: .survey, source: .photoLibrary,
                    )
                }
            }

            if rescanAfterConfirming {
                // Always runs both passes, even if a proposal already exists from a previous
                // launch - the point of this scenario is specifically the *second*, still-
                // pending batch.
                let firstPass = try await environment.findDemoItems(room: room, moveId: move.id)
                try confirmDemoItems(firstPass, in: room, moveID: move.id, using: environment)
                _ = try await environment.findDemoItems(room: room, moveId: move.id)
            } else if try environment.store.inventoryProposal(roomId: room.id) == nil {
                let proposal = try await environment.findDemoItems(room: room, moveId: move.id)
                if confirmAll {
                    try confirmDemoItems(proposal, in: room, moveID: move.id, using: environment)
                }
            }
        } catch {
            // Screenshots just show whatever state resulted; never crash a DEBUG build over it.
        }
    }

    @MainActor
    private static func confirmDemoItems(_ record: InventoryProposal, in room: RoomProjection, moveID: UUID, using environment: AppEnvironment) throws {
        let basis = try environment.store.walkthroughRoom(room, moveID: moveID)
        let ids = try basis.stored(record.id).together.map(\.id)
        if !ids.isEmpty { try environment.decideInventory(.confirm(ids), batchID: record.id, in: basis) }
    }

    /// `--homer-seed-demo-quote` (combine with `--homer-fake-gateway`, docs/briefs/
    /// phase-1b-ios-quote-flow.md Environment): seeds a move, then imports a generated demo PDF
    /// through the real import pipeline (`AppEnvironment.importDocument` - on-device text
    /// extraction, `FakeGatewayClient`'s canned classify/extract responses, the commit policy),
    /// so the quote card and its source sheet are screenshottable
    /// (`--homer-screenshot-quote`/`--homer-screenshot-quote-source` in `RootView`). The demo
    /// PDF's page text is exactly what `FakeGatewayClient.extractQuoteResponse`'s spans cite, so
    /// the on-device span re-verification genuinely passes rather than being faked twice.
    @MainActor
    private static func seedDemoQuoteIfNeeded(environment: AppEnvironment) async {
        guard let householdId = try? environment.store.household()?.id else { return }
        do {
            let existingMove = try environment.store.moves().first
            let move = try existingMove ?? makeDemoMove(householdId: householdId, environment: environment)

            if try environment.store.documents(moveId: move.id).isEmpty {
                _ = try await environment.importDemoDocument(data: makeDemoQuotePDFData(), moveId: move.id, channel: .fileImport)
            }
        } catch {
            // Screenshots just show whatever state resulted; never crash a DEBUG build over it.
        }
    }

    /// Confirms the demo quote's `quoteType` review item (always a review item in v1 - binding
    /// is a forced-review value - docs/briefs/phase-1d-wiring.md fix round 1 item 2) exactly the
    /// way the source sheet's own "Confirm" button does, so the "badge gone" screenshot is the
    /// real confirm flow, not a hand-built state.
    @MainActor
    private static func seedDemoQuoteConfirmedIfNeeded(environment: AppEnvironment) async {
        await seedDemoQuoteIfNeeded(environment: environment)
        guard let move = try? environment.store.moves().first else { return }
        guard let document = environment.documents(moveId: move.id).first else { return }
        guard let review = environment.reading(for: document),
              let candidate = review.proposal?.candidates.first(where: { $0.factPath == "quoteType" }) else { return }
        try? environment.recordQuoteEdit(.confirm(candidate), for: review)
    }

    /// The same four pages' worth of text `FakeGatewayClientTests`/`QuoteSpanVerificationTests`
    /// use in HomerGateway/HomerDomain, built as a real PDF via CoreGraphics/CoreText (no
    /// UIKit/AppKit needed) rather than a hand-rolled byte stream.
    private static func makeDemoQuotePDFData() -> Data {
        renderPDF(pages: [
            """
            Practice Cedar Movers
            USDOT# 99000002
            MC# 654321
            We are the carrier for this shipment.
            This is a binding estimate.
            charges are based on the actual weight of your shipment
            estimated weight: 8,200 lbs
            """,
            """
            Total: $2,450.00
            Base transportation charge .......... $2,000.00
            Fuel surcharge .......... $450.00
            Includes furniture pads and wrapping
            Packing materials not included
            Pickup window: Nov 3 - Nov 5, 2026
            Delivery window: Nov 8 - Nov 12, 2026
            Deposit required: $500.00
            """,
            """
            1 - Sofa
            12 - Boxes (books)
            Released Value Protection at $0.60 per pound per article.
            """,
            "Full refund if cancelled at least 7 days before the scheduled pickup date.",
        ])
    }

    /// Phase 2a's second demo quote: the same page shape as `makeDemoQuotePDFData`, with text
    /// matching `FakeGatewayClient.extractQuoteResponseCarrierNonbinding`'s spans verbatim.
    private static func makeDemoQuotePDFDataCarrierNonbinding() -> Data {
        renderPDF(pages: [
            """
            Practice Pine Van Lines
            USDOT# 99000003
            MC# 765432
            We are the carrier for this shipment.
            This is a nonbinding estimate.
            charges are based on the actual weight of your shipment
            estimated weight: 7,900 lbs
            """,
            """
            Total: $3,100.00
            Base transportation charge .......... $2,600.00
            Fuel surcharge .......... $500.00
            Pickup window: Nov 4 - Nov 6, 2026
            Delivery window: Nov 9 - Nov 13, 2026
            Deposit required: $300.00
            """,
            """
            1 - Sofa
            6 - Boxes (medium)
            1 - Floor lamp
            Full Value Protection included at no extra charge.
            """,
            "Full refund if cancelled at least 5 days before the scheduled pickup date.",
        ])
    }

    /// Phase 2a's third demo quote: text matching `FakeGatewayClient.
    /// extractQuoteResponseBrokerNonbindingLowMatch`'s spans verbatim - a broker, and a listed
    /// inventory (just a desk) that barely covers the household's own seeded items, so the
    /// comparison screen's inventory-match row genuinely computes low rather than being faked.
    private static func makeDemoQuotePDFDataBrokerNonbinding() -> Data {
        renderPDF(pages: [
            """
            Practice Harbor Brokers
            USDOT# 99000004
            MC# 876543
            We are a broker arranging your shipment.
            This is a nonbinding estimate.
            charges are based on the actual weight of your shipment
            estimated weight: 9,500 lbs
            """,
            """
            Total: $2,890.00
            Base transportation charge .......... $2,400.00
            Fuel surcharge .......... $490.00
            Pickup window: Nov 5 - Nov 7, 2026
            Delivery window: Nov 10 - Nov 15, 2026
            Deposit required: $200.00
            """,
            """
            1 - Desk
            Released Value Protection at $0.60 per pound per article.
            """,
            "Full refund if cancelled at least 3 days before the scheduled pickup date.",
        ])
    }

    /// Shared by every demo quote PDF builder above: one page per string, rendered via
    /// CoreGraphics/CoreText (no UIKit/AppKit needed, so this runs in a DEBUG-only Swift file
    /// with no simulator UI dependency).
    private static func renderPDF(pages: [String]) -> Data {
        let data = NSMutableData()
        let consumer = CGDataConsumer(data: data)!
        var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)
        let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil)!

        for pageText in pages {
            context.beginPDFPage(nil)
            let attributed = NSAttributedString(string: pageText, attributes: [.font: CTFontCreateWithName("Helvetica" as CFString, 14, nil)])
            let framesetter = CTFramesetterCreateWithAttributedString(attributed)
            let path = CGPath(rect: mediaBox.insetBy(dx: 40, dy: 40), transform: nil)
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: attributed.length), path, nil)
            CTFrameDraw(frame, context)
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }

    /// `--homer-seed-demo-compare-quotes` (docs/briefs/phase-2a-compare-quotes.md "DEBUG seed:
    /// three synthetic quotes for one move (carrier binding, carrier nonbinding, broker
    /// nonbinding with a low match and a minimum-valuation flag) through the fake gateway"):
    /// seeds the household's inventory first (the same confirmed batch `--homer-seed-demo-quote-
    /// and-inventory` uses - a blue sofa, 6 medium boxes, a floor lamp), then imports all three
    /// demo quotes through the real pipeline in order, so `AppEnvironment.verifyVendorIfNeeded`/
    /// `recomputeQuoteAnalysis` run against the household's items already being in place for
    /// every one of them, exactly like the single-quote seed above.
    @MainActor
    private static func seedDemoCompareQuotesIfNeeded(environment: AppEnvironment) async {
        guard let householdId = try? environment.store.household()?.id else { return }
        do {
            let existingMove = try environment.store.moves().first
            let move = try existingMove ?? makeDemoMove(householdId: householdId, environment: environment)
            await seedDemoInventoryReviewIfNeeded(environment: environment, confirmAll: true, captureCount: 2, rescanAfterConfirming: false)

            guard try environment.store.documents(moveId: move.id).isEmpty else { return }
            _ = try await environment.importDemoDocument(data: makeDemoQuotePDFData(), moveId: move.id, channel: .fileImport)
            _ = try await environment.importDemoDocument(data: makeDemoQuotePDFDataCarrierNonbinding(), moveId: move.id, channel: .fileImport)
            _ = try await environment.importDemoDocument(data: makeDemoQuotePDFDataBrokerNonbinding(), moveId: move.id, channel: .fileImport)
        } catch {
            // Screenshots just show whatever state resulted; never crash a DEBUG build over it.
        }
    }

    @MainActor
    private static func seedDemoMoveIfNeeded(environment: AppEnvironment) {
        // Reads the store directly, not `environment.household`/`environment.moves`: those are
        // only as fresh as `AppEnvironment`'s observation tasks have managed to run by now, which
        // `bootstrap()` does not wait for, while the store itself is already up to date the
        // moment `bootstrap()`'s own synchronous `append` calls return.
        guard let householdId = try? environment.store.household()?.id, (try? environment.store.moves().isEmpty) == true
        else {
            return
        }
        do {
            _ = try makeDemoMove(householdId: householdId, environment: environment)
        } catch {
            // Screenshots just show whatever state resulted; never crash a DEBUG build over it.
        }
    }

    /// A synthetic `CapturedRoomMirror` for the screenshot harness - a sofa and a table, the same
    /// shape as `RoomPlanSummaryMapperTests`' own "living-room" fixture, so the review screen has
    /// a believable measured candidate without a real scan.
    private static func makeDemoCapturedRoomMirror() -> CapturedRoomMirror {
        CapturedRoomMirror(
            floor: CapturedRoomMirror.Floor(widthM: 4.2672, lengthM: 3.5052),
            surfaces: [
                CapturedRoomMirror.Surface(kind: .wall, widthM: 4.2672, heightM: 2.4384),
                CapturedRoomMirror.Surface(kind: .wall, widthM: 3.5052, heightM: 2.4384),
                CapturedRoomMirror.Surface(kind: .window, widthM: 0.9144, heightM: 1.2192),
                CapturedRoomMirror.Surface(kind: .door, widthM: 0.9144, heightM: 2.0320),
            ],
            objects: [
                CapturedRoomMirror.Object(category: "sofa", widthM: 2.1946, lengthM: 0.9449, heightM: 0.8534, confidence: .high),
                CapturedRoomMirror.Object(category: "table", widthM: 1.2192, lengthM: 0.7620, heightM: 0.4572, confidence: .medium),
            ],
        )
    }

    @MainActor
    private static func seedDemoRoomPlanIfNeeded(environment: AppEnvironment) async {
        guard let householdId = try? environment.store.household()?.id else { return }
        do {
            let existingMove = try environment.store.moves().first
            let move = try existingMove ?? makeDemoMove(householdId: householdId, environment: environment)

            let existingRooms = try environment.store.rooms(homeId: move.originHomeId)
            let room = try existingRooms.first ?? environment.addRoom(homeId: move.originHomeId, name: "Living room", kind: .living)

            if try environment.store.inventoryProposal(roomId: room.id) == nil {
                let basis = try environment.store.roomSurveyBasis(room, moveID: move.id)
                _ = try await environment.scanRoomPlan(RoomSurvey(makeDemoCapturedRoomMirror()), in: basis)
            }
        } catch {
            // Screenshots just show whatever state resulted; never crash a DEBUG build over it.
        }
    }

    @MainActor
    private static func seedDemoCaptureIfNeeded(environment: AppEnvironment) async {
        guard let householdId = try? environment.store.household()?.id else { return }
        do {
            let existingMove = try environment.store.moves().first
            let move = try existingMove ?? makeDemoMove(householdId: householdId, environment: environment)

            let existingRooms = try environment.store.rooms(homeId: move.originHomeId)
            let room = try existingRooms.first ?? environment.addRoom(homeId: move.originHomeId, name: "Living room", kind: .living)

            let existingCaptures = try environment.store.captures(roomId: room.id)
            if existingCaptures.isEmpty {
                _ = try await environment.addCapture(
                    rawImageData: makeTestImageData(), homeId: move.originHomeId, roomId: room.id,
                    moveId: move.id, custodyPoint: .survey, source: .photoLibrary,
                )
            }
        } catch {
            // Screenshots just show whatever state resulted; never crash a DEBUG build over it.
        }
    }

    @MainActor
    @discardableResult
    private static func makeDemoMove(householdId: UUID, environment: AppEnvironment) throws -> MoveProjection {
        let seattle = Address(
            line1: "1200 2nd Ave", line2: nil, city: "Seattle", region: "WA",
            postalCode: "98101", country: "US", latitude: nil, longitude: nil,
        )
        let chicago = Address(
            line1: "233 S Wacker Dr", line2: nil, city: "Chicago", region: "IL",
            postalCode: "60606", country: "US", latitude: nil, longitude: nil,
        )

        let originEnvelopes = try Commands.addHome(
            householdId: householdId, address: seattle, kind: .house, context: environment.context(),
        )
        try environment.commit(originEnvelopes)
        guard case .homeAdded(let origin) = originEnvelopes[0].event else { throw DemoSeedError.unexpectedEventShape }

        let destinationEnvelopes = try Commands.addHome(
            householdId: householdId, address: chicago, kind: .apartment, context: environment.context(),
        )
        try environment.commit(destinationEnvelopes)
        guard case .homeAdded(let destination) = destinationEnvelopes[0].event else { throw DemoSeedError.unexpectedEventShape }

        // Three weeks ahead, whatever day it runs, so the sample stays a move being planned.
        let day = CalendarDate.civil(Date()).shifted(21)
        let dateWindow = DateWindow(
            earliestOn: day,
            latestOn: day,
            flexibility: .flexible,
        )
        let moveEnvelopes = try Commands.createMove(
            householdId: householdId, originHomeId: origin.homeId, destinationHomeId: destination.homeId,
            dateWindow: dateWindow, captureIntent: .scanHome, context: environment.context(),
        )
        try environment.commit(moveEnvelopes)
        guard case .moveCreated(let payload) = moveEnvelopes[0].event else { throw DemoSeedError.unexpectedEventShape }

        return MoveProjection(
            id: payload.moveId, householdId: householdId, originHomeId: payload.originHomeId,
            destinationHomeId: payload.destinationHomeId, dateWindow: payload.dateWindow,
            captureIntent: payload.captureIntent,
        )
    }

    /// A small solid-color JPEG, standing in for a camera photo - the simulator has no camera
    /// (docs/briefs/phase-1c-capture-and-encrypted-blobs.md Environment). Deliberately includes
    /// GPS metadata, the same way `CaptureImagePipelineTests` does, so a screenshot of the
    /// resulting thumbnail is evidence the real downsample-and-strip pipeline ran on it, not a
    /// pre-stripped fixture.
    private static func makeTestImageData() -> Data {
        let width = 640
        let height = 480
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue,
        )!
        context.setFillColor(CGColor(red: 0.64, green: 0.78, blue: 0.87, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(red: 0.95, green: 0.75, blue: 0.25, alpha: 1))
        context.fill(CGRect(x: width / 4, y: height / 4, width: width / 2, height: height / 2))
        let image = context.makeImage()!

        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
        let properties: [CFString: Any] = [
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 47.6062,
                kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 122.3321,
                kCGImagePropertyGPSLongitudeRef: "W",
            ],
            kCGImagePropertyOrientation: 1,
        ]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        CGImageDestinationFinalize(destination)
        return data as Data
    }

    private enum DemoSeedError: Error {
        case unexpectedEventShape
    }

    /// `--homer-seed-demo-boxes` (docs/briefs/phase-2d-diy-and-container-moves.md part 2d-2):
    /// three labeled boxes across two rooms, at different custody points, plus one heavy item -
    /// so the box manifest's unaccounted counts, a box's own label preview, and the crew
    /// briefing's heavy-items/box-counts/load-order sections all have real, non-empty content to
    /// screenshot. `--homer-screenshot-box-manifest`/`--homer-screenshot-box-label`/
    /// `--homer-screenshot-crew-briefing` (`MoveHomeView`'s own DEBUG branch) land directly on
    /// each sub-screen.
    @MainActor
    private static func seedDemoBoxesIfNeeded(environment: AppEnvironment) async {
        guard let householdId = try? environment.store.household()?.id else { return }
        do {
            let existingMove = try environment.store.moves().first
            let move = try existingMove ?? makeDemoMove(householdId: householdId, environment: environment)
            guard try environment.store.boxes(homeId: move.originHomeId).isEmpty else { return }

            let existingRooms = try environment.store.rooms(homeId: move.originHomeId)
            let kitchen = try existingRooms.first { $0.kind == .kitchen } ?? environment.addRoom(homeId: move.originHomeId, name: "Kitchen", kind: .kitchen)
            let living = try existingRooms.first { $0.kind == .living } ?? environment.addRoom(homeId: move.originHomeId, name: "Living room", kind: .living)

            let box1 = try environment.addBox(moveID: move.id, room: kitchen, contentsSummary: "Pots, pans, dishes", fragile: true)
            let box2 = try environment.addBox(moveID: move.id, room: kitchen, contentsSummary: "Pantry items", fragile: false)
            let box3 = try environment.addBox(moveID: move.id, room: living, contentsSummary: "Books, picture frames", fragile: true)

            _ = try environment.recordBoxCustody(boxId: box1.id, custodyPoint: .packed, who: .me)
            _ = try environment.recordBoxCustody(boxId: box1.id, custodyPoint: .loaded, who: .crew)
            _ = try environment.recordBoxCustody(boxId: box2.id, custodyPoint: .packed, who: .me)
            _ = try environment.recordBoxCustody(boxId: box3.id, custodyPoint: .packed, who: .me)
            _ = try environment.recordBoxCustody(boxId: box3.id, custodyPoint: .loaded, who: .crew)
            _ = try environment.recordBoxCustody(boxId: box3.id, custodyPoint: .unloaded, who: .crew)

            if try environment.store.items(homeId: move.originHomeId).isEmpty {
                try confirmDemoFitItem(
                    environment: environment, householdId: householdId, homeId: move.originHomeId, roomId: living.id,
                    label: "Dresser", category: .furniture, lowCuFt: 25, highCuFt: 35, lowLb: 80, highLb: 120,
                )
            }
        } catch {
            // Screenshots just show whatever state resulted; never crash a DEBUG build over it.
        }
    }
}
#endif
