import Foundation
import HomerContracts

/// The entries say what was recorded, not what was on an unseen document.
/// Absence of an entry never supplies a zero for arithmetic.
public struct StatedFigures: Sendable, Equatable {
    public enum Missing: String, Sendable {
        case none, bothMissing, offerMissing, requestMissing, differentUnits
        case offerVolume, offerWeight, requestVolume, requestWeight

        public var explanation: String? {
            switch self {
            case .none: nil
            case .bothMissing: "No shipment figures recorded here. Ask which units and figures were used."
            case .offerMissing:
                "No shipment figures recorded here for the offer. Ask for the figures and units on both documents."
            case .requestMissing:
                "No shipment figures recorded here for the request. Ask for the figures and units on both documents."
            case .differentUnits:
                "The units differ. Ask for figures measured on the same basis. Pounds and cubic feet cannot be compared directly."
            case .offerVolume: "No cubic feet recorded here for the offer. The difference covers weight alone."
            case .offerWeight: "No pounds recorded here for the offer. The difference covers volume alone."
            case .requestVolume: "No cubic feet recorded here for the request. The difference covers weight alone."
            case .requestWeight: "No pounds recorded here for the request. The difference covers volume alone."
            }
        }

        public var question: String? {
            switch self {
            case .none: nil
            case .bothMissing:
                "Please give the units and shipment figures you used for the offer and the additional request."
            case .offerMissing:
                "Please provide the shipment figures and units on the offer so I can compare them with the request."
            case .requestMissing:
                "Please provide the shipment figures and units behind the request so I can compare them with the offer."
            case .differentUnits:
                "Please give comparable figures for both records in the same units and explain which basis you used."
            case .offerVolume: "Please provide the volume in cubic feet on the offer or explain why it does not apply."
            case .offerWeight: "Please provide the weight in pounds on the offer or explain why it does not apply."
            case .requestVolume:
                "Please provide the volume in cubic feet for the request or explain why it does not apply."
            case .requestWeight: "Please provide the weight in pounds for the request or explain why it does not apply."
            }
        }
    }

    public let original: ShipmentReading?
    public let reported: ShipmentReading?
    public let missing: Missing
    public var change: String? { original.flatMap { reported?.change(since: $0) } }

    public init(original: ShipmentReading?, reported: ShipmentReading?) {
        self.original = original
        self.reported = reported
        switch (original, reported) {
        case (nil, nil): missing = .bothMissing
        case (nil, _): missing = .offerMissing
        case (_, nil): missing = .requestMissing
        case (let earlier?, let later?):
            if later.change(since: earlier) == nil {
                missing = .differentUnits
            } else if earlier.volume == nil && later.volume != nil {
                missing = .offerVolume
            } else if earlier.volume != nil && later.volume == nil {
                missing = .requestVolume
            } else if earlier.weight == nil && later.weight != nil {
                missing = .offerWeight
            } else if earlier.weight != nil && later.weight == nil {
                missing = .requestWeight
            } else {
                missing = .none
            }
        }
    }
}

extension ShipmentReading {
    /// Keep the sound unit when an old or synced value in the other
    /// field is unsupported. Check the canonical value, since 0.29 × 100
    /// in binary need not equal 29.
    static func supported(_ number: Double?, maximum: Double) -> Double? {
        guard let number, number.isFinite, (0.01...maximum).contains(number),
            (number * 100).rounded() / 100 == number
        else { return nil }
        return number
    }

    public static func correctionNotice(_ value: MoveMeasurementRecorded) -> String? {
        var problems: [String] = []
        if value.volumeCuFt != nil && supported(value.volumeCuFt, maximum: 1_000_000) == nil {
            problems.append("volume")
        }
        if value.weightLb != nil && supported(value.weightLb, maximum: 2_000_000) == nil {
            problems.append("weight")
        }
        guard !problems.isEmpty else { return nil }
        return
            "Check the \(problems.joined(separator: " and ")) on the original. The saved figure is outside the supported range or precision and was left out."
    }
}
