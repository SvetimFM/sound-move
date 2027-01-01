import Foundation
import HomerContracts

/// Compare transcriptions of two public records for one role. This is a
/// conservative input policy, not an agency lookup or evidence of authority.
public struct RegistrationComparison: Equatable, Sendable {
    public let issue: String?
    public let carrierNumberMatched: Bool?

    /// A dedicated carrier line names someone other than the seller. We
    /// have no carrier identifier in MoveTerms. Require a second source and
    /// throw away the extra transcription after comparing it locally.
    public init(
        _ terms: MoveTerms, subject: MoverCheckRecordedSubject, route: MoveRoute,
        name: String?, number: String?, carrierPaper: String? = nil
    ) {
        if subject == .carrier, terms.needsSeparateCarrierCheck, let written = ID(carrierPaper),
            let listed = ID(number), written.supported(on: route, role: .carrier),
            listed.supported(on: route, role: .carrier)
        {
            carrierNumberMatched = written == listed
        } else {
            carrierNumberMatched = nil
        }
        issue = Self.issue(
            terms, subject: subject, route: route, name: name, number: number,
            carrierNumberMatched: carrierNumberMatched)
    }

    public static func hint(route: MoveRoute, role: VendorRole) -> String {
        switch route {
        case .washington:
            "Use the HG, THG or CC permit on the 207 household goods row. Keep the prefix and leading zeros. Check the term and status with UTC."
        case .interstate where role == .broker:
            "Use the broker’s USDOT or MC number, including the prefix and leading zeros."
        case .interstate: "Use the carrier’s USDOT number, including the prefix and leading zeros."
        default: "Confirm the route and applicable rules. Keep an observation until you can check the right registry."
        }
    }

    // Also used at replay. A prior label or optimistic resolution does
    // not get to override the printed identity, role and current route.
    static func issue(
        _ terms: MoveTerms, subject: MoverCheckRecordedSubject, route: MoveRoute,
        name: String?, number: String?, carrierNumberMatched: Bool?
    ) -> String? {
        let carrier = subject == .carrier
        let separate = carrier && terms.needsSeparateCarrierCheck
        let role = terms.role(of: subject)
        let hint = hint(route: route, role: role)
        guard route == .washington || route == .interstate else { return hint }
        guard let expected = carrier ? terms.carrier : terms.vendor,
            let name, sameName(expected, name)
        else {
            return carrier
                ? "Compare the carrier’s full listed name with the carrier on this offer, including punctuation."
                : "Compare the full listed name with the company on this offer, including punctuation."
        }
        guard let listed = ID(number), listed.supported(on: route, role: role) else { return hint }
        if separate {
            if listed.couldBeSeller(terms.identifier) {
                return
                    "That number also appears for the seller. Check the carrier’s own paperwork and independent listing."
            }
            guard carrierNumberMatched == true else {
                return carrierNumberMatched == false
                    ? "The carrier’s written number differs from its listing. Record the discrepancy and ask the office."
                    : "Enter the carrier’s number from its own paperwork as well as the independent listing. " + hint
            }
        } else {
            guard let printed = ID(terms.identifier), printed.supported(on: route, role: role) else {
                return "Ask for a written offer with the company’s registration. " + hint
            }
            guard printed == listed else {
                return "The listed number differs from the offer. Check the prefix and every digit, including zeros."
            }
            if carrierNumberMatched != nil { return "Recheck which company is carrying the shipment." }
        }
        return nil
    }

    /// Preserve punctuation, word boundaries, accents and legal suffixes.
    /// Handle non-Latin business names without dropping unfamiliar letters.
    static func sameName(_ a: String, _ b: String) -> Bool {
        func key(_ text: String) -> String? {
            guard text.utf16.count <= 640, text.unicodeScalars.contains(where: { $0.properties.isAlphabetic }),
                text.unicodeScalars.allSatisfy({
                    ![.control, .format, .lineSeparator, .paragraphSeparator].contains($0.properties.generalCategory)
                })
            else { return nil }
            return QuickMoverCheck.clean(text).lowercased()
        }
        guard let first = key(a) else { return false }
        return first == key(b)
    }

    /// For the household’s own accounting, an unchanged printed reference
    /// can identify two versions even when it cannot establish a permit.
    /// Preserve every separator for an unfamiliar number format.
    static func sameReference(_ a: String, _ b: String) -> Bool {
        if let first = ID(a), let second = ID(b) { return first == second }
        guard a == b, a.utf8.count <= 64, a.utf8.allSatisfy({ (32...126).contains($0) }),
            a.contains(where: { ("1"..."9").contains($0) })
        else { return false }
        return a.range(of: #"^(?:[A-Za-z]{1,12}[ -]?)?[0-9]{1,12}$"#, options: .regularExpression) != nil
    }

    static func sellerOverlap(_ seller: String?, _ number: String) -> Bool {
        ID(number)?.couldBeSeller(seller) == true
    }

    private struct ID: Equatable {
        let kind: String
        let digits: String
        private static let pattern = try! NSRegularExpression(pattern: #"^(T?HG|CC|US ?DOT|MC)[ -]?#? ?([0-9]{1,8})$"#)
        init?(_ value: String?) {
            guard let value, value.utf8.count <= 64, value.utf8.allSatisfy({ (32...126).contains($0) }) else {
                return nil
            }
            let raw = QuickMoverCheck.clean(value).uppercased()
            guard let parts = Self.pattern.firstMatch(in: raw, range: NSRange(raw.startIndex..., in: raw)),
                let a = Range(parts.range(at: 1), in: raw), let b = Range(parts.range(at: 2), in: raw),
                raw[b].contains(where: { $0 != "0" })
            else { return nil }
            kind = raw[a].replacingOccurrences(of: " ", with: "")
            digits = String(raw[b])
        }
        func supported(on route: MoveRoute, role: VendorRole) -> Bool {
            switch route {
            case .washington: ["HG", "THG", "CC"].contains(kind) && digits.count >= 3
            case .interstate: kind == "USDOT" || (kind == "MC" && role == .broker)
            default: false
            }
        }
        func couldBeSeller(_ value: String?) -> Bool {
            guard let value else { return false }
            if let seller = ID(value), seller.kind != kind { return false }
            // A bare account number, malformed wrapper or added zeros on a
            // repeated number is good reason to check with the office too.
            return value.filter { ("0"..."9").contains($0) }.drop(while: { $0 == "0" })
                == digits.drop(while: { $0 == "0" })
        }
    }
}

public extension MoverCheckRecorded {
    var carrierComparison: String? {
        carrierNumberMatched.map {
            $0 ? "Carrier paperwork matched the listed number" : "Carrier number differed from the paperwork"
        }
    }
}
