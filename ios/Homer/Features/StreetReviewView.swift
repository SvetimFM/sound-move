import HomerContracts
import HomerDomain
import SwiftUI

struct StreetButton: View {
    var work: MoveWorkspace?
    var task: MoveTask?
    @State private var showing = false

    var body: some View {
        Button {
            showing = true
        } label: {
            Label(task?.streetAction ?? StreetWords()[.launch], systemImage: "parkingsign.circle")
                .frame(minHeight: 44)
        }
        .accessibilityIdentifier(task.map { "street." + $0.id } ?? "street.open")
        .openSheet(isPresented: $showing) { StreetReviewView(work: work, stop: task?.street) }
    }
}

/// All answers belong to this presentation. No permit, phone number,
/// street address, exact appointment or use of the links is recorded.
struct StreetReviewView: View {
    let work: MoveWorkspace?
    @Environment(\.dismiss) private var dismiss
    @State private var spanish = false
    @State private var review: StreetReview
    @State private var day: CalendarDate?
    @State private var suggested: StreetStop?
    @State private var time = ""
    @FocusState private var editingTime: Bool

    init(work: MoveWorkspace?, stop: StreetStop?, spanish: Bool = false) {
        self.work = work
        _spanish = State(initialValue: spanish)
        _review = State(initialValue: StreetReview(equipment: stop?.container == true ? .container : .unsure))
    }

    private var text: StreetWords { StreetWords(spanish: spanish) }
    private var stops: [StreetStop] { work?.board.streetStops ?? [] }
    var body: some View {
        let plan = review.path.plan
        NavigationStack {
            Form {
                Section {
                    Button(spanish ? "English" : "En español") { spanish.toggle() }
                        .frame(minHeight: 44).accessibilityIdentifier("street.language")
                    Text(text[.intro]).font(.subheadline)
                    Picker(text[.city], selection: $review.city) {
                        ForEach(StreetReview.City.allCases, id: \.self) { c in Text(text[c.phrase]).tag(c) }
                    }.accessibilityIdentifier("street.city")
                    if review.city == .inside {
                        Picker(text[.equipment], selection: $review.equipment) {
                            ForEach(StreetReview.Equipment.allCases, id: \.self) { e in Text(text[e.phrase]).tag(e) }
                        }.accessibilityIdentifier("street.equipment")
                        Picker(text[.space], selection: $review.space) {
                            ForEach(StreetReview.Space.allCases, id: \.self) { p in Text(text[p.phrase]).tag(p) }
                        }.accessibilityIdentifier("street.space")
                    }
                }
                Section(text[.instructions]) {
                    if let first = plan.steps.first {
                        Text(text[first]).font(.headline).fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(plan.calls, id: \.self) { k in
                        if let number = StreetWords.number(k), let target = URL(string: "tel:" + number) {
                            Link(destination: target) {
                                Label(text[k] + " · " + number, systemImage: "phone").frame(minHeight: 44)
                            }
                        }
                    }
                }
                if let clock = plan.clock { clockFields(clock) }
                if plan.steps.count > 1 {
                    Section {
                        ForEach(Array(plan.steps.dropFirst()), id: \.self) { step in Text(text[step]) }
                    }
                }
                if !plan.links.isEmpty {
                    Section {
                        ForEach(plan.links, id: \.self) { key in
                            if let url = StreetWords.link(key) {
                                Link(destination: url) {
                                    Label(text[key], systemImage: "arrow.up.right.square").frame(minHeight: 44)
                                }
                            }
                        }
                    } header: {
                        Text(text[.details])
                    } footer: {
                        Text(text[.privacy])
                    }
                }
            }
            .onChange(of: stops) {
                if let suggested, !stops.contains(suggested) {
                    self.suggested = nil
                    day = nil
                    time = ""
                }
            }
            .onChange(of: review) {
                suggested = nil
                day = nil
                time = ""
                editingTime = false
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollContentBackground(.hidden).homerScreen()
            .navigationTitle(text[.title]).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(text[.done]) { dismiss() }.accessibilityLabel(text[.close])
                        .accessibilityIdentifier("street.close")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(text[.done]) { editingTime = false }
                }
            }
        }
        .environment(\.locale, Locale(identifier: spanish ? "es_US" : "en_US"))
        .environment(\.calendar, Calendar(identifier: .gregorian))
        .environment(\.timeZone, StreetReview.zone)
        .privacySensitive()
    }

    private func clockFields(_ clock: StreetReview.Clock) -> some View {
        Section {
            Text(text[.dateNote]).font(.subheadline)
            ForEach(stops, id: \.side) { stop in
                if let value = stop.day {
                    let label = text[stop.side == .pickup ? .usePickup : .useDelivery]
                    Button(label + " · " + value.description) {
                        suggested = stop
                        day = value
                        time = ""
                    }.frame(minHeight: 44).accessibilityIdentifier("street.use." + stop.side.rawValue)
                }
            }
            Toggle(
                text[.date],
                isOn: Binding(
                    get: { day != nil },
                    set: { on in
                        suggested = nil
                        day = on ? CalendarDate.civil(Date(), zone: StreetReview.zone) : nil
                        time = ""
                    })
            ).accessibilityIdentifier("street.date")
            if let day {
                DatePicker(
                    text[.date],
                    selection: Binding(
                        get: { day.noon(zone: StreetReview.zone) },
                        set: {
                            suggested = nil
                            self.day = CalendarDate.civil($0, zone: StreetReview.zone)
                        }), displayedComponents: .date)
                TextField(text[.time], text: $time).keyboard(.numberPad)
                    .autocorrectionDisabled().writingToolsBehavior(.disabled).focused($editingTime)
                    .accessibilityIdentifier("street.time")
                Text(text[.example]).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
            TimelineView(.periodic(from: .now, by: 60)) { context in
                let times = StreetReview.timing(clock, day: day, time: StreetReview.entry(time), now: context.date)
                VStack(alignment: .leading, spacing: 10) {
                    if let status = times.status {
                        if status == .datesOpen {
                            Text(text[status])
                        } else {
                            Label(text[status], systemImage: "clock.badge.exclamationmark")
                                .foregroundStyle(HomerTheme.warning)
                        }
                    }
                    if let start = times.localStart, let apply = times.application {
                        Text(text[.timing]).font(.headline)
                        DetailPair(name: text[.localStart], value: start)
                        if let target = times.postTarget { DetailPair(name: text[.postTarget], value: target) }
                        DetailPair(name: text[.application], value: apply)
                    }
                }
            }
            if clock != .zone { Text(text[clock == .box ? .boxSigns : .signs]) }
            Text(text[.notice])
        } header: {
            Text(text[.optional])
        } footer: {
            Text(text[.timingNote])
        }
    }
}
