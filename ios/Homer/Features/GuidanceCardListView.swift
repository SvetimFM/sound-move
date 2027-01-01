import HomerContracts
import SwiftUI

/// A validated suggestion can help the resident decide. Answers live
/// only in this view and never become service requests or move events.
struct GuidanceCardListView: View {
    let actions: [GuidanceCard]

    var body: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
            ForEach(Array(actions.enumerated()), id: \.offset) { _, action in
                cardView(for: action)
            }
        }
    }

    @ViewBuilder
    private func cardView(for action: GuidanceCard) -> some View {
        switch action {
        case .guidanceTechniqueAction(let technique):
            techniqueCard(technique)
        case .guidanceMaterialsAction(let materials):
            materialsCard(materials)
        case .guidanceTimeEstimateAction(let timeEstimate):
            timeEstimateCard(timeEstimate)
        case .guidanceWarningAction(let warning):
            warningCard(warning)
        case .guidanceAskUserAction(let askUser):
            askUserCard(askUser)
        case .guidanceNoteAction(let note):
            noteCard(note)
        case .unrecognized:
            // Response validation rejects unknown cards before display.
            EmptyView()
        }
    }

    private func techniqueCard(_ technique: GuidanceTechniqueAction) -> some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            Label("How to pack it", systemImage: "list.number")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(HomerTheme.ink)
            ForEach(Array(technique.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(index + 1).")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(HomerTheme.secondaryInk)
                    Text(step)
                        .font(.subheadline)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .homerSurface()
    }

    private func materialsCard(_ materials: GuidanceMaterialsAction) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(materials.name, systemImage: "shippingbox")
                .font(.subheadline.weight(.semibold))
            PackingEstimate(
                label: quantityRangeText(materials.quantity), confidence: materials.quantity.confidence,
                method: materials.quantity.method, basis: .supplies)
            Text(materials.reason)
                .font(.caption)
                .foregroundStyle(HomerTheme.secondaryInk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .homerSurface()
    }

    private func timeEstimateCard(_ timeEstimate: GuidanceTimeEstimateAction) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(timeEstimate.label, systemImage: "clock")
                .font(.subheadline.weight(.semibold))
            let range = timeEstimate.minutes
            PackingEstimate(
                label: PackingEstimate.range(range.lowMin, range.highMin, "min"), confidence: range.confidence,
                method: range.method, basis: .time)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .homerSurface()
    }

    private func warningCard(_ warning: GuidanceWarningAction) -> some View {
        Label(warning.text, systemImage: "exclamationmark.triangle.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(HomerTheme.warning)
            .frame(maxWidth: .infinity, alignment: .leading)
            .homerSurface()
    }

    private func askUserCard(_ askUser: GuidanceAskUserAction) -> some View {
        PackingQuestion(question: askUser.question, options: askUser.options)
            .frame(maxWidth: .infinity, alignment: .leading)
            .homerSurface()
    }

    private func noteCard(_ note: GuidanceNoteAction) -> some View {
        Text(note.text)
            .font(.footnote)
            .foregroundStyle(HomerTheme.secondaryInk)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, HomerTheme.Space.inset)
    }

    private func quantityRangeText(_ range: QuantityRange) -> String {
        range.lowCount == range.highCount ? "\(range.lowCount)" : "\(range.lowCount)\u{2013}\(range.highCount)"
    }

}
