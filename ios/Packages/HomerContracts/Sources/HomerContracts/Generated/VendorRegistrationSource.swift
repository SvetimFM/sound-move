// GENERATED FILE - do not edit.
// Source: schemas/common/VendorRegistration.schema.json

import Foundation

/// Where this registration data came from: "fmcsa_qcmobile" is FMCSA's QCMobile API, and "fmcsa_open_data" is FMCSA's public tables on data.transportation.gov, which need no key.
public enum VendorRegistrationSource: Codable, Hashable, Sendable {
    case fmcsaQcmobile
    case fmcsaOpenData
    case unrecognized(String)

    public static let allKnown: [VendorRegistrationSource] = [.fmcsaQcmobile, .fmcsaOpenData]

    public var rawValue: String {
        switch self {
        case .fmcsaQcmobile: return "fmcsa_qcmobile"
        case .fmcsaOpenData: return "fmcsa_open_data"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "fmcsa_qcmobile": self = .fmcsaQcmobile
        case "fmcsa_open_data": self = .fmcsaOpenData
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = VendorRegistrationSource(rawValue: raw)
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
