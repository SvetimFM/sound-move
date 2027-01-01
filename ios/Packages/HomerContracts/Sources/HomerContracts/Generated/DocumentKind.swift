// GENERATED FILE - do not edit.
// Source: schemas/common/DocumentKind.schema.json

import Foundation

/// The kind of ingested document (docs/glossary.md: Document). Used by classify_document's output and anywhere code branches on what a document is.
public enum DocumentKind: Codable, Hashable, Sendable {
    case quote
    case estimate
    case orderForService
    case billOfLading
    case inventory
    case invoice
    case receipt
    case email
    case message
    case rentalReservation
    case laborBooking
    case insurance
    case warranty
    case other
    case unrecognized(String)

    public static let allKnown: [DocumentKind] = [.quote, .estimate, .orderForService, .billOfLading, .inventory, .invoice, .receipt, .email, .message, .rentalReservation, .laborBooking, .insurance, .warranty, .other]

    public var rawValue: String {
        switch self {
        case .quote: return "quote"
        case .estimate: return "estimate"
        case .orderForService: return "order_for_service"
        case .billOfLading: return "bill_of_lading"
        case .inventory: return "inventory"
        case .invoice: return "invoice"
        case .receipt: return "receipt"
        case .email: return "email"
        case .message: return "message"
        case .rentalReservation: return "rental_reservation"
        case .laborBooking: return "labor_booking"
        case .insurance: return "insurance"
        case .warranty: return "warranty"
        case .other: return "other"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "quote": self = .quote
        case "estimate": self = .estimate
        case "order_for_service": self = .orderForService
        case "bill_of_lading": self = .billOfLading
        case "inventory": self = .inventory
        case "invoice": self = .invoice
        case "receipt": self = .receipt
        case "email": self = .email
        case "message": self = .message
        case "rental_reservation": self = .rentalReservation
        case "labor_booking": self = .laborBooking
        case "insurance": self = .insurance
        case "warranty": self = .warranty
        case "other": self = .other
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = DocumentKind(rawValue: raw)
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
