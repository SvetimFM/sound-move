import Foundation
import HomerContracts
import HomerDomain
import Observation

/// File identities and pictures belong to the lifetime of a single view.
/// The selection is immutable. There is no network, export or write path.
public struct InspectionImages: Sendable {
    public let first: InspectionPhoto
    public let second: InspectionPhoto
    let pair: ConditionPair
    let draftID: InspectionSource?
    private let stamps: [UUID: SharedQueue.Stamp]

    private static func stamp(_ id: UUID, _ storage: CaptureBlobStore) throws -> SharedQueue.Stamp {
        guard let stamp = try? SharedQueue.Stamp.regular(at: storage.fileURL(captureId: id)) else {
            throw PhotoReviewError.local
        }
        return stamp
    }

    private func validate(store: HouseholdStore, storage: CaptureBlobStore) throws {
        try Task.checkCancellation()
        for (id, original) in stamps {
            guard try Self.stamp(id, storage) == original else { throw PhotoReviewError.stale }
        }
        try store.requireCurrentPair(pair, draft: draftID)
    }

    @concurrent static func load(
        _ pair: ConditionPair, draft: ConditionDraftPhoto?, store: HouseholdStore, storage: CaptureBlobStore
    ) async throws -> Self {
        try Task.checkCancellation()
        try store.requireCurrentPair(pair, draft: draft?.source)
        var stamps = [UUID: SharedQueue.Stamp]()
        func resolve(_ source: InspectionSource) async throws -> InspectionPhoto {
            try Task.checkCancellation()
            switch source {
            case .unsaved:
                guard let draft, draft.source == source else { throw PhotoReviewError.stale }
                return draft.display
            case .saved(let capture):
                let stamp = try Self.stamp(capture.id, storage)
                stamps[capture.id] = stamp
                let bytes: Data
                do {
                    guard let validated = try storage.reviewedImage(capture) else { throw PhotoReviewError.local }
                    bytes = validated
                } catch CaptureBlobStore.Error.householdKeyUnavailable {
                    throw PhotoReviewError.locked
                } catch {
                    throw PhotoReviewError.local
                }
                return try await PhotoDesk.shared.run { try InspectionPhoto(bytes) }
            }
        }
        let first = try await resolve(pair.first)
        let second = try await resolve(pair.second)
        let copy = Self(first: first, second: second, pair: pair, draftID: draft?.source, stamps: stamps)
        try copy.validate(store: store, storage: storage)
        return copy
    }

    @concurrent func inspect(confirmed: Bool, store: HouseholdStore, storage: CaptureBlobStore) async throws
        -> InspectionHint
    {
        guard confirmed else { return .needsConfirmation }
        try validate(store: store, storage: storage)
        let hint = try PhotoInspection.compare(first.samples(), second.samples(), sameViewConfirmed: confirmed)
        try validate(store: store, storage: storage)
        return hint
    }
}

public enum InspectionLayout: CaseIterable, Identifiable, Sendable {
    case both, earlier, later
    public var id: Self { self }
    public var label: String {
        switch self {
        case .both: "Both"
        case .earlier: "Earlier"
        case .later: "Delivery"
        }
    }
}

/// Selection changes, a dismissed sheet and loss of scene activity retire
/// both the displayed content and any unfinished operation.
@Observable @MainActor public final class InspectionSession {
    public var layout = InspectionLayout.both
    public var focus = InspectionFocus()
    public private(set) var views: InspectionImages?
    public private(set) var hint: InspectionHint?
    public private(set) var failure: PhotoReviewError?
    public private(set) var working = false
    public var confirmed = false {
        didSet {
            if !confirmed {
                operation = nil
                hint = nil
                working = false
            }
        }
    }
    private var lifetime = UUID()
    private var operation: UUID?

    public init() {}

    public func watch(
        _ pair: ConditionPair, draft: ConditionDraftPhoto?, store: HouseholdStore, storage: CaptureBlobStore
    ) async {
        clear()
        let token = lifetime
        do {
            for try await current in store.observePair(pair, draft: draft?.source) {
                guard token == lifetime, !Task.isCancelled else { return }
                guard current else { throw PhotoReviewError.stale }
                guard views == nil else { continue }
                let images = try await InspectionImages.load(pair, draft: draft, store: store, storage: storage)
                guard token == lifetime, !Task.isCancelled else { return }
                views = images
            }
            if token == lifetime { clear() }
        } catch {
            if token == lifetime { invalidate(error) }
        }
    }

    public func inspect(store: HouseholdStore, storage: CaptureBlobStore) async {
        guard let views, confirmed, !working else { return }
        let id = UUID()
        operation = id
        working = true
        hint = nil
        do {
            let result = try await views.inspect(confirmed: confirmed, store: store, storage: storage)
            guard id == operation, confirmed else { return }
            working = false
            operation = nil
            if !Task.isCancelled { hint = result }
        } catch {
            if id == operation { invalidate(error) }
        }
    }

    private func invalidate(_ error: Error) {
        clear()
        if !Task.isCancelled { failure = error as? PhotoReviewError ?? .stale }
    }

    public func clear() {
        lifetime = UUID()
        confirmed = false
        views = nil
        failure = nil
        layout = .both
        focus.reset()
    }
}
