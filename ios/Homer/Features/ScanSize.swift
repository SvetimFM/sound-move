import HomerContracts
import HomerDomain
import SwiftUI

/// The unit choice belongs to one view. Opening another result starts in feet.
struct ScanUnits: View {
    @Binding var unit: RoomMeasurement

    var body: some View {
        Menu {
            Picker("Measurement units", selection: $unit) {
                ForEach(RoomMeasurement.allCases, id: \.self) { option in
                    Text(verbatim: option.rawValue).tag(option)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label("Units · \(unit.rawValue)", systemImage: "ruler")
                .font(.body.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44)
        }
        .menuIndicator(.visible)
        .accessibilityLabel("Measurement units")
        .accessibilityValue(unit.rawValue)
        .accessibilityHint("Changes how measurements appear in this scan.")
        .accessibilityIdentifier("survey.units")
    }
}

struct ScanLayout: View {
    let dimensions: RoomPlanDimensions?
    let surfaces: [RoomPlanSurface]
    let unit: RoomMeasurement
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let size = dimensions, size.widthFt > 0 && size.lengthFt > 0 {
                let floor = unit.floor(size, locale: locale)
                Text("Floor bounds · \(floor.value)")
                    .accessibilityLabel("Floor bounds, \(floor.spoken)")
                    .accessibilityIdentifier("survey.floor")
                Text("This rectangle can include space outside the room or miss another section. Check the usable space by hand.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            } else {
                Text("No single floor size available.").foregroundStyle(HomerTheme.secondaryInk)
            }
            if let size = dimensions, size.wallHeightFt > 0 {
                let wall = unit.tallestWall(size, locale: locale)
                Text("Tallest recorded wall · \(wall.value)")
                    .accessibilityLabel("Tallest recorded wall, \(wall.spoken)")
            }
            if !surfaces.isEmpty {
                DisclosureGroup("Walls and openings (\(surfaces.count))") {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Width × height").font(.caption)
                        ForEach(surfaces.indices, id: \.self) { index in
                            let face = surfaces[index]
                            let name = face.kind.rawValue.capitalized
                            let size = unit.surface(face, locale: locale)
                            Text("\(name) · \(size.value)")
                                .accessibilityLabel("\(name) \(index + 1), \(size.spoken)")
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.frame(minHeight: 44)
            }
        }
        .font(.subheadline)
        .foregroundStyle(HomerTheme.secondaryInk)
    }
}
