import HomerContracts
import HomerDomain
import SwiftUI

struct EditCandidateSheet: View {
    @Environment(\.dismiss) private var dismiss
    let candidate: InventoryProposal.Candidate
    let temporary: Bool
    let onSave: (String, ItemCategory, Int, String?) throws -> Void
    @State private var label: String
    @State private var category: ItemCategory
    @State private var count: String
    @State private var notes: String
    @State private var problem: String?
    @FocusState private var keyboard: Bool
    init(
        candidate: InventoryProposal.Candidate, temporary: Bool = false,
        onSave: @escaping (String, ItemCategory, Int, String?) throws -> Void
    ) {
        self.candidate = candidate
        self.temporary = temporary
        self.onSave = onSave
        _label = State(initialValue: candidate.label)
        _category = State(initialValue: candidate.category)
        _count = State(initialValue: String(candidate.quantity))
        _notes = State(initialValue: candidate.disassemblyNotes ?? "")
    }
    private var quantity: Int? {
        guard !count.isEmpty, count.count <= 3, count.utf8.allSatisfy({ (48...57).contains($0) }),
            let value = Int(count), (1...500).contains(value)
        else { return nil }
        return value
    }
    private var name: String { label.trimmingCharacters(in: .whitespacesAndNewlines) }
    var body: some View {
        NavigationStack {
            Form {
                if temporary {
                    Text("Apply changes to this review. You’ll choose what to add afterward.")
                } else if candidate.origin == .measured && candidate.status == .pending {
                    Text("Updates to this measurement carry across its reviews.")
                } else if candidate.status == .confirmed {
                    Text("Saving updates the item in your household record.")
                }
                Section("Name") {
                    TextField("Item name", text: $label, axis: .vertical)
                        .focused($keyboard).accessibilityIdentifier("candidate.name")
                    if name.utf16.count > 200 { Text("Shorten this name.").foregroundStyle(HomerTheme.warning) }
                }
                Section("Quantity") {
                    TextField("1 to 500", text: $count)
                        .keyboard(.numberPad).focused($keyboard)
                        .accessibilityLabel("Pieces").accessibilityIdentifier("candidate.count")
                    if let value = quantity {
                        Stepper(
                            "\(value) \(value == 1 ? "piece" : "pieces")",
                            value: Binding(get: { value }, set: { count = String($0) }), in: 1...500)
                        if value != (candidate.originalRangeCount ?? candidate.quantity) {
                            Text("A new count needs new size ranges. Check the whole line in Rooms after saving.")
                        }
                    } else {
                        Text("Enter a whole number from 1 to 500.").foregroundStyle(HomerTheme.warning)
                    }
                }
                Section {
                    Picker("Category", selection: $category) {
                        ForEach(ItemCategory.allKnown, id: \.self) { category in
                            Label(category.displayName, systemImage: category.displayIcon).tag(category)
                        }
                    }.pickerStyle(.navigationLink)
                }
                Section {
                    TextField("None", text: $notes, axis: .vertical).focused($keyboard)
                        .accessibilityLabel("Disassembly notes")
                    if notes.utf16.count > 500 { Text("Shorten these notes.").foregroundStyle(HomerTheme.warning) }
                } header: {
                    Text("Disassembly notes")
                } footer: {
                    Text("Leave out contact details, keys and access codes.")
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Edit item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(temporary ? "Apply" : "Save") { save() }
                        .barButton(off: name.isEmpty || name.utf16.count > 200 || notes.utf16.count > 500 || quantity == nil)
                        .accessibilityIdentifier("candidate.apply")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { keyboard = false }
                }
            }
            .alert("Check this item", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } }))
            {
                Button("OK") { problem = nil }
            } message: {
                Text(verbatim: problem ?? "")
            }
        }
    }
    private func save() {
        guard let quantity else { return }
        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try onSave(name, category, quantity, trimmed.isEmpty ? nil : trimmed)
            dismiss()
        } catch {
            problem = (error as? GuidedIssue ?? .details).localizedDescription
        }
    }
}
