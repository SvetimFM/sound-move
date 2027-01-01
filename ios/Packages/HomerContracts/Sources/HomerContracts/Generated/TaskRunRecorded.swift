// GENERATED FILE - do not edit.
// Source: schemas/events/TaskRunRecorded.schema.json

import Foundation

/// Records every router candidate attempt the gateway made for one task run (docs/architecture/ai-layer.md, 'Cost and latency accounting'), so cost per move is knowable from the event log alone - the gateway itself stores nothing (ADR-0007). Written once per gateway call, right after the response comes back, regardless of what the commit policy later decides about its output.
public struct TaskRunRecorded: Codable, Hashable, Sendable {
    /// Discriminator; always "task.run_recorded".
    public let type: String
    /// The move this task run happened for.
    public let moveId: UUID
    /// The document this task run was about, when it was document-bound (classify_document, extract_quote). Null for a future task that is not.
    public let documentId: UUID?
    /// The task's name (for example "extract_quote").
    public let task: String
    /// Identifies this one run of the task, shared by every attempt in `attempts`.
    public let runId: UUID
    /// Every router candidate attempt made while producing this run's result, in the order they were tried.
    public let attempts: [GatewayAttempt]

    public init(type: String, moveId: UUID, documentId: UUID?, task: String, runId: UUID, attempts: [GatewayAttempt]) {
        self.type = type
        self.moveId = moveId
        self.documentId = documentId
        self.task = task
        self.runId = runId
        self.attempts = attempts
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case documentId
        case task
        case runId
        case attempts
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        if let documentIdString = try container.decodeIfPresent(String.self, forKey: .documentId) {
            guard let documentIdValue = UUID(uuidString: documentIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .documentId, in: container, debugDescription: "Invalid UUID string for documentId")
            }
            self.documentId = documentIdValue
        } else {
            self.documentId = nil
        }
        self.task = try container.decode(String.self, forKey: .task)
        let runIdString = try container.decode(String.self, forKey: .runId)
        guard let runIdValue = UUID(uuidString: runIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .runId, in: container, debugDescription: "Invalid UUID string for runId")
        }
        self.runId = runIdValue
        self.attempts = try container.decode([GatewayAttempt].self, forKey: .attempts)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(documentId?.uuidString.lowercased(), forKey: .documentId)
        try container.encode(task, forKey: .task)
        try container.encode(runId.uuidString.lowercased(), forKey: .runId)
        try container.encode(attempts, forKey: .attempts)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.task
            if v0.count < 1 {
                throw ValidationError(pointer: "/task", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.attempts
            if v0.count < 1 {
                throw ValidationError(pointer: "/attempts", keyword: "minItems", message: "expected at least 1 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/attempts" + "/\(i1)")
                    }
                }
            }
        }
    }
}
