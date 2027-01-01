import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

extension GuidedInventoryTests {
    private func oldProposal(
        method: String = "measured", source: UUID? = nil, confidence: Double? = 0.95
    ) -> Candidate {
        Candidate(
            id: UUID(), label: "Chair", category: .furniture, quantity: 1, quantityIsEstimate: false,
            volume: .init(lowCuFt: 2, highCuFt: 3, confidence: 0.95, method: method),
            weight: .init(lowLb: 6, highLb: 24, confidence: confidence, method: method),
            dimensionRange: .init(lowIn: 18, highIn: 24, confidence: 0.95, method: method),
            seenIn: [], fragile: false, disassemblyNotes: nil, confidence: 0.95, plausible: true,
            implausibilityReason: nil, duplicateOfCandidateIds: [], status: .pending, committedItemId: nil,
            origin: source == nil ? .model : .measured, sourceCaptureId: source,
            pendingKeyframeId: source == nil ? frame : nil)
    }

    @Test func pendingLegacyRoomScanKeepsSourceAndDimensionsButNotAScaleClaim() throws {
        let capture = UUID()
        let old = oldProposal(source: capture)
        let bytes = try HomerJSON.encoder.encode(old)
        let decoded = try HomerJSON.decoder.decode(Candidate.self, from: bytes)
        #expect(old == decoded)
        let state = try review([decoded])
        let preview = try state.preview(.single(decoded.id, keepPhoto: true))
        let line = try #require(preview.lines.first)
        #expect(line.source == "RoomPlan dimensions · estimated weight")
        #expect(line.candidate.groupEstimates.first?.contains("recorded size · high confidence in object type") == true)
        #expect(line.candidate.groupEstimates.first?.contains("%") == false)
        let pounds = try #require(line.candidate.groupEstimates.last)
        #expect(pounds.contains("estimated from size and category"))
        #expect(pounds.contains("confidence unknown"))
        #expect(!pounds.contains("95%") && !pounds.contains("measured"))
        let result = try state.confirm(preview, newPhotos: [:], context: context)
        let added = try #require(result.events.first)
        #expect(added.provenance.first?.source.id == capture.uuidString)
        #expect(added.provenance.first?.extractor.kind == .rule)
        guard case .itemAdded(let payload) = added.event else {
            Issue.record("Expected an item")
            return
        }
        #expect(payload.weight.method == "roomplan_category_estimate")
        #expect(payload.weight.lowLb == 6 && payload.weight.highLb == 24)
        #expect(payload.weight.confidence == nil)
        #expect(payload.volume == old.volume)
        #expect(payload.dimensionRange == old.dimensionRange)
        #expect(decoded.weight.method == "measured" && decoded.weight.confidence == 0.95)
        #expect(decoded.weight != payload.weight)
        #expect(try HomerJSON.encoder.encode(decoded) == bytes)

        var changed = decoded
        changed.quantity = 2
        #expect(changed.reviewedWeight.method == "review_quantity")
        #expect(changed.reviewedVolume.method == "review_quantity")
        #expect(changed.groupEstimates == ["Size unknown for this count"])
        changed.quantity = 1
        #expect(changed.reviewedWeight == payload.weight)
    }

    @Test func aPhotoCannotReportAScaleOrRoomScanThroughAMethodLabel() throws {
        for method in [
            "measured", " MEASURED ", "roomplan_scan", "roomplan_category_estimate", "scale_ticket", "weighed",
            "prior_inventory", "manual", "household_review", "user_measured", "packed_size_v1",
        ] {
            let proposal = oldProposal(method: method)
            let copy = proposal.groupEstimates.joined()
            #expect(!copy.contains("measured") && !copy.contains("recorded size") && !copy.contains("scale"))
            #expect(proposal.reviewedWeight.confidence == nil)
            #expect(proposal.reviewedWeight.method == "inventory_from_capture")
            #expect(proposal.reviewedVolume.method == "inventory_from_capture")
            #expect(proposal.reviewedDimensions?.method == "inventory_from_capture")
        }
        let candidate = oldProposal()
        let state = try review([candidate])
        let result = try state.confirm(
            state.preview(.single(candidate.id, keepPhoto: true)), newPhotos: photos, context: context)
        let item = try #require(result.review.existing.first)
        #expect(item.currentWeight?.method == "inventory_from_capture")
        #expect(item.currentWeight?.confidence == nil)
        #expect(item.dimensionRange?.method == "inventory_from_capture")
        #expect(item.currentVolume?.method == "inventory_from_capture")
    }

    @Test func aScoreOutsideTheContractIsNotRepairedByClearingIt() throws {
        for confidence in [Double.nan, Double.infinity, -0.01, 1.01] {
            let bad = oldProposal(source: UUID(), confidence: confidence)
            #expect(throws: GuidedIssue.measurement) { try Review.validate(bad) }
            #expect(bad.reviewedWeight.confidence != nil)
            #expect(bad.groupEstimates.last == "Weight unknown")
            #expect(InventoryEstimate.weightNote(bad.weight) == "weight unknown")
        }
    }
    @Test func noMethodCanIntroduceInstructionsOrIdentifiersIntoAReview() throws {
        for bad in [
            "Door code: 915739", "Report to 4009 Fictional Place", "Real Person Moving Co.",
            "scale\u{202E}ticket", "<script>alert(4)</script>", "contact@example.invalid", "Manually weighed 303777",
        ] {
            let copy = oldProposal(method: bad).groupEstimates.joined()
            #expect(!copy.contains(bad))
            #expect(copy.contains("method unverified"))
            let candidate = oldProposal(method: bad)
            #expect(candidate.reviewedWeight.method == "capture_method_unverified")
            #expect(candidate.reviewedVolume.method == "capture_method_unverified")
            #expect(candidate.reviewedDimensions?.method == "capture_method_unverified")
        }
    }
}

extension CrewHandoutTests {
    private func group(
        method: String = "measured", confidence: Double? = 0.95, lower: Double = 3, upper: Double = 6, count: Int = 1
    ) -> ItemProjection {
        .init(
            id: UUID(), householdId: owner, homeId: home, roomId: r, label: "Book", category: .books,
            quantity: count, quantityIsEstimate: false,
            volumeRange: .init(lowCuFt: 0.12, highCuFt: 0.22, confidence: 0.95, method: "measured"),
            weightRange: .init(lowLb: lower, highLb: upper, confidence: confidence, method: method),
            dimensionRange: nil, fragile: false, disassemblyNotes: nil, disposition: .move, rangeQuantity: 1)
    }

    @Test func noScaleClaimEscapesAnOldScanOnAnItemOrCarton() throws {
        let item = group()
        #expect(item.weightRange.method == "measured" && item.weightRange.confidence == 0.95)
        #expect(item.currentWeight?.method == "inventory_weight_estimate")
        #expect(item.currentWeight?.confidence == nil)
        #expect(item.currentVolume?.confidence == 0.95)
        let move = board([item])
        let load = try #require(InventoryBand(move.moving))
        #expect(load.confidence == nil)
        #expect(load.weight.lowLb == 3 && load.weight.highLb == 6)
        #expect(EquipmentSizing(move).band == load)
        let mixed = try #require(InventoryBand([item, group(method: "category_prior", confidence: 0.74)]))
        #expect(mixed.confidence == nil)
        #expect(mixed.weight.lowLb == 6 && mixed.weight.highLb == 12)
        let carton = Carton(id: UUID(), roomId: r, style: .small, contents: [item])
        #expect(carton.confidenceLabel == "confidence unknown")
        #expect(carton.lowLb == 3 && carton.highLb == 6)
        let english = CrewList(move).copy().text
        #expect(english.contains("3–6 lb · inventory weight estimate · confidence unknown"))
        #expect(!english.contains("manual entry"))
        var options = CrewChoices()
        options.spanish = true
        #expect(CrewList(move).copy(options).text.contains("peso estimado del inventario · confianza desconocida"))
        let latest = board([group(method: InventoryEstimate.scanWeight)])
        #expect(CrewList(latest).copy().text.contains("estimated from size and category · confidence unknown"))
        #expect(
            CrewList(latest).copy(options).text.contains("estimación por tamaño y categoría · confianza desconocida"))
        #expect(move.measurements.isEmpty && move.charges.isEmpty)
    }

    @Test func privateMethodsAndScanScoresDoNotReachEitherPackingRequestOrContentsCheck() throws {
        for method in ["measured", "roomplan_scan", InventoryEstimate.scanWeight, "Private mover 838179"] {
            let item = group(method: method)
            let move = board([item])
            let expected = method.hasPrefix("Private") ? 0.95 : nil
            let advice = try PackingAdviceRequest(move, item: item, role: .household)
            let request = try PackingRequest(move, role: .mixed)
            let box = try #require(request.value.rooms.first?.items.first)
            let preview = CartonSharing([item])
            let entry = try #require(preview.entries.first)
            #expect(advice.value.item.weight?.confidence == expected)
            #expect(advice.value.item.weight?.method == "inventory")
            #expect(entry.weight.confidence == expected && entry.weight.method == "inventory")
            #expect(entry.weight == box.weight && entry.weight == advice.value.item.weight)
            #expect(entry.weight.highLb == 6 && entry.weight.lowLb == 3)
            for bytes in [
                try HomerJSON.encoder.encode(advice.value), try HomerJSON.encoder.encode(request.value),
                try HomerJSON.encoder.encode(entry),
            ] {
                let value = String(decoding: bytes, as: UTF8.self)
                #expect(!value.contains(method))
            }
        }
    }

    @Test func invalidOrChangedQuantitiesStayUnknownEvenWithLegacyMethods() {
        for invalid in [
            group(confidence: Double.nan), group(confidence: 1.1), group(confidence: -0.01),
            group(lower: 8, upper: 4), group(upper: Double.infinity), group(lower: 0, upper: 0),
            group(upper: 5001), group(count: 2), group(method: "review_quantity"), group(method: "unmeasured_group"),
        ] {
            #expect(invalid.currentWeight == nil)
            #expect(InventoryBand([invalid]) == nil)
            #expect(CartonSharing([invalid]).entries.isEmpty)
        }
    }

    @Test func aFreshHouseholdReviewReplacesAnAmbiguousMethodOnlyByChoice() throws {
        let item = group()
        var correction = InventoryCorrection(item)
        #expect(try correction.packing().weight == item.weightRange)
        correction.basis = .totals
        correction.smallVolume = "0.21"
        correction.largeVolume = "0.28"
        correction.lowWeight = "5"
        correction.highWeight = "8"
        let change = try correction.packing()
        #expect(change.weight.confidence == nil)
        #expect(InventoryEstimate.weightNote(change.weight) == "household estimate · confidence unknown")
        #expect(InventoryEstimate.volumeNote(change.volume) == "household estimate · confidence unknown")
        #expect(change.weight.lowLb == 5 && change.weight.highLb == 8)
        #expect(group(method: "category_prior", confidence: 0.61).currentWeight?.confidence == 0.61)
        #expect(
            InventoryEstimate.weightNote(group(method: "inferred", confidence: 0.74).weightRange).contains("inferred"))
        #expect(
            InventoryEstimate.weightNote(group(method: "prior_inventory", confidence: nil).weightRange).contains(
                "prior inventory"))
    }
}

extension CartonDecisionTests {
    @Test func statusCannotPassOffAVisualWeightAsAWeighingOrHouseholdRecord() throws {
        let scan = try BoxPackingSession(board: board([]), boxID: box)
        for claim in ["measured", "scale_ticket", "manual", "household_review", "ROOMPLAN_SCAN"] {
            let status = BoxPackingStatus(
                boxNumber: 8, frameIndex: 0, fullness: .halfFull,
                estimatedWeight: .init(lowLb: 14.5, highLb: 45, confidence: 0.95, method: claim))
            let saved = try next(scan, response(status: status))
            let text = try #require(saved.viewEstimate)
            #expect(text.contains("14.5–45 lb · Visual estimate · Confidence unknown"))
            #expect(!text.contains(claim))
            #expect(!text.contains("95%"))
            #expect(saved.status == status)
            #expect(saved.warnings.contains(where: { $0.contains("splitting") }))
        }
    }

    @Test func methodsUseTheRealPackingContextAndKeepHonestScores() {
        let contexts: [(InventoryEstimate.PackingBasis, String)] = [
            (.photo, "Visual estimate"), (.inventory, "Inventory estimate"),
            (.supplies, "Materials estimate"), (.time, "Time estimate"), (.suggestedWeight, "Packing plan estimate"),
        ]
        for (source, name) in contexts {
            let value = InventoryEstimate.packingNote(source, method: "Private mover name", confidence: 0.29)
            let level = source == .inventory ? "low" : "29%"
            #expect(value == "\(name) · Confidence \(level)")
            #expect(InventoryEstimate.packingNote(source, method: "safe", confidence: nil).hasSuffix("unknown"))
            #expect(InventoryEstimate.packingNote(source, method: "safe", confidence: .nan).hasSuffix("unknown"))
        }
        #expect(InventoryEstimate.score(0.99999) == ">99.99%")
        #expect(InventoryEstimate.score(0.00001) == "<0.01%")
        #expect(InventoryEstimate.score(0) == "0%")
        #expect(InventoryEstimate.score(1) == "100%")
        #expect(InventoryEstimate.score(0.75678) == "75.68%")
        #expect(InventoryEstimate.score(1.1, spanish: true) == "desconocida")
    }
}

extension CrewHandoutTests {
    @Test func manuallyAssigningAStaleLineCannotRestoreItsPoundsOrVolume() throws {
        let stale = group(lower: 150, upper: 240, count: 2)
        let light = group(lower: 3, upper: 4)
        let move = board([stale, light])
        var plan = BoxPlanner(move)
        let first = try #require(plan.cartons.first)
        #expect(first.highLb == 4 && first.highVolume == 0.22)
        plan.assign(stale.id, to: first.id)
        let mixed = try #require(plan.cartons.first)
        #expect(mixed.contents.count == 2)
        #expect(mixed.inventoryWeight == nil && mixed.lowLb == nil && mixed.highLb == nil)
        #expect(mixed.highVolume == nil)
        #expect(mixed.confidenceLabel == "confidence unknown")
        #expect(mixed.warnings.contains(where: { $0.contains("needs review") }))
        #expect(!mixed.warnings.contains(where: { $0.contains("heavy") }))
        #expect(throws: MoveInputError.invalid) {
            try plan.commit(
                to: move, reviewedWarnings: false, context: .init(deviceId: UUID(), hlcGenerator: HLCGenerator()))
        }
        plan.assign(stale.id, to: nil)
        #expect(plan.cartons.first?.highLb == 4)
        let small = try Equipment.custom(volume: "90", payload: "100")
        let result = EquipmentSizing(move).result(for: small)
        #expect(result.units == nil && result.checkWeight.isEmpty)

        let match = box([stale, light], summary: nil)
        let scan = try BoxPackingSession(board: board([stale, light], [match]), boxID: match.id)
        var chosen = scan.startReview()
        #expect(chosen.itemIDs.isEmpty)
        #expect(!scan.reviewWarnings(chosen).contains(where: { $0.contains("unknown for this count") }))
        chosen.itemIDs = [stale.id, light.id]
        let warnings = scan.reviewWarnings(chosen)
        #expect(warnings.contains(where: { $0.contains("unknown for this count") }))
        #expect(!warnings.contains(where: { $0.contains("may be heavy") }))
        let heavy = group(lower: 30, upper: 52)
        let other = Carton(id: UUID(), roomId: r, style: .small, contents: [stale, heavy])
        #expect(other.inventoryWeight == nil)
        #expect(other.warnings.contains(where: { $0.contains("heavy") }))
        let boxWithHeavy = box([stale, heavy], summary: nil)
        let check = try BoxPackingSession(board: board([stale, heavy], [boxWithHeavy]), boxID: boxWithHeavy.id)
        var included = check.startReview()
        included.itemIDs = [stale.id, heavy.id]
        let notes = check.reviewWarnings(included)
        #expect(notes.contains(where: { $0.contains("may be heavy") }))
        #expect(notes.contains(where: { $0.contains("unknown for this count") }))
    }
}
