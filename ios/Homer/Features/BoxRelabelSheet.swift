import HomerDomain
import SwiftUI

struct BoxRelabelSheet: View {
    @Environment(AppEnvironment.self) private var app
    let review: BoxRelabel
    let saved: (BoxProjection) -> Void
    @State private var matched = false

    var body: some View {
        let carton = review.carton
        MoveEditor(
            title: "Change one label", button: "Use \(review.replacement)", enabled: matched,
            save: {
                guard app.household?.id == review.householdID else { throw BoxLabelError.stale }
                let fresh = try app.store.relabelBox(review, matched: matched, context: app.context())
                app.triggerSync()
                saved(fresh)
            }
        ) {
            Section {
                LabeledContent("Current number", value: String(review.original))
                LabeledContent("New number", value: String(review.replacement))
                Text(
                    "Only this number will change. Replace the printed number or write the new one by hand. The existing QR code will still identify this carton."
                )
                .font(.subheadline)
            }
            Section(carton.location.title) {
                Text(carton.location.explanation)
                if let note = carton.note { Text("Description · " + note) }
                if carton.fragile { Label("Fragile", systemImage: "wineglass") }
                Text("Pickup · " + carton.pickup)
                Text("Delivery · " + carton.delivery)
                if carton.unavailable > 0 {
                    Label(
                        "Some links are unavailable. Check the carton itself.", systemImage: "exclamationmark.triangle"
                    )
                    .foregroundStyle(HomerTheme.warning)
                }
            }
            if !carton.pieces.isEmpty {
                Section("Linked items") {
                    ForEach(carton.pieces) { item in
                        VStack(alignment: .leading) {
                            Text(item.title)
                            if item.needsReview {
                                Text(item.explanation).font(.footnote).foregroundStyle(HomerTheme.warning)
                            }
                        }
                    }
                }
            }
            Section {
                Toggle("I matched the carton to this record", isOn: $matched)
                    .accessibilityIdentifier("box.match")
            } footer: {
                Text(
                    "Compare the QR code, photos or contents. If the records look alike and you can’t tell which one is here, go back without changing a number."
                )
            }
        }
    }
}
