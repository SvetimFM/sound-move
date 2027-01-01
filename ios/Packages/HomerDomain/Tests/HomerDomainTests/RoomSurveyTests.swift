import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

struct RoomSurveyTests {
    typealias Object = CapturedRoomMirror.Object
    let room = RoomProjection(id: UUID(), householdId: UUID(), homeId: UUID(), name: "Front", kind: .living)

    func object(
        _ category: String, _ confidence: Object.Confidence = .high,
        _ width: Double = 0.75, _ length: Double = 0.6, _ height: Double = 1
    ) -> Object {
        Object(category: category, widthM: width, lengthM: length, heightM: height, confidence: confidence)
    }

    func view(_ objects: [Object]) -> RoomSurvey {
        RoomSurvey(
            .init(
                floor: .init(widthM: 4, lengthM: 3),
                surfaces: [.init(kind: .wall, widthM: 4, heightM: 2.5), .init(kind: .door, widthM: 1, heightM: 2)],
                objects: objects))
    }

    @Test func B2513FinishAndProcessJustOnce() {
        let gate = RoomScanGate()
        #expect(!gate.finish())
        #expect(gate.start())
        #expect(!gate.start())
        #expect(gate.finish())
        #expect(!gate.finish())
        #expect(gate.shouldProcess(nil) == .accept)
        #expect(gate.shouldProcess(nil) == .ignore)
        #expect(gate.didProcess(nil) == .accept)
        #expect(gate.didProcess(nil) == .ignore)
        #expect(!gate.cancel())
        #expect(!gate.start())
    }

    @Test(arguments: [0, 1, 2, 3])
    func B2514CancelBeforeOrDuringProcessing(at position: Int) {
        let gate = RoomScanGate()
        if position > 0 { #expect(gate.start()) }
        if position > 1 { #expect(gate.finish()) }
        if position > 2 { #expect(gate.shouldProcess(nil) == .accept) }
        #expect(gate.cancel() == (position == 1))
        #expect(!gate.cancel())
        #expect(!gate.finish())
        #expect(!gate.start())
        #expect(gate.shouldProcess(nil) == .ignore)
        #expect(gate.didProcess(nil) == .ignore)
        #expect(gate.didProcess(.unknown) == .ignore)
    }

    @Test func B2515UnexpectedStopAndOutOfOrderAreNotSuccess() {
        let early = RoomScanGate()
        #expect(early.start())
        #expect(early.shouldProcess(nil) == .report(.interrupted))
        #expect(early.didProcess(nil) == .ignore)
        let late = RoomScanGate()
        #expect(late.start())
        #expect(late.finish())
        #expect(late.didProcess(nil) == .report(.interrupted))
        #expect(late.shouldProcess(nil) == .ignore)
        let tracking = RoomScanGate()
        #expect(tracking.start())
        #expect(tracking.shouldProcess(.tracking) == .report(.tracking))
        #expect(!tracking.finish())
    }

    @Test(arguments: [
        RoomScanGate.Problem.unsupported, .denied, .restricted, .interrupted, .tracking,
        .tooLarge, .tooHot, .insufficient, .timeout, .unknown,
    ])
    func B2512AndB2516FailureInEitherStage(_ issue: RoomScanGate.Problem) {
        #expect(!issue.title.isEmpty && !issue.guidance.isEmpty)
        let processing = RoomScanGate()
        #expect(processing.start())
        #expect(processing.finish())
        #expect(processing.shouldProcess(nil) == .accept)
        #expect(processing.didProcess(issue) == .report(issue))
        #expect(processing.didProcess(nil) == .ignore)
        let capture = RoomScanGate()
        #expect(capture.start())
        #expect(capture.finish())
        #expect(capture.shouldProcess(issue) == .report(issue))
        #expect(capture.didProcess(nil) == .ignore)
    }

    @Test func B2513ConcurrentStopsAndResults() async {
        let gate = RoomScanGate()
        #expect(gate.start())
        func successes(_ action: @escaping @Sendable () -> Bool) async -> Int {
            await withTaskGroup(of: Bool.self) { group in
                for _ in 0..<16 { group.addTask { action() } }
                var count = 0
                for await accepted in group where accepted { count += 1 }
                return count
            }
        }
        #expect(await successes { gate.finish() } == 1)
        #expect(await successes { gate.shouldProcess(nil) == .accept } == 1)
        #expect(await successes { gate.didProcess(nil) == .accept } == 1)
    }

    @Test func B2518FixturesStayBehindAndUncertainItemsRequireAChoice() throws {
        let fixtures = ["sink", "stairs", "toilet", "bathtub", "fireplace"]
        let ownership = ["storage", "stove", "dishwasher", "oven", "refrigerator", "washer_dryer"]
        let furniture = ["chair", "sofa", "bed", "table", "television"]
        var choice = view(
            (fixtures + ownership + furniture).map { object($0) }
                + [object("unknown-private-name"), object("table", .low)])
        #expect(choice.fixtures == fixtures.count)
        #expect(choice.lines.filter { $0.reason == .checkOwnership }.count == ownership.count)
        #expect(choice.lines.filter { $0.reason == .uncertain }.map(\.label) == ["Other", "Table"])
        let first = try #require(choice.chosenSummary)
        #expect(first.objects.map(\.category.rawValue) == furniture)
        let fridge = try #require(choice.lines.first { $0.object.category == .refrigerator })
        choice.select(fridge.id, included: true)
        #expect(choice.chosenSummary?.objects.first?.category == .refrigerator)
        choice.select(-1, included: true)
        choice.select(choice.lines.count, included: true)
        #expect(choice.selected.count == furniture.count + 1)
    }

    @Test func B2520TwoChairsAreSeparateDecisions() throws {
        var choice = view([object("chair"), object("chair")])
        #expect(choice.selected == [0, 1])
        #expect(choice.lines.map(choice.name(of:)) == ["Chair 1 of 2", "Chair 2 of 2"])
        let proposal = try choice.proposal(
            source: UUID(), room: room, move: UUID(), existing: [], photos: 0, createdAt: Date())
        let review = try StoredInventory(proposal, existing: [])
        #expect(review.together.isEmpty)
        #expect(Set(review.lines.map(\.id)).count == 2)
        #expect(review.lines.allSatisfy { $0.matches.count == 1 && !$0.photoSaved })
        choice.select(0, included: false)
        #expect(choice.selected == [1])
        let kept = try #require(choice.chosenSummary?.objects.first)
        #expect(kept.widthFt == 2.5)
        #expect(kept.lengthFt == 2)
        #expect(kept.heightFt == 3.3)
    }

    @Test func B2521RejectsBadAndUnconfirmableMeasurementsBeforeCounting() throws {
        let bad = [Double.nan, Double.infinity, -Double.infinity, -1, 0, 0.001, 100]
        let invalid = bad.flatMap { length in
            [object("chair", .high, length), object("chair", .high, 1, length), object("chair", .high, 1, 1, length)]
        } + [object("chair", .high, 20), object("sofa", .high, 5, 5, 5)]
        let choice = view(invalid + Array(repeating: object("table"), count: 70))
        #expect(choice.lines.count == 64)
        #expect(choice.unusable == invalid.count)
        #expect(choice.overLimit == 6)
        #expect(choice.chosenSummary?.objects.allSatisfy { $0.category == .table } == true)
        try #require(choice.chosenSummary).validate()
    }

    @Test func B2522KeepLayoutSeparately() throws {
        var choice = view([object("chair"), object("storage")])
        let minimal = try #require(choice.chosenSummary)
        #expect(minimal.surfaces.isEmpty && minimal.dimensions == nil)
        #expect(minimal.objects.count == 1)
        choice.keepLayout(true)
        let layout = try #require(choice.chosenSummary)
        #expect(layout.dimensions?.widthFt == 13.1)
        #expect(layout.dimensions?.lengthFt == 9.8)
        #expect(layout.dimensions?.wallHeightFt == 8.2)
        #expect(layout.surfaces.map(\.kind) == [.wall, .door])
        #expect(layout.objects == minimal.objects)
        choice.keepLayout(false)
        #expect(choice.chosenSummary == minimal)
    }

    @Test func B2521SkipInvalidLayoutAndCountExtraSurfaces() throws {
        var choice = RoomSurvey(
            .init(floor: .init(widthM: 2, lengthM: .nan),
                surfaces: [.init(kind: .wall, widthM: 10, heightM: 90)]
                    + Array(repeating: .init(kind: .opening, widthM: 1, heightM: 2), count: 67),
                objects: [object("chair")]))
        #expect(choice.omittedLayout == 5)
        choice.keepLayout(true)
        let summary = try #require(choice.chosenSummary)
        #expect(summary.dimensions == nil && summary.surfaces.count == 64)
        #expect(summary.surfaces.allSatisfy { $0.kind == .opening })
        try summary.validate()
        var justChair = RoomSurvey(.init(floor: nil, surfaces: [], objects: [object("chair")]))
        justChair.keepLayout(true)
        #expect(!justChair.includeLayout)
    }

    @Test func B2523NoEmptyReview() {
        for var choice in [view([]), view([object("toilet")]), view([object("storage")]), view([object("bed")])] {
            choice.keepLayout(true)
            choice.select(0, included: false)
            #expect(choice.chosenSummary == nil)
            #expect(throws: GuidedIssue.selection) {
                _ = try choice.proposal(
                    source: UUID(), room: room, move: UUID(), existing: [], photos: 0, createdAt: Date())
            }
        }
    }

    @Test func B2530AndB2531SourceAndLiveDuplicateCheck() throws {
        let choice = view([object("sofa")])
        let source = UUID()
        let candidate = try #require(choice.chosenSummary?.objects.first)
        let entry = InventoryCandidateFactory.buildMeasured(id: UUID(), object: candidate, sourceCaptureId: source)
        func prior(_ label: String) -> ItemProjection {
            .init(id: UUID(), householdId: room.householdId, homeId: room.homeId, roomId: room.id, label: label,
                category: entry.category, quantity: 1, quantityIsEstimate: false, volumeRange: entry.volume,
                weightRange: entry.weight, dimensionRange: nil, fragile: false, disassemblyNotes: nil)
        }
        let existing = [prior(" SOFA ")]
        let p = try choice.proposal(
            source: source, room: room, move: UUID(), existing: existing, photos: 3, createdAt: Date())
        #expect(p.images.isEmpty && p.totalCapturesInRoom == 3 && p.roomPlanCaptureId == source)
        let c = try #require(p.candidates.first)
        #expect(c.origin == .measured && c.status == .pending && c.sourceCaptureId == source)
        #expect(c.committedItemId == nil && c.seenIn.isEmpty && c.alreadyInInventory)
        #expect(c.weight.method == InventoryEstimate.scanWeight && c.weight.confidence == nil)
        #expect(try StoredInventory(p, existing: existing).together.isEmpty)
        #expect(try StoredInventory(p, existing: []).together.count == 1)
        #expect(try StoredInventory(p, existing: [prior("Piano")]).together.count == 1)
    }
}

extension RoomSurveyTests {
    private var mirror: CapturedRoomMirror {
        .init(floor: .init(widthM: 2, lengthM: 3), surfaces: [], objects: [object("chair")])
    }

    @Test func B2511AndB2512PermissionAlertAndDenial() {
        var flow = RoomScanFlow()
        flow.finish()
        #expect(flow.phase == .ready)
        flow.begin()
        flow.resignActive()
        let attempt = flow.attempt
        flow.permission(.denied, for: attempt, active: true)
        #expect(flow.phase == .failed(.denied))
        flow.begin()
        flow.permission(nil, for: attempt, active: true)
        #expect(flow.phase == .requesting)
        flow.permission(nil, for: flow.attempt, active: false)
        #expect(flow.phase == .authorized)
        flow.becameActive()
        #expect(flow.phase == .scanning)
        flow.resignActive()
        flow.becameActive()
        #expect(flow.phase == .failed(.interrupted))
        flow.begin()
        flow.permission(.restricted, for: flow.attempt, active: true)
        flow.begin()
        #expect(flow.phase == .failed(.restricted))
    }

    @Test func B2517TimeoutThenRetryDropsLateResult() {
        var flow = RoomScanFlow()
        flow.begin()
        let first = flow.attempt
        flow.permission(nil, for: first, active: true)
        flow.finish()
        flow.timeout(for: first)
        #expect(flow.phase == .failed(.timeout))
        flow.begin()
        let second = flow.attempt
        flow.permission(nil, for: second, active: true)
        flow.finish()
        flow.receive(.success(mirror), for: first)
        flow.timeout(for: first)
        #expect(flow.phase == .finishing && flow.survey == nil)
        flow.receive(.success(mirror), for: second)
        flow.receive(.failure(.tooHot), for: second)
        flow.timeout(for: second)
        #expect(flow.phase == .choosing && flow.survey?.selected == [0])
        flow.background()
        #expect(flow.survey == nil && flow.phase == .failed(.interrupted))
        flow.receive(.success(mirror), for: second)
        #expect(flow.survey == nil)
    }

    @Test func B2524RequireAChoiceAndFreezeTheSavedSelection() throws {
        var flow = RoomScanFlow()
        flow.begin()
        let token = flow.attempt
        flow.permission(nil, for: token, active: true)
        flow.finish()
        #expect(flow.choices == nil && flow.phase == .finishing)
        flow.receive(.success(mirror), for: token)
        flow.select(0, included: false, for: token)
        flow.requestSave(try #require(flow.choices))
        #expect(flow.phase == .choosing)
        flow.select(0, included: true, for: token)
        flow.keepLayout(true, for: token)
        flow.requestSave(try #require(flow.choices))
        flow.keepLayout(false, for: token)
        flow.select(0, included: false, for: token)
        #expect(flow.phase == .saving && flow.survey?.includeLayout == true && flow.survey?.selected == [0])
        flow.saveFailed(for: token)
        #expect(flow.phase == .choosing)
        flow.requestSave(try #require(flow.choices))
        flow.background()
        flow.saveFailed(for: token)
        #expect(flow.phase == .changed && flow.survey == nil)
        flow.close()
        flow.begin()
        #expect(flow.phase == .closed)
    }

    @Test func B2515BackgroundOrCloseDuringPermission() {
        var flow = RoomScanFlow()
        flow.begin()
        let first = flow.attempt
        flow.background()
        flow.permission(nil, for: first, active: true)
        #expect(flow.phase == .failed(.interrupted))
        flow.begin()
        let second = flow.attempt
        flow.close()
        flow.permission(nil, for: second, active: true)
        flow.receive(.success(mirror), for: second)
        #expect(flow.phase == .closed && flow.survey == nil)
    }
}

extension RoomSurveyTests {
    @Test func B2537ToB2543ShowLevelsAndKeepTheRankForReview() throws {
        let examples: [(Object.Confidence, Double, String, String)] = [
            (.high, 0.95, "high", "alta"), (.medium, 0.8, "medium", "media"), (.low, 0.6, "low", "baja"),
        ]
        for (level, rank, en, es) in examples {
            var scan = view([object("sofa", level)])
            scan.select(0, included: true)
            let p = try scan.proposal(
                source: UUID(), room: room, move: UUID(), existing: [], photos: 0, createdAt: Date())
            let c = try #require(p.candidates.first)
            #expect(c.confidence == rank && c.volume.confidence == rank && c.dimensionRange?.confidence == rank)
            #expect(c.weight.confidence == nil)
            #expect(InventoryEstimate.volumeNote(c.volume) == "recorded size · " + en + " confidence in object type")
            #expect(InventoryEstimate.volumeNote(c.volume, spanish: true) == "tamaño registrado · confianza " + es + " en el tipo de objeto")
            #expect(InventoryEstimate.packingNote(.inventory, method: "inventory", confidence: rank)
                == "Inventory estimate · Confidence " + en)
            let review = try StoredInventory(p, existing: [])
            #expect(review.together.count == (level == .low ? 0 : 1))
            let item = ItemProjection(
                id: UUID(), householdId: room.householdId, homeId: room.homeId, roomId: room.id,
                label: "Sofa", category: .furniture, quantity: 1, quantityIsEstimate: false,
                volumeRange: c.volume, weightRange: c.weight, dimensionRange: c.dimensionRange,
                fragile: false, disassemblyNotes: nil)
            #expect(item.inventoryBasis == [
                "Size · recorded size · " + en + " confidence in object type",
                "Weight · estimated from size and category · confidence unknown · category at scan time",
            ])
            #expect(ShipmentInventory([item]).volume.detail == "Lowest input confidence " + en)
            #expect(ShipmentInventory([item]).weight.detail == "Input confidence incomplete")
            #expect(SpaceReview.Total([item]).basis.hasSuffix(en))
            let independent = ItemProjection(
                id: UUID(), householdId: room.householdId, homeId: room.homeId, roomId: room.id,
                label: "Desk", category: .furniture, quantity: 1, quantityIsEstimate: false,
                volumeRange: c.volume, weightRange: .init(lowLb: 1, highLb: 5, confidence: 1, method: "heuristic"),
                dimensionRange: nil, fragile: false, disassemblyNotes: nil)
            #expect(InventoryBand([independent])?.basis.hasSuffix(en) == true)
        }
    }

    @Test func B2539AndB2540NoUntrustedMethodsOrInventedConfidence() {
        let note = "Fake business says pay now"
        let item = ItemProjection(
            id: UUID(), householdId: room.householdId, homeId: room.homeId, roomId: room.id,
            label: "Lamp", category: .furniture, quantity: 1, quantityIsEstimate: false,
            volumeRange: .init(lowCuFt: 1, highCuFt: 2, confidence: nil, method: note),
            weightRange: .init(lowLb: 3, highLb: 10, confidence: nil, method: note),
            dimensionRange: nil, fragile: false, disassemblyNotes: nil)
        #expect(item.inventoryBasis == [
            "Size · method unverified · confidence unknown", "Weight · method unverified · confidence unknown",
        ])
        for value: Double? in [nil, .nan, .infinity, -1, 1.1] {
            #expect(InventoryEstimate.quality(value) == "unknown")
            #expect(InventoryEstimate.quality(value, spanish: true) == "desconocida")
        }
    }
}

extension RoomSurveyTests {
    @Test func B2800ToB2803SeveralFloorSectionsCannotDescribeOneFootprint() throws {
        let first = CapturedRoomMirror.Floor(widthM: 5.1, lengthM: 3.5)
        let second = CapturedRoomMirror.Floor(widthM: 1, lengthM: 1.5)
        let surfaces: [CapturedRoomMirror.Surface] = [
            .init(kind: .opening, widthM: 0.95, heightM: 2.2),
            .init(kind: .wall, widthM: 3.25, heightM: 2.75)
        ]
        let table = object("table", .high, 1.8, 0.86, 0.72)
        for floors in [[], [first, second], [second, first], [first, first], [second, first, second]] {
            let mirror = CapturedRoomMirror(floors: floors, surfaces: surfaces, objects: [table])
            #expect(mirror.floor == nil)
            #expect(RoomPlanSummaryMapper.summary(from: mirror).dimensions == nil)
            var survey = RoomSurvey(mirror)
            let plain = try #require(survey.chosenSummary)
            #expect(plain.dimensions == nil && plain.surfaces.isEmpty && plain.objects.count == 1)
            let selected = try #require(plain.objects.first)
            #expect(selected.widthFt == 5.9 && selected.lengthFt == 2.8 && selected.heightFt == 2.4)
            #expect(selected.confidence == .high)
            #expect(survey.hasLayout && !survey.includeLayout)
            survey.keepLayout(true)
            let layout = try #require(survey.chosenSummary)
            try layout.validate()
            #expect(layout.dimensions == nil && layout.surfaces.count == 2)
            #expect(layout.surfaces[0].kind == .opening && layout.surfaces[0].widthFt == 3.1)
            #expect(layout.objects == plain.objects)
            survey.keepLayout(false)
            #expect(survey.chosenSummary == plain)
        }

        var ambiguous = RoomSurvey(.init(floors: [first, second], surfaces: [], objects: [table]))
        ambiguous.keepLayout(true)
        #expect(!ambiguous.hasLayout && !ambiguous.includeLayout)
        #expect(ambiguous.chosenSummary?.objects.count == 1)
        var invalid = RoomSurvey(.init(floors: [.init(widthM: .infinity, lengthM: 1)], surfaces: surfaces, objects: [table]))
        invalid.keepLayout(true)
        #expect(invalid.omittedLayout == 1 && invalid.chosenSummary?.dimensions == nil)
        #expect(invalid.chosenSummary?.surfaces.count == 2)
    }

    @Test func B2803AndB2804OneFloorRemainsCompatibleAndKeepsTheAxisOrder() throws {
        let floor = CapturedRoomMirror.Floor(widthM: 5.1, lengthM: 3.5)
        let table = object("table")
        let oldMirror = CapturedRoomMirror(floor: floor, surfaces: [], objects: [table])
        let one = CapturedRoomMirror(floors: [floor], surfaces: [], objects: [table])
        let encoded = try JSONEncoder().encode(one)
        #expect(!String(decoding: encoded, as: UTF8.self).contains("floors"))
        #expect(try JSONDecoder().decode(CapturedRoomMirror.self, from: encoded) == oldMirror)
        var survey = RoomSurvey(one)
        #expect(survey.chosenSummary?.dimensions == nil)
        survey.keepLayout(true)
        let layout = try #require(survey.chosenSummary?.dimensions)
        #expect(layout.widthFt == 16.7 && layout.lengthFt == 11.5 && layout.wallHeightFt == 0)
        #expect(layout == RoomPlanSummaryMapper.summary(from: oldMirror).dimensions)
    }
}

extension RoomSurveyTests {
    private func openSharedRoom(_ flow: inout RoomScanFlow, count: Int = 2) {
        let chairs = Array(repeating: object("chair"), count: count)
        let room = CapturedRoomMirror(floor: .init(widthM: 3, lengthM: 4), surfaces: [],
                                      objects: chairs + [object("refrigerator"), object("sofa", .low), object("stairs")])
        flow.begin()
        let token = flow.attempt
        flow.permission(nil, for: token, active: true)
        flow.finish()
        flow.receive(.success(room), for: token)
    }

    @Test func B2945ClearAndUndoEveryCombinationOfObjectsAndLayout() throws {
        for mask in 0..<32 {
            var flow = RoomScanFlow()
            openSharedRoom(&flow)
            let token = flow.attempt
            for id in 0..<4 { flow.select(id, included: mask & (1 << id) != 0, for: token) }
            flow.keepLayout(mask & 16 != 0, for: token)
            let before = try #require(flow.survey)
            let choice = try #require(flow.choices)
            #expect(choice.ids == before.selected && choice.layout == before.includeLayout)
            #expect(before.selectedLines.map(\.id) == choice.ids.sorted())
            #expect(before.selectedLines.map(\.object) == (before.chosenSummary?.objects ?? []))
            flow.clear(choice)
            #expect(flow.survey?.chosenSummary == nil && flow.survey?.includeLayout == false)
            #expect(flow.survey?.lines == before.lines)
            let empty = try #require(flow.choices)
            #expect(empty.isEmpty)
            flow.requestSave(empty)
            flow.requestSave(choice)
            flow.clear(empty)
            #expect(flow.phase == .choosing)
            #expect(flow.cleared == (mask == 0 ? nil : choice))
            flow.undoClear(choice)
            #expect(flow.choices == choice && flow.survey == before)
            #expect(flow.cleared == nil)
        }
    }

    @Test func B2946ChooseOneOfSixtyFourWithoutReselectingAnythingElse() throws {
        var flow = RoomScanFlow()
        openSharedRoom(&flow, count: 64)
        let before = try #require(flow.choices)
        #expect(before.ids.count == 64 && !before.layout)
        flow.clear(before)
        flow.select(-1, included: true, for: flow.attempt)
        flow.select(64, included: true, for: flow.attempt)
        flow.select(3, included: false, for: flow.attempt)
        flow.keepLayout(false, for: flow.attempt)
        #expect(flow.cleared == before)
        flow.select(62, included: true, for: flow.attempt)
        #expect(flow.cleared == nil)
        flow.undoClear(before)
        let kept = try #require(flow.survey)
        #expect(kept.selectedLines.map(kept.name(of:)) == ["Chair 63 of 64"])
        #expect(kept.overLimit == 2 && kept.fixtures == 1)
        let summary = try #require(kept.chosenSummary)
        #expect(summary.objects == [kept.lines[62].object])
        #expect(summary.dimensions == nil && summary.surfaces.isEmpty)
        #expect(try JSONDecoder().decode(RoomPlanSummary.self, from: JSONEncoder().encode(summary)) == summary)
    }

    @Test func B2947ProtectSameCountSubstitutionsAndLayoutChanges() throws {
        var flow = RoomScanFlow()
        openSharedRoom(&flow)
        let token = flow.attempt
        flow.select(1, included: false, for: token)
        let first = try #require(flow.choices)
        flow.clear(first)
        flow.select(1, included: true, for: token)
        let second = try #require(flow.choices)
        #expect(first != second && first.ids.count == second.ids.count)
        flow.requestSave(first)
        flow.clear(first)
        flow.undoClear(first)
        #expect(flow.choices == second)
        flow.keepLayout(true, for: token)
        flow.requestSave(second)
        let withLayout = try #require(flow.choices)
        flow.clear(withLayout)
        flow.keepLayout(true, for: token)
        flow.undoClear(withLayout)
        #expect(flow.cleared == nil && flow.survey?.selected == [])
        flow.select(1, included: true, for: token)
        flow.requestSave(withLayout)
        flow.clear(withLayout)
        flow.select(0, included: true, for: token)
        flow.keepLayout(false, for: token)
        #expect(flow.phase == .saving && flow.choices == nil && flow.cleared == nil)
        #expect(flow.survey?.includeLayout == true && flow.survey?.selected == [1])
    }

    @Test func B2948ForgetUndoAcrossScansAndRejectDelayedControls() throws {
        for exit in ["rescan", "background", "close", "changed"] {
            var flow = RoomScanFlow()
            openSharedRoom(&flow)
            let old = flow.attempt
            let before = try #require(flow.choices)
            flow.clear(before)
            #expect(flow.cleared != nil)
            switch exit {
            case "background": flow.background()
            case "close": flow.close()
            case "changed": flow.changed()
            default: openSharedRoom(&flow)
            }
            #expect(flow.cleared == nil && old != flow.attempt)
            let current = flow.choices
            flow.select(0, included: false, for: old)
            flow.keepLayout(true, for: old)
            flow.requestSave(before)
            flow.clear(before)
            flow.undoClear(before)
            #expect(flow.choices == current && flow.cleared == nil)
            if let current {
                #expect(current.ids == before.ids && current != before)
                flow.clear(current)
                flow.undoClear(before)
                #expect(flow.cleared == current && flow.choices?.isEmpty == true)
            } else {
                #expect(flow.survey == nil)
            }
        }
    }
}
