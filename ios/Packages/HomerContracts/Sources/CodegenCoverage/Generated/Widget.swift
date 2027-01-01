// GENERATED FILE - do not edit.
// Source: schemas/common/Widget.schema.json

import Foundation
import HomerContracts

/// Test fixture: a struct exercising every supported field shape (scalars, formats, nullability, refs, inline enum, arrays and maps, including nested nullable refs).
public struct Widget: Codable, Hashable, Sendable {
    /// A non-null uuid.
    public let id: UUID
    /// A nullable plain string.
    public let nickname: String?
    /// A non-null integer.
    public let count: Int
    /// A nullable number.
    public let weight: Double?
    /// A non-null boolean.
    public let isActive: Bool
    /// A non-null date-time.
    public let createdAt: Date
    /// A nullable date.
    public let bornOn: CalendarDate?
    /// A non-null uri.
    public let homepage: String
    /// A nullable email.
    public let contactEmail: String?
    /// A non-null reference to a standalone, reused enum.
    public let color: Color
    /// A nullable inline enum. Includes "unknown" on purpose, to exercise the fallback-case collision: every generated enum already has a case named `unknown` for unrecognized values.
    public let mood: WidgetMood?
    /// A non-null reference to another struct.
    public let primaryLabel: Label
    /// A nullable reference to another struct.
    public let secondaryLabel: Label?
    /// An array of a referenced struct.
    public let labels: [Label]
    /// An array whose items are a nullable reference (a nested nullable ref).
    public let maybeLabels: [Label?]
    /// A map from string to a referenced struct.
    public let labelsByKey: [String: Label]
    /// A map whose values are a nullable reference (a nested nullable ref).
    public let labelsByKeyMaybe: [String: Label?]

    public init(id: UUID, nickname: String?, count: Int, weight: Double?, isActive: Bool, createdAt: Date, bornOn: CalendarDate?, homepage: String, contactEmail: String?, color: Color, mood: WidgetMood?, primaryLabel: Label, secondaryLabel: Label?, labels: [Label], maybeLabels: [Label?], labelsByKey: [String: Label], labelsByKeyMaybe: [String: Label?]) {
        self.id = id
        self.nickname = nickname
        self.count = count
        self.weight = weight
        self.isActive = isActive
        self.createdAt = createdAt
        self.bornOn = bornOn
        self.homepage = homepage
        self.contactEmail = contactEmail
        self.color = color
        self.mood = mood
        self.primaryLabel = primaryLabel
        self.secondaryLabel = secondaryLabel
        self.labels = labels
        self.maybeLabels = maybeLabels
        self.labelsByKey = labelsByKey
        self.labelsByKeyMaybe = labelsByKeyMaybe
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case nickname
        case count
        case weight
        case isActive
        case createdAt
        case bornOn
        case homepage
        case contactEmail
        case color
        case mood
        case primaryLabel
        case secondaryLabel
        case labels
        case maybeLabels
        case labelsByKey
        case labelsByKeyMaybe
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let idString = try container.decode(String.self, forKey: .id)
        guard let idValue = UUID(uuidString: idString) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Invalid UUID string for id")
        }
        self.id = idValue
        self.nickname = try container.decodeIfPresent(String.self, forKey: .nickname)
        self.count = try container.decode(Int.self, forKey: .count)
        self.weight = try container.decodeIfPresent(Double.self, forKey: .weight)
        self.isActive = try container.decode(Bool.self, forKey: .isActive)
        self.createdAt = try container.decode(Date.self, forKey: .createdAt)
        self.bornOn = try container.decodeIfPresent(CalendarDate.self, forKey: .bornOn)
        self.homepage = try container.decode(String.self, forKey: .homepage)
        self.contactEmail = try container.decodeIfPresent(String.self, forKey: .contactEmail)
        self.color = try container.decode(Color.self, forKey: .color)
        self.mood = try container.decodeIfPresent(WidgetMood.self, forKey: .mood)
        self.primaryLabel = try container.decode(Label.self, forKey: .primaryLabel)
        self.secondaryLabel = try container.decodeIfPresent(Label.self, forKey: .secondaryLabel)
        self.labels = try container.decode([Label].self, forKey: .labels)
        self.maybeLabels = try container.decode([Label?].self, forKey: .maybeLabels)
        self.labelsByKey = try container.decode([String: Label].self, forKey: .labelsByKey)
        self.labelsByKeyMaybe = try container.decode([String: Label?].self, forKey: .labelsByKeyMaybe)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(nickname, forKey: .nickname)
        try container.encode(count, forKey: .count)
        try container.encode(weight, forKey: .weight)
        try container.encode(isActive, forKey: .isActive)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(bornOn, forKey: .bornOn)
        try container.encode(homepage, forKey: .homepage)
        try container.encode(contactEmail, forKey: .contactEmail)
        try container.encode(color, forKey: .color)
        try container.encode(mood, forKey: .mood)
        try container.encode(primaryLabel, forKey: .primaryLabel)
        try container.encode(secondaryLabel, forKey: .secondaryLabel)
        try container.encode(labels, forKey: .labels)
        try container.encode(maybeLabels, forKey: .maybeLabels)
        try container.encode(labelsByKey, forKey: .labelsByKey)
        try container.encode(labelsByKeyMaybe, forKey: .labelsByKeyMaybe)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.color
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/color")
            }
        }
        if let v0 = self.mood {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/mood")
            }
        }
        do {
            let v0 = self.primaryLabel
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/primaryLabel")
            }
        }
        if let v0 = self.secondaryLabel {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/secondaryLabel")
            }
        }
        do {
            let v0 = self.labels
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/labels" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.maybeLabels
            for (i1, e1) in v0.enumerated() {
                if let v1 = e1 {
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/maybeLabels" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.labelsByKey
            for k1 in v0.keys.sorted() {
                let e1 = v0[k1]!
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/labelsByKey" + "/" + k1)
                    }
                }
            }
        }
        do {
            let v0 = self.labelsByKeyMaybe
            for k1 in v0.keys.sorted() {
                let e1 = v0[k1]!
                if let v1 = e1 {
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/labelsByKeyMaybe" + "/" + k1)
                    }
                }
            }
        }
    }
}
