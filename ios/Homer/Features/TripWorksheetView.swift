import HomerDomain
import SwiftUI

/// Available as a scratchpad before creating a move. A move can also supply
/// two addresses for a separate, opt-in car lookup. No save or export path.
struct TripButton: View {
    var work: MoveWorkspace? = nil
    @State private var open = false

    var body: some View {
        Button {
            open = true
        } label: {
            Label("Plan your trips", systemImage: "car")
                .frame(minHeight: 44)
        }.accessibilityIdentifier("trips.open")
            .openSheet(isPresented: $open) { TripWorksheetView(work: work) }
    }
}

struct TripWorksheetView: View {
    let work: MoveWorkspace?
    @State private var spanish: Bool
    private var words: TripWords { TripWords(spanish: spanish) }

    init(work: MoveWorkspace?, spanish: Bool = false) {
        self.work = work
        _spanish = State(initialValue: spanish)
    }

    @State private var trip = TripWorksheet()
    @State private var search = TripSearch()
    @State private var streets = false
    @State private var expanded = false
    @State private var useEstimate = false
    @FocusState private var focused: Bool
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.dismiss) private var dismiss
    @AccessibilityFocusState private var outcome: Bool

    private var places: TripPlaces? { work.flatMap { TripPlaces($0.board, useStreets: streets) } }
    private var car: CarRoutes? {
        guard useEstimate, expanded, let places, places == search.lookup.places else { return nil }
        return search.lookup.answer
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                Form {
                    Section {
                        Button(words(.language)) { spanish.toggle() }
                            .accessibilityIdentifier("trips.language")
                        field(words(.loads), "loads", $trip.loads)
                        Toggle(words(.returnAfter), isOn: $trip.returnAfter)
                    } header: {
                        Text(words(.oneVehicle))
                    } footer: {
                        Text(
                            words(.countLoads) + " " + words(.clearHint)
                        )
                    }
                    if work != nil {
                        Section {
                            DisclosureGroup(words(.carHeading), isExpanded: $expanded) {
                                TripMapReview(
                                    words: words, search: search, places: places, streets: $streets,
                                    useEstimate: $useEstimate)
                            }.onChange(of: expanded) { if !expanded { clearMap() } }
                        } footer: {
                            Text(words(.carPrivacy))
                        }
                    }
                    Section {
                        if let car {
                            DetailPair(name: words(.carDrive), value: car.minutes.duration(words))
                            DetailPair(name: words(.carDistance), value: "\(car.miles.text) mi")
                            Button(words(.own)) { useEstimate = false }
                        } else {
                            pair(words(.minutes), "minutes", $trip.minutes)
                            pair(words(.miles), "miles", $trip.miles)
                        }
                        pair(words(.handling), "handling", $trip.handling)
                    } header: {
                        Text(words(.loaded))
                    } footer: {
                        Text(
                            words(.range)
                        )
                    }
                    if trip.showsReturn {
                        Section {
                            Toggle(words(.differentReturn), isOn: $trip.differentReturn)
                            if trip.differentReturn {
                                pair(words(.backMinutes), "backMinutes", $trip.backMinutes)
                                pair(words(.backMiles), "backMiles", $trip.backMiles)
                            }
                        } header: {
                            Text(words(.oneReturn))
                        } footer: {
                            Text(
                                trip.differentReturn
                                    ? words(.returnHint)
                                    : words(.sameReturn)
                            )
                        }
                    }
                    Section {
                        pair(words(.extraMinutes), "extraMinutes", $trip.extraMinutes)
                        pair(words(.extraMiles), "extraMiles", $trip.extraMiles)
                    } header: {
                        Text(words(.once))
                    } footer: {
                        Text(words(.extras))
                    }
                    Section {
                        field(words(.availableHint), "available", $trip.available)
                    } footer: {
                        Text(words(.limitHint))
                    }
                    Section {
                        calculation.id("time").accessibilityFocused($outcome)
                        Button(words(.clear)) {
                            focused = false
                            clearMap()
                            streets = false
                            expanded = false
                            trip = .init()
                        }.accessibilityIdentifier("trips.clear")
                    } header: {
                        Text(car == nil ? words(.yours) : words(.usingMap))
                    } footer: {
                        Text(
                            words(.decisions) + " " + words(.clearHint)
                        )
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                .scrollContentBackground(.hidden)
                .homerScreen()
                .navigationTitle(words(.title))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(words(.close)) {
                            clearMap()
                            dismiss()
                        }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button(words(.see)) {
                            focused = false
                            scroll.scrollTo("time", anchor: .top)
                            outcome = true
                        }.accessibilityIdentifier("trips.result")
                    }
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button(words(.done)) { focused = false }
                    }
                }
            }
        }
        .onChange(of: work?.board.origin?.address) { reset() }
        .onChange(of: work?.board.destination?.address) { reset() }
        .onChange(of: phase) { if phase != .active { reset() } }
        .onDisappear { reset() }
    }

    private func clearMap() {
        search.cancel()
        useEstimate = false
    }

    private func reset() {
        clearMap()
        streets = false
        expanded = false
    }

    private func entry(_ label: String, _ id: String, _ binding: Binding<String>, _ hint: String) -> some View {
        TextField(hint, text: binding)
            .keyboard(.numberPad).monospacedDigit().focused($focused)
            .frame(minHeight: 44)
            .accessibilityLabel(label).accessibilityIdentifier("trips." + id)
    }
    private func field(_ label: String, _ id: String, _ binding: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.subheadline)
            entry(label, id, binding, words(.whole))
        }
    }
    private func pair(_ label: String, _ id: String, _ pair: Binding<TripWorksheet.Pair>) -> some View {
        let layout =
            size.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: 12))
        return VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.subheadline)
            layout {
                entry(label + ", " + words(.lowLabel), id, pair.low, words(.low))
                entry(label + ", " + words(.highLabel), id + "High", pair.high, words(.high))
            }
        }
    }

    @ViewBuilder private var calculation: some View {
        switch Result(catching: { try trip.calculate(using: car) }) {
        case .failure(let error):
            Label((error as? TripProblem)?.message(words) ?? words(.badTime), systemImage: "info.circle")
                .accessibilityIdentifier("trips.incomplete")
        case .success(let result):
            VStack(alignment: .leading, spacing: 10) {
                Text(result.detail(words)).font(.headline)
                Text(result.hasCompleteTime ? words(.time) : words(.timeSoFar)).font(.subheadline)
                Text(result.elapsed?.duration(words) ?? words(.unknown)).font(HomerTheme.heading).monospacedDigit()
                    .accessibilityIdentifier("trips.total")
                if let margin = result.margin(words) {
                    Text(margin).font(.headline).monospacedDigit()
                        .accessibilityIdentifier("trips.margin")
                }
                if result.status == .over || result.status == .tight {
                    Label(result.status.message(words), systemImage: "exclamationmark.triangle").foregroundStyle(
                        HomerTheme.warning)
                } else {
                    Text(result.status.message(words))
                }
                if let time = result.elapsed { DetailPair(name: words(.counted), value: time.text) }
                if let available = result.available { DetailPair(name: words(.available), value: String(available)) }
                if let driving = result.driving { DetailPair(name: words(.driving), value: driving.duration(words)) }
                if let handling = result.handling {
                    DetailPair(name: words(.allHandling), value: handling.duration(words))
                }
                if let extra = result.extra { DetailPair(name: words(.extra), value: extra.duration(words)) }
                if let mileage = result.mileage { DetailPair(name: words(.mileage), value: mileage.text) }
                let remaining = result.explanation(words)
                if !remaining.isEmpty { Text(remaining).font(.subheadline) }
                Text(words(.basis)).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                if let car = result.car {
                    Text(car.basis(words)).font(.footnote)
                    if car.hasTolls { Label(words(.tolls), systemImage: "exclamationmark.triangle") }
                    Text(words(.carCheck)).font(.footnote)
                }
            }
        }
    }
}
