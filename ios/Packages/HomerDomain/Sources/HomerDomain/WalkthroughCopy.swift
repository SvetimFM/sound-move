import Foundation

/// What the walkthrough screen's cards say (CORRECTNESS_BAR item 3: "what a card says" is a
/// decision, and belongs here, not in `ios/Homer/`). Plain words from `docs/glossary.md`; every
/// sentence here is composed from the model's own `target`/`reason`/`summary` text, never
/// invented copy pretending to know something the model didn't say.
public enum WalkthroughGuidanceCopy {
    /// "Zoom in on the bookshelf · I can see books but can't count them" (the brief's own
    /// example): `verbPhrase(for:)` plus the model's own `target` and `reason`, joined with a
    /// middle dot - the same separator the journey's own item-chip line uses.
    public static func line(for guidance: WalkthroughSession.GuidanceEntry) -> String {
        "\(verbPhrase(for: guidance.kind)) \(guidance.target) \u{00B7} \(guidance.reason)"
    }

    public static func verbPhrase(for kind: WalkthroughStep.GuidanceKind) -> String {
        switch kind {
        case .zoomIn: return "Zoom in on"
        case .open: return "Open"
        case .lookInside: return "Look inside"
        case .lookUnder: return "Look under"
        case .lookBehind: return "Look behind"
        case .stepBack: return "Step back from"
        case .pan: return "Pan across"
        case .betterLight: return "Get better light on"
        case .holdStill: return "Hold still on"
        case .other: return "Check"
        }
    }
}

/// The live item-chip line ("✓ Sectional sofa · ✓ 65\" TV · ✓ ~6 medium boxes of books",
/// docs/briefs/core-1-guided-walkthrough.md "Goal") for one proposed item.
public enum WalkthroughItemChipCopy {
    public static func chipText(for item: WalkthroughSession.ProposedItem) -> String {
        let quantityPrefix: String
        if item.quantity > 1 {
            quantityPrefix = (item.quantityIsEstimate ? "~\(item.quantity) " : "\(item.quantity) ")
        } else {
            quantityPrefix = ""
        }
        return "\u{2713} \(quantityPrefix)\(item.label)"
    }
}

/// The coverage line under the room name ("Mostly covered · still to check: closet, under the
/// bed", docs/briefs/core-1-guided-walkthrough.md "Walkthrough screen"). `nil` until the model's
/// first `room_status` action arrives.
public enum WalkthroughCoverageCopy {
    public static func line(for status: WalkthroughStep.RoomStatus?) -> String? {
        guard let status else { return nil }
        let coverageWords = coverageWords(status.coverage)
        guard !status.remainingAreas.isEmpty else { return coverageWords }
        return "\(coverageWords) \u{00B7} still to check: \(status.remainingAreas.joined(separator: ", "))"
    }

    public static func coverageWords(_ coverage: WalkthroughStep.Coverage) -> String {
        switch coverage {
        case .justStarted: return "Just started"
        case .partial: return "Partly covered"
        case .mostlyCovered: return "Mostly covered"
        case .complete: return "Covered"
        }
    }
}
