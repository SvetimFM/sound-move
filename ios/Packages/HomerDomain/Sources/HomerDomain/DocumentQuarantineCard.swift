import Foundation

/// "We couldn't import this file" (docs/briefs/testflight-review-flows.md deliverable 3): a card
/// for a shared file that was quarantined before it ever became a `DocumentProjection` at all -
/// distinct from `QuoteCardView`'s own "Couldn't read this quote - Retry" state, which is for a
/// document that DID ingest (`document.received` committed) but is still stuck on classify/
/// extract. The file itself is never named: the share extension deliberately renames every
/// incoming file before Homer ever sees it (`HomerShare/ShareViewController.swift`'s own "a fresh
/// name per copy, never the original filename"), so there is no real name this card could show
/// without inventing one - the brief's "*name*" placeholder is filled with a plain, honest "this
/// file" instead (docs/product/design-system.md, docs/glossary.md: calm, true copy).
public struct DocumentQuarantineCard: Hashable, Sendable {
    public let documentId: UUID
    public let title: String
    public let explanation: String
    /// Whether "Try again" should show. `false` whenever the reason is one the exact same bytes
    /// would hit again every time (too large, unreadable, empty) - retrying changes nothing.
    /// A retry clears the warning, then the person chooses the PDF again.
    public let canRetry: Bool

    public init(documentId: UUID, title: String, explanation: String, canRetry: Bool) {
        self.documentId = documentId
        self.title = title
        self.explanation = explanation
        self.canRetry = canRetry
    }
}

/// Builds `DocumentQuarantineCard`s from `HouseholdStore.undeliverableImport`'s own
/// `(documentId, lastError)` pairs (HomerData depends on HomerDomain, never the other way, so this
/// takes plain values rather than HomerData's own `UndeliverableImport` type - `AppEnvironment`
/// adapts one to the other).
public enum DocumentQuarantineCardBuilder {
    /// Persist only one known code. Old, unrecognized or missing values
    /// are temporary failures. Raw provider errors must never reach a card.
    public enum Reason: String, CaseIterable, Hashable, Sendable {
        case tooLarge = "tooLong"
        case unreadable = "unreadablePDF"
        case emptyDocument
        case lockedPDF
        case other = "local document import failed"

        public var canRetry: Bool { self == .other }

        public var explanation: String {
            switch self {
            case .tooLarge: "This file exceeds Homer’s size or page limit. Ask for a smaller copy or enter the terms by hand."
            case .unreadable: "Homer couldn’t open this PDF. Ask for a readable copy or enter the terms by hand."
            case .emptyDocument: "This PDF has no pages to read. Check the original and choose a complete copy."
            case .lockedPDF: "This PDF is locked. Ask for a readable copy or enter the terms by hand. Keep the password private."
            case .other: "Homer couldn’t finish saving the file. Check this device’s storage before trying again."
            }
        }
    }

    public static func reason(lastError: String?) -> Reason {
        lastError.flatMap(Reason.init(rawValue:)) ?? .other
    }

    public static func card(documentId: UUID, lastError: String?) -> DocumentQuarantineCard {
        let reason = reason(lastError: lastError)
        return DocumentQuarantineCard(documentId: documentId, title: "We couldn't import this file", explanation: reason.explanation, canRetry: reason.canRetry)
    }
}
