// GENERATED FILE - do not edit.
// Source: schemas/gateway/TryPapersResponse.schema.json

import Foundation

/// The answer of GET /v1/try/papers: every practice paper, for a page that needs no sign-in.
public struct TryPapersResponse: Codable, Hashable, Sendable {
    /// The papers, in the order to show them.
    public let papers: [TryPaper]

    public init(papers: [TryPaper]) {
        self.papers = papers
    }

    private enum CodingKeys: String, CodingKey {
        case papers
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.papers = try container.decode([TryPaper].self, forKey: .papers)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(papers, forKey: .papers)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.papers
            if v0.count < 1 {
                throw ValidationError(pointer: "/papers", keyword: "minItems", message: "expected at least 1 item(s), got \(v0.count)")
            }
            if v0.count > 10 {
                throw ValidationError(pointer: "/papers", keyword: "maxItems", message: "expected at most 10 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/papers" + "/\(i1)")
                    }
                }
            }
        }
    }
}
