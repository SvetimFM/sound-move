import MapKit
import SwiftUI

/// Keep attribution, zoom, place labels and results on the same Apple map.
/// Changing the selected route resets the viewport to both endpoints.
struct CheckedMap: View {
    struct Pin: Identifiable {
        let name: String
        let match: MapMatch
        var id: UUID { match.id }
    }
    let pins: [Pin]
    var routes: [MKRoute] = []

    var body: some View {
        Map {
            ForEach(pins) { pin in
                Marker(pin.name, coordinate: pin.match.coordinate)
            }
            ForEach(Array(routes.enumerated()), id: \.offset) { index, route in
                MapPolyline(route)
                    .stroke(
                        index == 0 ? Color.blue : HomerTheme.accent,
                        style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: index == 0 ? [] : [9, 5]))
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .id(pins.map(\.id.uuidString).joined() + String(routes.count))
        .frame(maxWidth: .infinity, minHeight: 250, idealHeight: 270, maxHeight: 310)
    }
}
