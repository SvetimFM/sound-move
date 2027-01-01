// GENERATED FILE - do not edit.
// Source: schemas/common/RentalArea.schema.json

import Foundation

/// One personally reported area in a room. Only a concern can have category labels.
public struct RentalArea: Codable, Hashable, Sendable {
    /// Part of the room checked or identified as inaccessible or absent.
    public let part: RentalAreaPart
    /// What the resident could observe. Omission leaves an area unchecked.
    public let condition: RentalAreaCondition
    /// Specific concerns in this area. A person can report more than one.
    public let concerns: [RentalConcern]
    /// Optional description of the concern or obstruction. Leave out access details and contacts.
    public let detail: String?
    /// The resident reports keeping a separate photo. No media is attached.
    public let hasPhoto: Bool

    public init(part: RentalAreaPart, condition: RentalAreaCondition, concerns: [RentalConcern], detail: String?, hasPhoto: Bool) {
        self.part = part
        self.condition = condition
        self.concerns = concerns
        self.detail = detail
        self.hasPhoto = hasPhoto
    }

    private enum CodingKeys: String, CodingKey {
        case part
        case condition
        case concerns
        case detail
        case hasPhoto
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.part = try container.decode(RentalAreaPart.self, forKey: .part)
        self.condition = try container.decode(RentalAreaCondition.self, forKey: .condition)
        self.concerns = try container.decode([RentalConcern].self, forKey: .concerns)
        self.detail = try container.decodeIfPresent(String.self, forKey: .detail)
        self.hasPhoto = try container.decode(Bool.self, forKey: .hasPhoto)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(part, forKey: .part)
        try container.encode(condition, forKey: .condition)
        try container.encode(concerns, forKey: .concerns)
        try container.encode(detail, forKey: .detail)
        try container.encode(hasPhoto, forKey: .hasPhoto)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.part
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/part")
            }
        }
        do {
            let v0 = self.condition
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/condition")
            }
        }
        do {
            let v0 = self.concerns
            if v0.count < 0 {
                throw ValidationError(pointer: "/concerns", keyword: "minItems", message: "expected at least 0 item(s), got \(v0.count)")
            }
            if v0.count > 8 {
                throw ValidationError(pointer: "/concerns", keyword: "maxItems", message: "expected at most 8 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/concerns", keyword: "uniqueItems", message: "items must be unique")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/concerns" + "/\(i1)")
                    }
                }
            }
        }
        if let v0 = self.detail {
            if v0.count < 1 {
                throw ValidationError(pointer: "/detail", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 140 {
                throw ValidationError(pointer: "/detail", keyword: "maxLength", message: "expected at most 140 character(s), got \(v0.count)")
            }
        }
    }
}
