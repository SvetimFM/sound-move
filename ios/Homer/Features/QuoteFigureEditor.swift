import HomerDomain
import SwiftUI

/// Same editor for a cited figure, a held suggestion, a manual addition
/// and a correction on a phone with no proposal.
struct QuoteFigureEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    @State private var form: QuoteFigureEntry
    @State private var editing: Bool
    @State private var problem: String?
    @State private var confirmingRemoval = false
    @FocusState private var active: Field?
    @AccessibilityFocusState private var focusError: Bool

    private enum Field: Hashable { case description, amount }
    private let save: (QuoteEdit) throws -> Void
    private var row: QuoteFigure { form.row }

    init(row: QuoteFigure, save: @escaping (QuoteEdit) throws -> Void) {
        _form = State(initialValue: QuoteFigureEntry(row))
        _editing = State(initialValue: !row.usable && !row.canConfirm)
        self.save = save
    }

    var body: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
            Divider()
            Text(row.title).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
            if let value = row.presentedValue {
                Text(value).font(.title3.weight(.medium)).monospacedDigit()
                Text(row.caption).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            } else if row.state == .removed {
                Label(row.caption, systemImage: "minus.circle")
            }
            if let original = row.original, original != row.presentedValue {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Earlier reading · check against the page").font(.caption.weight(.semibold))
                    Text(verbatim: original)
                }
                .foregroundStyle(HomerTheme.secondaryInk)
                .accessibilityElement(children: .combine)
            }
            if let reason = row.reason {
                Label(reason, systemImage: "exclamationmark.circle")
                    .font(.subheadline.weight(.medium)).foregroundStyle(HomerTheme.warning)
            }
            if !row.competing.isEmpty {
                Text("Household entries").font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(row.competing, id: \.self) { value in
                    Text(verbatim: value).monospacedDigit()
                }
                Text("Check the document and enter the value that applies, or leave it out.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
            Text(row.guide).font(.subheadline)
            if editing {
                fields
                preview
            }
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .font(.subheadline).foregroundStyle(HomerTheme.danger)
                    .accessibilityFocused($focusError)
            }
            actions
        }
        .fixedSize(horizontal: false, vertical: true)
        .homerContent()
        .onChange(of: form) { problem = nil }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Hide keyboard") { active = nil }
            }
        }
    }

    @ViewBuilder private var fields: some View {
        if row.isCharge {
            Text("Description").font(.subheadline.weight(.medium))
            TextField("As written on the quote", text: $form.description, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .focused($active, equals: .description)
                .accessibilityLabel("Line description")
                .accessibilityIdentifier("quote.entry.description")
            let layout =
                size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
            layout {
                ForEach(QuoteFigureEntry.Kind.allCases, id: \.self) { kind in
                    Button {
                        form.kind = kind
                    } label: {
                        Label(kind.rawValue, systemImage: form.kind == kind ? "checkmark.circle.fill" : "circle")
                            .font(.body.weight(form.kind == kind ? .semibold : .regular))
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                            .padding(.horizontal, 10)
                            .background(
                                form.kind == kind ? HomerTheme.accentSurface : HomerTheme.surface,
                                in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(form.kind == kind ? .isSelected : [])
                    .accessibilityHint(kind == .credit ? "Subtracts this amount." : "Adds this amount.")
                    .accessibilityIdentifier("quote.entry.\(kind.rawValue.lowercased())")
                }
            }
        }
        Text(form.inputLabel).font(.subheadline.weight(.medium))
        TextField(row.isMoney ? "Amount" : "Number", text: $form.amount)
            .textFieldStyle(.roundedBorder)
            .keyboard(.numbersAndPunctuation)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($active, equals: .amount)
            .submitLabel(.done)
            .onSubmit { active = nil }
            .accessibilityLabel(form.inputLabel)
            .accessibilityIdentifier("quote.entry.amount")
    }

    @ViewBuilder private var preview: some View {
        switch form.result {
        case .ready(let value):
            VStack(alignment: .leading, spacing: 5) {
                Text("Your entry").font(.caption.weight(.semibold))
                Text(verbatim: value).font(.headline).monospacedDigit()
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("quote.entry.preview")
        case .unchanged: Text("Your entry already matches.").font(.footnote)
        case .issue(let issue):
            if problem == nil {
                Text(form.amount.isEmpty ? row.entryHint : issue).font(.footnote)
                    .foregroundStyle(form.amount.isEmpty ? HomerTheme.secondaryInk : HomerTheme.warning)
            }
        }
    }

    @ViewBuilder private var actions: some View {
        if editing {
            Button("Save entry") {
                switch form.result {
                case .ready(let value): record(value)
                case .issue(let issue): show(issue)
                case .unchanged: dismiss()
                }
            }
            .buttonStyle(HomerPrimaryButtonStyle())
            .disabled(form.result == .unchanged)
            .accessibilityIdentifier("quote.entry.save")
            if row.usable || row.canConfirm {
                Button("Cancel changes") {
                    active = nil
                    form = QuoteFigureEntry(row)
                    problem = nil
                    editing = false
                }
                .frame(maxWidth: .infinity, minHeight: 44)
            }
        } else {
            if row.canConfirm {
                Button("I checked this figure against the original") { record(row.displayValue) }
                    .buttonStyle(HomerPrimaryButtonStyle())
            }
            Button("Edit entry") { editing = true }
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityIdentifier("quote.entry.edit")
        }
        if row.mayRemove {
            Button("Leave out of calculations", role: .destructive) {
                active = nil
                confirmingRemoval = true
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .accessibilityIdentifier("quote.entry.remove")
            .confirmationDialog("Leave out this entry?", isPresented: $confirmingRemoval, titleVisibility: .visible) {
                Button("Leave out", role: .destructive) { record(nil) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(
                    "The original stays available. You can enter a value again later. This won’t change any saved agreement."
                )
            }
        }
    }

    private func show(_ error: String) {
        active = nil
        problem = error
        focusError = true
    }

    private func record(_ value: String?) {
        do {
            try save(.figure(path: row.id, value: value))
            dismiss()
        } catch let issue as MoveInputError {
            show(issue.localizedDescription)
        } catch {
            show("Couldn’t save this entry. Check the document and try again.")
        }
    }
}
