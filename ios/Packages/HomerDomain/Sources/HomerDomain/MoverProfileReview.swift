import Foundation
import HomerContracts

public enum ProspectError: LocalizedError, Equatable {
    case details, identifier, businessOnly, duplicate, confirm, stale, conflict, date, source, missing, linked, erased, lookup, input, expired, resolution
    public var errorDescription: String? {
        switch self {
        case .details: "Use the company’s public business name and check any separate trade name."
        case .identifier: "Check each public number against its label. Leave uncertain numbers blank."
        case .businessOnly: "Use a business name only. Leave out links, phone numbers, contacts, addresses and codes."
        case .duplicate: "Another entry may be the same company. Open it or confirm why you need a separate entry."
        case .confirm: "Review these details before saving."
        case .stale: "The move or company record changed. Reopen the current version before continuing."
        case .conflict: "Check the competing updates before choosing what to keep."
        case .date: "Set the survey date and check that any follow-up is on or after it."
        case .source: "Check the official source for the current route and service first."
        case .missing: "This company or offer is no longer available for this move."
        case .linked: "This offer already has a company link. Check that link before adding another."
        case .erased: "Reopen the shortlist to review all the versions that would be erased."
        case .lookup: "The public lookup was unavailable or incomplete. Use FMCSA’s mover search and check the household goods service directly."
        case .expired: "The lookup date is in the future or over 30 days old. Check FMCSA directly for a current record."
        case .resolution: "To close a concern, check the name, numbers, service, role, phone and complaint history independently."
        case .input: "Copy a household goods carrier row with the column boundaries, or enter the business details yourself."
        }
    }
}

public extension MoverProfileOrigin {
    var label: String {
        switch self {
        case .stateDirectory: "Washington UTC directory"
        case .federalDirectory: "Federal mover search"
        case .referral: "Referral"
        case .incoming: "They contacted me"
        default: "Other source"
        }
    }
}

public extension MoverProfileRole {
    var label: String {
        switch self {
        case .carrier: "Carrier"
        case .broker: "Broker"
        case .both: "Both roles claimed"
        case .labor: "Labor only"
        default: "Role unclear"
        }
    }
    var offeredRole: VendorRole {
        switch self {
        case .carrier: .carrier
        case .broker: .broker
        default: .unknown
        }
    }
}

/// User-editable public identity. Never accepts a URL as a source or
/// automatically stores the original directory, query text or clipboard.
public struct BusinessFields: Sendable, Hashable {
    public var name = ""
    public var tradeName = ""
    public var role = MoverProfileRole.unknown
    public var origin = MoverProfileOrigin.other
    public var utcID = ""
    public var permit = ""
    public var usdot = ""
    public var mc = ""

    public init() {}
    public init(_ value: MoverProfile) {
        name = value.name
        tradeName = value.tradeName ?? ""
        role = value.role
        origin = value.origin
        utcID = value.utcId ?? ""
        permit = value.permit ?? ""
        usdot = value.usdot ?? ""
        mc = value.mc ?? ""
    }

    public func profile() throws -> MoverProfile {
        func normalized(_ text: String) throws -> String? {
            let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
                .precomposedStringWithCompatibilityMapping
            guard !text.isEmpty else { return nil }
            guard text.unicodeScalars.count <= 160, text.contains(where: \.isLetter) else { throw ProspectError.details }
            guard MoveTextPrivacy.publicField(text), ClassERedaction.redactClassE(text) == text,
                  !text.unicodeScalars.contains(where: { $0.properties.isBidiControl ||
                      $0.properties.isDefaultIgnorableCodePoint || CharacterSet.controlCharacters.contains($0) }),
                  text.filter(\.isNumber).count <= 5, !text.contains(where: { "@:/\\<>#|".contains($0) }),
                  text.range(of: #"\p{L}+\.[a-zA-Z]{2,}(?:\s|\.|$)|\b(?:www|pin|passcode|password|unit|apt|suite)\b|\b[0-9]+\s+.*\b(?:st|ave|road|street|way|blvd|dr|avenue)\b"#,
                             options: [.regularExpression, .caseInsensitive]) == nil else { throw ProspectError.businessOnly }
            return text
        }
        func number(_ text: String, permit: Bool = false) throws -> String? {
            let v = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !v.isEmpty else { return nil }
            guard v.utf8.allSatisfy({ (48...57).contains($0) || (permit && "THGthg".utf8.contains($0)) }),
                  v.contains(where: { $0.isNumber && $0 != "0" }) else { throw ProspectError.identifier }
            return v.uppercased()
        }
        guard let name = try normalized(name) else { throw ProspectError.details }
        let result = try MoverProfile(name: name, tradeName: normalized(tradeName), role: role, origin: origin,
                                      utcId: number(utcID), permit: number(permit, permit: true),
                                      usdot: number(usdot), mc: number(mc))
        guard (try? result.validate()) != nil else { throw ProspectError.identifier }
        return result
    }
}

public extension MoverProfile {
    var names: [String] { [name, tradeName].compactMap { $0 } }
    var identifiers: [String] {
        [utcId.map { "UTC ID " + $0 }, permit, usdot.map { "USDOT " + $0 }, mc.map { "MC " + $0 }].compactMap { $0 }
    }
    var companyPage: URL? {
        guard let id = utcId, id.range(of: #"^[1-9][0-9]{0,7}$"#, options: .regularExpression) != nil,
              id.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
        return URL(string: "https://www.utc.wa.gov/company/" + id)
    }
    func matchesName(_ other: String) -> Bool { names.contains { RegistryAssessment.same($0, other) } }

    /// A conservative overlap hint, never positive identification.
    var overlapKeys: Set<String> {
        var keys = Set(identifiers.map { "number/" + $0.uppercased().filter { $0.isLetter || $0.isNumber } })
        for value in names { keys.formUnion(Self.nameKeys(value)) }
        return keys
    }

    static func nameKeys(_ value: String) -> Set<String> {
        var keys = Set<String>()
        var parts = value.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        guard !parts.isEmpty else { return keys }
        keys.insert("name/" + parts.joined())
        while let last = parts.last, ["llc","inc","corp","corporation","ltd","limited","company","co"].contains(last) {
            parts.removeLast()
        }
        if !parts.isEmpty { keys.insert("name/" + parts.joined()) }
        return keys
    }

    func offeredIdentifier(_ route: MoveRoute) -> String? {
        switch route {
        case .washington: permit
        case .interstate: usdot.map { "USDOT " + $0 } ?? mc.map { "MC " + $0 }
        default: nil
        }
    }

    /// Prefill only the fields the resident reviewed. The quote still
    /// needs a separate review of its issuer, role, number and terms.
    func offerSeed(_ route: MoveRoute) -> MoveTerms {
        .init(vendor: name, role: role.offeredRole, carrier: nil, identifier: offeredIdentifier(route),
              quoteType: .unknown, total: nil, deposit: nil, pickup: nil, delivery: nil,
              valuation: .unknown, cancellationOn: nil, terms: nil,
              written: false, surveyed: false, cashOnly: false, blankFields: false)
    }
}
