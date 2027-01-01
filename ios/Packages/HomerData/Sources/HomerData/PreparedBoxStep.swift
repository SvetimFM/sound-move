import Foundation
import HomerContracts
import HomerDomain

/// Retain only a device-local frame id beside the request. Constructing a network-capable
/// step always runs the same image pipeline as walkthrough and inventory recognition.
public struct PreparedBoxStep: Sendable {
    public let value: BoxContentsStepInput
    public let sessionID: UUID
    public let frameIDs: [UUID]

    public init(session: BoxPackingSession, frames: [(id: UUID, bytes: Data)]) throws {
        guard (1...4).contains(frames.count), Set(frames.map(\.id)).count == frames.count else {
            throw BoxReviewError.response
        }
        let prepared = try frames.enumerated().map { index, frame in
            WalkthroughFrame(
                index: index, mediaType: .imageJpeg,
                data: try InventoryImagePrep.prepareWalkthroughFrameBase64(plaintext: frame.bytes),
                respondingToGuidanceId: nil)
        }
        try self.init(session, prepared: prepared, ids: frames.map(\.id))
    }

    private init(_ session: BoxPackingSession, prepared: [WalkthroughFrame], ids: [UUID]) throws {
        guard prepared.reduce(0, { $0 + $1.data.utf8.count }) <= WalkthroughStep.maxEncodedFrameBytes,
            ids.allSatisfy({ !session.includes(frameID: $0) })
        else { throw BoxReviewError.photo }
        sessionID = session.id
        value = try session.request(frames: prepared)
        frameIDs = ids
    }

    /// A person may answer while image processing runs. Use the same
    /// prepared bytes with the current decisions and the same scope.
    func includingReplies(_ session: BoxPackingSession) throws -> Self {
        guard session.id == sessionID, session.stepIndex == value.stepIndex, session.sentPlan == value.planned
        else { throw BoxReviewError.stale }
        return try Self(session, prepared: value.frames, ids: frameIDs)
    }

    #if DEBUG || (SWIFT_PACKAGE && os(macOS))
    public func sampleResponse() -> BoxContentsStepResponse {
        var found = value.planned.filter { !value.seenRefs.contains($0.ref) }.prefix(2).map {
            BoxObservation(
                boxNumber: value.boxNumber, frameIndex: 0, itemRef: $0.ref,
                label: WalkthroughPrivacy.limit($0.label, 120),
                quantity: $0.quantity == 6 ? 4 : min(10_000, $0.quantity), confidence: 0.65)
        }
        if value.stepIndex == 0 && found.isEmpty {
            found.append(
                .init(
                    boxNumber: value.boxNumber, frameIndex: 0, itemRef: nil, label: "Blue mugs", quantity: 4,
                    confidence: 0.68))
        }
        if value.stepIndex == 1 {
            found.append(
                .init(
                    boxNumber: value.boxNumber, frameIndex: 0, itemRef: nil, label: "Tea towel", quantity: 1,
                    confidence: 0.79))
        }
        let questions: [BoxPackingQuestion] =
            value.stepIndex == 0 ? [.init(question: "Is the whole set inside?", options: ["Yes", "Only some"])] : []
        let guide = value.stepIndex == 0 ? ["Check the padding before you close the box."] : []
        return .init(
            output: .init(
                recordContents: found, guides: guide, questions: questions, notes: [],
                boxStatus: .init(
                    boxNumber: value.boxNumber, frameIndex: 0, fullness: value.stepIndex == 1 ? .full : .halfFull,
                    estimatedWeight: nil)),
            verification: .init(rejectedCount: 0, warnings: []),
            attempts: [
                .init(
                    task: "box_contents_step", taskVersion: "2", adapter: "fake", model: "scripted",
                    inputTokens: 0, outputTokens: 0, costMicroUsd: 0, latencyMs: 0, outcome: .valid)
            ])
    }
    #endif
}
