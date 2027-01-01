import Foundation
import HomerContracts

/// The camera, local answer editor and gateway use the same bounded
/// patterns. Human-entered text is checked before it can be replayed.
public enum WalkthroughPrivacy {
    private static let camera = try! NSRegularExpression(
        pattern: AccessPatterns.cameraPrivate, options: .caseInsensitive)
    private static let digits = try! NSRegularExpression(pattern: AccessPatterns.cameraDigits)
    private static let id = try! NSRegularExpression(pattern: AccessPatterns.cameraIdentifier)
    private static let contacts = try! NSRegularExpression(
        pattern: AccessPatterns.walkContact, options: .caseInsensitive)
    private static let invisible = try! NSRegularExpression(pattern: AccessPatterns.hidden)
    private static func matches(_ expression: NSRegularExpression, _ value: String) -> Bool {
        expression.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)) != nil
    }
    private static func plain(_ text: String) -> String {
        let normalized = text.precomposedStringWithCompatibilityMapping
        return invisible.stringByReplacingMatches(
            in: normalized, range: NSRange(normalized.startIndex..., in: normalized), withTemplate: ""
        )
        .replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ")
    }
    /// Match the Unicode code point limits used by the server, including
    /// when a single visible grapheme consists of many scalars.
    public static func limit(_ value: String, _ length: Int) -> String {
        let safe = value.precomposedStringWithCanonicalMapping.unicodeScalars.prefix(max(length, 0))
        return String(safe).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    public static func identifier(_ raw: String) -> Bool {
        guard raw.unicodeScalars.count <= WalkthroughStep.maxRefLength,
            ClassERedaction.canShareDraft(raw), matches(id, raw), MoveTextPrivacy.publicField(raw)
        else { return false }
        let normalized = plain(raw)
        return !matches(camera, normalized) && !matches(digits, normalized)
    }
    /// A label or earlier note can enter the next request only after this
    /// check. Unacceptable text can be omitted independently of other items.
    public static func context(_ raw: String, maximum: Int) -> String? {
        guard ClassERedaction.canShareDraft(raw), MoveTextPrivacy.publicField(raw) else { return nil }
        let check = plain(raw)
        guard !matches(digits, check), !matches(contacts, check) else { return nil }
        let clean = limit(raw, maximum)
        return clean.isEmpty ? nil : clean
    }
    public static func instruction(_ raw: String) -> Bool {
        guard context(raw, maximum: WalkthroughStep.maxQuestionLength) != nil else { return false }
        let check = plain(raw)
        return !matches(camera, check) && !matches(camera, check.replacingOccurrences(of: ".", with: " "))
    }
    public static func reply(_ raw: String, to question: WalkthroughSession.PendingQuestion) throws -> String {
        let answer = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !answer.isEmpty else { throw WalkthroughReplyError.missing }
        guard answer.unicodeScalars.count <= WalkthroughStep.maxAnswerTextLength else {
            throw WalkthroughReplyError.length
        }
        guard question.options.isEmpty || question.options.contains(answer) else {
            throw WalkthroughReplyError.replaced
        }
        guard instruction(answer) else { throw WalkthroughReplyError.privateText }
        return answer
    }
}

public enum WalkthroughReplyError: Error, Equatable, Sendable, LocalizedError {
    case missing, length, privateText, replaced
    public var errorDescription: String? {
        switch self {
        case .missing: "Answer this question or skip it."
        case .length: "Use at most \(WalkthroughStep.maxAnswerTextLength) characters."
        case .privateText:
            "Leave out contact details, long numbers and private information. You can skip this question."
        case .replaced: "This prompt changed. Check the current question."
        }
    }
}

extension WalkthroughStep {
    /// Identifies one response that actually contributed a reviewed
    /// proposal. No input bytes, guidance text or service credentials.
    public struct Receipt: Codable, Hashable, Sendable {
        public let runID: UUID
        public let taskVersion: String
        public let model: String
        fileprivate static func serviceLabel(_ value: String) -> Bool {
            guard value.utf8.count <= 64,
                value.range(of: #"^[A-Za-z][A-Za-z0-9_.-]*\z"#, options: .regularExpression) != nil
            else {
                return false
            }
            return WalkthroughPrivacy.identifier(value)
        }
        fileprivate static func version(_ text: String) -> Bool {
            text.utf8.count <= 16
                && text.range(of: #"^[0-9]{1,3}([.][0-9]{1,3}){0,2}\z"#, options: .regularExpression) != nil
                && WalkthroughPrivacy.identifier(text)
        }
        public init(from decoder: any Decoder) throws {
            let box = try decoder.container(keyedBy: CodingKeys.self)
            runID = try box.decode(UUID.self, forKey: .runID)
            model = try box.decode(String.self, forKey: .model)
            taskVersion = try box.decode(String.self, forKey: .taskVersion)
            guard Self.serviceLabel(model), Self.version(taskVersion) else {
                throw DecodingError.dataCorrupted(
                    .init(codingPath: decoder.codingPath, debugDescription: "Invalid room check receipt"))
            }
        }
        public init?(last: GatewayAttempt, runID: UUID) {
            guard last.task == "walkthrough_step", [.valid, .repaired, .inconsistent].contains(last.outcome),
                Self.serviceLabel(last.model), Self.serviceLabel(last.adapter),
                Self.version(last.taskVersion)
            else { return nil }
            self.taskVersion = last.taskVersion
            self.model = last.model
            self.runID = runID
        }
    }

    /// A complete, bounded provider report for one contributing response.
    /// This transient value has no Codable conformance. Only a confirmed
    /// selection can create the ordinary per-move task event.
    public struct Usage: Hashable, Sendable {
        public let receipt: Receipt
        public let attempts: [GatewayAttempt]

        public init?(receipt: Receipt?, attempts: [GatewayAttempt]) {
            guard let receipt, let last = attempts.last,
                Receipt(last: last, runID: receipt.runID) == receipt,
                ServiceAttempts.valid(attempts, task: "walkthrough_step")
            else { return nil }
            self.receipt = receipt
            self.attempts = attempts
        }
    }

}

/// An attempt list is never inferred from a final model name. The two
/// camera tasks and packing tools use the same bounds before any service metadata can
/// become part of the household. The gateway still owns total spend.
enum ServiceAttempts {
    static func valid(_ attempts: [GatewayAttempt], task: String) -> Bool {
        guard (1...8).contains(attempts.count), let last = attempts.last,
            last.outcome == .valid || last.outcome == .repaired
                || (task == "walkthrough_step" && last.outcome == .inconsistent),
            WalkthroughStep.Receipt.version(last.taskVersion),
            attempts.dropLast().allSatisfy({ $0.outcome == .escalated })
        else { return false }
        return attempts.allSatisfy { attempt in
            attempt.task == task && attempt.taskVersion == last.taskVersion
                && WalkthroughStep.Receipt.serviceLabel(attempt.adapter)
                && WalkthroughStep.Receipt.serviceLabel(attempt.model)
                && (0...10_000_000).contains(attempt.inputTokens)
                && (0...10_000_000).contains(attempt.outputTokens)
                && (0...1_000_000_000).contains(attempt.costMicroUsd)
                && (0...86_400_000).contains(attempt.latencyMs)
        }
    }
}
