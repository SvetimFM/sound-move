// GENERATED FILE - do not edit.
// Source: schemas/common/QuoteAnalysisRiskRule.schema.json

import Foundation

/// Which risk rule a QuoteAnalysisFlag or QuoteAnalysisCheckNote rests on (docs/briefs/phase-1d-diff-and-risk.md's risk-rule table, in the table's own order). Shared between QuoteAnalysisFlag.rule and QuoteAnalysisCheckNote.rule, since the same rule can produce either depending on whether its facts verified.
public enum QuoteAnalysisRiskRule: Codable, Hashable, Sendable {
    case vendorNotAuthorizedOrOutOfService
    case brokerOnly
    case nonbindingQuote
    case releasedValueProtection
    case inventoryGaps
    case highDeposit
    case lineItemsDontAddUp
    case noTotalStated
    case identifierMismatch
    case unrecognized(String)

    public static let allKnown: [QuoteAnalysisRiskRule] = [.vendorNotAuthorizedOrOutOfService, .brokerOnly, .nonbindingQuote, .releasedValueProtection, .inventoryGaps, .highDeposit, .lineItemsDontAddUp, .noTotalStated, .identifierMismatch]

    public var rawValue: String {
        switch self {
        case .vendorNotAuthorizedOrOutOfService: return "vendor_not_authorized_or_out_of_service"
        case .brokerOnly: return "broker_only"
        case .nonbindingQuote: return "nonbinding_quote"
        case .releasedValueProtection: return "released_value_protection"
        case .inventoryGaps: return "inventory_gaps"
        case .highDeposit: return "high_deposit"
        case .lineItemsDontAddUp: return "line_items_dont_add_up"
        case .noTotalStated: return "no_total_stated"
        case .identifierMismatch: return "identifier_mismatch"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "vendor_not_authorized_or_out_of_service": self = .vendorNotAuthorizedOrOutOfService
        case "broker_only": self = .brokerOnly
        case "nonbinding_quote": self = .nonbindingQuote
        case "released_value_protection": self = .releasedValueProtection
        case "inventory_gaps": self = .inventoryGaps
        case "high_deposit": self = .highDeposit
        case "line_items_dont_add_up": self = .lineItemsDontAddUp
        case "no_total_stated": self = .noTotalStated
        case "identifier_mismatch": self = .identifierMismatch
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = QuoteAnalysisRiskRule(rawValue: raw)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    /// An unrecognized value is always invalid to write, even though decoding it succeeds
    /// (schemas/README.md "Validation in each language"): a case this app version does not
    /// know cannot have been a value it chose deliberately.
    public func validate() throws {
        if case .unrecognized(let raw) = self {
            throw ValidationError(pointer: "", keyword: "enum", message: "unrecognized value \(raw)")
        }
    }
}
