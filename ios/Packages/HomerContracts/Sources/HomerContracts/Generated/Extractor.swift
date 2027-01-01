// GENERATED FILE - do not edit.
// Source: schemas/common/Extractor.schema.json

import Foundation

/// What produced a fact from its source: a model task, a deterministic rule, or a human. Paired with SourceRef inside Provenance.
public struct Extractor: Codable, Hashable, Sendable {
    /// The category of extractor. `model` is an AI task run through packages/ai, `rule` is deterministic code, and `human` is a household member's direct input or decision.
    public let kind: ExtractorKind
    /// The name of the packages/ai task that produced this fact (for example "extract_quote"). Null for `rule` and `human`.
    public let task: String?
    /// The version of the task definition that ran, so a prompt or schema change can be told apart from an older run. Null for `rule` and `human`.
    public let taskVersion: String?
    /// The model id the router chose for this run (for example "anthropic:claude-sonnet-5"). Null for `rule` and `human`.
    public let model: String?
    /// The version of the prompt template used, independent of the task's own version. Null for `rule` and `human`.
    public let promptVersion: String?
    /// The id of the packages/ai run that produced this fact, linking back to its attempt log. Null for `rule` and `human`.
    public let runId: UUID?

    public init(kind: ExtractorKind, task: String?, taskVersion: String?, model: String?, promptVersion: String?, runId: UUID?) {
        self.kind = kind
        self.task = task
        self.taskVersion = taskVersion
        self.model = model
        self.promptVersion = promptVersion
        self.runId = runId
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case task
        case taskVersion
        case model
        case promptVersion
        case runId
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.kind = try container.decode(ExtractorKind.self, forKey: .kind)
        self.task = try container.decodeIfPresent(String.self, forKey: .task)
        self.taskVersion = try container.decodeIfPresent(String.self, forKey: .taskVersion)
        self.model = try container.decodeIfPresent(String.self, forKey: .model)
        self.promptVersion = try container.decodeIfPresent(String.self, forKey: .promptVersion)
        if let runIdString = try container.decodeIfPresent(String.self, forKey: .runId) {
            guard let runIdValue = UUID(uuidString: runIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .runId, in: container, debugDescription: "Invalid UUID string for runId")
            }
            self.runId = runIdValue
        } else {
            self.runId = nil
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encode(task, forKey: .task)
        try container.encode(taskVersion, forKey: .taskVersion)
        try container.encode(model, forKey: .model)
        try container.encode(promptVersion, forKey: .promptVersion)
        try container.encode(runId?.uuidString.lowercased(), forKey: .runId)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.kind
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/kind")
            }
        }
    }
}
