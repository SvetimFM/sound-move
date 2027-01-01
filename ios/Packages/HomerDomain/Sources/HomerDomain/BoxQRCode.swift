import Foundation

/// What a box label's QR code encodes, and how a scan is read back (docs/briefs/
/// phase-2d-diy-and-container-moves.md part 2d-2 "Labels": "a QR code that encodes only an opaque
/// box id. Not the contents, not the household, not an address, since anyone can read a label").
/// Pure string<->UUID encoding, no CoreImage/VisionKit dependency at all - the label's own pixels
/// (`BoxLabelPDF`, HomerData) and the scanner view (`BoxScannerView`, app target, thin per this
/// phase's own Environment note: "keep the decision logic testable and the scanner view thin")
/// both call through this type rather than growing any decision logic of their own.
public enum BoxQRCode {
    /// Every Homer box label's payload starts with this literal prefix, so a label can be told
    /// apart from a QR code that happens to contain a bare UUID for an unrelated reason, and so a
    /// decode failure can tell "not a Homer box code at all" apart from "a Homer box code for an
    /// id this household doesn't have" (`decode` only handles the former; the latter is the
    /// caller's own lookup, `BoxScanOutcome`).
    public static let payloadPrefix = "homer:box:"

    /// The exact text this box's printed label's QR code encodes. Lowercased, like every other
    /// id this codebase writes to a wire format (`EventEnvelope`'s own UUID encoding) - case
    /// never carries meaning here, so normalizing it keeps `encode`/`decode` exact inverses
    /// regardless of how a scanner happens to capitalize what it reads back.
    public static func encode(boxId: UUID) -> String {
        payloadPrefix + boxId.uuidString.lowercased()
    }

    /// Recovers the box id from a scanned string, or `nil` if it isn't shaped like a Homer box
    /// label at all (a foreign QR code - a URL, a product barcode, someone else's app's payload).
    /// Deliberately strict: anything other than the exact prefix followed by nothing but a valid
    /// UUID is rejected, so a lookalike string can never be half-parsed into the wrong id.
    public static func decode(_ payload: String) -> UUID? {
        guard payload.utf8.count == payloadPrefix.utf8.count + 36, payload.hasPrefix(payloadPrefix) else { return nil }
        let idPart = payload.dropFirst(payloadPrefix.count)
        return UUID(uuidString: String(idPart))
    }
}

/// What a scanner view hands back after `BoxQRCode.decode` and a lookup against this household's
/// own boxes - the decision `BoxScannerView` itself stays thin by delegating to (brief
/// Environment note). `.unknownBox` and `.foreignCode` both mean "rejected politely," but with
/// different, honest messages (CORRECTNESS_BAR 6, "failures are honest").
public enum BoxScanOutcome: Hashable, Sendable {
    /// A Homer box label, and this household has a box with that id.
    case recognized(boxId: UUID)
    /// Shaped like a Homer box label, but no box with that id exists in this household (a label
    /// from a deleted box, or - if that ever becomes possible - another household's label).
    case unknownBox(boxId: UUID)
    /// Not a Homer box label at all.
    case foreignCode

    /// The exact text `BoxScannerView` shows the user - a plain, true statement of what happened,
    /// never a generic "error" (CORRECTNESS_BAR 6/9).
    public var rejectionMessage: String? {
        switch self {
        case .recognized:
            return nil
        case .unknownBox:
            return "This label doesn't match a box in this move."
        case .foreignCode:
            return "That's not a Homer box label."
        }
    }

    /// Resolves a raw scanned string against the set of box ids this household currently has.
    /// `knownBoxIds` is the caller's read of its own store (`HomerData`) - this type has no
    /// storage access of its own, matching every other pure decision type in this package.
    public static func resolve(scannedPayload: String, knownBoxIds: Set<UUID>) -> BoxScanOutcome {
        guard let boxId = BoxQRCode.decode(scannedPayload) else { return .foreignCode }
        return knownBoxIds.contains(boxId) ? .recognized(boxId: boxId) : .unknownBox(boxId: boxId)
    }
}
