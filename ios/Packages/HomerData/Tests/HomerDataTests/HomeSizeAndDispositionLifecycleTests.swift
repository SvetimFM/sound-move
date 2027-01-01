import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

// --- home.size_set --------------------------------------------------------------------------------

private let apartmentFloorArea = AreaRange(lowSqFt: 550, highSqFt: 700, confidence: 0.4, method: "size_band")

@Test func homeSizeSetProjectsOntoAnAlreadyAddedHome() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let hlcGen = HLCGenerator()
    func ctx() -> CommandContext { CommandContext(deviceId: UUID(), hlc: hlcGen.now()) }

    let addEnvelopes = try Commands.addHome(
        householdId: householdId, address: Address(line1: "1 Main St", line2: nil, city: "Seattle", region: "WA", postalCode: "98101", country: "US", latitude: nil, longitude: nil),
        kind: .apartment, context: ctx(),
    )
    try store.append(addEnvelopes)
    guard case .homeAdded(let added) = addEnvelopes[0].event else {
        Issue.record("expected a homeAdded event")
        return
    }

    let sizeEnvelopes = try Commands.setHomeSize(
        householdId: householdId, homeId: added.homeId, bedrooms: 1, floorArea: apartmentFloorArea,
        hasGarage: false, hasBasement: false, hasStorageUnit: true, context: ctx(),
    )
    try store.append(sizeEnvelopes)

    let home = try store.homes().first { $0.id == added.homeId }
    #expect(home?.size?.bedrooms == 1)
    #expect(home?.size?.floorArea == apartmentFloorArea)
    #expect(home?.size?.hasGarage == false)
    #expect(home?.size?.hasStorageUnit == true)
    // Setting a home's size never disturbs its own address/kind.
    #expect(home?.kind == .apartment)
}

@Test func homeSizeIsNilUntilHomeSizeSetCommits() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let addEnvelopes = try Commands.addHome(
        householdId: householdId, address: Address(line1: "1 Main St", line2: nil, city: "Seattle", region: "WA", postalCode: "98101", country: "US", latitude: nil, longitude: nil),
        kind: .house, context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 1, counter: 0)),
    )
    try store.append(addEnvelopes)
    guard case .homeAdded(let added) = addEnvelopes[0].event else {
        Issue.record("expected a homeAdded event")
        return
    }
    #expect(try store.homes().first { $0.id == added.homeId }?.size == nil)
}

/// A `home.size_set` whose `hlc` sorts earlier than an already-applied sibling event on the same
/// household stream forces a full stream rebuild (`HouseholdStore.appendOne`'s `sortsLast`
/// check) - exercising the generic `HomeProjector`/`HouseholdStreamProjector` fold path, not the
/// bespoke incremental branch `homeSizeSetProjectsOntoAnAlreadyAddedHome` covers.
@Test func homeSizeSetStillAppliesCorrectlyAfterAForcedStreamRebuild() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let deviceId = UUID()
    let homeId1 = UUID()
    let homeId2 = UUID()

    let home1Added = homeAddedEnvelope(householdId: householdId, homeId: homeId1, hlc: "000000000001000:00000", deviceId: deviceId)
    let home2Added = homeAddedEnvelope(householdId: householdId, homeId: homeId2, hlc: "000000000003000:00000", deviceId: deviceId)
    // Sorts between the two homeAdded events above - appending it after both forces a rebuild.
    let sizeSet = homeSizeSetEnvelope(householdId: householdId, homeId: homeId1, hlc: "000000000002000:00000", deviceId: deviceId)

    try store.append([home1Added])
    try store.append([home2Added])
    try store.append([sizeSet])

    let homes = Dictionary(uniqueKeysWithValues: try store.homes().map { ($0.id, $0) })
    #expect(homes[homeId1]?.size?.bedrooms == 1)
    #expect(homes[homeId2]?.size == nil)
    // Nothing was lost or duplicated by the rebuild.
    #expect(try store.homes().count == 2)
}

private func homeAddedEnvelope(householdId: UUID, homeId: UUID, hlc: String, deviceId: UUID) -> EventEnvelope {
    EventEnvelope(
        id: UUID(), householdId: householdId, streamType: .household, streamId: householdId,
        hlc: hlc, deviceId: deviceId,
        event: .homeAdded(
            HomeAdded(
                type: "home.added", homeId: homeId,
                address: Address(line1: "1 Main St", line2: nil, city: "Seattle", region: "WA", postalCode: "98101", country: "US", latitude: nil, longitude: nil),
                kind: .apartment,
            )
        ),
        schemaVersion: 1, actor: Actor(kind: .user, id: nil, displayName: nil),
        provenance: [
            Provenance(
                source: SourceRef(kind: .userInput, id: "x", locator: nil),
                extractor: Extractor(kind: .human, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
                confidence: nil,
            )
        ],
        proposalId: nil, causationId: UUID(), correlationId: UUID(), occurredAt: Date(), recordedAt: nil,
    )
}

private func homeSizeSetEnvelope(householdId: UUID, homeId: UUID, hlc: String, deviceId: UUID) -> EventEnvelope {
    EventEnvelope(
        id: UUID(), householdId: householdId, streamType: .household, streamId: householdId,
        hlc: hlc, deviceId: deviceId,
        event: .homeSizeSet(
            HomeSizeSet(
                type: "home.size_set", homeId: homeId, bedrooms: 1, floorArea: apartmentFloorArea,
                hasGarage: false, hasBasement: false, hasStorageUnit: false,
            )
        ),
        schemaVersion: 1, actor: Actor(kind: .user, id: nil, displayName: nil),
        provenance: [
            Provenance(
                source: SourceRef(kind: .userInput, id: "x", locator: nil),
                extractor: Extractor(kind: .human, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
                confidence: nil,
            )
        ],
        proposalId: nil, causationId: UUID(), correlationId: UUID(), occurredAt: Date(), recordedAt: nil,
    )
}

// --- item.disposition_set --------------------------------------------------------------------------

private let sofaVolume = VolumeRange(lowCuFt: 30, highCuFt: 45, confidence: 0.6, method: "inventory_from_capture")
private let sofaWeight = WeightRange(lowLb: 100, highLb: 180, confidence: 0.6, method: "inventory_from_capture")

@Test func itemDispositionDefaultsToUndecidedBeforeAnyDispositionSetEvent() throws {
    let store = try HouseholdStore()
    let (itemId, added) = try ItemCommands.confirmItem(
        householdId: UUID(), homeId: UUID(), roomId: UUID(), label: "Blue sofa", category: .furniture,
        quantity: 1, quantityIsEstimate: false, volume: sofaVolume, weight: sofaWeight, dimensionRange: nil,
        fragile: false, disassemblyNotes: nil, modelProvenance: [],
        proposalId: UUID(), context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 1, counter: 0)),
    )
    try store.append([added])
    #expect(try store.item(id: itemId)?.disposition == .undecided)
}

@Test func itemDispositionSetUpdatesTheProjectedRowInPlace() throws {
    let store = try HouseholdStore()
    let homeId = UUID()
    let roomId = UUID()
    let hlcGen = HLCGenerator()
    let deviceId = UUID()
    func ctx() -> CommandContext { CommandContext(deviceId: deviceId, hlc: hlcGen.now()) }

    let (itemId, added) = try ItemCommands.confirmItem(
        householdId: UUID(), homeId: homeId, roomId: roomId, label: "Blue sofa", category: .furniture,
        quantity: 1, quantityIsEstimate: false, volume: sofaVolume, weight: sofaWeight, dimensionRange: nil,
        fragile: false, disassemblyNotes: nil, modelProvenance: [], proposalId: UUID(), context: ctx(),
    )
    try store.append([added])

    let dispositionEnvelope = try ItemCommands.setDisposition(householdId: added.householdId, itemId: itemId, disposition: .donate, context: ctx())
    try store.append([dispositionEnvelope])

    let item = try store.item(id: itemId)
    #expect(item?.disposition == .donate)
    // Every other field survives untouched.
    #expect(item?.label == "Blue sofa")
    #expect(try store.items(homeId: homeId).first?.disposition == .donate)
}

/// Setting a disposition more than once (the user changes their mind) always leaves the latest
/// choice in place - there is no special-casing of "already set" in the projector.
@Test func itemDispositionCanBeChangedMoreThanOnce() throws {
    let store = try HouseholdStore()
    let hlcGen = HLCGenerator()
    let deviceId = UUID()
    func ctx() -> CommandContext { CommandContext(deviceId: deviceId, hlc: hlcGen.now()) }

    let (itemId, added) = try ItemCommands.confirmItem(
        householdId: UUID(), homeId: UUID(), roomId: UUID(), label: "Blue sofa", category: .furniture,
        quantity: 1, quantityIsEstimate: false, volume: sofaVolume, weight: sofaWeight, dimensionRange: nil,
        fragile: false, disassemblyNotes: nil, modelProvenance: [], proposalId: UUID(), context: ctx(),
    )
    try store.append([added])

    try store.append([try ItemCommands.setDisposition(householdId: added.householdId, itemId: itemId, disposition: .storage, context: ctx())])
    #expect(try store.item(id: itemId)?.disposition == .storage)

    try store.append([try ItemCommands.setDisposition(householdId: added.householdId, itemId: itemId, disposition: .move, context: ctx())])
    #expect(try store.item(id: itemId)?.disposition == .move)
}
