// GENERATED FILE - do not edit.
// Source: schemas/gateway/InventoryVerificationReport.schema.json

import Foundation

/// The deterministic checks run on an inventory_from_capture output after schema validation: structural checks (range ordering, bounding boxes, image indexes and quantities), plausibility checks against per-category priors, and likely-duplicate flags across images. This task has no document spans, arithmetic or dates to check (its input is photos, not text), so it uses its own report shape rather than the shared VerificationReport.
public struct InventoryVerificationReport: Codable, Hashable, Sendable {
    /// Range ordering, bounding box and image index, and quantity checks - one or more per item.
    public let structuralChecks: [InventoryCheck]
    /// Per-item checks against the category priors table (typical volume and weight ranges).
    public let plausibilityChecks: [InventoryCheck]
    /// Pairs of items, seen in different images, that look like the same physical object counted twice.
    public let duplicateFlags: [InventoryCheck]

    public init(structuralChecks: [InventoryCheck], plausibilityChecks: [InventoryCheck], duplicateFlags: [InventoryCheck]) {
        self.structuralChecks = structuralChecks
        self.plausibilityChecks = plausibilityChecks
        self.duplicateFlags = duplicateFlags
    }

    private enum CodingKeys: String, CodingKey {
        case structuralChecks
        case plausibilityChecks
        case duplicateFlags
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.structuralChecks = try container.decode([InventoryCheck].self, forKey: .structuralChecks)
        self.plausibilityChecks = try container.decode([InventoryCheck].self, forKey: .plausibilityChecks)
        self.duplicateFlags = try container.decode([InventoryCheck].self, forKey: .duplicateFlags)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(structuralChecks, forKey: .structuralChecks)
        try container.encode(plausibilityChecks, forKey: .plausibilityChecks)
        try container.encode(duplicateFlags, forKey: .duplicateFlags)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.structuralChecks
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/structuralChecks" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.plausibilityChecks
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/plausibilityChecks" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.duplicateFlags
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/duplicateFlags" + "/\(i1)")
                    }
                }
            }
        }
    }
}
