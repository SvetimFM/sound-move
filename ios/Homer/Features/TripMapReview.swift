import HomerDomain
import MapKit
import SwiftUI

struct TripMapReview: View {
    let words: TripWords
    let search: TripSearch
    let places: TripPlaces?
    @Binding var streets: Bool
    @Binding var useEstimate: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(words(.streets), isOn: $streets)
                .onChange(of: streets) { clear() }
            Text(
                words(.stopPrivacy)
            )
            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            if let places {
                DetailPair(name: words(.fromPlace), value: places.from.query)
                DetailPair(name: words(.toPlace), value: places.to.query)
                if !places.hasDistinctStops {
                    Text(
                        streets
                            ? words(.samePlace)
                            : words(.sameCity))
                } else if search.lookup.stage == .idle {
                    Button(words(.lookup)) {
                        useEstimate = false
                        search.find(places)
                    }.frame(minHeight: 44).accessibilityIdentifier("trips.lookup")
                    if let message = search.status { Text(words(message)).font(.subheadline) }
                } else if search.lookup.places == places {
                    if search.busy {
                        ProgressView(search.lookup.stage == .finding ? words(.finding) : words(.routing))
                    }
                    if search.lookup.stage == .selecting { choices(places) }
                    if let estimate = search.lookup.answer, let start = search.first, let end = search.last {
                        routes(estimate, start, end)
                    }
                    Button(search.busy ? words(.cancelLookup) : words(.clearLookup), action: clear).frame(minHeight: 44)
                }
            } else {
                Text(
                    streets
                        ? words(.needStreet)
                        : words(.needCity)
                ).font(.subheadline)
            }
        }.padding(.vertical, 8).buttonStyle(.borderless)
    }
    private func clear() {
        useEstimate = false
        search.cancel()
    }

    @ViewBuilder private func choices(_ places: TripPlaces) -> some View {
        let a = search.from.enumerated().map { index, m in CheckedMap.Pin(name: "A\(index+1)", match: m) }
        let b = search.to.enumerated().map { index, m in CheckedMap.Pin(name: "B\(index+1)", match: m) }
        Text(words(.pins)).font(.subheadline)
        CheckedMap(pins: a + b)
        selection("A · " + words(.fromPlace), a, true)
        selection("B · " + words(.toPlace), b, false)
        if search.first != nil, search.last != nil {
            if search.distinct {
                Toggle(words(.pinsOk), isOn: Binding(get: { search.checked }, set: { search.confirm($0) }))
                Text(words(.sendPins)).font(.footnote)
                Button(words(.getRoutes)) { search.route(places) }
                    .frame(minHeight: 44).disabled(!search.checked)
            } else {
                Text(words(.overlap))
            }
        }
    }

    private func selection(_ title: String, _ pins: [CheckedMap.Pin], _ origin: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            ForEach(pins) { pin in
                let chosen = (origin ? search.selectedFrom : search.selectedTo) == pin.id
                Button {
                    search.choose(pin.id, origin: origin)
                } label: {
                    Label(pin.name + " · " + pin.match.title, systemImage: chosen ? "checkmark.circle.fill" : "circle")
                        .multilineTextAlignment(.leading).frame(minHeight: 44)
                }.accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private func routes(_ estimate: CarRoutes, _ start: MapMatch, _ end: MapMatch) -> some View {
        CheckedMap(pins: [.init(name: "A", match: start), .init(name: "B", match: end)], routes: search.routes)
        Text("A · " + start.title).font(.subheadline)
        Text("B · " + end.title).font(.subheadline)
        Text("\(estimate.miles.text) mi · \(estimate.minutes.duration(words))").monospacedDigit().font(.headline)
        Text(estimate.basis).font(.footnote)
        Text(
            words(.ideal)
        ).font(.subheadline)
        ForEach(Array(search.routes.enumerated()), id: \.offset) { index, route in
            VStack(alignment: .leading, spacing: 6) {
                Text("\(words(.route)) \(index+1) · " + route.name).font(.subheadline.bold())
                if route.hasTolls {
                    Label(words(.hasTolls), systemImage: "exclamationmark.triangle").foregroundStyle(
                        HomerTheme.warning)
                }
                ForEach(Array(route.advisoryNotices.enumerated()), id: \.offset) { _, message in
                    Text(verbatim: message).font(.subheadline)
                }
            }
        }
        Toggle(words(.tryRoute), isOn: $useEstimate)
        Text(words(.restore)).font(.footnote)
    }
}
