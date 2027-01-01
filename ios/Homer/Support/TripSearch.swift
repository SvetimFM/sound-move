import Foundation
import HomerDomain
import MapKit

/// An expiring, in-view session. Each action has its own token, including
/// repeated searches for identical text. Scene and form changes call cancel().
@MainActor @Observable
final class TripSearch {
    private(set) var lookup = TripLookup()
    private(set) var from: [MapMatch] = []
    private(set) var to: [MapMatch] = []
    private(set) var routes: [MKRoute] = []
    private(set) var status: TripWords.Phrase?
    private(set) var selectedFrom: UUID?
    private(set) var selectedTo: UUID?
    private(set) var checked = false

    @ObservationIgnored private var geocoder: MKGeocodingRequest?
    @ObservationIgnored private var directions: MKDirections?

    var first: MapMatch? { from.first { $0.id == selectedFrom } }
    var last: MapMatch? { to.first { $0.id == selectedTo } }
    var distinct: Bool {
        guard let first, let last else { return false }
        return first.item.location.distance(from: last.item.location) >= 1
    }
    var busy: Bool { lookup.stage == .finding || lookup.stage == .routing }

    func cancel() {
        lookup.cancel()
        geocoder?.cancel()
        directions?.cancel()
        directions = nil
        geocoder = nil
        from = []
        to = []
        routes = []
        status = nil
        selectedFrom = nil
        selectedTo = nil
        checked = false
    }
    private func fail(_ id: UUID, _ reason: TripWords.Phrase) {
        guard lookup.fail(id) else { return }
        cancel()
        status = reason
    }

    func find(_ places: TripPlaces) {
        cancel()
        #if HOMER_REHEARSAL
        status = .offline
        #else
        guard let key = lookup.start(places) else { return }
        // Request the second stop only if the first succeeded and the sheet
        // is still open. No queries on edit or in response to app lifecycle.
        Task { @MainActor [weak self] in
            guard let a = await self?.matches(places.from, id: key) else { return }
            guard let b = await self?.matches(places.to, id: key) else { return }
            guard let self, self.lookup.found(key) else { return }
            self.from = a
            self.to = b
        }
        #endif
    }

    #if !HOMER_REHEARSAL
    private func matches(_ stop: TripPlaces.Stop, id: UUID) async -> [MapMatch]? {
        guard lookup.isFinding(id) else { return nil }
        guard let request = MKGeocodingRequest(addressString: stop.query) else {
            fail(id, .checkAddress)
            return nil
        }
        geocoder = request
        let items = try? await request.mapItems
        guard geocoder === request else { return nil }
        geocoder = nil
        guard let items else {
            fail(id, .mapUnavailable)
            return nil
        }
        let choices = items.compactMap { MapMatch($0) }.filter { $0.corresponds(to: stop) }
        guard !choices.isEmpty else {
            fail(id, .noStops)
            return nil
        }
        return Array(choices.prefix(4))
    }
    #endif

    func choose(_ id: UUID, origin: Bool) {
        guard lookup.stage == .selecting else { return }
        if origin { selectedFrom = id } else { selectedTo = id }
        checked = false
    }
    func confirm(_ value: Bool) {
        checked = lookup.stage == .selecting && distinct && value
    }

    func route(_ places: TripPlaces) {
        #if !HOMER_REHEARSAL
        guard let start = first, let end = last, distinct,
            let key = lookup.route(places, checked: checked)
        else { return }
        let spec = MKDirections.Request()
        spec.source = start.item
        spec.destination = end.item
        spec.transportType = .automobile
        spec.requestsAlternateRoutes = true
        let request = MKDirections(request: spec)
        directions = request
        Task { @MainActor [weak self] in
            guard self?.directions === request else { return }
            let response = try? await request.calculate()
            guard let self, self.directions === request else { return }
            self.directions = nil
            do {
                let routes = response?.routes.filter { $0.transportType == .automobile } ?? []
                let estimate = try CarRoutes(routes.map { ($0.distance, $0.expectedTravelTime, $0.hasTolls) })
                guard self.lookup.received(key, result: estimate) else { return }
                self.routes = routes
            } catch {
                self.fail(key, .noRoute)
            }
        }
        #endif
    }
}
