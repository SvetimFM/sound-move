import Foundation
import HomerContracts

/// One household concept (a synonym group's canonical member, e.g. "sofa") matched against the
/// quote's listed inventory, with both sides' quantities so a quantity shortfall is visible even
/// when the item itself is present (docs/briefs/phase-1d-diff-and-risk.md deliverable 2:
/// "normalized label tokens, a category synonym table... and quantities"). `quotedQuantity` is
/// at least `householdQuantity` here - see `MissingInventoryItem` for the partial-shortfall case.
public struct MatchedInventoryItem: Hashable, Sendable {
    public let label: String
    public let category: ItemCategory
    public let householdQuantity: Int
    public let quotedQuantity: Int
    public let weightRange: WeightRange?

    public init(label: String, category: ItemCategory, householdQuantity: Int, quotedQuantity: Int, weightRange: WeightRange?) {
        self.label = label
        self.category = category
        self.householdQuantity = householdQuantity
        self.quotedQuantity = quotedQuantity
        self.weightRange = weightRange
    }
}

/// A household concept the quote doesn't fully cover: either entirely absent (`quotedQuantity ==
/// 0`, the brief's "Sectional missing") or short by count (`0 < quotedQuantity <
/// householdQuantity`, e.g. the household has two nightstands and the quote lists one).
public struct MissingInventoryItem: Hashable, Sendable {
    public let label: String
    public let category: ItemCategory
    public let householdQuantity: Int
    public let quotedQuantity: Int
    public let weightRange: WeightRange?

    public init(label: String, category: ItemCategory, householdQuantity: Int, quotedQuantity: Int, weightRange: WeightRange?) {
        self.label = label
        self.category = category
        self.householdQuantity = householdQuantity
        self.quotedQuantity = quotedQuantity
        self.weightRange = weightRange
    }
}

/// A concept the quote lists that no household item matches (the brief's "extra on the quote").
public struct ExtraQuoteItem: Hashable, Sendable {
    public let description: String
    public let quantity: Int

    public init(description: String, quantity: Int) {
        self.description = description
        self.quantity = quantity
    }
}

/// The quote's box count against the household's own box-category items (docs/briefs/
/// phase-1d-diff-and-risk.md deliverable 2: "a box-count comparison using box-category items",
/// e.g. "18 boxes quoted, ~34 estimated").
public struct BoxCountComparison: Hashable, Sendable {
    public let quotedCount: Int
    public let estimatedCount: Int

    public init(quotedCount: Int, estimatedCount: Int) {
        self.quotedCount = quotedCount
        self.estimatedCount = estimatedCount
    }

    /// True when the quote falls more than 25% short of the household's own box estimate (the
    /// brief's risk-rule table: "box shortfall over 25%"). False when we have no estimate of our
    /// own (`estimatedCount == 0`) - there is nothing yet to compare the quote against.
    public var isShortfallOverThreshold: Bool {
        guard estimatedCount > 0 else { return false }
        let shortfall = Double(estimatedCount - quotedCount) / Double(estimatedCount)
        return shortfall > 0.25
    }
}

/// `QuoteInventoryMatcher.matchInventory`'s full result.
public struct InventoryMatchResult: Hashable, Sendable {
    public let matched: [MatchedInventoryItem]
    public let missing: [MissingInventoryItem]
    public let extra: [ExtraQuoteItem]
    public let boxes: BoxCountComparison

    public init(matched: [MatchedInventoryItem], missing: [MissingInventoryItem], extra: [ExtraQuoteItem], boxes: BoxCountComparison) {
        self.matched = matched
        self.missing = missing
        self.extra = extra
        self.boxes = boxes
    }
}

/// Matches a quote's listed inventory against the household's own items (docs/briefs/
/// phase-1d-diff-and-risk.md deliverable 2). Deterministic and pure. Unlike `QuoteRiskAssessor`'s
/// scalar quote facts, there is no single "Sourced" value to check against a span here - this
/// compares two lists - but each quote-side entry still has its own span to verify, so
/// `matchInventory` gates every entry by its own `inventory[i]` fact path (fix round 1, item 3).
///
/// Box-category items are handled separately from everything else, by `ItemCategory` on the
/// household side (we know a box when we see one) and by the category synonym table on the quote
/// side (a `QuoteInventoryItem` has no category - only a free-text description). A household item
/// in `category == .boxes` never appears in `matched`/`missing`; a quote item whose description
/// resolves to the "box" concept never appears in `matched`/`extra`. Both instead feed
/// `InventoryMatchResult.boxes`.
public enum QuoteInventoryMatcher {
    /// - Parameters:
    ///   - verifiedFactPaths: Which of the quote's `inventory[i]` entries have re-verified their
    ///     span against the app's own copy of the source document (docs/architecture/domain-model.md
    ///     Provenance), using the same `"inventory[\(i)]"` fact-path convention
    ///     `packages/ai/src/verifiers/spans.ts`'s `checkSpans` uses. An unverified entry is
    ///     dropped before any comparison runs, so it never counts toward `matched`, `missing`,
    ///     `extra` or the box count (fix round 1, item 3: "inventory gaps respect verification") -
    ///     the caller surfaces its own check note about what's still unconfirmed.
    public static func matchInventory(
        household: [InventoryItemSummary], quote: [QuoteInventoryItem], verifiedFactPaths: Set<String>,
    ) -> InventoryMatchResult {
        let verifiedQuote = quote.enumerated()
            .filter { index, _ in verifiedFactPaths.contains("inventory[\(index)]") }
            .map(\.element)
        let householdBoxCount = household.filter { $0.category == .boxes }.reduce(0) { $0 + $1.quantity }
        let nonBoxHousehold = household.filter { $0.category != .boxes }

        // Fold the household's non-box items into one entry per concept, summing quantity and
        // keeping the first-seen label and category. A merged row has no single weight. Two
        // items sharing a concept (e.g. two separately-labeled nightstands) are shown under
        // whichever label was encountered first.
        var householdByConcept: [String: HouseholdConceptEntry] = [:]
        for item in nonBoxHousehold {
            let key = concept(for: item.label)
            if let existing = householdByConcept[key] {
                householdByConcept[key] = HouseholdConceptEntry(
                    label: existing.label, category: existing.category,
                    quantity: existing.quantity + item.quantity, weightRange: nil,
                )
            } else {
                householdByConcept[key] = HouseholdConceptEntry(
                    label: item.label, category: item.category, quantity: item.quantity, weightRange: item.quantity == 1 ? item.weightRange : nil,
                )
            }
        }

        // Same fold for the quote's items, splitting off box-concept items into their own count
        // (a missing `quantity` means "a single named item with no stated quantity" per
        // QuoteInventoryItem's schema doc, so it defaults to 1).
        var quoteBoxCount = 0
        var quoteByConcept: [String: QuoteConceptEntry] = [:]
        for item in verifiedQuote {
            let key = concept(for: item.description)
            let quantity = item.quantity ?? 1
            if key == boxConceptKey {
                quoteBoxCount += quantity
                continue
            }
            if let existing = quoteByConcept[key] {
                quoteByConcept[key] = QuoteConceptEntry(description: existing.description, quantity: existing.quantity + quantity)
            } else {
                quoteByConcept[key] = QuoteConceptEntry(description: item.description, quantity: quantity)
            }
        }

        var matched: [MatchedInventoryItem] = []
        var missing: [MissingInventoryItem] = []
        for (key, entry) in householdByConcept {
            let quotedQuantity = quoteByConcept[key]?.quantity ?? 0
            if quotedQuantity >= entry.quantity {
                matched.append(MatchedInventoryItem(
                    label: entry.label, category: entry.category, householdQuantity: entry.quantity,
                    quotedQuantity: quotedQuantity, weightRange: entry.weightRange,
                ))
            } else {
                missing.append(MissingInventoryItem(
                    label: entry.label, category: entry.category, householdQuantity: entry.quantity,
                    quotedQuantity: quotedQuantity, weightRange: entry.weightRange,
                ))
            }
        }

        let householdConceptKeys = Set(householdByConcept.keys)
        let extra = quoteByConcept
            .filter { key, _ in !householdConceptKeys.contains(key) }
            .map { _, entry in ExtraQuoteItem(description: entry.description, quantity: entry.quantity) }

        // Dictionary iteration order is not deterministic - sort for a stable, testable result.
        return InventoryMatchResult(
            matched: matched.sorted { $0.label < $1.label },
            missing: missing.sorted { $0.label < $1.label },
            extra: extra.sorted { $0.description < $1.description },
            boxes: BoxCountComparison(quotedCount: quoteBoxCount, estimatedCount: householdBoxCount),
        )
    }

    private struct HouseholdConceptEntry {
        let label: String
        let category: ItemCategory
        let quantity: Int
        let weightRange: WeightRange?
    }

    private struct QuoteConceptEntry {
        let description: String
        let quantity: Int
    }

    /// The canonical key `concept(for:)` returns for the box-item synonym group. Box-category
    /// household items are detected via `ItemCategory` instead, so this only matters for the
    /// quote side.
    private static let boxConceptKey = "box"

    /// Each inner array is one concept's synonyms, checked against a label's *head noun* (not
    /// just single tokens appearing anywhere) against a label's normalized tokens; the concept's
    /// canonical key is the array's first entry. docs/briefs/phase-1d-diff-and-risk.md names
    /// couch/sofa/sectional, dresser/chest/bureau, bed/mattress/box spring and TV/television
    /// explicitly; the rest round out common moving-inventory items.
    ///
    /// Order matters: "bed" (with the two-token phrase "box spring") is checked before "box", so
    /// a quote line reading just "Box spring" resolves to the bed concept rather than being
    /// counted as a moving box. Do not reorder "box" above "bed".
    private static let synonymGroups: [[String]] = [
        ["sofa", "couch", "sectional", "loveseat"],
        ["dresser", "chest", "bureau", "chest of drawers"],
        ["bed", "mattress", "box spring", "boxspring", "bed frame", "headboard"],
        ["tv", "television"],
        ["table", "dining table", "kitchen table", "coffee table"],
        ["desk"],
        ["chair", "armchair", "recliner", "office chair"],
        ["nightstand", "night stand", "end table"],
        ["bookshelf", "bookcase"],
        ["wardrobe", "armoire"],
        ["refrigerator", "fridge"],
        ["washer", "washing machine"],
        ["dryer", "clothes dryer"],
        ["piano"],
        ["treadmill", "exercise bike", "elliptical"],
        [boxConceptKey, "boxes", "carton", "cartons", "tote", "totes"],
    ]

    /// The concept a label or description resolves to: a synonym group's canonical key, or - when
    /// nothing matches - the label's own cleaned-up text, so two otherwise-unknown items only
    /// match each other when they say essentially the same thing.
    ///
    /// A synonym matches only on the label's *head noun* - the tail of its primary clause once
    /// count/size/color/material modifiers are dropped - never a word that merely appears
    /// somewhere earlier (fix round 1, item 2). That is what keeps "TV stand" distinct from "TV",
    /// "chest freezer" from "dresser" and "desk chair" from "desk", while still resolving "65 inch
    /// TV" (digit and size-unit modifiers dropped, head noun "tv"), "large sectional sofa" (size
    /// modifier dropped, head noun "sofa") and "queen box spring" (size modifier dropped, head
    /// phrase "box spring") correctly - the box-spring special case falls out of the same
    /// tail-anchored phrase check, so it needs no separate handling.
    static func concept(for text: String) -> String {
        // A Seattle file keeps the printed line number as a prefix. Match
        // on the original words without dropping sizes in arbitrary labels.
        let prefix = text.range(of: #"^Item [0-9]{2,4} · "#, options: .regularExpression)
        let text = prefix.map { String(text[$0.upperBound...]) } ?? text
        let headNounTokens = headNounTokens(in: primaryClause(of: text))
        for group in synonymGroups {
            for synonym in group where endsWithPhrase(normalizedTokens(synonym), tail: headNounTokens) {
                return group[0]
            }
        }
        return normalizedTokens(text).joined(separator: " ")
    }

    /// The portion of a label before its first dash or comma. A label often adds an elaboration
    /// after one of those ("Boxes - books", "6 boxes, misc", "Boxspring, queen") that describes
    /// the same item further rather than naming a second one - the head noun always lives in this
    /// primary clause.
    private static func primaryClause(of text: String) -> Substring {
        if let separator = text.rangeOfCharacter(from: headNounClauseSeparators) {
            return text[text.startIndex..<separator.lowerBound]
        }
        return text[...]
    }

    private static let headNounClauseSeparators = CharacterSet(charactersIn: "-,")

    /// `normalizedTokens`, with count/size/color/material modifier tokens filtered out - what
    /// remains is the label's head noun (or, for a multi-word synonym like "box spring" or "chest
    /// of drawers", its head-noun phrase).
    private static func headNounTokens(in clause: Substring) -> [String] {
        normalizedTokens(String(clause)).filter { !isModifier($0) }
    }

    private static func isModifier(_ token: String) -> Bool {
        token.allSatisfy(\.isNumber) || modifierTokens.contains(token)
    }

    /// Count modifiers (bare numbers, handled separately in `isModifier`) plus the size, color and
    /// material words common in household-item descriptions. Not exhaustive - just enough to keep
    /// a head noun like "tv" or "sofa" from being buried under an adjective ahead of it.
    private static let modifierTokens: Set<String> = [
        // size
        "small", "medium", "large", "mini", "compact", "oversized", "jumbo", "standard",
        "king", "queen", "full", "twin", "double", "single",
        "inch", "inches", "in", "ft", "feet", "foot", "cm",
        // color
        "black", "white", "gray", "grey", "red", "blue", "green", "yellow", "brown",
        "beige", "tan", "navy", "silver", "gold", "ivory", "cream", "purple", "orange", "pink",
        // material
        "wood", "wooden", "metal", "plastic", "glass", "leather", "fabric", "steel",
        "aluminum", "oak", "pine", "mahogany", "walnut", "upholstered", "wicker", "rattan",
        "marble", "granite", "ceramic",
    ]

    /// True when `phrase`'s tokens equal the *tail* of `tokens` (so the two-token phrase "box
    /// spring" only matches a label whose last two words are "box" then "spring", not one that
    /// separately mentions a "box" somewhere earlier and a "spring" at the end).
    private static func endsWithPhrase(_ phrase: [String], tail tokens: [String]) -> Bool {
        guard !phrase.isEmpty, phrase.count <= tokens.count else { return false }
        return Array(tokens.suffix(phrase.count)) == phrase
    }

    /// Lowercases, turns punctuation into spaces, and lightly singularizes each token (drops a
    /// trailing "s" or "es", but never for a token already ending "ss" like "mattress") so
    /// "Boxes", "box" and "TVs" all compare equal. A deliberately simple stemmer, not a general
    /// one - good enough for the short labels and descriptions this comparison actually sees.
    private static func normalizedTokens(_ text: String) -> [String] {
        let cleaned = String(text.lowercased().map { $0.isLetter || $0.isNumber ? $0 : " " })
        return cleaned.split(separator: " ").map { singularize(String($0)) }
    }

    private static func singularize(_ token: String) -> String {
        guard token.count > 3, !token.hasSuffix("ss") else { return token }
        if token.hasSuffix("es") { return String(token.dropLast(2)) }
        if token.hasSuffix("s") { return String(token.dropLast(1)) }
        return token
    }
}
