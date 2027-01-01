// GENERATED FILE - do not edit.
// Source: schemas/events/HouseholdCreated.schema.json

import Foundation

/// A household was created. The app appends this silently on first launch, before the user has named anything, so the household stream always starts with a well-defined first event.
public struct HouseholdCreated: Codable, Hashable, Sendable {
    /// Discriminator; always "household.created".
    public let type: String
    /// A display name for the household, when one has been given (for example "The Riveras"). Null when the household has not been named yet.
    public let name: String?

    public init(type: String, name: String?) {
        self.type = type
        self.name = name
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case name
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        self.name = try container.decodeIfPresent(String.self, forKey: .name)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(name, forKey: .name)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
    }
}
