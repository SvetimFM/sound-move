import Foundation
import HomerContracts

/// The tappable bands on the "How big is...?" card (docs/briefs/phase-2b-make-everything-fit.md:
/// "a small skippable card per home... with bands to tap rather than typing"). A band is a UI
/// input affordance, not a ledger fact: tapping one fills in `home.size_set`'s `bedrooms` and
/// `floorArea` from the table below, so the event always stores one honest range rather than a
/// separate, less-precise "band" fact that would just restate the same thing twice. What the card
/// shows and what it writes both live here (CLAUDE.md "No logic in the app target"), so this is
/// what `HomeSizeBandTests` covers.
public enum HomeSizeBand: String, CaseIterable, Hashable, Sendable {
    case studio
    case oneBedroom
    case twoBedroom
    case threeBedroom
    case fourPlusBedroom

    /// The label on the band's own tap target.
    public var displayLabel: String {
        switch self {
        case .studio: return "Studio"
        case .oneBedroom: return "1 bedroom"
        case .twoBedroom: return "2 bedroom"
        case .threeBedroom: return "3 bedroom"
        case .fourPlusBedroom: return "4+ bedroom"
        }
    }

    /// `home.size_set.bedrooms` for this band. The top band is recorded as 4 (schemas/events/
    /// HomeSizeSet.schema.json's own doc comment).
    public var bedrooms: Int {
        switch self {
        case .studio: return 0
        case .oneBedroom: return 1
        case .twoBedroom: return 2
        case .threeBedroom: return 3
        case .fourPlusBedroom: return 4
        }
    }

    /// `home.size_set.floorArea` for this band - a typical range for a home with this many
    /// bedrooms, method `"size_band"` (not `"heuristic"`, which `HomeCapacityEstimator` reserves
    /// for its own derived capacity figure - this is the input the user actually chose, not
    /// something derived from it).
    public var floorArea: AreaRange {
        let (low, high) = Self.floorAreaRangeSqFt[bedrooms] ?? Self.floorAreaRangeSqFt[4]!
        return AreaRange(lowSqFt: low, highSqFt: high, confidence: 0.4, method: "size_band")
    }

    private static let floorAreaRangeSqFt: [Int: (Double, Double)] = [
        0: (400, 600),
        1: (550, 800),
        2: (800, 1200),
        3: (1200, 1800),
        4: (1800, 2800),
    ]
}
