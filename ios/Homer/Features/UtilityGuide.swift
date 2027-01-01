import Foundation
import HomerContracts
import HomerDomain
import SwiftUI

struct UtilitiesButton: View {
    var work: MoveWorkspace?
    var home: UtilityHome?
    @State private var showing = false

    var body: some View {
        Button {
            showing = true
        } label: {
            Label(home?.action ?? UtilityWords()[.launch], systemImage: "bolt.house")
                .frame(minHeight: 44)
        }
        .accessibilityIdentifier("utilities." + (home?.rawValue ?? "open"))
        .openSheet(isPresented: $showing) { UtilityGuide(work: work, home: home ?? .old) }
    }
}

/// Advice can be used without a move or a network connection. Only the
/// separate date editor can write anything to the household.
struct UtilityGuide: View {
    let work: MoveWorkspace?
    @Environment(\.dismiss) private var dismiss
    @State private var spanish = false
    @State private var review: UtilityReview
    @State private var editing: UtilityStop?
    @State private var reading = false
    private var text: UtilityWords { .init(spanish: spanish) }
    private var selectedHome: UtilityWords.Phrase { review.home == .old ? .old : .new }

    init(work: MoveWorkspace?, home: UtilityHome, spanish: Bool = false) {
        self.work = work
        _spanish = State(initialValue: spanish)
        _review = State(initialValue: .init(home))
    }

    var body: some View {
        NavigationStack {
            Form {
                language
                payment
                questions
                plan
                assistance
            }
            .scrollContentBackground(.hidden).homerScreen()
            .navigationTitle(text[.title]).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { close }
            }
            .navigationDestination(isPresented: $reading) {
                checklist
            }
            .openSheet(item: $editing) { stop in
                if let work {
                    UtilityDateEditor(work: work, source: stop, spanish: spanish)
                }
            }
        }
        .environment(\.locale, Locale(identifier: spanish ? "es_US" : "en_US"))
        .environment(\.calendar, Calendar(identifier: .gregorian))
    }

    private var close: some View {
        Button(text[.close]) { dismiss() }.accessibilityIdentifier("utilities.close")
    }

    private var language: some View {
        Button(spanish ? "English" : "En español") { spanish.toggle() }
            .frame(minHeight: 44)
            .accessibilityIdentifier("utilities.language")
    }

    @ViewBuilder private func official(_ key: UtilityWords.Phrase) -> some View {
        if let url = UtilityWords.link(key) {
            Link(destination: url) {
                Label(text[key], systemImage: "arrow.up.right.square").frame(minHeight: 44)
            }
        }
    }

    private var payment: some View {
        Section {
            Label(text[.scam], systemImage: "phone.down").font(.headline)
                .foregroundStyle(HomerTheme.warning)
            Text(text[.pause])
            Text(text[.callback])
            if let url = URL(string: "tel:+1" + UtilityWords.phone) {
                Link(destination: url) {
                    Label(text[.customerService] + " · " + UtilityWords.phone, systemImage: "phone")
                        .frame(minHeight: 44)
                }.accessibilityIdentifier("utilities.phone")
            }
            official(.scamSource)
        }
    }

    private var assistance: some View {
        Section {
            Text(text[.support])
            official(.billHelp)
        } header: {
            Text(text[.cityHeading])
        } footer: {
            Text(text[.disclaimer])
        }
    }

    @ViewBuilder private var questions: some View {
        Section {
            Text(text[selectedHome]).font(.title3.bold())
            Button(text[review.home == .old ? .checkNew : .checkOld]) {
                review = .init(review.home == .old ? .new : .old)
            }.frame(minHeight: 44).accessibilityIdentifier("utilities.other")
        } footer: {
            Text(text[.switchNotice] + " " + text[.temporary])
        }
        Section {
            Text(text[.privacy])
            Picker(text[.role], selection: $review.role) {
                ForEach(UtilityReview.Role.allCases, id: \.self) { value in Text(text[value.phrase]).tag(value) }
            }.accessibilityIdentifier("utilities.role")
            Picker(text[.electric], selection: $review.electric) {
                ForEach(UtilityReview.Electric.allCases, id: \.self) { value in Text(text[value.phrase]).tag(value) }
            }.accessibilityIdentifier("utilities.electric")
            Picker(text[.payer], selection: $review.payer) {
                ForEach(UtilityReview.Payer.allCases, id: \.self) { value in Text(text[value.phrase]).tag(value) }
            }.accessibilityIdentifier("utilities.payer")
            Picker(text[.water], selection: $review.water) {
                ForEach(UtilityReview.Water.allCases, id: \.self) { value in Text(text[value.phrase]).tag(value) }
            }.accessibilityIdentifier("utilities.water")
            Button(text[.checklist]) { reading = true }.buttonStyle(HomerPrimaryButtonStyle())
                .accessibilityIdentifier("utilities.steps")
        }
    }

    @ViewBuilder private var plan: some View {
        if let work {
            let stop = UtilityStop(work.board, home: review.home)
            Section {
                if stop.disputed {
                    Text(text[.conflict]).foregroundStyle(HomerTheme.warning)
                } else {
                    if let day = stop.date {
                        UtilityDayLine(name: text[.previousDate], day: day)
                    } else {
                        Text(text[.fallback])
                    }
                    if let reminder = stop.reminder {
                        UtilitySuggestion(text: text, day: reminder)
                    }
                    Button(text[stop.date == nil ? .beginDay : .editDate]) { editing = stop }
                        .frame(minHeight: 44).accessibilityIdentifier("utilities.date")
                }
            } header: {
                Text(text[selectedHome] + " · " + text[.dateHeading])
            } footer: {
                Text(text[.timing])
            }
        }
    }

    private func section(_ key: UtilityWords.Phrase, _ rows: [UtilityWords.Phrase]) -> some View {
        Section(text[key]) {
            ForEach(rows, id: \.self) { word in Text(text[word]).textSelection(.enabled) }
        }
    }

    private var checklist: some View {
        let steps = review.steps
        return Form {
            language
            section(.ask, steps.ask)
            section(.powerHeading, steps.power)
            section(.waterHeading, steps.water)
            section(.finish, [.proof])
            if !steps.links.isEmpty {
                Section {
                    ForEach(steps.links, id: \.self) { key in official(key) }
                }
            }
            plan
            payment
            assistance
            Button(text[.change]) { reading = false }.frame(minHeight: 44)
                .accessibilityIdentifier("utilities.change")
        }.scrollContentBackground(.hidden).homerScreen()
            .navigationTitle(text[review.home == .old ? .leaving : .arriving])
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { close } }
    }
}

private struct UtilitySuggestion: View {
    let text: UtilityWords
    let day: CalendarDate
    var body: some View {
        if day.description < CalendarDate.civil(Date()).description {
            DetailPair(name: text[.reminder], value: text[.startNow])
        } else {
            UtilityDayLine(name: text[.reminder], day: day)
        }
    }
}

private struct UtilityDayLine: View {
    let name: String
    let day: CalendarDate
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.caption).foregroundStyle(HomerTheme.secondaryInk)
            Text(day.noon(zone: .gmt), format: .dateTime.weekday(.wide).month(.wide).day().year())
                .font(.headline).fixedSize(horizontal: false, vertical: true)
        }.environment(\.timeZone, .gmt).accessibilityElement(children: .combine)
    }
}

struct UtilityDateEditor: View {
    let work: MoveWorkspace
    @State private var stop: UtilityStop
    @State private var day: CalendarDate?
    @State private var spanish: Bool
    @State private var preview = false
    @State private var problem: UtilityWords.Phrase?
    @Environment(\.dismiss) private var dismiss
    private let expected: UUID?
    private var text: UtilityWords { .init(spanish: spanish) }
    private var valid: Bool {
        guard !stop.disputed, expected == stop.bookingID else { return false }
        return stop == UtilityStop(work.board, home: stop.home)
    }
    init(work: MoveWorkspace, source: UtilityStop, spanish: Bool = false, expected: UUID? = nil) {
        self.work = work
        _spanish = State(initialValue: spanish)
        _stop = State(initialValue: source)
        self.expected = expected ?? source.bookingID
    }

    var body: some View {
        NavigationStack {
            Form {
                Button(spanish ? "English" : "En español") { spanish.toggle() }
                    .frame(minHeight: 44).accessibilityIdentifier("utilities.dayLanguage")
                Section(text[stop.home == .old ? .old : .new]) {
                    if let earlier = stop.date { UtilityDayLine(name: text[.previousDate], day: earlier) }
                    if !valid {
                        Text(text[.stale]).foregroundStyle(HomerTheme.warning)
                    } else if preview, let day {
                        UtilityDayLine(name: text[.day], day: day)
                        UtilitySuggestion(text: text, day: day.shifted(-14))
                        if let truck = stop.truck {
                            UtilityDayLine(name: text[stop.home == .old ? .loadDay : .unloadDay], day: truck)
                        }
                        Text(text[.timing])
                        Text(text[.dateSeparate])
                        Text(text[.disclaimer])
                        Button(text[.back]) {
                            preview = false
                            problem = nil
                        }.frame(minHeight: 44).accessibilityIdentifier("utilities.dayBack")
                    } else {
                        Text(text[.dateIntro])
                        Toggle(
                            text[.chooseDate],
                            isOn: Binding(get: { day != nil }, set: { day = $0 ? .civil(Date()) : nil })
                        )
                        .accessibilityIdentifier("utilities.addDay")
                        if let chosen = day {
                            DatePicker(
                                text[.day],
                                selection: Binding(
                                    get: { chosen.noon(zone: .gmt) }, set: { day = .civil($0, zone: .gmt) }),
                                in: CalendarDate(year: 1900, month: 1, day: 1).noon(
                                    zone: .gmt)...CalendarDate(year: 2199, month: 12, day: 31).noon(zone: .gmt),
                                displayedComponents: .date
                            )
                            .accessibilityIdentifier("utilities.dayPicker")
                            if chosen == stop.date {
                                Text(text[.invalid]).foregroundStyle(HomerTheme.warning)
                            }
                        }
                    }
                }
                if valid {
                    if let problem { Text(text[problem]).foregroundStyle(HomerTheme.warning) }
                    Button(text[preview ? .saveDay : .reviewDate]) {
                        guard let day, day != stop.date else { return }
                        if preview { save(day) } else { preview = true }
                    }
                    .buttonStyle(HomerPrimaryButtonStyle())
                    .disabled(day == nil || day == stop.date)
                    .accessibilityIdentifier(preview ? "utilities.saveDay" : "utilities.reviewDay")
                }
            }
            .scrollContentBackground(.hidden).homerScreen()
            .navigationTitle(text[.dateHeading]).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(text[.close]) { dismiss() }.accessibilityIdentifier("utilities.dayClose")
                }
            }
        }
        .environment(\.locale, Locale(identifier: spanish ? "es_US" : "en_US"))
        .environment(\.calendar, Calendar(identifier: .gregorian))
        .environment(\.timeZone, .gmt)
    }
    private func save(_ value: CalendarDate) {
        do {
            try work.save(.utilityDay(stop, value))
            dismiss()
        } catch MoveInputError.reference { problem = .stale } catch UtilityDateError.change { problem = .invalid } catch
        { problem = .failure }
    }
}
