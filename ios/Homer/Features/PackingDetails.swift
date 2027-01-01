import HomerContracts
import HomerDomain
import SwiftUI

extension PlanPackingInputWhoPacks {
    var packingTitle: String {
        switch self {
        case .household: "Our household"
        case .mover: "The movers"
        case .mixed: "We’re splitting the work"
        case .unrecognized: "Choose who packs"
        }
    }
}

struct PackingEstimate: View {
    let label: String
    let confidence: Double?
    let method: String?
    let basis: InventoryEstimate.PackingBasis
    var body: some View {
        let source = InventoryEstimate.packingNote(basis, method: method, confidence: confidence)
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
            Text(verbatim: source).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }.fixedSize(horizontal: false, vertical: true).accessibilityElement(children: .combine)
    }
    static func range(_ low: Double, _ high: Double, _ unit: String) -> String {
        InventoryPrecision.range(low, high) + " " + unit
    }
}

struct PackingAnswerInfo: View {
    let practice: Bool
    let generatedAt: Date
    let role: PlanPackingInputWhoPacks
    let pickup: DateWindow?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(
                practice ? "Practice suggestion" : "AI suggestion", systemImage: practice ? "play.rectangle" : "network"
            )
            .font(.headline)
            Text("\(role.packingTitle) · \(generatedAt.formatted(date:.abbreviated,time:.shortened))")
            if let pickup { Text("Pickup shared for this request · \(pickup.dates(showYear:true))") }
            Text(
                practice
                    ? "A scripted example on this device. No live service was contacted."
                    : "Check these estimates and instructions against the item and its manufacturer’s guide."
            )
            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }.fixedSize(horizontal: false, vertical: true).accessibilityElement(children: .combine)
            .accessibilityIdentifier("packing.result")
    }
}

struct PackingLineDetails: View {
    let line: PackingLine
    let choose: @MainActor @Sendable (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if line.label != line.item.label {
                Text("On this device · \(line.item.label)").font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            }
            Text("Label to share · \(line.label)").font(.headline).accessibilityIdentifier("packing.line.label")
            if line.name == .general || line.name == .included {
                Toggle(
                    "Include my full item name for this request",
                    isOn: Binding(get: { line.name == .included }, set: { choose($0) })
                )
                .accessibilityIdentifier("packing.line.name.\(line.id)")
                .accessibilityHint("Applies only to \(line.item.label). Check for personal information first.")
            } else if line.name == .withheld {
                Label(
                    "The original name may contain private or unsupported text. Only the general label is available.",
                    systemImage: "lock"
                )
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
            let item = line.item
            Text(
                "\(item.quantityIsEstimate ? "About " : "")\(item.quantity) × \(item.category.displayName) · \(item.fragile ? "Marked fragile" : "No fragile mark")"
            )
            if let weight = line.weight {
                PackingEstimate(
                    label: "Group weight · " + PackingEstimate.range(weight.lowLb, weight.highLb, "lb"),
                    confidence: weight.confidence, method: weight.method, basis: .inventory)
            }
            if let volume = line.volume {
                PackingEstimate(
                    label: "Group volume · " + PackingEstimate.range(volume.lowCuFt, volume.highCuFt, "ft³"),
                    confidence: volume.confidence, method: volume.method, basis: .inventory)
            }
            if let length = line.length {
                PackingEstimate(
                    label: "Length · " + PackingEstimate.range(length.lowIn, length.highIn, "in"),
                    confidence: length.confidence, method: length.method, basis: .inventory)
            }
            let absent = [
                line.weight == nil ? "weight" : nil, line.volume == nil ? "volume" : nil,
                line.length == nil ? "length" : nil,
            ].compactMap { $0 }
            if !absent.isEmpty {
                Text("Left out · \(absent.formatted(.list(type:.and)))").font(.footnote).foregroundStyle(
                    HomerTheme.secondaryInk)
            }
        }.font(.subheadline).fixedSize(horizontal: false, vertical: true).padding(.vertical, 4)
    }
}

/// Deliberation only. No default answer, outbound message, record of
/// agreement or implicit edit to the household’s packing plan.
struct PackingQuestion: View {
    let question: String
    let options: [String]
    @State private var answer: Int?
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(question, systemImage: "questionmark.circle").font(.headline)
                .fixedSize(horizontal: false, vertical: true)
            Text("Think it over here. Your choice stays on this screen and makes no changes.")
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                Button {
                    answer = answer == index ? nil : index
                } label: {
                    Label(option, systemImage: answer == index ? "checkmark.circle.fill" : "circle")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }.buttonStyle(.borderless)
                    .accessibilityAddTraits(answer == index ? .isSelected : [])
                    .accessibilityHint(answer == index ? "Tap again to clear." : "Select for this review.")
            }
        }
    }
}
