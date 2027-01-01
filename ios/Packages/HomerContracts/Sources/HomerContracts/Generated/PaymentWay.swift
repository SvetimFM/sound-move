// GENERATED FILE - do not edit.
// Source: schemas/ai/PaymentWay.schema.json

import Foundation

/// How a payment is asked for in moving paperwork.
public enum PaymentWay: Codable, Hashable, Sendable {
    case creditCard
    case debitCard
    case check
    case cash
    case zelle
    case wire
    case cashApp
    case giftCard
    case crypto
    case moneyOrder
    case other
    case unrecognized(String)

    public static let allKnown: [PaymentWay] = [.creditCard, .debitCard, .check, .cash, .zelle, .wire, .cashApp, .giftCard, .crypto, .moneyOrder, .other]

    public var rawValue: String {
        switch self {
        case .creditCard: return "credit_card"
        case .debitCard: return "debit_card"
        case .check: return "check"
        case .cash: return "cash"
        case .zelle: return "zelle"
        case .wire: return "wire"
        case .cashApp: return "cash_app"
        case .giftCard: return "gift_card"
        case .crypto: return "crypto"
        case .moneyOrder: return "money_order"
        case .other: return "other"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "credit_card": self = .creditCard
        case "debit_card": self = .debitCard
        case "check": self = .check
        case "cash": self = .cash
        case "zelle": self = .zelle
        case "wire": self = .wire
        case "cash_app": self = .cashApp
        case "gift_card": self = .giftCard
        case "crypto": self = .crypto
        case "money_order": self = .moneyOrder
        case "other": self = .other
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = PaymentWay(rawValue: raw)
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
