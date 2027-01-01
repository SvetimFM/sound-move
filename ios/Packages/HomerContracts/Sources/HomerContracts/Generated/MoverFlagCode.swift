// GENERATED FILE - do not edit.
// Source: schemas/ai/MoverFlagCode.schema.json

import Foundation

/// One thing in a mover's own paperwork that a household should stop at or ask about before paying. Codes are fixed so the app can explain each in plain words. A code describes what the paperwork says, never that a company is dishonest.
public enum MoverFlagCode: Codable, Hashable, Sendable {
    case untraceablePayment
    case largeDeposit
    case pressureToActNow
    case priceCanChangeAtPickup
    case blankOrUnsignedTerms
    case noRegistrationShown
    case differentCompanyNamed
    case payBeforeDeliveryExtra
    case asksForCodeOrId
    case instructionsToSoftware
    case limitedLiabilityOnly
    case noneOfThese
    case unrecognized(String)

    public static let allKnown: [MoverFlagCode] = [.untraceablePayment, .largeDeposit, .pressureToActNow, .priceCanChangeAtPickup, .blankOrUnsignedTerms, .noRegistrationShown, .differentCompanyNamed, .payBeforeDeliveryExtra, .asksForCodeOrId, .instructionsToSoftware, .limitedLiabilityOnly, .noneOfThese]

    public var rawValue: String {
        switch self {
        case .untraceablePayment: return "untraceable_payment"
        case .largeDeposit: return "large_deposit"
        case .pressureToActNow: return "pressure_to_act_now"
        case .priceCanChangeAtPickup: return "price_can_change_at_pickup"
        case .blankOrUnsignedTerms: return "blank_or_unsigned_terms"
        case .noRegistrationShown: return "no_registration_shown"
        case .differentCompanyNamed: return "different_company_named"
        case .payBeforeDeliveryExtra: return "pay_before_delivery_extra"
        case .asksForCodeOrId: return "asks_for_code_or_id"
        case .instructionsToSoftware: return "instructions_to_software"
        case .limitedLiabilityOnly: return "limited_liability_only"
        case .noneOfThese: return "none_of_these"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "untraceable_payment": self = .untraceablePayment
        case "large_deposit": self = .largeDeposit
        case "pressure_to_act_now": self = .pressureToActNow
        case "price_can_change_at_pickup": self = .priceCanChangeAtPickup
        case "blank_or_unsigned_terms": self = .blankOrUnsignedTerms
        case "no_registration_shown": self = .noRegistrationShown
        case "different_company_named": self = .differentCompanyNamed
        case "pay_before_delivery_extra": self = .payBeforeDeliveryExtra
        case "asks_for_code_or_id": self = .asksForCodeOrId
        case "instructions_to_software": self = .instructionsToSoftware
        case "limited_liability_only": self = .limitedLiabilityOnly
        case "none_of_these": self = .noneOfThese
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoverFlagCode(rawValue: raw)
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
