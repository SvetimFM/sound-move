// GENERATED FILE - do not edit.
// Source: schemas/events/MessageDrafted.schema.json

import Foundation

/// A "Questions to send this mover" email was drafted (docs/briefs/phase-2c-questions-to-send.md, journey stage 6: "one tap drafts a short email from the structured facts"). The draft is a deterministic template over already-committed facts - never a model call - built by HomerDomain's MessageDraftBuilder from a quote's risk flags and check notes. Lives on the quote's own document stream, like quote.extracted and quote.analyzed: one document can have many drafts over time (negotiation history), each its own event with its own messageId. A later message.sent on the same stream, carrying the same messageId, records that this particular draft actually went out.
public struct MessageDrafted: Codable, Hashable, Sendable {
    /// Discriminator; always "message.drafted".
    public let type: String
    /// This draft's own id, so a later message.sent event can reference exactly which draft went out.
    public let messageId: UUID
    /// The quote document this draft's questions were built from.
    public let documentId: UUID
    /// The move this quote belongs to.
    public let moveId: UUID
    /// The mover's name, as stated on the quote. Null when the quote doesn't state one.
    public let vendorName: String?
    /// The drafted email's subject line.
    public let subject: String
    /// The template body for the selected questions: a greeting, the move in one line, the questions as a numbered list, and a polite close. Never the user's own edits (see `userEdited`). The template never adds a street address (recipients see only cities), and class E data is redacted at commit as a second line of defense.
    public let body: String
    /// The stable ids of the questions the user kept ticked for this draft, in the order they appear in the body - a question the user unticked before sending is simply absent here.
    public let questionIds: [String]
    /// The mover's email address, pre-filled only when the quote states one as a verified fact. Null when the quote doesn't state one - the To field is then left empty for the user to fill in.
    public let recipientEmail: String?
    /// True when the user edited the preview before sending. Then `body` is the template text for the selected questions, not the user's edited words: those stay only in the user's own mail app. Homer never syncs free text the user typed into a message, because redaction is pattern-based and could miss a code written in an unusual way.
    public let userEdited: Bool

    public init(type: String, messageId: UUID, documentId: UUID, moveId: UUID, vendorName: String?, subject: String, body: String, questionIds: [String], recipientEmail: String?, userEdited: Bool) {
        self.type = type
        self.messageId = messageId
        self.documentId = documentId
        self.moveId = moveId
        self.vendorName = vendorName
        self.subject = subject
        self.body = body
        self.questionIds = questionIds
        self.recipientEmail = recipientEmail
        self.userEdited = userEdited
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case messageId
        case documentId
        case moveId
        case vendorName
        case subject
        case body
        case questionIds
        case recipientEmail
        case userEdited
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let messageIdString = try container.decode(String.self, forKey: .messageId)
        guard let messageIdValue = UUID(uuidString: messageIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .messageId, in: container, debugDescription: "Invalid UUID string for messageId")
        }
        self.messageId = messageIdValue
        let documentIdString = try container.decode(String.self, forKey: .documentId)
        guard let documentIdValue = UUID(uuidString: documentIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .documentId, in: container, debugDescription: "Invalid UUID string for documentId")
        }
        self.documentId = documentIdValue
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        self.vendorName = try container.decodeIfPresent(String.self, forKey: .vendorName)
        self.subject = try container.decode(String.self, forKey: .subject)
        self.body = try container.decode(String.self, forKey: .body)
        self.questionIds = try container.decode([String].self, forKey: .questionIds)
        self.recipientEmail = try container.decodeIfPresent(String.self, forKey: .recipientEmail)
        self.userEdited = try container.decode(Bool.self, forKey: .userEdited)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(messageId.uuidString.lowercased(), forKey: .messageId)
        try container.encode(documentId.uuidString.lowercased(), forKey: .documentId)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(vendorName, forKey: .vendorName)
        try container.encode(subject, forKey: .subject)
        try container.encode(body, forKey: .body)
        try container.encode(questionIds, forKey: .questionIds)
        try container.encode(recipientEmail, forKey: .recipientEmail)
        try container.encode(userEdited, forKey: .userEdited)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.subject
            if v0.count < 1 {
                throw ValidationError(pointer: "/subject", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 300 {
                throw ValidationError(pointer: "/subject", keyword: "maxLength", message: "expected at most 300 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.body
            if v0.count < 1 {
                throw ValidationError(pointer: "/body", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 10000 {
                throw ValidationError(pointer: "/body", keyword: "maxLength", message: "expected at most 10000 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.questionIds
            if v0.count > 20 {
                throw ValidationError(pointer: "/questionIds", keyword: "maxItems", message: "expected at most 20 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1.count < 1 {
                        throw ValidationError(pointer: "/questionIds" + "/\(i1)", keyword: "minLength", message: "expected at least 1 character(s), got \(v1.count)")
                    }
                }
            }
        }
    }
}
