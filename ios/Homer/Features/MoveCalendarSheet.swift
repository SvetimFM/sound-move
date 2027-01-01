import Combine
import HomerContracts
import HomerDomain
import SwiftUI
import UIKit
import UniformTypeIdentifiers

private struct CalendarFile: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: UTType(filenameExtension: "ics") ?? .data) { $0.data }
            .suggestedFileName("Moving checklist.ics")
    }
}

struct MoveCalendarSheet: View {
    let work: MoveWorkspace
    @Environment(\.dismiss) private var dismiss
    @State private var includeLabels = false
    @State private var includeEarlier = false
    @State private var checked: MoveCalendar.Review?
    @State private var today: CalendarDate
    @Environment(\.scenePhase) private var scene

    init(work: MoveWorkspace) {
        self.work = work
        let day = CalendarDate.civil(Date())
        _today = State(initialValue: day)
        _checked = State(initialValue: MoveCalendar.Review(board: work.board, today: day))
    }

    var body: some View {
        let current = MoveCalendar.Review(board: work.board, today: today)
        let calendar = MoveCalendar(review: current, includeLabels: includeLabels, includeEarlier: includeEarlier)
        NavigationStack {
            List {
                if work.app.household?.id != work.board.move.householdId {
                    Text("Close the calendar and reopen your move.")
                } else if current != checked {
                    Text("The day or the list of reminders changed. Review the dates again before sharing.")
                        .foregroundStyle(HomerTheme.warning)
                    Button("Review updated calendar") {
                        includeLabels = false
                        includeEarlier = false
                        checked = current
                    }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("calendar.refresh")
                } else if calendar.blocked {
                    Label(
                        "Choose between competing dates in Timeline before exporting.",
                        systemImage: "calendar.badge.exclamationmark"
                    )
                    .foregroundStyle(HomerTheme.warning)
                } else {
                    Section {
                        if calendar.hasConflicts {
                            Label(
                                "Some arrangements conflict. Check the dates in Timeline before importing.",
                                systemImage: "calendar.badge.exclamationmark"
                            )
                            .foregroundStyle(HomerTheme.warning)
                        }
                        if calendar.earlier > 0 {
                            Toggle("Include earlier dates (\(calendar.earlier))", isOn: $includeEarlier)
                                .accessibilityIdentifier("calendar.earlier")
                        }
                        if !calendar.events.isEmpty {
                            Toggle("Include company, item and reminder names", isOn: $includeLabels)
                                .accessibilityIdentifier("calendar.names")
                            if includeLabels {
                                Text("Check each title for private information before sharing.")
                                    .font(.footnote).foregroundStyle(HomerTheme.warning)
                            }
                            let file = CalendarFile(data: calendar.export(now: Date()))
                            ShareLink(item: file, preview: SharePreview("Moving checklist.ics")) {
                                Label(
                                    calendar.events.count == 1
                                        ? "Export 1 event" : "Export \(calendar.events.count) events",
                                    systemImage: "square.and.arrow.up"
                                )
                                .frame(minHeight: 44)
                            }.accessibilityIdentifier("calendar.export")
                        }
                        if calendar.excludedInvalid > 0 {
                            Text(
                                calendar.excludedInvalid == 1
                                    ? "One date is outside the calendar range and was left out."
                                    : "\(calendar.excludedInvalid) dates are outside the calendar range and were left out."
                            )
                            .foregroundStyle(HomerTheme.warning)
                        }
                    } header: {
                        Text("Review your calendar file")
                    } footer: {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(
                                "Only unfinished checks with dates. Left out · \(calendar.excludedPast) earlier and \(calendar.excludedUndated) undated."
                            )
                            Text("Each range shows all possible days. Confirm the time directly.")
                            Text(
                                "A shared calendar may show these dates to others. Changes in Sound Move won’t update the file. Importing again can create duplicates."
                            )
                        }
                    }
                    if calendar.events.isEmpty {
                        Text(
                            calendar.earlier > 0
                                ? "No upcoming dates. Include earlier dates to review those reminders."
                                : "No unfinished checks with dates. Add a date or reopen a check in Timeline.")
                    } else {
                        Section("In this file") {
                            ForEach(calendar.events) { entry in
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(entry.title)
                                    Text(HumanDateFormatting.humanDateRange(from: entry.start, to: entry.last))
                                        .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                }
            }
            .onChange(of: current) { _, newValue in
                if newValue != checked { checked = nil }
            }
            .onChange(of: scene) { _, phase in
                if phase == .active { today = .civil(Date()) }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) {
                _ in
                today = .civil(Date())
            }
            .scrollContentBackground(.hidden)
            .homerScreen()
            .navigationTitle("Calendar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
    }
}
