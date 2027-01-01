import HomerContracts
import HomerDomain
import SwiftUI

/// Every sheet keeps the branch that was open when the resident began
/// editing. The store checks the same branch in the write transaction.
private struct LogSheet: Identifiable {
    let id = UUID()
    let series: CrewSeries
    let review: CrewReview
    let page: Page
    enum Page {
        case edit(CrewStamp?)
        case terms(CrewRate?)
        case draft, paper
    }
}

private struct LogDecision: Identifiable {
    let id = UUID()
    let series: CrewSeries
    let change: Choice
    enum Choice {
        case erase
        case remove(CrewStamp, restart: CrewStamp?)
        case choose(CrewResolution, CrewVersion, Int)
    }
}

struct CrewLogView: View {
    let work: MoveWorkspace
    let id: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var sheet: LogSheet?
    @State private var decision: LogDecision?
    @State private var problem: String?
    @State private var money = false
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let log = work.board.crewLogs.first { $0.id == id }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let series = log {
                    if let current = series.current, let review = try? CrewReview(current.value.shift) {
                        active(series, review)
                    } else if series.conflict {
                        let review = CrewResolution(series, in: work.board)
                        CrewAlternatives(board: work.board, initial: review) { checked, version, number in
                            decision = .init(series: series, change: .choose(checked, version, number))
                        }.id(review.key)
                    } else {
                        HomerSectionHeading(
                            title: "Check the original", detail: CrewError.incomplete.localizedDescription)
                    }
                    if series.hasRoot {
                        Button("Erase this log and its history", role: .destructive) {
                            decision = .init(series: series, change: .erase)
                        }.frame(minHeight: 44).accessibilityIdentifier("crew.erase")
                    }
                } else {
                    ContentUnavailableView(
                        "Crew log unavailable", systemImage: "clock.badge.questionmark",
                        description: Text("Return to the move to check the current logs."))
                }
                PublicHelpButton(work: work)
            }.homerContent()
        }
        .homerScreen()
        .moveSaveNotice(work)
        .navigationTitle("Crew log").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { TruckGuideShortcut() } }
        .openSheet(item: $sheet) { item in
            switch item.page {
            case .edit(let stamp): CrewMarkEditor(work: work, series: item.series, log: item.review.log, stamp: stamp)
            case .terms(let rate): CrewTermsEditor(work: work, series: item.series, review: item.review, rate: rate)
            case .draft: CrewRequestView(work: work, series: item.series, review: item.review)
            case .paper: CrewPaperView(work: work, series: item.series, review: item.review)
            }
        }
        .openSheet(isPresented: $money) { MoneySheet(work: work) }
        .alert("Check this log", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK") { problem = nil }
        } message: {
            Text(problem ?? "")
        }
        .confirmationDialog(
            "Review this change", isPresented: Binding(get: { decision != nil }, set: { if !$0 { decision = nil } }),
            titleVisibility: .visible, presenting: decision
        ) { pending in
            switch pending.change {
            case .erase:
                Button("Erase the whole log", role: .destructive) { save(.erase(pending.series), erasing: true) }
            case .remove(let mark, let restart):
                if let restart {
                    Button("Exclude both marks", role: .destructive) {
                        save(.edit(pending.series, .join(mark, restart: restart)))
                    }
                } else {
                    Button("Keep as an earlier reading", role: .destructive) {
                        save(.edit(pending.series, .remove(mark)))
                    }
                }
            case .choose(let review, let version, let number):
                Button("Continue version \(number)") { save(.choose(review, version: version.id)) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { pending in
            switch pending.change {
            case .erase:
                Text(
                    "Remove all marks, bill figures and \(pending.series.versions.count) saved versions? Copies already shared or saved outside this app remain. You can’t undo this."
                )
            case .remove(let stamp, let restart):
                if let restart {
                    Text(
                        "Exclude both \(stamp.activity.label) at \(stamp.reading) and the return to \(restart.activity.label) at \(restart.reading)? This counts the \(restart.minute - stamp.minute) min between them as \(restart.activity.label). Both readings stay in the private record."
                    )
                } else {
                    Text(
                        "Exclude \(stamp.activity.label) at \(stamp.reading)? Check the surrounding intervals afterwards. The old reading will still appear in the private record."
                    )
                }
            case .choose(_, let version, let number):
                Text(
                    "Use version \(number), saved \(version.occurredAt.formatted()) with \(version.value.shift.marks.count) marks? The other versions remain in history."
                )
            }
        }
    }

    @ViewBuilder private func active(_ series: CrewSeries, _ review: CrewReview) -> some View {
        let log = review.log
        if let current = log.marks.last {
            VStack(alignment: .leading, spacing: 13) {
                HomerEyebrow(title: log.part.label)
                HomerSectionHeading(
                    title: current.activity.label, detail: (log.finished ? "At " : "Since ") + current.reading
                )
                .accessibilityIdentifier("crew.now")
                if let first = log.marks.first, first != current {
                    Text("Started \(first.reading)").font(.footnote)
                }
                if !log.finished {
                    Text("Tap when the activity changes. The last mark stays open until your next one.").font(
                        .subheadline)
                    LazyVGrid(
                        columns: Array(
                            repeating: GridItem(.flexible(), spacing: 10), count: size.isAccessibilitySize ? 1 : 2),
                        spacing: 10
                    ) {
                        ForEach(CrewStampActivity.allKnown.filter { $0 != current.activity }, id: \.self) { next in
                            Button {
                                do {
                                    let stamp = try CrewStamp.capture(next)
                                    save(.edit(series, .mark(stamp)))
                                } catch { problem = MoveWorkspace.message(error) }
                            } label: {
                                Text(next.action).font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.bordered)
                            .accessibilityIdentifier("crew.mark." + next.rawValue)
                        }
                    }
                }
                Button {
                    sheet = .init(series: series, review: review, page: .edit(nil))
                } label: {
                    Label("Add missed time", systemImage: "clock.badge").frame(minHeight: 44)
                }.accessibilityIdentifier("crew.missed")
            }.homerSurface()
        }
        VStack(alignment: .leading, spacing: 9) {
            HomerSectionHeading(title: "\(review.observed.elapsed) min recorded", detail: review.observedText)
            if !log.finished { Text("Only closed intervals are included.").font(.footnote) }
            if series.includesGuide {
                Label("Times from an imported copy. Check the original.", systemImage: "doc").font(.footnote)
            }
        }
        if log.finished || log.bill != .blank {
            CrewComparisonView(review: review)
        }
        if let offer = log.offerId {
            Text("Linked version · " + work.board.crewOffer(offer)).font(.subheadline)
            if work.board.offers.contains(where: { $0.value.baselineId == offer }) {
                Text("Another version refers to these terms. Recheck which one applies.").foregroundStyle(
                    HomerTheme.warning)
            }
        }
        VStack(alignment: .leading, spacing: 6) {
            Button(log.bill == .blank ? "Compare a time charge" : "Edit rate or bill") {
                sheet = .init(series: series, review: review, page: .terms(nil))
            }.buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("crew.bill")
            let rates = work.board.crewRates(for: log)
            if !rates.isEmpty {
                DisclosureGroup("Use an hourly rate from planning") {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(
                            "These rates match this part of the job and offer selection. Review the terms before using a line."
                        ).font(.subheadline)
                        ForEach(rates) { rate in
                            Divider()
                            Text(rate.title).font(.headline)
                            Text(rate.detail).font(.subheadline)
                            Button("Review \(rate.title)") {
                                sheet = .init(series: series, review: review, page: .terms(rate))
                            }
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("crew.rate.\(rate.optionNumber).\(rate.lineNumber)")
                        }
                    }
                }.padding(.vertical, 8)
            }
            Button {
                sheet = .init(series: series, review: review, page: .draft)
            } label: {
                Label("Ask for an itemized bill", systemImage: "text.bubble").frame(minHeight: 44)
            }
            .accessibilityIdentifier("crew.request")
            Button {
                sheet = .init(series: series, review: review, page: .paper)
            } label: {
                Label("Review a private PDF", systemImage: "doc.text").frame(minHeight: 44)
            }
            .accessibilityIdentifier("crew.paper")
            Button {
                money = true
            } label: {
                Label("Log a separate charge or payment", systemImage: "receipt").frame(minHeight: 44)
            }
        }.multilineTextAlignment(.leading)
        VStack(alignment: .leading, spacing: 10) {
            HomerSectionHeading(title: "Time marks", detail: CrewReview.historyNote)
            ForEach(Array(log.marks.enumerated()), id: \.element.minute) { index, stamp in
                Divider()
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(stamp.activity.label).font(.headline)
                        Text(stamp.reading).monospacedDigit().font(.subheadline)
                        Text("\(stamp.source.label) · saved \(stamp.enteredAt.formatted())").font(.footnote)
                        if index + 1 < log.marks.count {
                            Text("\(log.marks[index+1].minute-stamp.minute) min").font(.subheadline.bold())
                        }
                    }
                    Spacer()
                    Menu {
                        Button("Correct this mark") {
                            sheet = .init(series: series, review: review, page: .edit(stamp))
                        }
                        if log.marks.count > 1 {
                            Button(stamp.activity == .end ? "Undo finish" : "Exclude this mark", role: .destructive) {
                                decision = .init(
                                    series: series, change: .remove(stamp, restart: log.restartAfterExcluding(stamp)))
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle").font(.title2).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Change \(stamp.activity.label) at \(stamp.reading)")
                    .accessibilityIdentifier("crew.change.\(index)")
                }
            }
        }
        if !log.retired.isEmpty {
            DisclosureGroup("Earlier readings · \(log.retired.count)") {
                Text("Excluded from the current intervals.").font(.footnote)
                ForEach(log.retired.indices, id: \.self) { index in
                    let old = log.retired[index]
                    DetailPair(name: old.activity.label, value: old.entry).font(.subheadline)
                }
            }
        }
        if series.versions.count > 1 {
            DisclosureGroup("History · \(series.versions.count) versions") {
                ForEach(series.versions.reversed()) { version in
                    DisclosureGroup("\(version.occurredAt.formatted()) · \(version.value.shift.marks.count) marks") {
                        CrewBranch(board: work.board, version: version)
                    }.padding(.vertical, 6)
                }
            }
        }
    }

    private func save(_ command: CrewCommand, erasing: Bool = false) {
        do {
            try work.save(.crew(command))
            if erasing { dismiss() }
        } catch { problem = MoveWorkspace.message(error) }
    }
}

private struct CrewAlternatives: View {
    let board: MoveBoard
    @State private var comparison: CrewResolution
    let select: (CrewResolution, CrewVersion, Int) -> Void

    init(board: MoveBoard, initial: CrewResolution, select: @escaping (CrewResolution, CrewVersion, Int) -> Void) {
        self.board = board
        _comparison = State(initialValue: initial)
        self.select = select
    }

    var body: some View {
        let versions = Array(comparison.series.heads.enumerated())
        VStack(alignment: .leading, spacing: 14) {
            HomerSectionHeading(
                title: "Review competing edits",
                detail:
                    "\(versions.count) versions are saved. Check each one, then choose which to continue. All will stay in the private history."
            )
            if comparison.differences.isEmpty {
                Text("The log details match. These edits were saved separately.")
            } else {
                Text("What differs").font(.headline)
                Text(comparison.differences.joined(separator: " · ")).font(.subheadline).foregroundStyle(
                    HomerTheme.warning)
            }
            if comparison.series.includesGuide {
                Label("Some readings came from an imported copy. Check the original.", systemImage: "doc").font(
                    .footnote)
            }
            ForEach(versions, id: \.element.id) { index, version in
                VStack(alignment: .leading, spacing: 10) {
                    Text("Version \(index+1)").font(.headline)
                    Text("Saved \(version.occurredAt.formatted())").font(.subheadline)
                    CrewBranch(board: board, version: version)
                    Toggle(
                        "I checked version \(index+1)",
                        isOn: Binding(
                            get: { comparison.reviewed.contains(version.id) },
                            set: { comparison.acknowledge(version.id, $0) }
                        )
                    ).accessibilityIdentifier("crew.check.\(index)")
                }.homerSurface()
            }
            if !comparison.ready {
                Text("Reviewed \(comparison.reviewed.count) of \(versions.count). Check all versions to continue.")
                    .font(.subheadline)
            }
            ForEach(versions, id: \.element.id) { index, version in
                Button("Use version \(index+1)") { select(comparison, version, index + 1) }
                    .frame(minHeight: 44).disabled(!comparison.ready)
                    .accessibilityIdentifier("crew.choose.\(index)")
            }
        }
    }
}

private struct CrewBranch: View {
    let board: MoveBoard
    let version: CrewVersion
    var body: some View {
        let log = version.value.shift
        VStack(alignment: .leading, spacing: 7) {
            Text(log.part.label + " · " + (log.finished ? "Finished" : "Open")).font(.subheadline.bold())
            DetailPair(name: "Offer", value: board.crewOffer(log.offerId))
            if let checked = try? CrewReview(log) {
                Text(checked.observedText)
                ForEach(Array(log.marks.enumerated()), id: \.element.minute) { index, mark in
                    DetailPair(name: "\(index+1) · \(mark.activity.label)", value: mark.entry)
                }
                if !log.retired.isEmpty {
                    Text("Earlier readings · excluded").font(.subheadline.bold())
                    ForEach(log.retired.indices, id: \.self) { index in
                        let prior = log.retired[index]
                        DetailPair(name: prior.activity.label, value: prior.entry)
                    }
                }
                Divider()
                ForEach(checked.termsFields, id: \.title) { DetailPair(name: $0.title, value: $0.value) }
            }
        }.font(.footnote)
    }
}

private struct CrewMarkEditor: View {
    let work: MoveWorkspace
    let series: CrewSeries
    @State private var input: CrewTimeInput
    init(work: MoveWorkspace, series: CrewSeries, log: CrewShift, stamp: CrewStamp?) {
        self.work = work
        self.series = series
        _input = State(initialValue: .init(correcting: stamp, near: log.marks.last))
    }
    var body: some View {
        MoveEditor(
            title: input.previous == nil ? "Add missed time" : "Correct a mark",
            save: {
                let stamp = try input.stamp()
                let action: CrewChange = input.previous.map { .correct($0, with: stamp) } ?? .mark(stamp)
                try work.save(.crew(.edit(series, action)))
            }
        ) {
            if let old = input.previous {
                Section("Earlier reading") { Text(old.activity.label + " · " + old.reading) }
            }
            Section {
                CrewTimeFields(input: $input)
            } footer: {
                Text(
                    "Keep a correction between its neighbors. Choose the UTC offset that applied at the time. Earlier readings stay with the log."
                )
            }
        }
    }
}
