// GENERATED FILE - do not edit.
// Source: schemas/gateway/GatewayAttempt.schema.json

import Foundation

/// One router candidate's full attempt at a task, as returned to the app (docs/architecture/ai-layer.md, "Cost and latency accounting"). The app records these per move; the gateway itself stores nothing (ADR-0007).
public struct GatewayAttempt: Codable, Hashable, Sendable {
    /// The task's name (for example "extract_quote").
    public let task: String
    /// The version of the task definition that ran.
    public let taskVersion: String
    /// The id of the provider adapter used (for example "anthropic").
    public let adapter: String
    /// The model id the router chose for this attempt (for example "claude-sonnet-5").
    public let model: String
    /// Input tokens consumed by this attempt, summed across its repair call if it made one.
    public let inputTokens: Int
    /// Output tokens produced by this attempt, summed across its repair call if it made one.
    public let outputTokens: Int
    /// This attempt's cost in micro-USD (1/1,000,000 of a US dollar), summed across its repair call if it made one.
    public let costMicroUsd: Int
    /// This attempt's wall-clock latency in milliseconds, summed across its repair call if it made one.
    public let latencyMs: Int
    /// How this attempt ended.
    public let outcome: GatewayAttemptOutcome

    public init(task: String, taskVersion: String, adapter: String, model: String, inputTokens: Int, outputTokens: Int, costMicroUsd: Int, latencyMs: Int, outcome: GatewayAttemptOutcome) {
        self.task = task
        self.taskVersion = taskVersion
        self.adapter = adapter
        self.model = model
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.costMicroUsd = costMicroUsd
        self.latencyMs = latencyMs
        self.outcome = outcome
    }

    private enum CodingKeys: String, CodingKey {
        case task
        case taskVersion
        case adapter
        case model
        case inputTokens
        case outputTokens
        case costMicroUsd
        case latencyMs
        case outcome
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.task = try container.decode(String.self, forKey: .task)
        self.taskVersion = try container.decode(String.self, forKey: .taskVersion)
        self.adapter = try container.decode(String.self, forKey: .adapter)
        self.model = try container.decode(String.self, forKey: .model)
        self.inputTokens = try container.decode(Int.self, forKey: .inputTokens)
        self.outputTokens = try container.decode(Int.self, forKey: .outputTokens)
        self.costMicroUsd = try container.decode(Int.self, forKey: .costMicroUsd)
        self.latencyMs = try container.decode(Int.self, forKey: .latencyMs)
        self.outcome = try container.decode(GatewayAttemptOutcome.self, forKey: .outcome)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(task, forKey: .task)
        try container.encode(taskVersion, forKey: .taskVersion)
        try container.encode(adapter, forKey: .adapter)
        try container.encode(model, forKey: .model)
        try container.encode(inputTokens, forKey: .inputTokens)
        try container.encode(outputTokens, forKey: .outputTokens)
        try container.encode(costMicroUsd, forKey: .costMicroUsd)
        try container.encode(latencyMs, forKey: .latencyMs)
        try container.encode(outcome, forKey: .outcome)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.outcome
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/outcome")
            }
        }
    }
}
