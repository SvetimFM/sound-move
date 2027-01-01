import HomerContracts
import HomerDomain
import SwiftUI

struct HomeWorkSheet: View {
    @Environment(\.dismiss) private var dismiss
    let work: MoveWorkspace
    @State var draft: HomeWork
    @State private var next: Plan = .unchanged
    @State private var day = Date()
    @State private var months: Int?
    @State private var confirming = false
    @State private var problem: String?

    private enum Plan { case unchanged, complete, repeatInterval, custom }

    private var change: CareUpdate {
        switch next {
        case .unchanged: .unchanged
        case .complete: .complete
        case .repeatInterval: .repeatInterval
        case .custom: .newPlan(day: .civil(day), months: months)
        }
    }

    private var chosen: Bool { draft.job == nil || draft.basedOn != nil }

    var body: some View {
        let editing = draft.job != nil
        MoveEditor(title: editing ? "Review work" : "Completed work",
                   button: editing ? "Save" : "Record", enabled: chosen && draft.confirmed, save: {
            var entry = draft
            entry.care = change
            try work.saveHome(.service(entry))
        }) {
            if let job = draft.job, job.versions.count > 1 { compare(job) }
            if chosen {
                ServiceFieldsView(fields: $draft.fields, item: draft.snapshot.item.label)
                if !editing { nextDate }
                Section {
                    Toggle(editing ? "I reviewed this correction" : "I checked the work and dates", isOn: $draft.confirmed)
                        .accessibilityIdentifier("home.workReviewed")
                } footer: {
                    Text(editing ? "This corrects the visit and keeps earlier versions. Edit home details separately to change a planned date."
                         : "The saved entry describes work that took place. Service costs stay separate from moving expenses.")
                }
            }
            if let job = draft.job {
                Section {
                    if job.records.count > job.versions.count {
                        DisclosureGroup("Earlier versions") {
                            ForEach(job.records.reversed().filter { !job.versions.contains($0) }) { row in
                                ServiceDisplay(row: row, showTime: true)
                            }
                        }
                    }
                    Button("Erase this visit", role: .destructive) { confirming = true }
                        .frame(minHeight: 44)
                        .confirmationDialog("Erase every version of this visit?", isPresented: $confirming, titleVisibility: .visible) {
                            Button("Erase visit", role: .destructive) { erase(job) }
                        } message: {
                            Text("Other visits and the next planned date stay. This cannot be undone. Other devices update when sync succeeds.")
                        }
                    if let problem { Text(problem).foregroundStyle(HomerTheme.danger) }
                }
            }
        }
    }

    private func compare(_ job: HomeJob) -> some View {
        Section {
            Text("Compare the versions of this visit. No cost is counted until you choose one and confirm the details.")
            ForEach(Array(job.versions.enumerated()), id: \.element.id) { index, row in
                VStack(alignment: .leading, spacing: 8) {
                    Text("Version \(index + 1)").font(.headline)
                    ServiceDisplay(row: row, showTime: true)
                    if draft.basedOn == row.id {
                        Label("Starting version", systemImage: "checkmark")
                    } else {
                        Button("Use version \(index + 1)") { draft.keep(row.id) }
                            .buttonStyle(.borderless).frame(minHeight: 44)
                    }
                }
            }
        } header: { Text("Same visit, different edits") }
    }

    private var nextDate: some View {
        Section {
            if let reminder = draft.reminder {
                DetailPair(name: draft.snapshot.careChecked ? "Checked reminder" : "Current plan", value: reminder.description)
            }
            Picker("After this visit", selection: $next) {
                Text(draft.reminder == nil ? "No reminder" : "Keep the existing plan").tag(Plan.unchanged)
                if draft.reminder != nil {
                    if let suggested = draft.suggested {
                        Text("Repeat on " + suggested.description).tag(Plan.repeatInterval)
                    }
                    Text("Finish and stop reminding").tag(Plan.complete)
                }
                Text("Pick a different date").tag(Plan.custom)
            }.pickerStyle(.inline)
            if next == .custom {
                DatePicker("Next service", selection: $day, displayedComponents: .date)
                CareIntervalControl(months: $months)
            }
            if next == .repeatInterval, let interval = draft.interval {
                Text("From the day of this visit · \(interval) months").font(.subheadline)
            }
        } header: {
            Text("Next service")
        } footer: {
            Text("A new date replaces the previous item reminder. Choose a separate home reminder for a different job.")
        }
    }

    private func erase(_ job: HomeJob) {
        do {
            try work.saveHome(.eraseService(draft.snapshot, job: job.id))
            dismiss()
        } catch { problem = MoveWorkspace.message(error) }
    }
}

private struct ServiceFieldsView: View {
    @Binding var fields: ServiceFields
    let item: String
    var body: some View {
        Section {
            Picker("Work", selection: $fields.kind) {
                ForEach(MoveHomeServiceRecordedKind.allKnown, id: \.self) { Text($0.label).tag($0) }
            }
            DatePicker("Completed on", selection: Binding(
                get: { fields.performed.noon() }, set: { fields.performed = .civil($0) }
            ), displayedComponents: .date)
            TextField("Business name, if any", text: $fields.provider)
                .accessibilityIdentifier("home.provider")
            TextField("Amount you paid in USD", text: $fields.paid)
                .keyboard(.decimalPad).accessibilityIdentifier("home.paid")
            TextField("Receipt reference or location", text: $fields.receipt)
            TextField("Work completed", text: $fields.note, axis: .vertical)
                .accessibilityIdentifier("home.workNote")
        } header: {
            Text(item)
        } footer: {
            Text("Enter 0 for free work. Leave the price empty if you don’t know it. Leave out personal contacts, passwords, card numbers and access codes.")
        }
    }
}
