import Foundation
import HomerContracts

extension BoxPackingSession {
    /// A later view without a status never silently updates the time
    /// of an earlier estimate.
    public var viewEstimate: String? {
        guard let status, let statusStep else { return nil }
        var lines = ["View \(statusStep+1) · \(status.fullness.descriptionForReview)"]
        if let estimate = status.estimatedWeight, InventoryEstimate.usable(estimate) {
            let note = InventoryEstimate.packingNote(.photo, method: estimate.method, confidence: estimate.confidence)
            lines.append("\(InventoryPrecision.range(estimate.lowLb, estimate.highLb)) lb · \(note)")
        } else {
            lines.append("Weight unknown")
        }
        return lines.joined(separator: "\n")
    }

    public func note(for line: BoxFinding) -> String {
        let source = "View \(line.step+1) · \(line.observation.confidence.formatted(.percent)) confidence"
        guard let total = line.plannedQuantity else { return source }
        if line.countDiffers {
            return "\(source). The plan lists \(total). Check the whole group or use a description instead."
        }
        if line.nameDiffers { return "\(source). The name differs from the plan." }
        return source
    }

    public func selectionIssue(_ choice: BoxReviewSelection) -> String? {
        if selectedTwice(choice) { return BoxReviewError.both.errorDescription }
        let text = label(choice)
        if text.isEmpty { return BoxReviewError.noContents.errorDescription }
        do { try BoxCommands.checkSummary(text) } catch let issue as BoxReviewError {
            return issue.errorDescription
        } catch { return "Keep access codes off the box label." }
        if choice.itemIDs.count > 500 { return "Choose at most 500 inventory lines for this box." }
        return nil
    }

    public func removedPlan(_ choice: BoxReviewSelection) -> [ItemProjection] {
        planned.filter { !choice.itemIDs.contains($0.id) }
    }
}
