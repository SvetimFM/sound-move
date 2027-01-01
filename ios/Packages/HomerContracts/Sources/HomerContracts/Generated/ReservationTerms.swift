// GENERATED FILE - do not edit.
// Source: schemas/common/ReservationTerms.schema.json

import Foundation

/// Terms of a transport, storage or labor booking. A missing field says nothing about who is covered or what it costs.
public struct ReservationTerms: Codable, Hashable, Sendable {
    /// Company supplying the service.
    public let vendor: String
    /// Service type.
    public let kind: ReservationTermsKind
    /// Equipment size or service description.
    public let equipment: String?
    /// Origin or service city only.
    public let fromCity: String?
    /// Destination or return city only.
    public let toCity: String?
    /// Pickup, delivery of an empty container or first day of work.
    public let startWindow: DateWindow?
    /// Equipment return, container collection or last day of work.
    public let endWindow: DateWindow?
    /// Product names and relevant wording on the reservation. No coverage is assumed.
    public let coverage: String?
    /// Booked labor hours.
    public let hours: Double?
    /// Number of workers booked.
    public let workers: Int?
    /// Total stated in the booking.
    public let total: Money?

    public init(vendor: String, kind: ReservationTermsKind, equipment: String?, fromCity: String?, toCity: String?, startWindow: DateWindow?, endWindow: DateWindow?, coverage: String?, hours: Double?, workers: Int?, total: Money?) {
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
        self.vendor = try container.decode(String.self, forKey: .vendor)
        self.kind = try container.decode(ReservationTermsKind.self, forKey: .kind)
        self.equipment = try container.decodeIfPresent(String.self, forKey: .equipment)
        self.fromCity = try container.decodeIfPresent(String.self, forKey: .fromCity)
        self.toCity = try container.decodeIfPresent(String.self, forKey: .toCity)
        self.startWindow = try container.decodeIfPresent(DateWindow.self, forKey: .startWindow)
        self.endWindow = try container.decodeIfPresent(DateWindow.self, forKey: .endWindow)
        self.coverage = try container.decodeIfPresent(String.self, forKey: .coverage)
        self.hours = try container.decodeIfPresent(Double.self, forKey: .hours)
        self.workers = try container.decodeIfPresent(Int.self, forKey: .workers)
        self.total = try container.decodeIfPresent(Money.self, forKey: .total)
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
        do {
            let v0 = self.vendor
            if v0.count < 1 {
                throw ValidationError(pointer: "/vendor", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 160 {
                throw ValidationError(pointer: "/vendor", keyword: "maxLength", message: "expected at most 160 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.kind
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/kind")
            }
        }
        if let v0 = self.equipment {
            if v0.count < 1 {
                throw ValidationError(pointer: "/equipment", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 120 {
                throw ValidationError(pointer: "/equipment", keyword: "maxLength", message: "expected at most 120 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.fromCity {
            if v0.count < 1 {
                throw ValidationError(pointer: "/fromCity", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 80 {
                throw ValidationError(pointer: "/fromCity", keyword: "maxLength", message: "expected at most 80 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.toCity {
            if v0.count < 1 {
                throw ValidationError(pointer: "/toCity", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 80 {
                throw ValidationError(pointer: "/toCity", keyword: "maxLength", message: "expected at most 80 character(s), got \(v0.count)")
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
            if v0.count < 1 {
                throw ValidationError(pointer: "/coverage", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 350 {
                throw ValidationError(pointer: "/coverage", keyword: "maxLength", message: "expected at most 350 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.hours {
            if v0 < 0.01 {
                throw ValidationError(pointer: "/hours", keyword: "minimum", message: "must be >= 0.01, got \(v0)")
            }
            if v0 > 500 {
                throw ValidationError(pointer: "/hours", keyword: "maximum", message: "must be <= 500, got \(v0)")
            }
        }
        if let v0 = self.workers {
            if v0 < 1 {
                throw ValidationError(pointer: "/workers", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 100 {
                throw ValidationError(pointer: "/workers", keyword: "maximum", message: "must be <= 100, got \(v0)")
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
