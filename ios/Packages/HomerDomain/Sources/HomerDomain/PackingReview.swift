import Foundation
import HomerContracts

/// A second check after the generated contract validation. Both the phone
/// and service read the same examples and bounded patterns. No expression
/// is sufficient to recognize every private or harmful message.
enum PackingText {
    private static let privateTerms = try! NSRegularExpression(
        pattern: AccessPatterns.packingRestricted, options: .caseInsensitive)
    private static let numbers = try! NSRegularExpression(pattern: AccessPatterns.cameraDigits)
    private static let labelTerms = try! NSRegularExpression(
        pattern: AccessPatterns.walkContact, options: .caseInsensitive)
    private static let identifier = try! NSRegularExpression(pattern: #"^[A-Za-z0-9][A-Za-z0-9_-]*\z"#)
    private static let readable = try! NSRegularExpression(pattern: #"[\p{L}\p{Nd}]"#)
    private static let separators = try! NSRegularExpression(pattern: #"[_\p{Pd}]"#)
    private static func matches(_ regex: NSRegularExpression, _ text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }
    private static func words(_ plain: String) -> String {
        separators.stringByReplacingMatches(
            in: plain, range: NSRange(plain.startIndex..., in: plain), withTemplate: " ")
    }
    private static func contactFree(_ text: String) -> Bool {
        // Sentence-ending punctuation in "avoid contact." is harmless.
        MoveTextPrivacy.publicField(text.hasSuffix(".") ? String(text.dropLast()) : text)
    }
    static func permitted(_ text: String, limit: Int = 500) -> Bool {
        guard text.utf16.count <= 1000, text.unicodeScalars.count <= limit,
            matches(readable, text), ClassERedaction.redactClassE(text) == text
        else { return false }
        let normalized = text.precomposedStringWithCompatibilityMapping
        let plain = words(normalized)
        return contactFree(normalized) && contactFree(plain) && !matches(numbers, plain)
            && !matches(privateTerms, plain) && !matches(privateTerms, plain.replacingOccurrences(of: ".", with: " "))
    }
    static func context(_ text: String) -> Bool {
        permitted(text, limit: 200) && !matches(labelTerms, words(text.precomposedStringWithCompatibilityMapping))
    }
    static func reference(_ value: String, limit: Int) -> Bool {
        value.utf8.count <= limit && matches(identifier, value) && permitted(value)
    }
    static func optional(_ text: String?, limit: Int = 120) -> Bool { text.map { permitted($0, limit: limit) } ?? true }
    static func choices(_ values: [String], limit: Int) -> Bool {
        let keys = Set(
            values.map {
                $0.precomposedStringWithCompatibilityMapping.trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
            })
        return keys.count == values.count && values.allSatisfy { permitted($0, limit: limit) }
    }
}

/// This gate protects both the first display and any associated usage record.
/// A well-formed weight concern remains a visible suggestion for review.
enum PackingReview {
    static func attempts(_ attempts: [GatewayAttempt], task: String) -> Bool {
        ServiceAttempts.valid(attempts, task: task)
            && attempts.allSatisfy {
                ["1", "2"].contains($0.taskVersion) && PackingText.permitted($0.adapter, limit: 64)
                    && PackingText.permitted($0.model, limit: 64)
            }
    }

    static func valid(_ action: GuidanceMaterialsAction) -> Bool {
        let range = action.quantity
        return (try? action.validate()) != nil && action.type == "materials"
            && range.lowCount <= range.highCount && range.confidence?.isFinite != false
            && PackingText.permitted(action.name, limit: 100) && PackingText.permitted(action.reason, limit: 200)
            && PackingText.optional(range.method)
    }

    static func valid(_ response: PackingGuidanceResponse) -> Bool {
        guard (try? response.validate()) != nil, attempts(response.attempts, task: "packing_guidance"),
            response.verification.spans.isEmpty, response.verification.arithmetic.isEmpty,
            response.verification.dates.isEmpty
        else { return false }
        var ids = Set<String>()
        for card in response.output.actions {
            switch card {
            case .guidanceTechniqueAction(let action):
                guard action.type == "technique", action.steps.allSatisfy({ PackingText.permitted($0, limit: 200) })
                else { return false }
            case .guidanceWarningAction(let action):
                guard action.type == "warning", PackingText.permitted(action.text, limit: 200) else { return false }
            case .guidanceNoteAction(let action):
                guard action.type == "note", PackingText.permitted(action.text, limit: 280) else { return false }
            case .guidanceAskUserAction(let action):
                guard action.type == "ask_user", PackingText.reference(action.id, limit: 64),
                    ids.insert(action.id.lowercased()).inserted, PackingText.permitted(action.question, limit: 200),
                    PackingText.choices(action.options, limit: 40)
                else { return false }
            case .guidanceMaterialsAction(let action):
                guard valid(action) else { return false }
            case .guidanceTimeEstimateAction(let action):
                let range = action.minutes
                guard action.type == "time_estimate", range.lowMin.isFinite, range.highMin.isFinite,
                    range.lowMin <= range.highMin, range.confidence?.isFinite != false,
                    PackingText.permitted(action.label, limit: 100), PackingText.optional(range.method)
                else { return false }
            case .unrecognized: return false
            }
        }
        return true
    }

    static func valid(_ response: PlanPackingResponse, input: PlanPackingInput) -> Bool {
        guard (try? response.validate()) != nil, attempts(response.attempts, task: "plan_packing") else { return false }
        let output = response.output
        let byRoom = input.rooms.map { Set($0.items.map(\.itemId)) }
        let all = input.rooms.flatMap(\.items).map(\.itemId)
        guard !all.isEmpty, all.count <= 200, Set(all).count == all.count else { return false }
        var items = Set<UUID>()
        var refs = Set<String>()
        var unique = Set<String>()
        for box in output.boxes {
            let range = box.estimatedWeight
            guard PackingText.reference(box.ref, limit: 40), unique.insert(box.ref.lowercased()).inserted,
                refs.insert(box.ref).inserted, byRoom.indices.contains(box.roomIndex),
                !box.itemRefs.isEmpty || !box.looseDescriptions.isEmpty,
                range.lowLb.isFinite, range.highLb.isFinite, range.lowLb <= range.highLb,
                range.confidence?.isFinite != false, PackingText.optional(range.method),
                PackingText.optional(box.packingNotes, limit: 500),
                box.looseDescriptions.allSatisfy({ PackingText.permitted($0, limit: 200) })
            else { return false }
            for id in box.itemRefs {
                guard byRoom[box.roomIndex].contains(id), items.insert(id).inserted else { return false }
            }
        }
        for supply in output.materials {
            let range = supply.quantity
            guard range.low <= range.high, range.confidence?.isFinite != false, PackingText.optional(range.method),
                PackingText.permitted(supply.name, limit: 100), PackingText.permitted(supply.why, limit: 300)
            else { return false }
        }
        for question in output.questions {
            guard question.relatedBoxRef.map(refs.contains) ?? true,
                PackingText.permitted(question.question, limit: 300), PackingText.choices(question.options, limit: 100)
            else { return false }
        }
        guard output.notes.allSatisfy({ PackingText.permitted($0.text) }) else { return false }
        let checks = response.verification
        guard checks.structuralChecks.count <= 400, checks.softFlags.count <= 600,
            checks.structuralChecks.allSatisfy(\.passed),
            checks.softFlags.allSatisfy({ !$0.passed && $0.reason != nil })
        else { return false }
        for check in checks.structuralChecks + checks.softFlags {
            guard check.boxRefs.allSatisfy(refs.contains), PackingText.permitted(check.description),
                PackingText.optional(check.reason, limit: 500)
            else { return false }
        }
        return true
    }
}

/// A validated suggestion stays in memory only. Its local scope keeps
/// a reader from displaying a result for a different room or move.
public struct PackingAdvice: Identifiable, Sendable {
    public var id: UUID { request.id }
    public let request: PackingAdviceRequest
    public let actions: [GuidanceCard]
    public let generatedAt: Date
    public let practice: Bool

    public init(
        request: PackingAdviceRequest, response: PackingGuidanceResponse, on board: MoveBoard, generatedAt: Date
    ) throws {
        try request.validate(against: board)
        guard PackingReview.valid(response) else { throw PackingPlanError.invalid }
        self.request = request
        actions = response.output.actions
        self.generatedAt = generatedAt
        practice = response.attempts.last?.adapter == "fake"
    }
}
