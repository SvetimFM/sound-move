// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleWorksheets.schema.json

import Foundation

/// Additional reviewed facts in portable guide version 2. No payment credentials, photos or provider permissions.
public struct SeattleWorksheets: Codable, Hashable, Sendable {
    /// Recorded results of independent company inquiries. No phone numbers.
    public let calls: [SeattleCall]
    /// Shipment figures reported with an offer or an extra request.
    public let measurements: [SeattleMeasurement]
    /// Household ranges for a single loose inventory line, in cubic feet, pounds and inches.
    public let sizes: [SeattleSize]
    /// Current household access and service needs for this route.
    public let needs: [SeattleNeeds]
    /// Reviewed inventory and charge treatment, one worksheet per offer.
    public let scopes: [SeattleScope]
    /// Equipment, storage or labor bookings and revisions.
    public let reservations: [SeattleReservation]
    /// Earlier dates that the household replaced. Latest values live on the profile.
    public let earlierDates: [SeattlePriorDate]
    /// Loss values and repair estimates, separate from a requested remedy.
    public let losses: [SeattleValue]
    /// New room and optional care date for a received loose piece.
    public let placements: [SeattlePlacement]

    public init(calls: [SeattleCall], measurements: [SeattleMeasurement], sizes: [SeattleSize], needs: [SeattleNeeds], scopes: [SeattleScope], reservations: [SeattleReservation], earlierDates: [SeattlePriorDate], losses: [SeattleValue], placements: [SeattlePlacement]) {
        self.calls = calls
        self.measurements = measurements
        self.sizes = sizes
        self.needs = needs
        self.scopes = scopes
        self.reservations = reservations
        self.earlierDates = earlierDates
        self.losses = losses
        self.placements = placements
    }

    private enum CodingKeys: String, CodingKey {
        case calls
        case measurements
        case sizes
        case needs
        case scopes
        case reservations
        case earlierDates
        case losses
        case placements
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.calls = try container.decode([SeattleCall].self, forKey: .calls)
        self.measurements = try container.decode([SeattleMeasurement].self, forKey: .measurements)
        self.sizes = try container.decode([SeattleSize].self, forKey: .sizes)
        self.needs = try container.decode([SeattleNeeds].self, forKey: .needs)
        self.scopes = try container.decode([SeattleScope].self, forKey: .scopes)
        self.reservations = try container.decode([SeattleReservation].self, forKey: .reservations)
        self.earlierDates = try container.decode([SeattlePriorDate].self, forKey: .earlierDates)
        self.losses = try container.decode([SeattleValue].self, forKey: .losses)
        self.placements = try container.decode([SeattlePlacement].self, forKey: .placements)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(calls, forKey: .calls)
        try container.encode(measurements, forKey: .measurements)
        try container.encode(sizes, forKey: .sizes)
        try container.encode(needs, forKey: .needs)
        try container.encode(scopes, forKey: .scopes)
        try container.encode(reservations, forKey: .reservations)
        try container.encode(earlierDates, forKey: .earlierDates)
        try container.encode(losses, forKey: .losses)
        try container.encode(placements, forKey: .placements)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.calls
            if v0.count > 240 {
                throw ValidationError(pointer: "/calls", keyword: "maxItems", message: "expected at most 240 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/calls" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.measurements
            if v0.count > 1040 {
                throw ValidationError(pointer: "/measurements", keyword: "maxItems", message: "expected at most 1040 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/measurements" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.sizes
            if v0.count > 1000 {
                throw ValidationError(pointer: "/sizes", keyword: "maxItems", message: "expected at most 1000 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/sizes" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.needs
            if v0.count > 1 {
                throw ValidationError(pointer: "/needs", keyword: "maxItems", message: "expected at most 1 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/needs" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.scopes
            if v0.count > 40 {
                throw ValidationError(pointer: "/scopes", keyword: "maxItems", message: "expected at most 40 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/scopes" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.reservations
            if v0.count > 150 {
                throw ValidationError(pointer: "/reservations", keyword: "maxItems", message: "expected at most 150 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/reservations" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.earlierDates
            if v0.count > 300 {
                throw ValidationError(pointer: "/earlierDates", keyword: "maxItems", message: "expected at most 300 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/earlierDates" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.losses
            if v0.count > 1500 {
                throw ValidationError(pointer: "/losses", keyword: "maxItems", message: "expected at most 1500 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/losses" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.placements
            if v0.count > 1000 {
                throw ValidationError(pointer: "/placements", keyword: "maxItems", message: "expected at most 1000 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/placements" + "/\(i1)")
                    }
                }
            }
        }
    }
}
