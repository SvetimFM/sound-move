import Foundation
import HomerDomain
import MapKit

/// A search result can be viewed alongside an Apple map. No conversion to
/// a saved home, attachment, log entry, lookup history or contact.
@MainActor
struct MapMatch: Identifiable {
    let id = UUID()
    let item: MKMapItem
    let title: String

    var coordinate: CLLocationCoordinate2D { item.location.coordinate }

    init?(_ item: MKMapItem) {
        guard !item.isCurrentLocation, CLLocationCoordinate2DIsValid(item.location.coordinate),
            let label = item.address?.fullAddress ?? item.name,
            !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return nil }
        title = label
        self.item = item
    }

    /// For checking the selected pin only. No copy of the pin enters the
    /// address form or the event log. Missing regions require manual review.
    func corresponds(to stop: TripPlaces.Stop) -> Bool {
        let hint = item.addressRepresentations
        let preview = PostalEntry(
            street: item.address?.shortAddress, city: hint?.cityName,
            country: hint?.region?.identifier, context: hint?.cityWithContext(.short),
            fullAddress: hint?.fullAddress(includingRegion: false, singleLine: false),
            latitude: nil, longitude: nil)
        return stop.consistent(with: preview)
    }
}

@MainActor @Observable
final class AddressSearchViewModel {
    private(set) var suggestions: [MapMatch] = []
    private(set) var status: String?
    private(set) var busy = false
    @ObservationIgnored private var search: MKGeocodingRequest?

    func cancel() {
        let old = search
        search = nil
        old?.cancel()
        busy = false
        suggestions = []
        status = nil
    }

    func find(_ entry: PostalEntry) {
        cancel()
        #if HOMER_REHEARSAL
        status = "The practice app stays offline. Check the address in the form."
        #else
        guard let input = entry.mapQuery, let request = MKGeocodingRequest(addressString: input) else {
            status = "Check the street and city or continue without Maps."
            return
        }
        search = request
        busy = true
        Task { @MainActor [weak self] in
            guard self?.search === request else { return }
            let items = try? await request.mapItems
            guard let self, self.search === request else { return }
            self.search = nil
            self.busy = false
            guard let items else {
                self.status = "Maps is unavailable. You can fill in the form offline."
                return
            }
            self.suggestions = Array(items.compactMap { MapMatch($0) }.prefix(5))
            if self.suggestions.isEmpty {
                self.status = "No address matches. Check the street or continue without Maps."
            }
        }
        #endif
    }
}
