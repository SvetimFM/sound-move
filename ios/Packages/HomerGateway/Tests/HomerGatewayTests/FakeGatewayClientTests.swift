import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

import HomerContracts
import HomerData
import HomerDomain
@testable import HomerGateway

/// A minimal, real, decodable JPEG - `PreparedInventoryInput` can only be produced by
/// `InventoryImagePrep.prepareInput`, which actually decodes its input.
private func makeTinyJPEGData() -> Data {
    let context = CGContext(
        data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue,
    )!
    context.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
    let image = context.makeImage()!

    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    CGImageDestinationFinalize(destination)
    return data as Data
}

@Test func fakeGatewayClientClassifiesAsAQuoteAboveTheAutoCommitThreshold() async throws {
    let client = FakeGatewayClient(delay: .zero)
    let response = try await client.classifyDocument(ClassERedaction.redact(DocumentText(text: "anything", pageCount: 1)))
    #expect(response.output.kind == .quote)
    #expect(response.output.confidence >= 0.9)
}

@Test func fakeGatewayClientExtractsABindingCarrierQuoteWithSpansOnEveryPage() async throws {
    let client = FakeGatewayClient(delay: .zero)
    let response = try await client.extractQuote(ClassERedaction.redact(DocumentText(text: "anything", pageCount: 4)))
    #expect(response.output.vendor.role.value == .carrier)
    #expect(response.output.quoteType.value == .binding)
    #expect(response.output.total?.value.amountCents == 245000)
    #expect(response.output.lineItems.count == 2)

    // Every span this scenario cites must land within the 4-page demo document
    // FakeGatewayClientDemoDocument builds, or the on-device re-verification would never pass.
    let pages = Set(spanPages(in: response.output))
    #expect(pages.isSubset(of: [1, 2, 3, 4]))
    #expect(!pages.isEmpty)
}

/// The `--homer-screenshot-inconsistency` fixture (fix round 1 exit criteria screenshot): its
/// total must genuinely disagree with its line items, with every other field (including the
/// total's own span) identical to the normal scenario.
@Test func arithmeticMismatchFixtureTotalDisagreesWithLineItems() {
    let output = FakeGatewayClient.extractQuoteResponseWithArithmeticMismatch.output
    let lineItemSum = output.lineItems.reduce(0) { $0 + $1.amount.amountCents }
    #expect(output.total?.value.amountCents == 480000)
    #expect(lineItemSum == 245000)
    #expect(output.total?.value.amountCents != lineItemSum)
    #expect(output.total?.span == FakeGatewayClient.extractQuoteResponse.output.total?.span)
}

@Test func fakeGatewayClientReturnsThreeInventoryItemsAcrossTwoImages() async throws {
    let client = FakeGatewayClient(delay: .zero)
    let input = try InventoryImagePrep.prepareInput(
        roomKind: .living, plaintextImages: [makeTinyJPEGData(), makeTinyJPEGData()], roomPlanSummary: nil,
    )
    let response = try await client.inventoryFromCapture(input)
    #expect(response.output.items.count == 3)
    #expect(Set(response.output.items.map(\.seenInImageIndex)) == [0, 1])
    // The fixture's own items must stay plausible and un-flagged, so a screenshot of the review
    // screen shows a clean, happy-path batch.
    #expect(response.verification.plausibilityChecks.allSatisfy { $0.passed })
    #expect(response.verification.duplicateFlags.isEmpty)
}

private func packingGuidanceItem(disassemblyNotes: String? = nil) -> PackingGuidanceItem {
    PackingGuidanceItem(
        label: "Framed mirror", category: .decor, quantity: 1, quantityIsEstimate: false, fragile: true, disassemblyNotes: disassemblyNotes,
        dimensionRange: nil, volume: nil, weight: nil, photo: nil,
    )
}

@Test func fakeGatewayClientGivesTheFullCardSetForAnOrdinarySelfPackedItem() async throws {
    let client = FakeGatewayClient(delay: .zero)
    let input = try PackingGuidanceImagePrep.prepareInput(
        item: packingGuidanceItem(), roomKind: .living, whoPacks: .household, moveDateWindow: nil, plaintextPhoto: nil,
    )
    let response = try await client.packingGuidance(input)
    let types = Set(response.output.actions.map(\.kind))
    #expect(types == ["technique", "materials", "time_estimate", "warning", "ask_user", "note"])
    #expect(response.attempts.first?.adapter == "fake" && response.attempts.first?.costMicroUsd == 0)
}

@Test func fakeGatewayClientGivesOnlyAWarningForAMoverPackedItem() async throws {
    let client = FakeGatewayClient(delay: .zero)
    let input = try PackingGuidanceImagePrep.prepareInput(
        item: packingGuidanceItem(), roomKind: .living, whoPacks: .mover, moveDateWindow: nil, plaintextPhoto: nil,
    )
    let response = try await client.packingGuidance(input)
    #expect(response.output.actions.map(\.kind) == ["warning"])
}

@Test func fakeGatewayClientLeavesLegacyDisassemblyNotesOutOfTheSample() async throws {
    let client = FakeGatewayClient(delay: .zero)
    let input = try PackingGuidanceImagePrep.prepareInput(
        item: packingGuidanceItem(disassemblyNotes: "Frame detaches from its stand."), roomKind: .living,
        whoPacks: .household, moveDateWindow: nil, plaintextPhoto: nil,
    )
    let response = try await client.packingGuidance(input)
    guard case .guidanceTechniqueAction(let technique) = response.output.actions.first else {
        Issue.record("expected a technique card first")
        return
    }
    #expect(!technique.steps.isEmpty)
    let encoded = String(decoding: try HomerJSON.encoder.encode(response), as: UTF8.self)
    #expect(!encoded.contains("Frame detaches from its stand."))
}

private extension GuidanceCard {
    /// A short discriminator string for `Set`/array equality assertions above, without pattern-
    /// matching every case by hand.
    var kind: String {
        switch self {
        case .guidanceTechniqueAction: return "technique"
        case .guidanceMaterialsAction: return "materials"
        case .guidanceTimeEstimateAction: return "time_estimate"
        case .guidanceWarningAction: return "warning"
        case .guidanceAskUserAction: return "ask_user"
        case .guidanceNoteAction: return "note"
        case .unrecognized(let type, _): return type
        }
    }
}

/// The fake FMCSA lookup mirrors `extractQuoteResponse`'s own vendor (docs/briefs/
/// phase-1d-wiring.md deliverable 3) - a `--homer-fake-gateway` screenshot run resolves to a
/// "Carrier" badge, not "Couldn't check yet".
@Test func fakeGatewayClientLookupFmcsaReturnsAnActiveCarrierRegistrationMatchingTheDemoVendor() async throws {
    let client = FakeGatewayClient(delay: .zero)
    let registration = try await client.lookupFmcsa(FmcsaLookupInput(usdot: "1234567", mcNumber: nil))
    #expect(registration.usdot == FakeGatewayClient.extractQuoteResponse.output.vendor.usdot?.value)
    #expect(registration.operatingStatus == .active)
    #expect(registration.authorities.contains { $0.kind == .carrierCommon && $0.status == .active })
    #expect(!registration.authorities.contains { $0.kind == .broker && $0.status == .active })
}

private func spanPages(in extraction: QuoteExtraction) -> [Int] {
    var pages: [Int] = []
    if let page = extraction.vendor.name?.span?.page { pages.append(page) }
    if let page = extraction.vendor.role.span?.page { pages.append(page) }
    if let page = extraction.quoteType.span?.page { pages.append(page) }
    if let page = extraction.total?.span?.page { pages.append(page) }
    pages.append(contentsOf: extraction.lineItems.compactMap(\.span?.page))
    pages.append(contentsOf: extraction.inventory.compactMap(\.span?.page))
    if let page = extraction.cancellationTerms?.span?.page { pages.append(page) }
    return pages
}
