// GENERATED FILE - do not edit.
// Source: schemas/ai/RentalReservationExtraction.schema.json

import Foundation

/// Review-only booking facts with page sources. Use a whole supporting line. No contact information, account numbers, street addresses or access details.
public struct RentalReservationExtraction: Codable, Hashable, Sendable {
    /// Company providing the service. Null if missing or ambiguous.
    public let vendor: SourcedText?
    /// Booked service or equipment type. Null if missing or ambiguous.
    public let kind: SourcedReservationKind?
    /// Equipment size or service description as stated. Null if missing or ambiguous.
    public let equipment: SourcedText?
    /// Pickup or job city name only. Omit the street, postal code and state. Null if missing or ambiguous.
    public let fromCity: SourcedText?
    /// Return or destination city only. Omit the street, postal code and state. Null if missing or ambiguous.
    public let toCity: SourcedText?
    /// Equipment pickup, empty container placement, or first job date. Null if missing or ambiguous.
    public let startWindow: SourcedDateWindow?
    /// Return, collection or last job date. Null if missing or ambiguous.
    public let endWindow: SourcedDateWindow?
    /// Complete product wording, including status or negation. Never infer a purchase or protection. Null if missing or ambiguous.
    public let coverage: SourcedText?
    /// Booked labor hours. Do not multiply by crew size. Null if missing or ambiguous.
    public let hours: SourcedNumber?
    /// Number of helpers. Null if missing or ambiguous.
    public let workers: SourcedNumber?
    /// Explicit booking total in USD. Ignore hourly rates, deposits and amounts due now. Null if missing or ambiguous.
    public let total: SourcedMoney?

    public init(vendor: SourcedText?, kind: SourcedReservationKind?, equipment: SourcedText?, fromCity: SourcedText?, toCity: SourcedText?, startWindow: SourcedDateWindow?, endWindow: SourcedDateWindow?, coverage: SourcedText?, hours: SourcedNumber?, workers: SourcedNumber?, total: SourcedMoney?) {
        self.vendor = vendor
        self.kind = kind
        self.equipment = equipment
        self.fromCity = fromCity
        self.toCity = toCity
        self.startWindow = startWindow
        self.endWindow = endWindow
        self.coverage = coverage
        self.hours = hours
        self.workers = workers
        self.total = total
    }

    private enum CodingKeys: String, CodingKey {
        case vendor
        case kind
        case equipment
        case fromCity
        case toCity
        case startWindow
        case endWindow
        case coverage
        case hours
        case workers
        case total
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.vendor = try container.decodeIfPresent(SourcedText.self, forKey: .vendor)
        self.kind = try container.decodeIfPresent(SourcedReservationKind.self, forKey: .kind)
        self.equipment = try container.decodeIfPresent(SourcedText.self, forKey: .equipment)
        self.fromCity = try container.decodeIfPresent(SourcedText.self, forKey: .fromCity)
        self.toCity = try container.decodeIfPresent(SourcedText.self, forKey: .toCity)
        self.startWindow = try container.decodeIfPresent(SourcedDateWindow.self, forKey: .startWindow)
        self.endWindow = try container.decodeIfPresent(SourcedDateWindow.self, forKey: .endWindow)
        self.coverage = try container.decodeIfPresent(SourcedText.self, forKey: .coverage)
        self.hours = try container.decodeIfPresent(SourcedNumber.self, forKey: .hours)
        self.workers = try container.decodeIfPresent(SourcedNumber.self, forKey: .workers)
        self.total = try container.decodeIfPresent(SourcedMoney.self, forKey: .total)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(vendor, forKey: .vendor)
        try container.encode(kind, forKey: .kind)
        try container.encode(equipment, forKey: .equipment)
        try container.encode(fromCity, forKey: .fromCity)
        try container.encode(toCity, forKey: .toCity)
        try container.encode(startWindow, forKey: .startWindow)
        try container.encode(endWindow, forKey: .endWindow)
        try container.encode(coverage, forKey: .coverage)
        try container.encode(hours, forKey: .hours)
        try container.encode(workers, forKey: .workers)
        try container.encode(total, forKey: .total)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        if let v0 = self.vendor {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/vendor")
            }
        }
        if let v0 = self.kind {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/kind")
            }
        }
        if let v0 = self.equipment {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/equipment")
            }
        }
        if let v0 = self.fromCity {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/fromCity")
            }
        }
        if let v0 = self.toCity {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/toCity")
            }
        }
        if let v0 = self.startWindow {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/startWindow")
            }
        }
        if let v0 = self.endWindow {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/endWindow")
            }
        }
        if let v0 = self.coverage {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/coverage")
            }
        }
        if let v0 = self.hours {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/hours")
            }
        }
        if let v0 = self.workers {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/workers")
            }
        }
        if let v0 = self.total {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/total")
            }
        }
    }
}
