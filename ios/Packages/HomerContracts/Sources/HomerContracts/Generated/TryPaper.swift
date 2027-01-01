// GENERATED FILE - do not edit.
// Source: schemas/gateway/TryPaper.schema.json

import Foundation

/// A made-up mover's paper, to try the mover check with. No such company exists.
public struct TryPaper: Codable, Hashable, Sendable {
    /// Which paper.
    public let id: TryPaperId
    /// The language the paper is in, as a two-letter code.
    public let language: TryPaperLanguage
    /// What the paper is, in a few words.
    public let title: String
    /// The paper's text. One page, without a page marker.
    public let text: String

    public init(id: TryPaperId, language: TryPaperLanguage, title: String, text: String) {
        self.id = id
        self.language = language
        self.title = title
        self.text = text
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case language
        case title
        case text
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(TryPaperId.self, forKey: .id)
        self.language = try container.decode(TryPaperLanguage.self, forKey: .language)
        self.title = try container.decode(String.self, forKey: .title)
        self.text = try container.decode(String.self, forKey: .text)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(language, forKey: .language)
        try container.encode(title, forKey: .title)
        try container.encode(text, forKey: .text)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.id
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/id")
            }
        }
        do {
            let v0 = self.language
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/language")
            }
        }
        do {
            let v0 = self.title
            if v0.count < 1 {
                throw ValidationError(pointer: "/title", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 80 {
                throw ValidationError(pointer: "/title", keyword: "maxLength", message: "expected at most 80 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.text
            if v0.count < 1 {
                throw ValidationError(pointer: "/text", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 2000 {
                throw ValidationError(pointer: "/text", keyword: "maxLength", message: "expected at most 2000 character(s), got \(v0.count)")
            }
        }
    }
}
