import HomerContracts
import HomerDomain
import SwiftUI

struct DateChangeButton: View {
    let work: MoveWorkspace
    var offer: Offer?
    @State private var showing = false

    var body: some View {
        Button {
            showing = true
        } label: {
            Label(
                offer == nil
                    ? (work.board.pickup == nil && work.board.delivery == nil
                        ? "Set pickup or delivery" : "Review a date change") : "Check these dates against my plan",
                systemImage: "calendar.badge.clock"
            )
            .frame(minHeight: 44)
        }.accessibilityIdentifier("date.compare").openSheet(isPresented: $showing) {
            DateChangeView(work: work, offer: offer)
        }
    }
}

struct DateChangeView: View {
    let commit: MessageCommit?
    let work: MoveWorkspace
    let offer: Offer?
    @State private var edit: DateChange
    @State private var confirmed: DatePreview?
    @State private var reading = false
    @State private var reply = false

    init(
        work: MoveWorkspace, offer: Offer?, proposed: DateMessage? = nil, commit: MessageCommit? = nil,
        revising: MoveBookingRecordedKind? = nil
    ) {
        self.work = work
        self.offer = offer
        self.commit = commit
        var edit = DateChange(work.board, from: offer)
        if revising == .pickup { edit.pickup = edit.currentPickup }
        if revising == .delivery { edit.delivery = edit.currentDelivery }
        if let proposed { edit.use(proposed) }
        _edit = State(initialValue: edit)
    }

    var body: some View {
        let preview = try? edit.preview(work.board)
        MoveEditor(
            title: "Review date change", button: "Use dates", enabled: preview != nil && confirmed == preview,
            save: {
                guard let confirmed else { throw DateChangeError.review }
                try commit?.verify(work)
                try work.record(.schedule) {
                    try work.app.store.saveDates(edit, reviewed: confirmed, context: work.app.context())
                }
                commit?.saved()
            }
        ) {
            Section("Your current timeline") {
                DetailPair(name: "Pickup", value: edit.currentPickup?.completeDates ?? "Open")
                DetailPair(name: "Delivery", value: edit.currentDelivery?.completeDates ?? "Open")
                if let offer {
                    Text(
                        "Dates from \(offer.value.terms.vendor). You can change one or both without accepting the other terms."
                    )
                } else if commit != nil {
                    Text("Proposed dates from the message. Check both dates against the original.")
                } else {
                    if edit.hasMessage {
                        Button("Remove message suggestions") { edit.discardMessage() }.frame(minHeight: 44)
                        Text("Reading a new message removes earlier suggestions. Dates you typed stay in the review.")
                            .font(.footnote)
                    }
                    Button {
                        confirmed = nil
                        edit.discardMessage()
                        reading = true
                    } label: {
                        Label("Read dates from a message", systemImage: "text.bubble").frame(minHeight: 44)
                    }.openSheet(isPresented: $reading) { DateMessageView(edit: $edit) }
                }
            }
            ForEach(edit.questions) { question in
                WeekQuestionSection(edit: $edit, board: work.board, question: question)
            }
            Section {
                WindowFields(label: "Change pickup", value: $edit.pickup, initial: edit.currentPickup?.earliestOn)
                if edit.usesSuggestion(for: .pickup) {
                    Button("Undo pickup suggestion") { edit.undoSuggestion(for: .pickup) }.frame(minHeight: 44)
                }
            }
            Section {
                WindowFields(
                    label: "Change delivery", value: $edit.delivery,
                    initial: edit.currentDelivery?.earliestOn ?? edit.pickup?.latestOn ?? edit.currentPickup?.latestOn)
                if edit.usesSuggestion(for: .delivery) {
                    Button("Undo delivery suggestion") { edit.undoSuggestion(for: .delivery) }.frame(minHeight: 44)
                }
            } footer: {
                Text("Turn off either change to keep that date as it is.")
            }
            if let preview {
                Section("What would change") {
                    ForEach(preview.changes) { row in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(row.kind.label).font(.headline)
                            Text("From " + (row.old?.completeDates ?? "open"))
                            Text("To " + row.new.completeDates).fontWeight(.medium)
                            if let hint = row.hint {
                                Text(hint.explanation).font(.footnote)
                            } else if row.offerID != nil {
                                Text("From the offer").font(.footnote)
                            } else {
                                Text("Entered by hand").font(.footnote)
                            }
                        }
                    }
                }
                Section("Dates for reminders") {
                    DetailPair(name: "Pickup", value: preview.pickup?.earliestOn.description ?? "Open")
                    DetailPair(name: "Delivery", value: preview.delivery?.earliestOn.description ?? "Open")
                    Text("For a window, Homer plans from the first day. Confirm the actual time with each provider.")
                        .font(.footnote)
                }
                if !preview.conflicts.isEmpty {
                    Section("New conflicts to check") {
                        ForEach(preview.conflicts, id: \.self) { text in
                            Label(text, systemImage: "calendar.badge.exclamationmark").foregroundStyle(
                                HomerTheme.warning)
                        }
                    }
                }
                if !preview.continuing.isEmpty {
                    Section("Still to check") {
                        ForEach(preview.continuing, id: \.self) { Text($0) }
                    }
                }
                Section {
                    Button("Draft a reply asking to keep my dates") { reply = true }.frame(minHeight: 44)
                        .openSheet(isPresented: $reply) {
                            DraftSheet(
                                title: "Review your reply", text: preview.reply,
                                current: (try? edit.preview(work.board)) == preview)
                        }
                    Toggle(
                        "I reviewed these dates and want them on my timeline",
                        isOn: Binding(
                            get: { confirmed == preview },
                            set: { confirmed = $0 ? preview : nil }
                        )
                    ).accessibilityIdentifier("date.confirm")
                } footer: {
                    Text(
                        "Saving updates your plan only. Confirm changes with the mover, building and other providers. Update any calendar copy you exported."
                    )
                }
            } else if case .failure(let error) = Result(catching: { try edit.preview(work.board) }) {
                Section { Text(MoveWorkspace.message(error)).foregroundStyle(HomerTheme.secondaryInk) }
            }
        }.onChange(of: preview) { confirmed = nil }
    }
}

private struct WeekQuestionSection: View {
    @Binding var edit: DateChange
    let board: MoveBoard
    let question: WeekdayChange
    @State private var clarify = false
    @State private var problem: String?

    var body: some View {
        Section("\(question.kind.label) · which \(question.requested)?") {
            Text(
                "Line \(question.line) names a weekday. Your current date is \(question.current.description). Check the week with the sender."
            )
            if let options = try? edit.alternatives(for: question, on: board) {
                Button("Draft a question about the date") { clarify = true }
                    .accessibilityIdentifier("date.\(question.kind.rawValue).ask")
                    .frame(minHeight: 44)
                    .openSheet(isPresented: $clarify) {
                        DraftSheet(
                            title: "Check the week", text: question.clarification,
                            current: (try? edit.alternatives(for: question, on: board)) != nil)
                    }
                if let other = question.kind == .pickup
                    ? edit.delivery ?? edit.currentDelivery : edit.pickup ?? edit.currentPickup
                {
                    Text(
                        question.kind == .pickup
                            ? "Compared with delivery on \(other.completeDates)."
                            : "Compared with pickup on \(other.completeDates)."
                    ).font(.footnote)
                }
                ForEach(options) { option in
                    optionRow(option)
                }
                Text("Choose a date for review or enter it below. Your plan stays as it is until you confirm.").font(
                    .footnote)
                if let problem { Text(problem).foregroundStyle(HomerTheme.warning) }
            } else {
                Text("Reopen this review to compare the latest dates.").foregroundStyle(HomerTheme.warning)
            }
        }
    }

    private func optionRow(_ option: DateAlternative) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(question.requested) · \(option.date.description)").font(.headline)
            Text(option.direction).foregroundStyle(HomerTheme.secondaryInk)
            if option.conflicts.isEmpty {
                Text("No new conflicts found in the plan.").font(.subheadline)
            } else {
                ForEach(option.conflicts, id: \.self) { issue in
                    Label(issue, systemImage: "calendar.badge.exclamationmark")
                        .foregroundStyle(HomerTheme.warning)
                }
            }
            if !option.continuing.isEmpty {
                DisclosureGroup("Still to check (\(option.continuing.count))") {
                    ForEach(option.continuing, id: \.self) { Text($0).padding(.vertical, 4) }
                }
            }
            Button {
                do {
                    if option.selected {
                        edit.undoSuggestion(for: question.kind)
                    } else {
                        try edit.choose(option.date, for: question)
                    }
                    problem = nil
                } catch { problem = MoveWorkspace.message(error) }
            } label: {
                Label(
                    option.selected ? "Undo this choice" : "Compare this date",
                    systemImage: option.selected ? "checkmark.circle.fill" : "circle"
                )
                .frame(minHeight: 44)
            }
            .accessibilityLabel(
                "\(option.selected ? "Undo" : "Choose") \(question.kind.label.lowercased()) on \(question.requested), \(option.date.description)"
            )
            .accessibilityIdentifier("date.\(question.kind.rawValue).weekday.\(option.date.description)")
            .buttonStyle(.borderless)
        }.padding(.vertical, 4)
    }
}

private struct DateMessageView: View {
    @Binding var edit: DateChange
    @State private var text = ""
    @State private var message: DateMessage?
    @State private var issue: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(
                        "Paste just the schedule. Use a separate line for each date, like “Pickup June 18, 2027” or “Delivery 2027-06-22 to 2027-06-25”."
                    )
                    Text(
                        "For a weekday change, try “Shift pickup from Tuesday to Wednesday” or “Cambiar la recogida del martes al miércoles”."
                    ).font(.footnote)
                    TextEditor(text: $text).frame(minHeight: 130).accessibilityLabel("Message about dates")
                        .autocorrectionDisabled().writingToolsBehavior(.disabled).privacySensitive()
                        .onChange(of: text) {
                            message = nil
                            issue = nil
                        }
                    Button("Check the dates") {
                        do { message = try edit.read(text) } catch { issue = MoveWorkspace.message(error) }
                    }.disabled(text.isEmpty)
                    if let issue { Text(issue).foregroundStyle(HomerTheme.warning) }
                } footer: {
                    Text(
                        "Read on this device. The message is discarded when you close this sheet. Keep the original separately."
                    )
                }
                if let message {
                    Section("Review against the message") {
                        ForEach(message.warnings, id: \.self) { Text($0).foregroundStyle(HomerTheme.warning) }
                        ForEach(message.hints) { hint in
                            Text(hint.kind.label + " · " + hint.window.completeDates).font(.headline)
                            Text(hint.explanation).font(.subheadline)
                        }
                        ForEach(message.questions) { question in
                            Text(
                                "Check which \(question.requested) for \(question.kind.label.lowercased()) · line \(question.line)"
                            )
                            .foregroundStyle(HomerTheme.warning)
                        }
                        if !message.hints.isEmpty || !message.questions.isEmpty {
                            Button("Use these suggestions for review") {
                                edit.use(message)
                                dismiss()
                            }
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollContentBackground(.hidden).homerScreen()
            .navigationTitle("Proposed dates").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

struct ChooseBookingSheet: View {
    let work: MoveWorkspace
    let options: BookingAlternatives
    @State private var selected: UUID?

    var body: some View {
        MoveEditor(
            title: "Choose a date", button: "Use date", enabled: selected != nil,
            save: {
                guard let selected else { throw MoveInputError.required }
                try work.save(.chooseBooking(options, keeping: selected))
            }
        ) {
            Section {
                Picker(options.kind.label, selection: $selected) {
                    Text("Choose after checking").tag(UUID?.none)
                    ForEach(options.options) { booking in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(booking.value.label).font(.headline)
                            Text(booking.window.completeDates)
                            Text("Recorded " + booking.occurredAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.footnote)
                        }.tag(Optional(booking.id))
                    }
                }.pickerStyle(.inline)
            } footer: {
                Text(
                    "Confirm the right date with the other party. This keeps earlier entries in Activity and changes only your timeline."
                )
            }
        }
    }
}
