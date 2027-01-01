import HomerContracts
import HomerDomain
import SwiftUI

struct QuoteScheduleEditor: View {
    let review: QuoteReview
    let stop: QuoteStop
    @Binding var form: QuoteScheduleForm
    let shownPage: Int?
    let save: (QuoteEdit) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var problem: String?
    @State private var editingOther = false
    @AccessibilityFocusState private var focusError: Bool

    private var schedule: QuoteSchedule { review.schedule }

    var body: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
            Divider()
            editor(stop)
            Divider()
            if editingOther || form[stop.other].mode != .keep || schedule[stop.other].outOfOrder {
                editor(stop.other)
            } else {
                Button {
                    editingOther = true
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(stop.other.title).font(.subheadline.weight(.semibold))
                            Text(schedule[stop.other].label).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                        }
                        Spacer()
                        Label("Edit", systemImage: "pencil").font(.subheadline.weight(.semibold))
                    }
                    .multilineTextAlignment(.leading)
                    .frame(minHeight: 44)
                }.accessibilityIdentifier("quote.stop.editOther")
            }
            if form.hasChanges {
                Divider()
                preview
                Button("Reset date edits") { form = QuoteScheduleForm() }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("quote.stop.reset")
            }
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(HomerTheme.danger).accessibilityFocused($focusError)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .homerContent()
        .onChange(of: form) { problem = nil }
    }

    private func editor(_ key: QuoteStop) -> some View {
        QuoteStopEditor(
            row: schedule[key],
            form: Binding(get: { form[key] }, set: { form[key] = $0 }), page: shownPage)
    }

    @ViewBuilder private var preview: some View {
        if let checked = try? form.preview(in: review) {
            Text("For new offer drafts").font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(QuoteStop.allCases) { key in
                VStack(alignment: .leading, spacing: 4) {
                    let selection = form[key]
                    Text(key.label + (checked.changes(key) ? "" : " · unchanged"))
                        .font(.subheadline.weight(.medium))
                    if let window = checked[key] {
                        Text(window.dates(showYear: true)).monospacedDigit()
                        if let linked = selection.page {
                            Text("Linked to page \(linked)").font(.footnote)
                        }
                    } else {
                        Text(selection.mode == .omit ? "Leave out" : "No checked date")
                    }
                }
                .accessibilityElement(children: .combine)
            }
            Text(
                "This updates the quote for your household. Your booked move, calendar and saved offers stay as they are."
            )
            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            Button("Save quote dates") { record(checked) }
                .buttonStyle(HomerPrimaryButtonStyle())
                .accessibilityIdentifier("quote.stop.save")
        } else {
            Label(guidance, systemImage: "calendar.badge.exclamationmark")
                .font(.subheadline.weight(.medium)).foregroundStyle(HomerTheme.warning)
                .accessibilityIdentifier("quote.stop.check")
        }
    }
    private var guidance: String {
        do { _ = try form.preview(in: review) } catch let issue as QuoteScheduleError {
            return issue.localizedDescription
        } catch {}
        return "Check the dates before saving."
    }
    private func record(_ preview: QuoteSchedulePreview) {
        do {
            guard try form.preview(in: review) == preview else { throw QuoteScheduleError.stale }
            try save(.schedule(form.edit()))
            dismiss()
        } catch let issue as QuoteScheduleError {
            problem = issue.localizedDescription
            focusError = true
        } catch {
            problem = "Couldn’t save these dates. Reopen the quote and check the latest entries."
            focusError = true
        }
    }
}

private struct QuoteStopEditor: View {
    private struct CalendarChoice: Identifiable {
        let end: QuoteStopForm.End
        let title: String
        let seed: CalendarDate?
        var id: String { end.rawValue }
    }
    let row: QuoteSchedule.Row
    @Binding var form: QuoteStopForm
    let page: Int?
    @State private var picking: CalendarChoice?
    private var stop: QuoteStop { row.stop }
    private var prefix: String { "quote.stop." + row.id + "." }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(stop.title).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
            if row.state != .absent {
                Text(row.label).font(.title3.weight(.medium)).monospacedDigit()
            }
            Label(row.explanation, systemImage: row.needsReview ? "exclamationmark.circle" : "calendar")
                .foregroundStyle(row.needsReview ? HomerTheme.warning : HomerTheme.secondaryInk)
                .font(.subheadline)
            if !row.canEdit {
                Text("If this stays open, check the original when entering a separate offer.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            } else {
                if row.state == .conflict || row.state == .earlierEdit || row.outOfOrder {
                    previous
                }
                controls
                if form.mode == .day || form.mode == .range {
                    dateButton(.first)
                    if form.mode == .range { dateButton(.last) }
                    pageLink
                }
            }
        }
        .openSheet(item: $picking) { request in
            StopCalendar(title: request.title, seed: request.seed) { date in
                form.choose(date, for: request.end)
            }
        }
    }

    @ViewBuilder private var previous: some View {
        if !row.alternatives.isEmpty {
            Text("Household answers").font(.subheadline.weight(.semibold))
            ForEach(row.alternatives) { option in
                Button {
                    if let window = option.window { form.use(window) } else { form.choose(.omit) }
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(
                            option.window == nil ? option.label : "Use \(option.label)",
                            systemImage: "arrow.down.circle"
                        )
                        .monospacedDigit()
                        .multilineTextAlignment(.leading)
                        if !option.pages.isEmpty {
                            Text("Pages marked · " + option.pages.map(String.init).joined(separator: ", "))
                                .font(.caption).foregroundStyle(HomerTheme.secondaryInk)
                        }
                    }
                    .frame(minHeight: 44, alignment: .leading)
                }
                .accessibilityIdentifier(prefix + "answer." + option.id)
                .accessibilityHint("Preview this answer for \(stop.label.lowercased()) before saving.")
            }
        }
    }

    private var controls: some View {
        Menu {
            ForEach(QuoteStopForm.Mode.allCases) { choice in
                Button {
                    form.choose(choice)
                    if (choice == .day || choice == .range) && form.first == nil { open(.first) }
                } label: {
                    if choice == form.mode { Label(choice.label, systemImage: "checkmark") } else { Text(choice.label) }
                }.accessibilityIdentifier(prefix + choice.id)
            }
        } label: {
            HStack {
                Text(form.mode == .keep ? "Enter \(stop.label.lowercased()) dates" : form.mode.label)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down").imageScale(.small)
            }
            .font(.body.weight(.medium)).multilineTextAlignment(.leading)
            .frame(minHeight: 44).padding(.horizontal, 12)
            .background(HomerTheme.ink.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
        }
        .accessibilityLabel("\(stop.label) dates")
        .accessibilityValue(form.mode.label)
        .accessibilityIdentifier(prefix + "choose")
    }

    private func title(_ end: QuoteStopForm.End) -> String {
        let name = stop.label
        if form.mode == .day { return name + " day" }
        return name + (end == .first ? " · earliest day" : " · latest day")
    }
    private func open(_ end: QuoteStopForm.End) {
        let original = row.checked?.value
        let seed = end == .first ? form.first ?? original?.earliestOn : form.last ?? form.first ?? original?.latestOn
        picking = CalendarChoice(end: end, title: title(end), seed: seed)
    }
    private func dateButton(_ end: QuoteStopForm.End) -> some View {
        let value = end == .first ? form.first : form.last
        return Button {
            open(end)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(title(end)).font(.caption.weight(.semibold)).foregroundStyle(HomerTheme.secondaryInk)
                Label(value?.description ?? "Choose a date", systemImage: "calendar")
                    .font(.headline).monospacedDigit()
            }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }.accessibilityIdentifier(prefix + end.rawValue)
    }

    @ViewBuilder private var pageLink: some View {
        if let linked = form.page {
            Button {
                form.attach(nil)
            } label: {
                Label("Unlink page \(linked) from \(stop.label.lowercased())", systemImage: "bookmark.slash")
                    .frame(minHeight: 44).multilineTextAlignment(.leading)
            }.accessibilityIdentifier(prefix + "unlink")
        } else if let page, (try? form.value()) != nil {
            Button {
                form.attach(page)
            } label: {
                Label("Link page \(page) to \(stop.label.lowercased())", systemImage: "bookmark")
                    .frame(minHeight: 44).multilineTextAlignment(.leading)
            }.accessibilityIdentifier(prefix + "link")
            Text("Optional. Use the page above where you found this window.")
                .font(.caption).foregroundStyle(HomerTheme.secondaryInk)
        }
    }
}

// Work in a Gregorian, fixed-zone calendar for the printed y/m/d.
// The Today shortcut alone refers to the person's current local date.
private struct StopCalendar: View {
    let title: String
    let use: (CalendarDate) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Date
    private static let zone = TimeZone.gmt
    private static var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = zone
        return value
    }
    private static let years =
        CalendarDate(year: 1900, month: 1, day: 1).noon(zone: zone).addingTimeInterval(
            -43200)...CalendarDate(year: 2199, month: 12, day: 31).noon(zone: zone).addingTimeInterval(43199)
    init(title: String, seed: CalendarDate?, use: @escaping (CalendarDate) -> Void) {
        self.title = title
        self.use = use
        let day = seed ?? .civil(Date())
        _selected = State(initialValue: day.noon(zone: Self.zone))
    }

    private var day: CalendarDate { .civil(selected, zone: Self.zone) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    DatePicker(title, selection: $selected, in: Self.years, displayedComponents: .date)
                        .environment(\.timeZone, Self.zone)
                        .environment(\.calendar, Self.calendar)
                        .datePickerStyle(.graphical)
                        .accessibilityIdentifier("quote.stop.calendar")
                    Button("Today on this device") {
                        selected = CalendarDate.civil(Date()).noon(zone: Self.zone)
                    }.frame(minHeight: 44)
                    Button("Use \(day.description)") {
                        use(day)
                        dismiss()
                    }
                    .buttonStyle(HomerPrimaryButtonStyle()).padding(.horizontal)
                    .accessibilityIdentifier("quote.stop.useDay")
                }.padding(.bottom)
            }
            .homerScreen()
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }
}
