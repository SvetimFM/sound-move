// GENERATED FILE - do not edit.
// Source: schemas/common/Actor.schema.json

import Foundation

/// Who caused a fact or event: a household member, the AI pipeline, the system itself, or an external counterparty such as a mover.
public struct Actor: Codable, Hashable, Sendable {
    /// The category of actor. `user` is a household member, `ai` is a model-driven pipeline, `system` is deterministic code acting on its own (for example a scheduled job), and `counterparty` is an external party such as a mover.
    public let kind: ActorKind
    /// The actor's identifier when one exists: a user id for `user`, a run id for `ai`, or an email or name for `counterparty`. Null when the actor has no stable identifier (for example `system`).
    public let id: String?
    /// A human-readable label for the actor, shown in history and provenance views (for example a member's name or a mover's company name). Null when no label is available.
    public let displayName: String?

    public init(kind: ActorKind, id: String?, displayName: String?) {
        self.kind = kind
        self.id = id
        self.displayName = displayName
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case id
        case displayName
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.kind = try container.decode(ActorKind.self, forKey: .kind)
        self.id = try container.decodeIfPresent(String.self, forKey: .id)
        self.displayName = try container.decodeIfPresent(String.self, forKey: .displayName)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encode(id, forKey: .id)
        try container.encode(displayName, forKey: .displayName)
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
