import HomerContracts
import HomerDomain
import SwiftUI

/// An alternate input for a collection in progress. No store or
/// camera is reachable from this form. Confirmation is in the parent.
struct CartonNumberSheet: View {
    let index: BoxHandoffIndex
    let point: BoxCustodyPoint
    let who: BoxCustodyRecordedWho
    @Binding var list: BoxHandoffs?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var number = ""
    @State private var matched: BoxHandoffIndex.Row?
    @State private var receipt: String?
    @State private var warning: String?
    @FocusState private var typing: Bool

    private var lookup: CartonNumberMatch { CartonNumberMatch(number, in: index) }

    var body: some View {
        let result = lookup
        NavigationStack {
            List {
                Section {
                    Text(point.displayName + " · " + (who == .crew ? "Crew" : "Me")).font(.headline)
                    Text("Use the number after Box or Caja on a Homer label. Check mover stickers separately.")
                        .font(.subheadline)
                    TextField("Box number", text: $number)
                        .accessibilityIdentifier("handoff.number")
                        .keyboard(.numberPad).autocorrectionDisabled()
                        .focused($typing).frame(minHeight: 44)
                    if let prompt = result.prompt { Text(prompt).foregroundStyle(HomerTheme.warning) }
                    if let receipt { Label(receipt, systemImage: "list.bullet") }
                    if let warning {
                        Label(warning, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning)
                    }
                } footer: {
                    Text("In review · \(list?.rows.count ?? 0). Nothing is recorded until you check the list and save.")
                }
                if let conflict = result.rows.first?.line.collision {
                    Section {
                        Label(conflict.warning, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(HomerTheme.warning)
                        Text("The record order only helps tell these entries apart on the screen.")
                    }
                }
                ForEach(result.rows) { row in
                    Section {
                        choice(row, in: result)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .homerScreen()
            .navigationTitle("Printed numbers").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("handoff.numbers.done")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Hide keyboard") { typing = false }
                }
            }
            .onChange(of: result) {
                matched = nil
                warning = nil
                if !number.isEmpty { receipt = nil }
            }
            .onChange(of: phase) { _, next in
                if next != .active { matched = nil }
                if next == .background {
                    number = ""
                    receipt = nil
                    warning = nil
                }
            }
        }
    }

    @ViewBuilder private func choice(_ row: BoxHandoffIndex.Row, in result: CartonNumberMatch) -> some View {
        let position = row.line.collision?.position ?? 1
        VStack(alignment: .leading, spacing: 6) {
            Text(row.name).font(.headline)
            Text(row.room)
            if let note = row.note { Text("Description · " + note) }
            if row.fragile { Label("Fragile", systemImage: "wineglass") }
        }.accessibilityElement(children: .combine)
        if list?.contains(row.id) == true {
            Label("Already in review", systemImage: "list.bullet")
        } else if let problem = row.problem(at: point) {
            Text(problem.localizedDescription).foregroundStyle(HomerTheme.secondaryInk)
        } else if !result.distinguishable(row) {
            Text("Two records have the same room and description. Use the QR or compare photos in the box manifest.")
                .foregroundStyle(HomerTheme.warning)
        } else {
            if row.repeatedNumber {
                Toggle("I matched this physical carton", isOn: Binding(
                    get: { matched == row }, set: { matched = $0 ? row : nil }
                ))
                .accessibilityLabel("I matched " + row.name + " · " + (row.note ?? row.room))
                .accessibilityIdentifier("handoff.match.\(position)")
            }
            Button("Add \(row.name) to review") { append(row, from: result) }
                .buttonStyle(.borderless).frame(minHeight: 44)
                .disabled(row.repeatedNumber && matched != row)
                .accessibilityIdentifier("handoff.add.\(position)")
        }
    }

    private func append(_ row: BoxHandoffIndex.Row, from search: CartonNumberMatch) {
        guard phase == .active else { return }
        do {
            guard search == lookup else { throw BoxHandoffError.stale }
            var draft = try list ?? BoxHandoffs(in: index, point: point, who: who)
            guard draft.point == point, draft.who == who else { throw BoxHandoffError.stale }
            guard try draft.byNumber(row, from: search, matched: matched == row, in: index) != nil else { return }
            list = draft
            let message = row.name + " added for review."
            matched = nil
            receipt = message
            warning = nil
            number = ""
            AccessibilityNotification.Announcement(message).post()
        } catch {
            matched = nil
            warning = MoveWorkspace.message(error)
        }
    }
}
