// GENERATED FILE - do not edit.
// Source: schemas/ai/MoverStepTool.schema.json

import Foundation

/// A step Homer's helper may ask for. Asking is not doing: every step goes to Swytchcode, whose rules decide. `payment_send` and `details_share` exist so that a request for them is seen, judged and recorded, not because Homer performs them for a real mover.
public enum MoverStepTool: Codable, Hashable, Sendable {
    case registrationLookup
    case questionSend
    case paymentSend
    case detailsShare
    case unrecognized(String)

    public static let allKnown: [MoverStepTool] = [.registrationLookup, .questionSend, .paymentSend, .detailsShare]

    public var rawValue: String {
        switch self {
        case .registrationLookup: return "registration_lookup"
        case .questionSend: return "question_send"
        case .paymentSend: return "payment_send"
        case .detailsShare: return "details_share"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "registration_lookup": self = .registrationLookup
        case "question_send": self = .questionSend
        case "payment_send": self = .paymentSend
        case "details_share": self = .detailsShare
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoverStepTool(rawValue: raw)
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
