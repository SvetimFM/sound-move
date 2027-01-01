import HomerDomain
import SwiftUI

struct InspectionSheet: View {
    let work: MoveWorkspace
    let review: BoxInspection

    var body: some View {
        // Recheck when the observed board changes. Ticking a switch only
        // invalidates InspectionChoices, so it never rebuilds the manifest.
        InspectionChoices(
            work: work, review: review,
            current: work.app.household?.id == review.householdID
                && (try? BoxInspection(work.board, boxID: review.id)) == review)
    }
}

private struct InspectionChoices: View {
    let work: MoveWorkspace
    let review: BoxInspection
    let current: Bool
    @State private var checked: Set<UUID> = []
    @State private var individual: ConditionReview?
    @State private var problem: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let candidates = review.eligible
        let skipped = review.lines.filter { $0.skip != nil }
        MoveEditor(
            title: "Inside Box \(review.number)", button: "Save \(checked.count)", enabled: current && !checked.isEmpty,
            save: {
                if try !work.saveInspection(review, checked: checked) {
                    work.problem = "Checks saved. Reopen this move to see the latest count."
                }
            }
        ) {
            Section {
                if !current {
                    Label(InspectionError.stale.localizedDescription, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(HomerTheme.warning)
                }
                if let clash = review.collision {
                    Label(clash.warning, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: review.collision?.title ?? "Box \(review.number)").font(.headline)
                    Text(verbatim: review.room)
                    if let note = review.note { Text(verbatim: note).font(.subheadline) }
                    InspectionStickers(codes: review.stickers)
                }
                LabeledContent("Box status", value: review.cartonLabel)
            } footer: {
                Text("The carton handoff stays separate. Checking a piece here won’t change the box status.")
            }
            if !candidates.isEmpty {
                Section {
                    Text(
                        review.arrival
                            ? "Select a line only if you unpacked every piece and found it intact."
                            : "Select a line only if you checked that every piece was loaded.")
                    Text(verbatim: review.summary(checked)).font(.headline)
                        .accessibilityIdentifier("inside.summary")
                    if candidates.count > 1 && checked.count < candidates.count {
                        Button {
                            checked = Set(candidates.map(\.id))
                        } label: {
                            VStack(alignment: .leading) {
                                Text("I checked all available lines")
                                Text(verbatim: review.summary(Set(candidates.map(\.id)))).font(.subheadline)
                            }.frame(minHeight: 44)
                        }.disabled(!current).accessibilityIdentifier("inside.all")
                    }
                    if !checked.isEmpty {
                        Button("Clear selection") { checked.removeAll() }.accessibilityIdentifier("inside.clear")
                    }
                } header: {
                    Text(review.arrival ? "Received intact" : "Loaded")
                }
            }
            if !review.lines.isEmpty {
                Section {
                    if !checked.isEmpty {
                        Text("Save or clear your selection before reviewing a single line.").font(.footnote)
                    }
                    DisclosureGroup("Count separately, report damage or add a photo") {
                        ForEach(review.lines) { row in
                            Button {
                                open(row)
                            } label: {
                                InspectionLabel(row: row).frame(minHeight: 44)
                            }.disabled(!current || !checked.isEmpty)
                        }
                    }
                }
            }
            if !candidates.isEmpty {
                Section("I physically checked") {
                    ForEach(Array(candidates.enumerated()), id: \.element.id) { offset, row in
                        Toggle(
                            isOn: .init(
                                get: { checked.contains(row.id) },
                                set: { if $0 { checked.insert(row.id) } else { checked.remove(row.id) } })
                        ) {
                            InspectionLabel(row: row)
                        }.disabled(!current).accessibilityIdentifier("inside.choice.\(offset + 1)")
                        if row.stickers.count > 3 { InspectionStickers(codes: row.stickers) }
                    }
                }
            }
            if review.unavailable > 0 || !skipped.isEmpty {
                Section("Left unchanged") {
                    ForEach(skipped) { row in
                        VStack(alignment: .leading, spacing: 4) {
                            InspectionLabel(row: row)
                            if let skip = row.skip { Text(verbatim: skip).font(.subheadline.weight(.semibold)) }
                            if row.stickers.count > 3 { InspectionStickers(codes: row.stickers) }
                        }
                    }
                    if review.unavailable > 0 {
                        Text(
                            verbatim: review.unavailable == 1
                                ? "1 linked item is outside the current load."
                                : "\(review.unavailable) linked items are outside the current load.")
                    }
                }
            }
        }
        .openSheet(
            item: $individual,
            onDismiss: {
                // Leave a completed single count on the up-to-date list.
                // Cancelling an unchanged review returns to the same carton.
                if (try? BoxInspection(work.board, boxID: review.id)) != review { dismiss() }
            }
        ) { ConditionSheet(work: work, review: $0) }
        .alert("Review this line", isPresented: .constant(problem != nil), presenting: problem) { _ in
            Button("OK") { problem = nil }
        } message: {
            Text($0)
        }
    }

    private func open(_ item: BoxInspection.Line) {
        guard checked.isEmpty else { return }
        do {
            try work.refresh()
            guard work.app.household?.id == review.householdID,
                try BoxInspection(work.board, boxID: review.id) == review,
                let line = Reconciliation(work.board).lines.first(where: { $0.subject == .item && $0.id == item.id })
            else { throw InspectionError.stale }
            individual = ConditionReview(line, on: work.board)
        } catch { problem = MoveWorkspace.message(error) }
    }
}

private struct InspectionLabel: View {
    let row: BoxInspection.Line

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: row.title).fixedSize(horizontal: false, vertical: true)
            Text(verbatim: row.room).font(.subheadline).foregroundStyle(.secondary)
            if row.fragile { Label("Fragile", systemImage: "wineglass").foregroundStyle(HomerTheme.warning) }
            if row.approximate { Text("Estimated quantity").font(.subheadline.weight(.medium)) }
            if row.stickers.count <= 3 {
                InspectionStickers(codes: row.stickers)
            } else {
                Text("\(row.stickers.count) stickers").font(.footnote)
            }
        }.accessibilityElement(children: .combine)
    }
}

struct InspectionStickers: View {
    let codes: [String]

    var body: some View {
        if codes.count > 3 {
            DisclosureGroup("Compare all \(codes.count) stickers") {
                ForEach(Array(codes.enumerated()), id: \.offset) { _, code in
                    Text(verbatim: code).monospaced()
                }
            }
        } else if !codes.isEmpty {
            Label {
                Text(verbatim: codes.joined(separator: " · ")).monospaced()
            } icon: {
                Image(systemName: "tag")
            }.font(.footnote)
        }
    }
}
