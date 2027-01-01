// GENERATED FILE - do not edit.
// Source: schemas/ai/BoxContentsStepInput.schema.json

import Foundation

/// Newest prepared images of a single open carton plus bounded, device-held context. No stable household identifiers.
public struct BoxContentsStepInput: Codable, Hashable, Sendable {
    /// The household's box number, 1 through 9999.
    public let boxNumber: Int
    /// Type of room being packed.
    public let roomKind: RoomKind
    /// Zero-based position in this session.
    public let stepIndex: Int
    /// Downsampled images in capture order.
    public let frames: [WalkthroughFrame]
    /// Planned contents.
    public let planned: [BoxPlannedItem]
    /// Planned lines already seen this session.
    public let seenRefs: [Int]
    /// Unplanned observations so far.
    public let looseDescriptions: [String]
    /// Previous packing tips and their outcomes.
    public let guidanceHistory: [String]
    /// Responses selected in this session.
    public let answers: [WalkthroughAnswer]
    /// Prior short notes.
    public let notes: [String]

    public init(boxNumber: Int, roomKind: RoomKind, stepIndex: Int, frames: [WalkthroughFrame], planned: [BoxPlannedItem], seenRefs: [Int], looseDescriptions: [String], guidanceHistory: [String], answers: [WalkthroughAnswer], notes: [String]) {
        self.boxNumber = boxNumber
        self.roomKind = roomKind
        self.stepIndex = stepIndex
        self.frames = frames
        self.planned = planned
        self.seenRefs = seenRefs
        self.looseDescriptions = looseDescriptions
        self.guidanceHistory = guidanceHistory
        self.answers = answers
        self.notes = notes
    }

    private enum CodingKeys: String, CodingKey {
        case boxNumber
        case roomKind
        case stepIndex
        case frames
        case planned
        case seenRefs
        case looseDescriptions
        case guidanceHistory
        case answers
        case notes
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.boxNumber = try container.decode(Int.self, forKey: .boxNumber)
        self.roomKind = try container.decode(RoomKind.self, forKey: .roomKind)
        self.stepIndex = try container.decode(Int.self, forKey: .stepIndex)
        self.frames = try container.decode([WalkthroughFrame].self, forKey: .frames)
        self.planned = try container.decode([BoxPlannedItem].self, forKey: .planned)
        self.seenRefs = try container.decode([Int].self, forKey: .seenRefs)
        self.looseDescriptions = try container.decode([String].self, forKey: .looseDescriptions)
        self.guidanceHistory = try container.decode([String].self, forKey: .guidanceHistory)
        self.answers = try container.decode([WalkthroughAnswer].self, forKey: .answers)
        self.notes = try container.decode([String].self, forKey: .notes)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(boxNumber, forKey: .boxNumber)
        try container.encode(roomKind, forKey: .roomKind)
        try container.encode(stepIndex, forKey: .stepIndex)
        try container.encode(frames, forKey: .frames)
        try container.encode(planned, forKey: .planned)
        try container.encode(seenRefs, forKey: .seenRefs)
        try container.encode(looseDescriptions, forKey: .looseDescriptions)
        try container.encode(guidanceHistory, forKey: .guidanceHistory)
        try container.encode(answers, forKey: .answers)
        try container.encode(notes, forKey: .notes)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.boxNumber
            if v0 < 1 {
                throw ValidationError(pointer: "/boxNumber", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 9999 {
                throw ValidationError(pointer: "/boxNumber", keyword: "maximum", message: "must be <= 9999, got \(v0)")
            }
        }
        do {
            let v0 = self.roomKind
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/roomKind")
            }
        }
        do {
            let v0 = self.stepIndex
            if v0 < 0 {
                throw ValidationError(pointer: "/stepIndex", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 200 {
                throw ValidationError(pointer: "/stepIndex", keyword: "maximum", message: "must be <= 200, got \(v0)")
            }
        }
        do {
            let v0 = self.frames
            if v0.count < 1 {
                throw ValidationError(pointer: "/frames", keyword: "minItems", message: "expected at least 1 item(s), got \(v0.count)")
            }
            if v0.count > 4 {
                throw ValidationError(pointer: "/frames", keyword: "maxItems", message: "expected at most 4 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/frames" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.planned
            if v0.count > 80 {
                throw ValidationError(pointer: "/planned", keyword: "maxItems", message: "expected at most 80 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/planned" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.seenRefs
            if v0.count > 80 {
                throw ValidationError(pointer: "/seenRefs", keyword: "maxItems", message: "expected at most 80 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/seenRefs", keyword: "uniqueItems", message: "items must be unique")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1 < 1 {
                        throw ValidationError(pointer: "/seenRefs" + "/\(i1)", keyword: "minimum", message: "must be >= 1, got \(v1)")
                    }
                    if v1 > 80 {
                        throw ValidationError(pointer: "/seenRefs" + "/\(i1)", keyword: "maximum", message: "must be <= 80, got \(v1)")
                    }
                }
            }
        }
        do {
            let v0 = self.looseDescriptions
            if v0.count > 50 {
                throw ValidationError(pointer: "/looseDescriptions", keyword: "maxItems", message: "expected at most 50 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1.count < 1 {
                        throw ValidationError(pointer: "/looseDescriptions" + "/\(i1)", keyword: "minLength", message: "expected at least 1 character(s), got \(v1.count)")
                    }
                    if v1.count > 120 {
                        throw ValidationError(pointer: "/looseDescriptions" + "/\(i1)", keyword: "maxLength", message: "expected at most 120 character(s), got \(v1.count)")
                    }
                }
            }
        }
        do {
            let v0 = self.guidanceHistory
            if v0.count > 20 {
                throw ValidationError(pointer: "/guidanceHistory", keyword: "maxItems", message: "expected at most 20 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1.count < 1 {
                        throw ValidationError(pointer: "/guidanceHistory" + "/\(i1)", keyword: "minLength", message: "expected at least 1 character(s), got \(v1.count)")
                    }
                    if v1.count > 240 {
                        throw ValidationError(pointer: "/guidanceHistory" + "/\(i1)", keyword: "maxLength", message: "expected at most 240 character(s), got \(v1.count)")
                    }
                }
            }
        }
        do {
            let v0 = self.answers
            if v0.count > 12 {
                throw ValidationError(pointer: "/answers", keyword: "maxItems", message: "expected at most 12 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/answers" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.notes
            if v0.count > 12 {
                throw ValidationError(pointer: "/notes", keyword: "maxItems", message: "expected at most 12 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1.count < 1 {
                        throw ValidationError(pointer: "/notes" + "/\(i1)", keyword: "minLength", message: "expected at least 1 character(s), got \(v1.count)")
                    }
                    if v1.count > 200 {
                        throw ValidationError(pointer: "/notes" + "/\(i1)", keyword: "maxLength", message: "expected at most 200 character(s), got \(v1.count)")
                    }
                }
            }
        }
    }
}
