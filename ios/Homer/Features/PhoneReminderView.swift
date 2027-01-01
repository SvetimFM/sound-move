import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

struct PhoneReminderLink: View {
    let work: MoveWorkspace

    var body: some View {
        NavigationLink {
            PhoneReminderView(work: work)
        } label: {
            Label("Reminders on this iPhone", systemImage: "bell").frame(minHeight: 44)
        }
        .accessibilityIdentifier("phone.settings")
    }
}

private struct PhoneReminderView: View {
    let work: MoveWorkspace
    @Environment(\.openURL) private var openURL

    private var hub: PhoneReminders { work.app.reminders }

    var body: some View {
        Form {
            Section {
                Label(PhoneNotice.title, systemImage: "bell").font(.headline)
                Text(PhoneNotice.body)
            } header: {
                Text("Lock screen preview")
            } footer: {
                Text("One alert per day across your selected moves, without item names, places or prices. No sound or badge. The choices stay on this iPhone.")
            }
            if LocalChecklistCenter.rehearsing {
                Section {
                    Text("Rehearsal only. The permission prompt and alerts are simulated on this screen.")
                        .font(.footnote)
                }
            }
            if let report = hub.report, !hub.readFailed {
                status(report)
            }
            if let source = hub.source, source.household == work.board.move.householdId {
                let current = source.options(for: work.board.move.id)
                PhoneChoiceEditor(work: work, original: current)
            } else if hub.readFailed {
                Section {
                    Label("Can’t read reminder settings. Your checklist is still available.", systemImage: "exclamationmark.triangle")
                    Button("Check again") { hub.refresh() }
                }
            } else {
                ProgressView("Opening reminders…")
            }
            Section {
                Button("View reminders across moves") { work.app.showReminderOverview = true }
                    .frame(minHeight: 44)
            } footer: {
                Text("Delivery depends on system settings. Use the timeline to check for missed dates. Open Sound Move again after travel or changes from another device.")
            }
        }
        .scrollContentBackground(.hidden)
        .homerScreen()
        .navigationTitle("Phone reminders")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            hub.refresh()
            await work.observe()
        }
    }

    private func status(_ report: PhoneReminderReport) -> some View {
        Section {
            if hub.updating {
                ProgressView("Updating reminders…")
            } else {
                switch report.permission {
                case .enabled, .quiet:
                    LabeledContent("Days scheduled", value: String(report.scheduled))
                    if report.permission == .quiet {
                        Text("Your iPhone is set for quiet delivery. Look in Notification Center.")
                    }
                    if report.deferred > 0 {
                        Text("\(report.deferred) later days have no alert yet. Open Sound Move again nearer the time to add the next dates.")
                    }
                case .denied:
                    Text("Notifications are off. Previously saved choices can resume when you allow notifications and reopen Sound Move.")
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                        Button("Open notification settings") { openURL(url) }.frame(minHeight: 44)
                    }
                case .unavailable:
                    Text("Notifications are unavailable. Check your timeline for upcoming dates.")
                case .notDetermined:
                    Text("No permission requested. Your iPhone will ask if you turn on reminders.")
                }
                if report.needsRetry {
                    Text("Some alerts could not be updated. Use the timeline while you wait.")
                    Button("Try again") { hub.refresh() }.frame(minHeight: 44)
                }
            }
        } header: {
            Text("Across this household")
        } footer: {
            Text("Up to \(PhoneReminderPlan.budget) upcoming days, at 9 AM in the time zone used on the last update. Past times remain on your checklist.")
        }
    }
}

private struct PhoneChoiceEditor: View {
    let work: MoveWorkspace
    let original: PhoneReminderOptions
    @State private var draft: PhoneReminderOptions
    @State private var change: Change?
    @State private var problem: String?

    private struct Change: Identifiable {
        let id = UUID()
        let value: PhoneReminderOptions
    }

    init(work: MoveWorkspace, original: PhoneReminderOptions) {
        self.work = work
        self.original = original
        _draft = .init(initialValue: original)
    }

    var body: some View {
        let hub = work.app.reminders
        let dates = PhoneReminderDates(work.board, options: draft, today: .civil(Date()))
        let plan = PhoneReminderPlan(days: dates.days, household: work.board.move.householdId,
                                     now: Date(), zone: .current)
        Section {
            Toggle("Service and home care", isOn: $draft.service)
                .accessibilityIdentifier("phone.service")
            Toggle("Warranty dates", isOn: $draft.warranty)
                .accessibilityIdentifier("phone.warranty")
            Toggle("Other dated checklist tasks", isOn: $draft.timeline)
                .accessibilityIdentifier("phone.timeline")
        } header: {
            Text("This move")
        } footer: {
            Text("Service includes home maintenance appointments. Warranty reminders use the end date you saved and 30 days before it. Other dated tasks can include suggested planning dates, bookings and follow-ups.")
        }.disabled(change != nil)
        Section {
            if draft.active {
                if dates.waitingForDates {
                    Label("Review competing bookings first. Affected reminders are paused.", systemImage: "calendar.badge.exclamationmark")
                        .foregroundStyle(HomerTheme.warning)
                }
                if let first = plan.next.first {
                    DetailPair(name: "First upcoming day", value: first.day.description)
                    DetailPair(name: "Time zone", value: first.zone.identifier)
                } else {
                    Text("No upcoming alerts in this selection. Saving keeps the choice for future dates.")
                }
            }
            if change != nil || hub.updating {
                ProgressView("Checking dates…")
            } else {
                if draft != original {
                    Button(draft.active ? "Save reminders" : "Turn off for this move") { change = .init(value: draft) }
                        .accessibilityIdentifier("phone.save")
                        .frame(minHeight: 44)
                } else if original.active {
                    Label("Saved for this move", systemImage: "checkmark")
                } else { Text("Off for this move") }
                if original.active && draft.active {
                    Button("Turn off for this move", role: .destructive) { change = .init(value: .init()) }
                        .frame(minHeight: 44)
                }
            }
            if let problem { Text(problem).foregroundStyle(HomerTheme.danger) }
        }
        // Giving the form a new identity instead brings back an old draft when the saved choice returns.
        .onChange(of: original) { _, saved in draft = saved }
        .task(id: change?.id) {
            guard let request = change else { return }
            defer { if change?.id == request.id { change = nil } }
            problem = nil
            do {
                try await hub.save(request.value, for: work.board.move.id,
                                   household: work.board.move.householdId, expected: original)
            } catch {
                if !Task.isCancelled { problem = MoveWorkspace.message(error) }
            }
        }
    }
}

/// The notification contains no route or record ID. Show the live household
/// after bootstrap, including reminders on moves other than the current one.
struct PhoneReminderOverview: View {
    @Environment(AppEnvironment.self) private var app
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                if let ledger = app.reminders.source, ledger.household == app.household?.id {
                    if ledger.preferences.isEmpty {
                        Text("No moves have phone reminders on. Open a timeline to choose dates.")
                    } else {
                        Section {
                            ForEach(ledger.preferences.keys.sorted { $0.uuidString < $1.uuidString }, id: \.self) { id in
                                ReminderMoveRow(id: id, days: ledger.sources[id]?.days ?? [])
                            }
                        } header: { Text("Open a timeline") } footer: {
                            Text("Dates include any selected warranty checks 30 days ahead. Completed tasks leave the reminder list.")
                        }
                    }
                } else if app.reminders.readFailed {
                    Button("Try reading reminders again") { app.reminders.refresh() }
                } else {
                    ProgressView("Checking current dates…")
                }
            }
            .scrollContentBackground(.hidden)
            .homerScreen()
            .navigationTitle("Your reminders")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

private struct ReminderMoveRow: View {
    @Environment(AppEnvironment.self) private var app
    let id: UUID
    let days: Set<CalendarDate>
    @State private var work: MoveWorkspace?
    @State private var unavailable = false

    var body: some View {
        Group {
            if let work {
                let board = work.board
                NavigationLink {
                    MovePage(work: work, section: .schedule)
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("\(board.origin?.address.shortLabel ?? "Origin") → \(board.destination?.address.shortLabel ?? "Destination")")
                            .font(.headline)
                        Text(board.stage.label + " · " + detail).font(.subheadline)
                    }.frame(minHeight: 44)
                }
            } else if unavailable { Text("This move is no longer available.") }
            else { ProgressView("Opening timeline…") }
        }
        .task(id: id) {
            do {
                let store = app.store, moveID = id
                let board = try await Task.detached { try store.moveBoard(id: moveID) }.value
                try Task.checkCancellation()
                guard let board, board.move.householdId == app.household?.id else { throw MoveInputError.reference }
                let session = MoveWorkspace(app, board)
                work = session
                await session.observe()
            } catch { if !Task.isCancelled { unavailable = true } }
        }
    }

    private var detail: String {
        let today = CalendarDate.civil(Date())
        if days.contains(today) { return "Check today’s dates" }
        if let first = days.map(\.description).filter({ $0 > today.description }).min() { return "Next · " + first }
        return "Review earlier dates"
    }
}
