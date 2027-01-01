import Foundation
import HomerContracts

extension GuidedInventory.Line {
    public var title: String {
        let count = (candidate.quantityIsEstimate ? "About " : "") + String(candidate.quantity)
        return "\(candidate.label) · \(count)"
    }
    public var source: String {
        if candidate.origin == .measured { return "RoomPlan dimensions · estimated weight" }
        if candidate.basis == .inferred { return "Homer’s estimate" }
        if candidate.evidenceMissing { return "Check by hand" }
        return photoSaved ? "Seen in a saved photo" : "Seen in a temporary photo"
    }

    public var matchNames: [String] {
        existing.map { item in
            "\(item.label) · \(item.quantityIsEstimate ? "about " : "")\(item.quantity) already on your list"
        }
    }
}

extension InventoryProposal.Candidate {
    /// Estimates belong to the group. Never display old sizing after a
    /// changed count or round a narrow interval down to a single integer.
    public var groupEstimates: [String] {
        guard !sizingChanged else { return ["Size unknown for this count"] }
        func range(_ low: Double, _ high: Double, unit: String, note: String) -> String {
            "\(InventoryPrecision.range(low, high)) \(unit) · \(note)"
        }
        let space = reviewedVolume
        let pounds = reviewedWeight
        return [
            InventoryEstimate.usable(space)
                ? range(space.lowCuFt, space.highCuFt, unit: "ft³", note: InventoryEstimate.volumeNote(space))
                : "Volume unknown",
            InventoryEstimate.usable(pounds)
                ? range(pounds.lowLb, pounds.highLb, unit: "lb", note: InventoryEstimate.weightNote(pounds))
                : "Weight unknown",
        ]
    }
}

extension GuidedInventory.Preview {
    public var itemCount: String {
        "\(lines.count) \(lines.count == 1 ? "line" : "lines")"
    }
    public var saveTitle: String {
        if !newFrames.isEmpty {
            return "Add \(itemCount) and \(newFrames.count) \(newFrames.count == 1 ? "photo" : "photos")"
        }
        if !knownFrames.isEmpty { return "Add \(itemCount) with saved photos" }
        if lines.allSatisfy({ $0.candidate.origin == .measured }) { return "Add \(itemCount)" }
        return "Add \(itemCount) without photos"
    }
    public var remaining: String {
        if unselected == 0 { return "These are the last suggestions." }
        return unselected == 1 ? "One more line will stay in review." : "\(unselected) lines will stay in review."
    }
    public var photoNote: String? {
        if !newFrames.isEmpty {
            return
                "Homer will save each whole photo, including its background. Even an item you skip may be visible. To leave out a photo, go back and review a line on its own."
        }
        if !knownFrames.isEmpty {
            return "These photos are already saved. Homer will link them to the selected items."
        }
        if lines.contains(where: \.photoSaved) {
            return "This choice leaves out the photo link. It keeps the earlier photo in your household."
        }
        return nil
    }
}
