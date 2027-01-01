import Foundation
import HomerContracts

/// Fix round 1 item 7 ("Already in your inventory"): whether a fresh "Find items" candidate
/// plausibly names an item this room already has a *confirmed* `item.added` for, from an earlier
/// run - same category plus a label match, or a capture-and-bounding-box overlap with an
/// already-confirmed candidate's own `seenIn`. Pure and testable without a database: the caller
/// (`AppEnvironment.findItems`) resolves every past run's confirmed candidates to
/// `ConfirmedInventoryRecord`s (via `HouseholdStore.allInventoryProposals(roomId:)`, each
/// candidate's `seenIn` already resolved to a real capture id through its own proposal) before
/// calling in here.
public enum InventoryDuplicateDetection {
    /// One already-confirmed candidate from some past "Find items" run in this room, with its
    /// `seenIn` already resolved from image index to capture id (through whichever proposal it
    /// came from - a `SeenCapture` carries no image index of its own, since that's only ever
    /// meaningful relative to one specific request).
    public struct ConfirmedInventoryRecord: Hashable, Sendable {
        public let category: ItemCategory
        public let label: String
        public let seenIn: [SeenCapture]

        public init(category: ItemCategory, label: String, seenIn: [SeenCapture]) {
            self.category = category
            self.label = label
            self.seenIn = seenIn
        }
    }

    public struct SeenCapture: Hashable, Sendable {
        public let captureId: UUID
        public let boundingBox: BoundingBox?

        public init(captureId: UUID, boundingBox: BoundingBox?) {
            self.captureId = captureId
            self.boundingBox = boundingBox
        }
    }

    /// A box counts as "the same object, seen again" once it overlaps an existing box by at
    /// least this fraction of its own area (intersection-over-union) - high enough that two
    /// merely-nearby items in a cluttered room don't false-positive, low enough to tolerate the
    /// model drawing a visibly different box around the same physical object on a second pass.
    static let boundingBoxOverlapThreshold = 0.3

    public static func isAlreadyInInventory(
        label: String, category: ItemCategory, seenIn: [SeenCapture], existing: [ConfirmedInventoryRecord],
    ) -> Bool {
        existing.contains { record in
            guard record.category == category else { return false }
            if labelsMatch(label, record.label) { return true }
            return seenIn.contains { candidateSeen in
                record.seenIn.contains { existingSeen in
                    candidateSeen.captureId == existingSeen.captureId
                        && overlapRatio(candidateSeen.boundingBox, existingSeen.boundingBox) >= boundingBoxOverlapThreshold
                }
            }
        }
    }

    /// Simple, deliberately literal matching (unlike `packages/ai`'s `fuzzyLabelMatch`, which
    /// this doesn't need to stay byte-for-byte compatible with - there is no shared-vectors
    /// contract for this on-device-only heuristic): case-insensitive and whitespace-trimmed, so
    /// "Blue sofa" and "blue sofa " match but "Sofa" and "Loveseat" do not. A model describing
    /// the exact same still-sitting-there object on a second pass over the same room typically
    /// repeats its own label near-verbatim; category already narrows the comparison a great deal.
    static func labelsMatch(_ a: String, _ b: String) -> Bool {
        normalize(a) == normalize(b)
    }

    static func normalize(_ label: String) -> String {
        label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// RoomPlan 1 (docs/briefs/roomplan-1-capture-per-room.md): one `.measured` candidate still
    /// pending in this room's own proposal, for `duplicateOfMeasured` to check a fresh photo
    /// candidate against. Unlike `ConfirmedInventoryRecord`, this has no `seenIn` - a measured
    /// candidate was never "seen" in a photo at all - so only category and label matching apply.
    public struct MeasuredCandidate: Hashable, Sendable {
        public let id: UUID
        public let category: ItemCategory
        public let label: String

        public init(id: UUID, category: ItemCategory, label: String) {
            self.id = id
            self.category = category
            self.label = label
        }
    }

    /// Whether a fresh photo-derived candidate plausibly describes the same physical object as
    /// one of this room's still-pending RoomPlan-measured candidates.
    ///
    /// Fix round 1 finding 1 (correctness review): matching this *only* by exact label
    /// (`labelsMatch`, same as `isAlreadyInInventory` uses for same-source matching) almost never
    /// fires in practice, because the two sources don't describe items the same way - RoomPlan's
    /// own labels are generic category names (`InventoryCandidateFactory.measuredLabel`: "Sofa",
    /// "Washer dryer"), while the model's photo labels are descriptive ("Gray sectional sofa").
    /// Deliberately *not* reusing `labelsMatch` for same-source matching (`isAlreadyInInventory`,
    /// `duplicateOfMeasuredReturnsTheFirstMatchWhenMoreThanOneMeasuredCandidateQualifies` below) -
    /// those stay exact, since both sides there already describe things the same way.
    ///
    /// This instead matches, within the same category, on any of:
    /// 1. an exact label match (still checked first - cheap and unambiguous when it holds);
    /// 2. a shared whole word between the two labels, checked in either direction
    ///    (`crossSourceLabelsOverlap`) - since a measured label's words *are* the RoomPlan
    ///    category's own keyword (`measuredLabel(for:)`'s output), this is what catches "Gray
    ///    sectional sofa" against "Sofa" without the reverse holding too strictly;
    /// 3. category alone, but *only* when exactly one pending measured candidate of that
    ///    category exists in the room - with a single candidate there is nothing else in that
    ///    category it could be confused with, so an otherwise-unmatched label still counts as the
    ///    same item; with more than one, matching on category alone would be a guess about
    ///    *which* one, so this deliberately returns `nil` instead.
    ///
    /// Returns the matching measured candidate's id, or `nil`. The caller
    /// (`AppEnvironment.findItems`) adds that id to the photo candidate's own
    /// `duplicateOfCandidateIds`, the same flag any other flagged duplicate carries - which
    /// excludes it from "Confirm all" (`InventoryReviewPolicy.isEligibleForConfirmAll`) and
    /// means "Merge" folds it *into* the measured candidate (`InventoryReviewPolicy.
    /// firstPendingDuplicateTarget` finds the measured one; `merge(_:into:)` keeps the target's
    /// own volume/weight untouched) - "a measured candidate wins the volume when both describe
    /// one item" (the brief's own words), without any new UI or merge logic needed.
    public static func duplicateOfMeasured(
        label: String, category: ItemCategory, measured: [MeasuredCandidate],
    ) -> UUID? {
        let sameCategory = measured.filter { $0.category == category }
        if let matched = sameCategory.first(where: { crossSourceLabelsOverlap(label, $0.label) }) {
            return matched.id
        }
        guard sameCategory.count == 1 else { return nil }
        return sameCategory[0].id
    }

    /// Cross-source label match for `duplicateOfMeasured` (fix round 1 finding 1): an exact
    /// match (`labelsMatch`), or any whole word shared between the two labels once normalized -
    /// checked by simple non-empty set intersection, so it holds regardless of which label is the
    /// generic, RoomPlan-shaped one and which is the longer, descriptive, model-shaped one.
    static func crossSourceLabelsOverlap(_ a: String, _ b: String) -> Bool {
        if labelsMatch(a, b) { return true }
        let tokensA = wordTokens(a)
        let tokensB = wordTokens(b)
        guard !tokensA.isEmpty, !tokensB.isEmpty else { return false }
        return !tokensA.isDisjoint(with: tokensB)
    }

    /// Lowercased, whitespace-trimmed words of `label`, split on anything that isn't a letter or
    /// digit (so "Washer-dryer" and "Washer dryer" tokenize the same way). Used only by
    /// `crossSourceLabelsOverlap` - same-source matching (`labelsMatch`) stays a literal,
    /// whole-string comparison, per this finding's own "don't loosen same-source `labelsMatch`".
    static func wordTokens(_ label: String) -> Set<String> {
        Set(
            normalize(label)
                .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
                .map(String.init)
        )
    }

    /// Intersection-over-union of two normalized (0-1) boxes, or 0 when either is missing or
    /// they don't overlap at all.
    static func overlapRatio(_ a: BoundingBox?, _ b: BoundingBox?) -> Double {
        guard let a, let b else { return 0 }
        let intersectionLeft = max(a.x, b.x)
        let intersectionTop = max(a.y, b.y)
        let intersectionRight = min(a.x + a.width, b.x + b.width)
        let intersectionBottom = min(a.y + a.height, b.y + b.height)
        let intersectionWidth = max(0, intersectionRight - intersectionLeft)
        let intersectionHeight = max(0, intersectionBottom - intersectionTop)
        let intersectionArea = intersectionWidth * intersectionHeight
        guard intersectionArea > 0 else { return 0 }
        let unionArea = a.width * a.height + b.width * b.height - intersectionArea
        guard unionArea > 0 else { return 0 }
        return intersectionArea / unionArea
    }
}
