import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

struct CrewLink: View {
    let work: MoveWorkspace
    var resume = false
    var onlyUnfinished = false
    /// Space above, only when there is something to show. A stack around an
    /// empty row would leave a hole in the page.
    var gap: CGFloat = 0

    @State private var destination: Destination?
    private enum Destination: Hashable {
        case log(UUID)
        case list
    }

    var body: some View {
        let logs = work.board.crewLogs
        let active = logs.filter { $0.open || $0.current == nil }
        // Keep the presentation anchor alive when finishing changes the
        // active count, including the last open log after a relaunch.
        VStack(alignment: .leading, spacing: 0) {
            if onlyUnfinished && active.isEmpty {
                EmptyView()
            } else if resume, let row = active.count == 1 ? active.first : (logs.count == 1 ? logs.first : nil) {
                Button {
                    destination = .log(row.id)
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        let title =
                            row.open ? "Continue crew log" : row.current != nil ? "Check the crew’s time" : row.title
                        Label(title, systemImage: "clock").font(.headline)
                        if let last = row.current?.value.shift.marks.last {
                            Text(last.activity.label + (row.open ? " since " : " at ") + last.reading)
                                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).homerSurface()
                }.accessibilityIdentifier("crew.resume")
            } else if !resume || !logs.isEmpty {
                Button {
                    destination = .list
                } label: {
                    Label(
                        logs.isEmpty
                            ? "Time the crew"
                            : active.isEmpty ? "Crew logs and time charges" : "Crew logs · \(active.count) to review",
                        systemImage: "clock"
                    ).frame(minHeight: 44)
                }.accessibilityIdentifier("crew.logs")
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.top, resume && !logs.isEmpty ? gap : 0)
        .navigationDestination(item: $destination) { value in
            switch value {
            case .log(let id): CrewLogView(work: work, id: id)
            case .list: CrewDesk(work: work)
            }
        }
    }
}

struct CrewDesk: View {
    let work: MoveWorkspace
    @State private var starting = false
    @State private var newLog: UUID?
    @State private var selected: UUID?

    var body: some View {
        let series = work.board.crewLogs
        let open = series.filter { $0.current == nil || $0.open }
        let closed = series.filter { $0.current != nil && !$0.open }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !open.isEmpty {
                    group("In progress or needs review", open)
                }
                VStack(alignment: .leading, spacing: 12) {
                    HomerSectionHeading(
                        title: series.isEmpty ? "When did work start?" : "Another shift?",
                        detail:
                            "Record work, breaks and travel. Compare them with one hourly charge when the job is done.")
                    Button(series.isEmpty ? "Start a crew log" : "Add a separate crew log") { starting = true }
                        .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("crew.new")
                    Text(
                        "Keep one shift together so a minimum is applied only once. A fixed trip price or overtime needs a separate check."
                    )
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }.homerSurface()
                if !closed.isEmpty { group("Finished", closed) }
                PublicHelpButton(work: work)
            }.homerContent()
        }.homerScreen()
            .moveSaveNotice(work)
            .navigationTitle("Crew time")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { TruckGuideShortcut() } }
            .navigationDestination(item: $selected) { CrewLogView(work: work, id: $0) }
            .openSheet(
                isPresented: $starting,
                onDismiss: {
                    selected = newLog
                    newLog = nil
                }
            ) {
                CrewStartSheet { mark, stage in
                    let saved = try work.save(.crew(.start(mark, part: stage)))
                    newLog = work.saveStatus.pending == nil ? saved : nil
                }
            }
    }

    private func group(_ title: String, _ logs: [CrewSeries]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HomerEyebrow(title: title)
            ForEach(logs) { log in
                NavigationLink {
                    CrewLogView(work: work, id: log.id)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(log.title).font(.headline)
                            if let current = log.current, let last = current.value.shift.marks.last {
                                Text("\(last.activity.label) · \(last.reading)").font(.subheadline).foregroundStyle(
                                    HomerTheme.secondaryInk)
                            }
                        }
                        Spacer()
                        Image(systemName: "chevron.right").accessibilityHidden(true)
                    }.multilineTextAlignment(.leading).frame(minHeight: 50)
                }
                Divider()
            }
        }
    }
}

struct CrewStartSheet: View {
    @Environment(\.dismiss) private var dismiss
    var opening: String?
    let save: (CrewStamp, CrewShiftPart) throws -> Void
    @State private var stage: CrewShiftPart = .wholeMove
    @State private var input = CrewTimeInput(starting: true)
    @State private var problem: String?
    @State private var busy = false

    var body: some View {
        NavigationStack {
            Form {
                if let opening {
                    Section("New move") {
                        Text(opening)
                        Text("This saves a new move with the city and state shown. No street address is needed.").font(
                            .footnote)
                    }
                }
                Section {
                    Picker("Part of the job", selection: $stage) {
                        ForEach(CrewShiftPart.allKnown, id: \.self) { Text($0.label).tag($0) }
                    }
                    Button("Start work now") { submit(.work) }.accessibilityIdentifier("crew.start.work")
                    Button("Start driving now") { submit(.drive) }.accessibilityIdentifier("crew.start.drive")
                } header: {
                    Text("Use the device clock")
                } footer: {
                    Text(
                        "You can put the phone away between marks. No location or background tracking. Check the time on the device."
                    )
                }
                Section {
                    DisclosureGroup("Enter an earlier start") {
                        CrewTimeFields(input: $input)
                        Button("Save this start") { submit(nil) }.accessibilityIdentifier("crew.start.earlier")
                    }
                }
                if let problem { Text(problem).foregroundStyle(HomerTheme.danger) }
                Section {
                    Text(CrewReview.historyNote)
                    Text("You can correct a mark later. Earlier readings stay with the log until you erase it.")
                }.font(.footnote)
            }
            .disabled(busy)
            .scrollDismissesKeyboard(.interactively)
            .scrollContentBackground(.hidden)
            .homerScreen()
            .navigationTitle("Time the crew").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { TruckGuideShortcut() }
            }
        }
    }

    private func submit(_ now: CrewStampActivity?) {
        guard !busy else { return }
        busy = true
        do {
            let mark = try now.map { try CrewStamp.capture($0) } ?? input.stamp()
            try save(mark, stage)
            dismiss()
        } catch {
            problem = MoveWorkspace.message(error)
            busy = false
        }
    }
}

struct CrewTimeFields: View {
    @Binding var input: CrewTimeInput
    var body: some View {
        Picker("What began?", selection: $input.activity) {
            ForEach(input.starting ? [.work, .drive] : CrewStampActivity.allKnown, id: \.self) {
                Text($0.label).tag($0)
            }
        }.accessibilityIdentifier("crew.activity")
        LabeledContent("Date") {
            TextField("YYYY-MM-DD", text: $input.day).keyboard(.numbersAndPunctuation)
                .accessibilityIdentifier("crew.day")
        }
        LabeledContent("24-hour time") {
            TextField("HH:MM", text: $input.time).keyboard(.numbersAndPunctuation)
                .accessibilityIdentifier("crew.time")
        }
        Picker("Time zone", selection: $input.zone) {
            Text("Seattle").tag("seattle")
            Text("Seattle · first occurrence").tag("earlier")
            Text("Seattle · second occurrence").tag("later")
            Text("UTC offset").tag("fixed")
        }.accessibilityIdentifier("crew.zone")
        if input.zone == "fixed" {
            LabeledContent("Offset at the time") {
                TextField("-08:00", text: $input.fixed).keyboard(.numbersAndPunctuation)
                    .accessibilityIdentifier("crew.offset")
            }
        }
        if !input.time.isEmpty {
            switch Result(catching: { try input.reading() }) {
            case .success(let moment): Text(moment.reading).font(.subheadline).monospacedDigit()
            case .failure(let error):
                Text(MoveWorkspace.message(error)).font(.footnote).foregroundStyle(HomerTheme.warning)
            }
        }
    }
}
