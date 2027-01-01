import HomerContracts
import HomerDomain
import SwiftUI

struct HomeDetailsSheet: View {
    let work: MoveWorkspace
    @State var draft: HomeCardEdit

    var body: some View {
        let history = draft.snapshot.history
        MoveEditor(title: "Home details",
                   enabled: !history.conflict || (draft.basedOn != nil && draft.reviewedConflicts),
                   save: { try work.saveHome(.edit(draft)) }) {
            if history.conflict {
                Section {
                    Text("Review each version. Start from one, then make any changes below. Earlier versions will remain in the item history.")
                    ForEach(Array(history.versions.enumerated()), id: \.element.id) { index, row in
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Version \(index + 1)").font(.headline)
                            HomeCardDisplay(row: row, showTime: true)
                            if draft.basedOn == row.id {
                                Label("Starting version", systemImage: "checkmark")
                            } else {
                                Button("Start with version \(index + 1)") { draft.useVersion(row.id) }
                                    .frame(minHeight: 44).buttonStyle(.borderless)
                            }
                        }.padding(.vertical, 8)
                    }
                } header: { Text("Different edits") }
            }
            if !history.conflict || draft.basedOn != nil {
                CardFieldsView(label: draft.snapshot.item.label, fields: $draft.fields, quantity: draft.snapshot.item.quantity)
                if history.conflict {
                    Section {
                        Toggle("I compared the edits and want to keep these details", isOn: $draft.reviewedConflicts)
                    }
                }
            }
        }
    }
}

struct HomeAdditionSheet: View {
    let work: MoveWorkspace
    @State var draft: HomeAcquisition

    var body: some View {
        let matches = draft.matches(work.board)
        MoveEditor(title: "Add to this home", button: "Add",
                   enabled: draft.confirmed && draft.line.label.trimmedValue != nil && (matches.isEmpty || draft.keepSeparate),
                   save: { try work.saveHome(.acquire(draft)) }) {
            Section {
                TextField("Item name", text: $draft.line.label)
                    .accessibilityIdentifier("home.name")
                    .onChange(of: draft.line.label) { draft.keepSeparate = false; draft.confirmed = false }
                Stepper("Quantity · \(draft.line.quantity)", value: $draft.line.quantity, in: 1...500)
                Picker("Size of each piece", selection: $draft.line.size) {
                    ForEach(PackedSize.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Toggle("Fragile", isOn: $draft.line.fragile)
                let v = draft.line.volume, w = draft.line.weight
                Text("\(ShipmentReading.number(v.lowCuFt))–\(ShipmentReading.number(v.highCuFt)) ft³ · \(ShipmentReading.number(w.lowLb))–\(ShipmentReading.number(w.highLb)) lb")
                    .font(.subheadline)
            } header: {
                Text("New possession")
            } footer: {
                Text("A rough range for the next move uses the size you chose times the count, with 30% confidence. You can replace it with measurements later.")
            }
            if !matches.isEmpty {
                Section("Already at home") {
                    ForEach(matches) { item in
                        Text("\(item.quantity) × \(item.label) · \(work.board.homeSnapshot(item.id)?.room ?? "Unassigned")")
                    }
                    Toggle("This is a separate possession", isOn: $draft.keepSeparate)
                }
            }
            CardFieldsView(label: "Optional home details", fields: $draft.fields, quantity: draft.line.quantity)
            Section {
                Toggle("I checked the item and size", isOn: $draft.confirmed)
                    .accessibilityIdentifier("home.addReviewed")
            } footer: {
                Text("This adds a possession to the current home. Your earlier move, boxes, costs and delivery records stay the same.")
            }
        }
    }
}

private struct CardFieldsView: View {
    let label: String
    @Binding var fields: HomeCardFields
    let quantity: Int
    @State private var showSerial = false

    var body: some View {
        Section {
            TextField("Room here", text: $fields.room)
                .accessibilityIdentifier("home.room")
            TextField("Manufacturer", text: $fields.manufacturer)
            TextField("Model", text: $fields.model).autocorrectionDisabled()
                .accessibilityIdentifier("home.model")
            if showSerial { TextField("Serial number", text: $fields.serial).autocorrectionDisabled() }
            else { SecureField("Serial number", text: $fields.serial).textContentType(nil) }
            Button(showSerial ? "Hide serial number" : "Show serial number") { showSerial.toggle() }
                .buttonStyle(.borderless).frame(minHeight: 44)
        } header: { Text(label) } footer: {
            if quantity > 1 { Text("These details and the purchase price cover all \(quantity) pieces together.") }
        }
        Section {
            OptionalDay(label: "Purchase date", day: $fields.purchased)
            TextField("Purchase price in USD", text: $fields.price).keyboard(.decimalPad)
            TextField("Receipt reference or location", text: $fields.receipt)
            OptionalDay(label: "Warranty ends", day: $fields.warranty)
        } header: { Text("Purchase and warranty") }
        Section {
            OptionalDay(label: "Next service", day: $fields.care)
                .onChange(of: fields.care) { if fields.care == nil { fields.intervalMonths = nil } }
            if fields.care != nil { CareIntervalControl(months: $fields.intervalMonths) }
            TextField("Maintenance note", text: $fields.note, axis: .vertical)
        } header: {
            Text("Home care")
        } footer: {
            Text("Save dates you confirmed against your paperwork. A repeat interval suggests another date when you record completed work. Turn off the date to stop reminders.")
        }
        Section {
            Text("Your household record can sync with iCloud. Edits keep earlier versions. Leave out passwords, access codes and account or card numbers.")
                .font(.footnote)
        }
    }
}

struct CareIntervalControl: View {
    @Binding var months: Int?

    var body: some View {
        Toggle("Repeat after service", isOn: Binding(
            get: { months != nil }, set: { months = $0 ? 1 : nil }
        ))
        if let count = months {
            Stepper(count == 1 ? "Every month" : "Every \(count) months", value: Binding(
                get: { months ?? 1 }, set: { months = $0 }
            ), in: 1...120)
            Menu("Choose a common interval") {
                ForEach([1, 3, 6, 12, 24, 36, 60], id: \.self) { n in
                    Button(n == 1 ? "Monthly" : "Every \(n) months") { months = n }
                }
            }.frame(minHeight: 44)
        }
    }
}
