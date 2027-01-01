// GENERATED FILE - do not edit.
// Source: schemas/common/QuoteStopDecision.schema.json

import Foundation

/// A household member's decision for one stop on a written quote. An explicit omission is distinct from leaving the existing decision untouched.
public struct QuoteStopDecision: Codable, Hashable, Sendable {
    /// Only an explicit omit removes a stop. A missing or malformed window cannot be interpreted as an omission.
    public let operation: QuoteStopDecisionOperation
    /// The exact calendar day or full ordered range checked by a person. Null explicitly leaves this stop out of new drafts.
    public let window: DateWindow?
    /// A page of the original the person chose to attach to this answer. Null if no page was selected or this is an omission.
    public let page: Int?
    /// IDs of prior decisions visible to this person for this stop on this document, sorted and without duplicates.
    public let basisIds: [UUID]

    public init(operation: QuoteStopDecisionOperation, window: DateWindow?, page: Int?, basisIds: [UUID]) {
        self.operation = operation
        self.window = window
        self.page = page
        self.basisIds = basisIds
    }

    private enum CodingKeys: String, CodingKey {
        case operation
        case window
        case page
        case basisIds
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.operation = try container.decode(QuoteStopDecisionOperation.self, forKey: .operation)
        self.window = try container.decodeIfPresent(DateWindow.self, forKey: .window)
        self.page = try container.decodeIfPresent(Int.self, forKey: .page)
        self.basisIds = try container.decode([UUID].self, forKey: .basisIds)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(operation, forKey: .operation)
        try container.encode(window, forKey: .window)
        try container.encode(page, forKey: .page)
        try container.encode(basisIds.map { value0 in value0.uuidString.lowercased() }, forKey: .basisIds)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.operation
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/operation")
            }
        }
        if let v0 = self.window {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/window")
            }
        }
        if let v0 = self.page {
            if v0 < 1 {
                throw ValidationError(pointer: "/page", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 1000 {
                throw ValidationError(pointer: "/page", keyword: "maximum", message: "must be <= 1000, got \(v0)")
            }
        }
        do {
            let v0 = self.basisIds
            if v0.count > 3000 {
                throw ValidationError(pointer: "/basisIds", keyword: "maxItems", message: "expected at most 3000 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/basisIds", keyword: "uniqueItems", message: "items must be unique")
            }
        }
    }
}
