import HomerContracts
import HomerDomain
import SwiftUI

struct InventoryCorrectionView: View {
    let work: MoveWorkspace
    @Environment(\.dismiss) private var dismiss
    @State private var draft: InventoryCorrection

    init(work: MoveWorkspace, item: ItemProjection) {
        self.work = work
        _draft = .init(initialValue: InventoryCorrection(item))
    }

    var body: some View {
        MoveEditor(title: "Review item", enabled: draft.label.trimmedValue != nil, save: {
            try work.refresh()
            let events = try draft.review(in: work.board, context: work.app.context())
            if !events.isEmpty {
                try work.record(.item) {
                    try work.app.store.updateItem(draft.original, with: events)
                }
                work.app.recomputeQuoteAnalyses(homeId: draft.original.homeId)
            }
        }) {
            Section {
                TextField("Name", text: $draft.label).writingToolsBehavior(.disabled).privacySensitive()
                    .accessibilityIdentifier("packing.name")
                Picker("Category", selection: $draft.category) {
                    ForEach(ItemCategory.allKnown, id: \.self) { Text($0.displayName).tag($0) }
                }
                Stepper("Quantity · \(draft.quantity)", value: $draft.quantity, in: 1...500)
                Toggle("Approximate count", isOn: $draft.approximate)
                Toggle("Fragile", isOn: $draft.fragile)
                Toggle("Valuable", isOn: $draft.highValue)
            } footer: {
                Text("The valuable flag helps you check exclusions. It stays off box labels and crew sheets.")
            }
            Section {
                TextField("Disassembly note", text: $draft.notes, axis: .vertical)
                    .lineLimit(2...6).privacySensitive().writingToolsBehavior(.disabled)
                    .accessibilityIdentifier("packing.note")
                if !draft.notes.isEmpty {
                    Button("Clear note") { draft.notes = "" }.accessibilityIdentifier("packing.clearNote")
                }
                let matches = PackingReason.check(draft.label, notes: draft.notes)
                if !matches.isEmpty { PackingReminders(reasons: matches, detail: true) }
            } header: {
                Text("Household notes")
            } footer: {
                Text("Use up to 200 characters for edits. Leave out private details and access codes. Changes stay in household history and may sync. Review what you share with the crew.")
            }
            Section("Size of all \(draft.quantity) together") {
                Picker("How to size this line", selection: $draft.basis) {
                    ForEach(InventoryCorrection.Basis.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                if draft.basis == .estimate {
                    Picker("Each piece", selection: $draft.size) {
                        ForEach(PackedSize.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Text("Rough size per piece times the count · 30% confidence")
                } else if draft.basis == .totals {
                    Text("Enter low and high estimates for the entire group. For a known measurement, enter it twice. Use a decimal point.")
                    sizeRow("Volume in ft³", low: $draft.smallVolume, high: $draft.largeVolume)
                    sizeRow("Weight in lb", low: $draft.lowWeight, high: $draft.highWeight)
                } else if draft.original.rangeQuantity != draft.quantity || draft.original.needsSizing {
                    Label("You can correct the name or note now. Choose an estimate per piece or enter new totals to update this size.", systemImage: "ruler")
                        .foregroundStyle(HomerTheme.warning)
                }
                if let p = try? draft.packing() {
                    let space = InventoryPrecision.recorded(p.volume, count: draft.quantity)
                    let pounds = InventoryPrecision.recorded(p.weight, count: draft.quantity)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(InventoryPrecision.range(space.lowCuFt, space.highCuFt)) ft³")
                        Text(verbatim: InventoryEstimate.volumeNote(p.volume)).font(.footnote)
                            .foregroundStyle(HomerTheme.secondaryInk)
                    }.accessibilityElement(children: .combine)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(InventoryPrecision.range(pounds.lowLb, pounds.highLb)) lb")
                        Text(verbatim: InventoryEstimate.weightNote(p.weight)).font(.footnote)
                            .foregroundStyle(HomerTheme.secondaryInk)
                    }.accessibilityElement(children: .combine)
                }
            }
            Section {
                sizeRow("Longest side in inches", low: $draft.shortEnd, high: $draft.longEnd)
            } header: {
                Text("One piece (optional)")
            } footer: {
                Text("Use the longest piece after disassembly. Check the other dimensions and door openings before booking.")
            }
            Section {
                NavigationLink {
                    ItemRemovalView(work: work, expected: draft.original) { dismiss() }
                } label: {
                    Label("Review permanent removal", systemImage: "trash").foregroundStyle(HomerTheme.danger)
                }
            } footer: {
                Text(work.board.isAfterMove(draft.original)
                     ? "Edits keep a history. Removing this possession also erases its home details and services."
                     : "Edits keep a history. To leave something behind and keep its records, change its status in \(MoveDestination.rooms.label). Removal uses the last saved details.")
            }
        }
    }

    private func sizeRow(_ title: String, low: Binding<String>, high: Binding<String>) -> some View {
        VStack(alignment: .leading) {
            Text(title).font(.subheadline)
            HStack {
                TextField("Low", text: low).accessibilityLabel("Low \(title)")
                Text("to")
                TextField("High", text: high).accessibilityLabel("High \(title)")
            }.textFieldStyle(.roundedBorder).keyboard(.decimalPad)
        }
    }
}
