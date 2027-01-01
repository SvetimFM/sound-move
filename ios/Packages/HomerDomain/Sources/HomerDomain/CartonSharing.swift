import Foundation
import HomerContracts

public struct CartonPrompt: Identifiable, Hashable, Sendable {
    public let id = UUID()
    public let text: String
    public let options: [String]
    init(_ text: String, options: [String] = []) {
        self.text = text
        self.options = options
    }
}

public struct CartonCheck: Hashable, Sendable {
    public let runID: UUID
    public let attempts: [GatewayAttempt]
    let final: GatewayAttempt
    init?(runID: UUID, attempts: [GatewayAttempt]) {
        guard let last = attempts.last, ServiceAttempts.valid(attempts, task: "box_contents_step") else { return nil }
        final = last
        self.runID = runID
        self.attempts = attempts
    }
}

/// The editable checklist always contains the whole local plan.
/// Recognition can use only the lines shown in this separate preview.
public struct CartonSharing: Hashable, Sendable {
    public let entries: [BoxPlannedItem]
    let ids: [UUID]
    public let hiddenCount: Int
    public var canInclude: Bool { (1...80).contains(entries.count) }

    init(_ items: [ItemProjection]) {
        var shared: [BoxPlannedItem] = []
        var selected: [UUID] = []
        for item in items {
            let label = item.label.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let weight = item.currentWeight, item.packingReasons.isEmpty,
                label.unicodeScalars.count <= 200, WalkthroughPrivacy.instruction(label),
                !BoxPackingSession.identity(label).isEmpty, weight.lowLb <= weight.highLb
            else { continue }
            let line = BoxPlannedItem(
                ref: shared.count + 1, label: label, quantity: item.quantity, fragile: item.fragile,
                weight: .init(
                    lowLb: weight.lowLb, highLb: weight.highLb, confidence: weight.confidence, method: "inventory"))
            // Never offer an invalid subset by clipping the plan to 80
            // lines. Keep the count visible and leave all lines local.
            if shared.count < 80, (try? line.validate()) == nil { continue }
            shared.append(line)
            selected.append(item.id)
        }
        entries = shared
        ids = selected
        hiddenCount = items.count - selected.count
    }
}
