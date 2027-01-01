// GENERATED FILE - do not edit.
// Source: schemas/common/CrewStamp.schema.json

import Foundation

/// The start of one observed activity or the end of a shift. The neutral wall-clock reading and offset are reported by the resident.
public struct CrewStamp: Codable, Hashable, Sendable {
    /// Whole minutes since the UTC epoch. Supported instants are in 2000 through 2099 UTC.
    public let minute: Int
    /// Minutes east of UTC at the reported time. Retain the original wall-clock reading across time zone changes.
    public let offset: Int
    /// What began at this minute. End closes the preceding interval.
    public let activity: CrewStampActivity
    /// Device clock, entered by hand or a correction to an earlier record.
    public let source: CrewStampSource
    /// Separate device time when the resident captured or entered this mark.
    public let enteredAt: Date

    public init(minute: Int, offset: Int, activity: CrewStampActivity, source: CrewStampSource, enteredAt: Date) {
        self.minute = minute
        self.offset = offset
        self.activity = activity
        self.source = source
        self.enteredAt = enteredAt
    }

    private enum CodingKeys: String, CodingKey {
        case minute
        case offset
        case activity
        case source
        case enteredAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.minute = try container.decode(Int.self, forKey: .minute)
        self.offset = try container.decode(Int.self, forKey: .offset)
        self.activity = try container.decode(CrewStampActivity.self, forKey: .activity)
        self.source = try container.decode(CrewStampSource.self, forKey: .source)
        self.enteredAt = try container.decode(Date.self, forKey: .enteredAt)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(minute, forKey: .minute)
        try container.encode(offset, forKey: .offset)
        try container.encode(activity, forKey: .activity)
        try container.encode(source, forKey: .source)
        try container.encode(enteredAt, forKey: .enteredAt)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.minute
            if v0 < 15778080 {
                throw ValidationError(pointer: "/minute", keyword: "minimum", message: "must be >= 15778080, got \(v0)")
            }
            if v0 > 68374079 {
                throw ValidationError(pointer: "/minute", keyword: "maximum", message: "must be <= 68374079, got \(v0)")
            }
        }
        do {
            let v0 = self.offset
            if v0 < -720 {
                throw ValidationError(pointer: "/offset", keyword: "minimum", message: "must be >= -720, got \(v0)")
            }
            if v0 > 840 {
                throw ValidationError(pointer: "/offset", keyword: "maximum", message: "must be <= 840, got \(v0)")
            }
        }
        do {
            let v0 = self.activity
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/activity")
            }
        }
        do {
            let v0 = self.source
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/source")
            }
        }
    }
}
