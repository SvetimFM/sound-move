import Foundation
import HomerContracts
import HomerDomain

/// A whole image inspected at review. A separate records photo has no
/// recognition step, and is never an input to a recognition request.
public struct CartonFrame: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let data: Data
    public let step: Int?
    public let takenAt: Date
    private let sessionID: UUID?

    public init(recordsPhoto: Data, takenAt: Date = Date()) {
        id = UUID()
        data = recordsPhoto
        step = nil
        self.takenAt = takenAt
        sessionID = nil
    }

    /// Only prepared bytes from this exact step can support a finding.
    init(_ request: PreparedBoxStep, takenAt: Date) throws {
        guard request.frameIDs.count == 1, let id = request.frameIDs.first,
            request.value.frames.count == 1, let encoded = request.value.frames.first?.data,
            let jpeg = Data(base64Encoded: encoded), !jpeg.isEmpty
        else { throw BoxReviewError.photo }
        self.id = id
        data = jpeg
        self.takenAt = takenAt
        self.sessionID = request.sessionID
        step = request.value.stepIndex
    }

    public var sourceFrameID: UUID? { step == nil ? nil : id }
    func matches(_ session: BoxPackingSession) -> Bool {
        guard let step else { return sessionID == nil }
        return sessionID == session.id && session.includes(frameID: id, at: step)
    }
    public var name: String {
        if let step { return "View \(step+1)" }
        return "Records photo"
    }
}
