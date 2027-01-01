// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughStepInput.schema.json

import Foundation

/// The input to one step of the walkthrough_step task (ADR-0009, "guided capture: the model leads, the harness equips"): the newest keyframes from walking one room, plus the compact session context the app carries between steps (what's known, guidance already given, answers, the model's own notes) and RoomPlan as a hint. Each step is stateless on the gateway - the app sends everything the model needs to pick up where the last step left off.
public struct WalkthroughStepInput: Codable, Hashable, Sendable {
    /// The kind of room this walkthrough is covering.
    public let roomKind: RoomKind
    /// This room's own label (for example "Primary bedroom"), so guidance and questions can refer to it naturally.
    public let roomLabel: String
    /// This step's 0-based position in the session, for logging and pacing only - the model does not need to count steps itself.
    public let stepIndex: Int
    /// The newest keyframes, 1 to 4 of them, in capture order.
    public let frames: [WalkthroughFrame]
    /// Everything already known in this room's session so far - do not repeat identifying these; propose a `refines` update instead when a new frame changes one.
    public let knownItems: [WalkthroughKnownItem]
    /// Every guidance prompt already given in this session and its outcome. Never repeat a prompt for the same kind and target once it is "done" or "skipped" here.
    public let guidanceHistory: [WalkthroughGuidanceRecord]
    /// The user's answers to earlier questions in this session.
    public let answers: [WalkthroughAnswer]
    /// The model's own notes from earlier steps in this session (from `note` actions), returned verbatim as memory - nothing else writes to this list.
    public let notes: [String]
    /// A structured summary of an on-device RoomPlan scan of this room, when one is available, as a hint only - never re-report an object RoomPlan already measured. Null when no scan was taken.
    public let roomPlanSummary: RoomPlanSummary?

    public init(roomKind: RoomKind, roomLabel: String, stepIndex: Int, frames: [WalkthroughFrame], knownItems: [WalkthroughKnownItem], guidanceHistory: [WalkthroughGuidanceRecord], answers: [WalkthroughAnswer], notes: [String], roomPlanSummary: RoomPlanSummary?) {
        self.roomKind = roomKind
        self.roomLabel = roomLabel
        self.stepIndex = stepIndex
        self.frames = frames
        self.knownItems = knownItems
        self.guidanceHistory = guidanceHistory
        self.answers = answers
        self.notes = notes
        self.roomPlanSummary = roomPlanSummary
    }

    private enum CodingKeys: String, CodingKey {
        case roomKind
        case roomLabel
        case stepIndex
        case frames
        case knownItems
        case guidanceHistory
        case answers
        case notes
        case roomPlanSummary
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.roomKind = try container.decode(RoomKind.self, forKey: .roomKind)
        self.roomLabel = try container.decode(String.self, forKey: .roomLabel)
        self.stepIndex = try container.decode(Int.self, forKey: .stepIndex)
        self.frames = try container.decode([WalkthroughFrame].self, forKey: .frames)
        self.knownItems = try container.decode([WalkthroughKnownItem].self, forKey: .knownItems)
        self.guidanceHistory = try container.decode([WalkthroughGuidanceRecord].self, forKey: .guidanceHistory)
        self.answers = try container.decode([WalkthroughAnswer].self, forKey: .answers)
        self.notes = try container.decode([String].self, forKey: .notes)
        self.roomPlanSummary = try container.decodeIfPresent(RoomPlanSummary.self, forKey: .roomPlanSummary)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(roomKind, forKey: .roomKind)
        try container.encode(roomLabel, forKey: .roomLabel)
        try container.encode(stepIndex, forKey: .stepIndex)
        try container.encode(frames, forKey: .frames)
        try container.encode(knownItems, forKey: .knownItems)
        try container.encode(guidanceHistory, forKey: .guidanceHistory)
        try container.encode(answers, forKey: .answers)
        try container.encode(notes, forKey: .notes)
        try container.encode(roomPlanSummary, forKey: .roomPlanSummary)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.roomKind
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/roomKind")
            }
        }
        do {
            let v0 = self.roomLabel
            if v0.count < 1 {
                throw ValidationError(pointer: "/roomLabel", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 80 {
                throw ValidationError(pointer: "/roomLabel", keyword: "maxLength", message: "expected at most 80 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.stepIndex
            if v0 < 0 {
                throw ValidationError(pointer: "/stepIndex", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 100000 {
                throw ValidationError(pointer: "/stepIndex", keyword: "maximum", message: "must be <= 100000, got \(v0)")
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
            let v0 = self.knownItems
            if v0.count > 300 {
                throw ValidationError(pointer: "/knownItems", keyword: "maxItems", message: "expected at most 300 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/knownItems" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.guidanceHistory
            if v0.count > 40 {
                throw ValidationError(pointer: "/guidanceHistory", keyword: "maxItems", message: "expected at most 40 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/guidanceHistory" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.answers
            if v0.count > 20 {
                throw ValidationError(pointer: "/answers", keyword: "maxItems", message: "expected at most 20 item(s), got \(v0.count)")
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
            if v0.count > 20 {
                throw ValidationError(pointer: "/notes", keyword: "maxItems", message: "expected at most 20 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1.count < 1 {
                        throw ValidationError(pointer: "/notes" + "/\(i1)", keyword: "minLength", message: "expected at least 1 character(s), got \(v1.count)")
                    }
                    if v1.count > 280 {
                        throw ValidationError(pointer: "/notes" + "/\(i1)", keyword: "maxLength", message: "expected at most 280 character(s), got \(v1.count)")
                    }
                }
            }
        }
        if let v0 = self.roomPlanSummary {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/roomPlanSummary")
            }
        }
    }
}
