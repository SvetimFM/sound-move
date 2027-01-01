import Foundation
import HomerContracts

/// One candidate's structural, plausibility and duplicate flags, read from an
/// `InventoryVerificationReport` (docs/briefs/phase-1c-inventory-review.md deliverable 2:
/// "plausibility or duplicate flags"; fix round 1 item 3: "items that fail any structural check
/// aren't eligible for Confirm all").
public struct InventoryItemFlags: Hashable, Sendable {
    /// False when a structural check (range ordering, bounding box, image index or quantity) for
    /// this item failed - fix round 1 item 3: never eligible for "Confirm all", regardless of how
    /// confident or plausible the item otherwise looks.
    public let structurallyValid: Bool
    /// False when a plausibility check for this item failed.
    public let plausible: Bool
    /// Why the plausibility check failed. Null when `plausible` is true.
    public let implausibilityReason: String?
    /// Other items' indices (in the same `InventoryCandidates.items` array) this one was flagged
    /// as a likely duplicate of.
    public let duplicateOfIndices: [Int]

    public init(structurallyValid: Bool = true, plausible: Bool, implausibilityReason: String?, duplicateOfIndices: [Int]) {
        self.structurallyValid = structurallyValid
        self.plausible = plausible
        self.implausibilityReason = implausibilityReason
        self.duplicateOfIndices = duplicateOfIndices
    }

    public static let clean = InventoryItemFlags(structurallyValid: true, plausible: true, implausibilityReason: nil, duplicateOfIndices: [])
}

/// Reads `InventoryVerificationReport.structuralChecks`/`plausibilityChecks`/`duplicateFlags`
/// back into per-item flags, by item index.
///
/// Fix round 1 item 4: resolves every check to the item(s) it concerns via `InventoryCheck.
/// itemIndices` - a structured field the TS verifier (`packages/ai/src/verifiers/inventory.ts`)
/// populates - rather than parsing `description`'s free text. The previous version parsed the
/// leading `"item <N> "` prefix and, for a duplicate flag, the first `" and item "` substring;
/// that broke when a model-derived item *label* itself happened to contain text shaped like
/// another check's description (for example the literal substring `" and item 7"` inside a
/// label), since the parser had no way to tell the label's own text apart from the description's
/// real second index. `itemIndices` is never derived from `description`, so it can't be confused
/// by anything inside it.
public enum InventoryVerificationFlags {
    /// One entry per index in `0..<itemCount`, defaulting to `.clean` for any index the report
    /// says nothing about (every structural check passed, no plausibility failure, no duplicate
    /// flag naming it). An index outside `0..<itemCount` named by a check is ignored, the same
    /// defensive stance the old description-parsing version took for an unparseable description.
    public static func flagsByItemIndex(report: InventoryVerificationReport, itemCount: Int) -> [Int: InventoryItemFlags] {
        var structurallyValid: [Int: Bool] = [:]
        for check in report.structuralChecks where !check.passed {
            for index in check.itemIndices where index < itemCount {
                structurallyValid[index] = false
            }
        }

        var plausible: [Int: Bool] = [:]
        var reasons: [Int: String] = [:]
        for check in report.plausibilityChecks {
            for index in check.itemIndices where index < itemCount {
                // A plausibility check appears at most once per item (`checkPlausibility` in
                // packages/ai/src/verifiers/inventory.ts emits exactly one per item), so there is
                // never a second write to overwrite here - but `passed` wins over any stale
                // default regardless.
                plausible[index] = check.passed
                if !check.passed { reasons[index] = check.reason }
            }
        }

        var duplicatesOf: [Int: [Int]] = [:]
        for check in report.duplicateFlags {
            let indices = check.itemIndices.filter { $0 < itemCount }
            for index in indices {
                duplicatesOf[index, default: []].append(contentsOf: indices.filter { $0 != index })
            }
        }

        var result: [Int: InventoryItemFlags] = [:]
        for index in 0..<itemCount {
            result[index] = InventoryItemFlags(
                structurallyValid: structurallyValid[index] ?? true,
                plausible: plausible[index] ?? true,
                implausibilityReason: reasons[index],
                duplicateOfIndices: Array(Set(duplicatesOf[index] ?? [])).sorted(),
            )
        }
        return result
    }
}
