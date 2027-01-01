import HomerDomain
import SwiftUI

/// The private record is the place to change a link. The finder itself
/// remains read-only. Do not choose a location for a disputed piece.
struct BoxLinksSection: View {
    @Environment(AppEnvironment.self) private var app
    let moveID: UUID
    let carton: BoxFinder.Carton
    let refresh: () -> Void
    @State private var draft: BoxLinkRemoval?
    @State private var problem: String?
    @State private var expanded = false
    @State private var removedItem: UUID?

    var body: some View {
        let flagged = carton.pieces.filter(\.needsReview)
        VStack(alignment: .leading, spacing: 10) {
            if let removedItem, !carton.pieces.contains(where: { $0.id == removedItem }) {
                Label(
                    "Link removed from this box. Check any other locations separately.", systemImage: "checkmark.circle"
                ).font(.subheadline)
            }
            if carton.unavailable > 0 {
                Label(
                    "Some linked records are unavailable. Wait for the household list before changing contents.",
                    systemImage: "exclamationmark.triangle"
                )
                .foregroundStyle(HomerTheme.warning)
            } else if !carton.pieces.isEmpty {
                HomerSectionHeading(
                    title: "Linked items",
                    detail: flagged.isEmpty
                        ? "Review a link if something was listed in the wrong box."
                        : "Check these links before replacing the contents. Keep any that match this carton.")
                ForEach(flagged) { item in
                    link(item)
                }
                if flagged.count < carton.pieces.count {
                    DisclosureGroup(
                        flagged.isEmpty
                            ? "Review \(carton.pieces.count) linked lines"
                            : "Other linked items (\(carton.pieces.count - flagged.count))",
                        isExpanded: $expanded
                    ) {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(carton.pieces.filter { !$0.needsReview }) { item in link(item) }
                        }.padding(.top, 8)
                    }.frame(minHeight: 44)
                }
            }
            if let problem { Text(problem).font(.footnote).foregroundStyle(HomerTheme.danger) }
        }
        .openSheet(item: $draft) { review in
            BoxLinkEditor(value: review) {
                removedItem = review.piece.id
                problem = nil
                refresh()
            }
        }
    }

    private func link(_ item: BoxFinder.Piece) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(carton.linkTitle(for: item)).font(.headline)
            Text(item.room + (item.approximate ? " · estimated count" : "")).font(.subheadline)
            if let pickup = item.pickup, let delivery = item.delivery {
                Text("Pickup · " + pickup + ". Delivery · " + delivery).font(.footnote)
            }
            if item.needsReview {
                Label(item.explanation, systemImage: "exclamationmark.triangle")
                    .font(.subheadline).foregroundStyle(HomerTheme.warning)
            }
            Button("Review this link") {
                do {
                    guard let board = try app.store.moveBoard(id: moveID),
                        board.move.householdId == app.household?.id
                    else { throw BoxReviewError.stale }
                    let selected = try BoxLinkRemoval(board, boxID: carton.id, itemID: item.id)
                    guard selected.carton == carton else { throw BoxReviewError.stale }
                    problem = nil
                    removedItem = nil
                    draft = selected
                } catch { problem = MoveWorkspace.message(error) }
            }
            .frame(minHeight: 44)
            .accessibilityLabel("Review link for " + carton.linkTitle(for: item))
            .accessibilityIdentifier("box.link." + item.id.uuidString)
        }
    }
}

private struct BoxLinkEditor: View {
    @Environment(AppEnvironment.self) private var app
    @State private var edit: BoxLinkRemoval
    let saved: () -> Void

    init(value: BoxLinkRemoval, saved: @escaping () -> Void) {
        _edit = State(initialValue: value)
        self.saved = saved
    }

    var body: some View {
        let carton = edit.carton
        let tooLong = edit.proposed.unicodeScalars.count > 500
        MoveEditor(
            title: "Check a link", button: "Remove link", enabled: edit.checked && !tooLong,
            save: {
                guard app.household?.id == edit.householdID else { throw BoxReviewError.stale }
                try app.store.removeBoxLink(edit, context: app.context())
                app.triggerSync()
                saved()
            }
        ) {
            Section(carton.location.title) {
                Text(carton.location.explanation)
                if carton.location.ambiguous {
                    Label(
                        "Another carton has this number. Check the QR, photo or actual contents first.",
                        systemImage: "exclamationmark.triangle"
                    ).foregroundStyle(HomerTheme.warning)
                }
                Text(carton.linkTitle(for: edit.piece)).font(.headline)
                Text(edit.piece.room + (edit.piece.approximate ? " · estimated count" : ""))
                if carton.linkTitle(for: edit.piece) != edit.piece.title {
                    Text(
                        "Several lines have the same name and count. If you can’t tell which one this is, cancel and check the inventory first."
                    )
                    .foregroundStyle(HomerTheme.warning)
                }
                if edit.piece.quantity > 1 {
                    Text("This removes the link for all \(edit.piece.quantity) pieces together.")
                }
                Text("The item stays in inventory. This won’t change packing, receipt, photos or damage reports.")
                    .font(.subheadline)
            }
            Section("Other records for this item") {
                if edit.otherRecords.isEmpty {
                    Text("No other box lists this item. Its location will be unassigned.")
                } else {
                    ForEach(edit.otherRecords) { record in
                        VStack(alignment: .leading) {
                            Text(record.title)
                            if let note = edit.otherNote(record) { Text(note).font(.subheadline) }
                            Text(record.explanation).font(.footnote)
                        }
                    }
                    Text("These links will stay as they are. Check the other cartons before relying on them.").font(
                        .footnote)
                }
            }
            Section {
                if let note = carton.note { Text("Current description · " + note).font(.subheadline) }
                TextField("Description to keep", text: $edit.proposed, axis: .vertical).lineLimit(2...7)
                    .accessibilityIdentifier("box.link.note")
                if !edit.proposed.isEmpty {
                    Button("Clear description") { edit.proposed = "" }.frame(minHeight: 44)
                }
                if tooLong { Text("Shorten this to 500 characters.").foregroundStyle(HomerTheme.warning) }
            } header: {
                Text("After removal")
            } footer: {
                Text(
                    "Update any words that no longer fit. A blank description leaves the other links intact. Leave out entry codes."
                )
            }
            Section("Links left on this carton") {
                if edit.remaining.isEmpty { Text("No other items linked. The carton may still contain other things.") }
                ForEach(edit.remaining) { item in Text(carton.linkTitle(for: item)) }
            }
            Section {
                Toggle("I checked this carton and the description. Remove only this link.", isOn: $edit.checked)
                    .accessibilityIdentifier("box.link.confirm")
            }
        }
    }
}
