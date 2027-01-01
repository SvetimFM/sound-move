// GENERATED FILE - do not edit.
// Source: schemas/common/Label.schema.json

import Foundation
import HomerContracts

/// Test fixture: a small struct used as a $ref target inside arrays and maps.
public struct Label: Codable, Hashable, Sendable {
    /// The label text. Non-empty, to exercise validate()'s minLength check and, when nested (Widget, Constrained), its pointer-prefixing on recursion.
    public let text: String

    public init(text: String) {
        self.text = text
    }

    private enum CodingKeys: String, CodingKey {
        case text
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.text = try container.decode(String.self, forKey: .text)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(text, forKey: .text)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.text
            if v0.count < 1 {
                throw ValidationError(pointer: "/text", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
        }
    }
}
