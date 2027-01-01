import Foundation
import HomerContracts

/// What feature code calls to run one `walkthrough_step` - never a model, never a provider SDK
/// (CLAUDE.md invariant 4), mirroring `GatewayClientProtocol`'s own role for the existing tasks.
/// Operates on the mirror types in `WalkthroughStep`, not on any generated contract type, so this
/// protocol (and everything built against it: `WalkthroughSessionEngine`, every view in
/// `ios/Homer/`) can exist before W1's schemas/gateway task merge. Once they do, the lead's
/// adapter in HomerGateway implements this by calling the real gateway task and mapping
/// `HomerContracts.WalkthroughStepInput`/`Output` to and from `WalkthroughStep.Input`/`Output`
/// field for field - nothing here changes.
public protocol WalkthroughStepping: Sendable {
    func step(_ input: WalkthroughStep.Input) async throws -> WalkthroughStep.Output
}

#if DEBUG || (SWIFT_PACKAGE && os(macOS))
/// A scripted session for tests and DEBUG screenshots (docs/briefs/core-1-guided-walkthrough.md
/// W2: "a fake stepper that plays a scripted session (proposals, a zoom prompt, a question,
/// status changes)"). Deterministic by `input.stepIndex` alone - the lead can screenshot every
/// state of the walkthrough screen without the simulator's absent camera ever needing to produce
/// a real frame. Keep the example in the Mac test host and out of
/// the app and Share extension in iOS Release builds.
public struct FakeWalkthroughStepper: WalkthroughStepping {
    public let script: [WalkthroughStep.Output]
    private let delay: Duration

    public init(script: [WalkthroughStep.Output] = FakeWalkthroughStepper.defaultScript, delay: Duration = .milliseconds(300)) {
        self.script = script
        self.delay = delay
    }

    public func step(_ input: WalkthroughStep.Input) async throws -> WalkthroughStep.Output {
        try await Task.sleep(for: delay)
        guard !script.isEmpty else { return WalkthroughStep.Output(actions: []) }
        return script[min(input.stepIndex, script.count - 1)]
    }

    /// Four steps: a first look (a sofa, a rough box count), guidance plus a question, a
    /// `refines` after the user follows the zoom prompt (a tighter box count, plus the books the
    /// closer look actually revealed), and an inferred closet item to finish - every action kind
    /// the vocabulary has, and every one of this PR's own screenshot states
    /// (`--homer-screenshot-walkthrough-*`, see `DebugLaunchSupport`).
    public static let defaultScript: [WalkthroughStep.Output] = [
        WalkthroughStep.Output(actions: [
            .proposeItem(
                WalkthroughStep.ProposeItem(
                    ref: "sofa-1", label: "Blue sectional sofa", category: .furniture, quantity: 1, quantityIsEstimate: false,
                    volume: VolumeRange(lowCuFt: 55, highCuFt: 70, confidence: 0.7, method: "walkthrough_step"),
                    weight: WeightRange(lowLb: 180, highLb: 260, confidence: 0.7, method: "walkthrough_step"),
                    dimensionRange: DimensionRange(lowIn: 95, highIn: 110, confidence: 0.6, method: "walkthrough_step"),
                    fragile: false, disassemblyNotes: nil, confidence: 0.88, basis: .seen, basisReason: nil,
                    frameReference: WalkthroughStep.FrameReference(frameIndex: 0, boundingBox: BoundingBox(x: 0.1, y: 0.4, width: 0.6, height: 0.4)),
                    refines: nil,
                )
            ),
            .proposeItem(
                WalkthroughStep.ProposeItem(
                    ref: "boxes-1", label: "Moving boxes, medium", category: .boxes, quantity: 6, quantityIsEstimate: true,
                    volume: VolumeRange(lowCuFt: 12, highCuFt: 24, confidence: 0.5, method: "walkthrough_step"),
                    weight: WeightRange(lowLb: 60, highLb: 180, confidence: 0.5, method: "walkthrough_step"),
                    dimensionRange: nil, fragile: false, disassemblyNotes: nil, confidence: 0.6, basis: .seen, basisReason: nil,
                    frameReference: WalkthroughStep.FrameReference(frameIndex: 0, boundingBox: BoundingBox(x: 0.65, y: 0.5, width: 0.3, height: 0.3)),
                    refines: nil,
                )
            ),
            .roomStatus(
                WalkthroughStep.RoomStatus(coverage: .partial, remainingAreas: ["bookshelf", "closet"], summary: "A good start. Still need the bookshelf and the closet.")
            ),
        ]),
        WalkthroughStep.Output(actions: [
            .guide(
                WalkthroughStep.Guide(
                    id: "guide-bookshelf-1", kind: .zoomIn, target: "the bookshelf", reason: "I can see books but can't count them",
                    frameReference: WalkthroughStep.FrameReference(frameIndex: 0, boundingBox: BoundingBox(x: 0.05, y: 0.05, width: 0.3, height: 0.5)),
                    priority: .high,
                )
            ),
            .askUser(WalkthroughStep.AskUser(id: "ask-cabinet-1", question: "Is this cabinet coming with you?", options: ["Yes", "No"], aboutRef: nil)),
            .roomStatus(
                WalkthroughStep.RoomStatus(coverage: .partial, remainingAreas: ["bookshelf", "closet"], summary: "A good start. Still need the bookshelf and the closet.")
            ),
        ]),
        WalkthroughStep.Output(actions: [
            .proposeItem(
                WalkthroughStep.ProposeItem(
                    ref: "boxes-2", label: "Moving boxes, medium", category: .boxes, quantity: 8, quantityIsEstimate: true,
                    volume: VolumeRange(lowCuFt: 16, highCuFt: 28, confidence: 0.75, method: "walkthrough_step"),
                    weight: WeightRange(lowLb: 80, highLb: 220, confidence: 0.75, method: "walkthrough_step"),
                    dimensionRange: nil, fragile: false, disassemblyNotes: nil, confidence: 0.8, basis: .seen, basisReason: nil,
                    frameReference: WalkthroughStep.FrameReference(frameIndex: 0, boundingBox: BoundingBox(x: 0.6, y: 0.45, width: 0.35, height: 0.4)),
                    refines: "boxes-1",
                )
            ),
            .proposeItem(
                WalkthroughStep.ProposeItem(
                    ref: "books-1", label: "Boxes of books", category: .books, quantity: 3, quantityIsEstimate: true,
                    volume: VolumeRange(lowCuFt: 6, highCuFt: 10, confidence: 0.7, method: "walkthrough_step"),
                    weight: WeightRange(lowLb: 90, highLb: 150, confidence: 0.7, method: "walkthrough_step"),
                    dimensionRange: nil, fragile: false, disassemblyNotes: nil, confidence: 0.82, basis: .seen, basisReason: nil,
                    frameReference: WalkthroughStep.FrameReference(frameIndex: 0, boundingBox: BoundingBox(x: 0.05, y: 0.1, width: 0.25, height: 0.45)),
                    refines: nil,
                )
            ),
            .note(WalkthroughStep.Note(text: "Bookshelf is mostly full of books, two shelves deep.")),
            .roomStatus(
                WalkthroughStep.RoomStatus(coverage: .mostlyCovered, remainingAreas: ["closet"], summary: "Mostly covered. Just the closet left.")
            ),
        ]),
        WalkthroughStep.Output(actions: [
            .proposeItem(
                WalkthroughStep.ProposeItem(
                    ref: "closet-1", label: "Winter coats", category: .clothing, quantity: 1, quantityIsEstimate: true,
                    volume: VolumeRange(lowCuFt: 8, highCuFt: 14, confidence: 0.35, method: "walkthrough_step"),
                    weight: WeightRange(lowLb: 15, highLb: 30, confidence: 0.35, method: "walkthrough_step"),
                    dimensionRange: nil, fragile: false, disassemblyNotes: nil, confidence: 0.4, basis: .inferred,
                    basisReason: "The closet was closed. It may hold winter clothes.",
                    frameReference: nil,
                    refines: nil,
                )
            ),
            .note(WalkthroughStep.Note(text: "Closet checked from outside. The door stayed closed.")),
            .roomStatus(WalkthroughStep.RoomStatus(coverage: .complete, remainingAreas: [], summary: "Room looks fully covered.")),
        ]),
    ]
}
#endif
