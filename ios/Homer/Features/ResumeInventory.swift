import HomerData
import HomerDomain
import SwiftUI

/// Keep the next incomplete review one tap from the estimate. Opening
/// the sheet reloads that particular batch. It never starts a camera.
struct ResumeInventory: View {
    let work: MoveWorkspace
    let progress: InventoryProgress
    let target: UnfinishedReviews.Target

    @State private var found: UnfinishedReviews?
    @State private var failed: UnfinishedReviews.Target?
    @State private var selection: UnfinishedReviews.Link?
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            if let found, found.target == target {
                if !found.links.isEmpty {
                    Text("Resume a review")
                        .font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
                    Text("Only items you add count toward the estimate. These reviews stay on this device.")
                        .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                    ForEach(found.links.prefix(2)) { entry in
                        row(entry)
                    }
                    if found.links.count > 2 {
                        DisclosureGroup(isExpanded: $expanded) {
                            ForEach(found.links.dropFirst(2)) { entry in
                                row(entry)
                            }
                        } label: {
                            Text("More unfinished reviews (\(found.links.count - 2))").frame(minHeight: 44)
                        }
                    }
                }
            } else if failed == target {
                Text("Couldn’t check for unfinished reviews. Open a room and look under Earlier reviews.")
                    .font(.subheadline).foregroundStyle(HomerTheme.warning)
            } else {
                ProgressView("Checking saved reviews…").font(.subheadline)
            }
        }
        .task(id: target) {
            found = nil
            failed = nil
            expanded = false
            do {
                for try await update in work.app.store.observeUnfinishedReviews(target) {
                    guard !Task.isCancelled else { return }
                    found = update
                    failed = update == nil ? target : nil
                }
            } catch {
                guard !Task.isCancelled else { return }
                found = nil
                failed = target
            }
        }
        .onChange(of: target) { _, _ in selection = nil }
        .openSheet(item: $selection) { entry in
            if let title = title(for: entry) {
                InventoryReviewView(resuming: entry, title: title)
            }
        }
    }

    private func title(for entry: UnfinishedReviews.Link) -> String? {
        progress.rooms.first { $0.place == entry.room }?.title
    }

    @ViewBuilder private func row(_ entry: UnfinishedReviews.Link) -> some View {
        if let title = title(for: entry) {
            Button {
                selection = entry
            } label: {
                HStack(spacing: HomerTheme.Space.small) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: title).font(.headline)
                        Text(verbatim: "\(entry.source) · \(entry.summary)").font(.subheadline)
                        Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").accessibilityHidden(true)
                }
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
                .frame(minHeight: 44)
                .padding(.vertical, HomerTheme.Space.small)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(verbatim:
                "Resume \(title), \(entry.source), \(entry.summary), \(entry.date.formatted(date: .abbreviated, time: .shortened))"))
            .accessibilityHint("Open this review without adding items.")
            .accessibilityIdentifier("room.resume")
        }
    }
}
