import Foundation
import HomerContracts

/// The role is part of a photo's identity. Both pre-load and loaded photos
/// use .pickup at the media layer, but are not interchangeable in a report.
public enum ConditionMoment: String, CaseIterable, Equatable, Hashable, Sendable, Identifiable {
    case before, pickup, delivery
    public var id: Self { self }
    public var label: String {
        switch self {
        case .before: "Before loading"
        case .pickup: "At pickup"
        case .delivery: "At delivery"
        }
    }
    var point: CustodyPoint { self == .delivery ? .delivery : .pickup }
    init?(_ status: MoveConditionRecordedStatus) {
        guard MoveConditionRecordedStatus.allKnown.contains(status) else { return nil }
        self = status == .beforeLoading ? .before : status.point == .pickup ? .pickup : .delivery
    }
}

/// One index per reconciliation. Two disconnected writers might independently
/// use a photo for different subjects. Fail closed on both, including in a
/// claim, until the family can reconcile the records.
struct ConditionPhotoIndex {
    private struct Owner: Hashable {
        let id: UUID
        let kind: MoveConditionRecordedSubject
        let moment: ConditionMoment
    }
    private var sources = [UUID: CaptureProjection]()
    private var owners = [UUID: Owner]()
    private var conflicts = Set<UUID>()

    init(_ board: MoveBoard) {
        for image in board.captures {
            guard image.moveId == board.move.id, image.householdId == board.move.householdId,
                image.homeId == board.move.originHomeId, [.jpeg, .heic].contains(image.mediaType),
                [.pickup, .delivery].contains(image.custodyPoint), image.byteCount > 0
            else { continue }
            if sources.updateValue(image, forKey: image.id) != nil { conflicts.insert(image.id) }
        }
        for note in board.observations {
            let value = note.value
            guard let photo = value.captureId else { continue }
            guard let moment = ConditionMoment(value.status), value.consistentCount else {
                conflicts.insert(photo)
                continue
            }
            let owner = Owner(id: value.subjectId, kind: value.subject, moment: moment)
            if let stored = owners.updateValue(owner, forKey: photo), stored != owner { conflicts.insert(photo) }
        }
    }

    func matches(
        _ photo: UUID, moment: ConditionMoment, id: UUID, subject: MoveConditionRecordedSubject, room: UUID
    ) -> Bool {
        guard let source = sources[photo], source.custodyPoint == moment.point, source.roomId == room,
            !conflicts.contains(photo)
        else { return false }
        let needed = Owner(id: id, kind: subject, moment: moment)
        return owners[photo].map { $0 == needed } ?? true
    }
}

extension LoadLine {
    public func photo(at moment: ConditionMoment) -> UUID? {
        switch moment {
        case .before: beforePhotoID
        case .pickup: loadingPhotoID
        case .delivery: deliveryPhotoID
        }
    }
}

/// The selected source identity. Even a brand-new delivery picture is
/// bound to one immutable selection, never supplied by "latest" lookup.
public enum InspectionSource: Equatable, Sendable {
    case saved(CaptureProjection)
    case unsaved(selection: UUID, source: CaptureAddedSource)

    public var sourceLabel: String {
        switch self {
        case .saved(let capture): capture.proofSource
        case .unsaved(_, .camera): "Camera · not saved"
        case .unsaved: "Selected photo · not saved"
        }
    }
    public var savedAt: Date? {
        guard case .saved(let capture) = self else { return nil }
        return capture.takenAt
    }
}

public struct ConditionPair: Identifiable, Equatable, Sendable {
    public let review: ConditionReview
    public let earlier: ConditionMoment
    public let first: InspectionSource
    public let second: InspectionSource
    public var id: ConditionMoment { earlier }
    public var buttonTitle: String {
        switch (earlier, second) {
        case (.before, .unsaved): "Compare new photo with before loading"
        case (.pickup, .unsaved): "Compare new photo with pickup"
        case (.before, .saved): "Compare before loading and delivery"
        default: "Compare pickup and delivery"
        }
    }
    public var reminder: String {
        if review.line.isGroup {
            return
                "This line covers \(review.line.quantity) pieces. Make sure both pictures show the same piece in the group."
        }
        if review.line.subject == .box {
            return "Check the same box and side. A photo of a box cannot establish the condition of its contents."
        }
        return "Look for a shared detail, such as the same corner or handle. Check the whole piece in person."
    }

    public static func available(
        for review: ConditionReview, on board: MoveBoard, draft: InspectionSource? = nil
    ) -> [Self] {
        guard review.arrival, (try? review.check(on: board)) != nil else { return [] }
        let line = review.line
        func saved(_ moment: ConditionMoment) -> InspectionSource? {
            guard let id = line.photo(at: moment),
                let photo = board.captures.first(where: { $0.id == id && $0.moveId == review.moveID })
            else { return nil }
            return .saved(photo)
        }
        let second: InspectionSource
        if let draft {
            guard case .unsaved(_, let source) = draft, [.camera, .photoLibrary].contains(source) else { return [] }
            second = draft
        } else {
            guard let delivery = saved(.delivery) else { return [] }
            second = delivery
        }
        return [ConditionMoment.before, .pickup].compactMap { earlier in
            guard let first = saved(earlier) else { return nil }
            return Self(review: review, earlier: earlier, first: first, second: second)
        }
    }

    public func check(on board: MoveBoard, draft: InspectionSource?) throws {
        guard Self.available(for: review, on: board, draft: draft).contains(self) else { throw CountError.stale }
    }
}
