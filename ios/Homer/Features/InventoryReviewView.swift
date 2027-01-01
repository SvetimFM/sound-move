import HomerContracts
import HomerData
import HomerDomain
import SwiftUI
import UIKit

/// Reopens a local batch by identity. All decisions refer to the live room
/// that supplied the displayed rows, including a second phone’s changes.
struct InventoryReviewView: View {
    private typealias Line = GuidedInventory.Line
    private typealias Candidate = InventoryProposal.Candidate
    private enum Intent: Identifiable {
        case edit(Candidate)
        case confirm([Line])
        case compare(Line, Line)
        case skip(Line)
        var id: String {
            switch self {
            case .edit(let c): "edit-\(c.id)"
            case .confirm: "add"
            case .compare: "compare"
            case .skip: "skip"
            }
        }
    }
    @Environment(AppEnvironment.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var batch: UUID
    @State private var basis: WalkthroughRoom?
    @State private var loaded = false
    @State private var intent: Intent?
    @State private var choosingPhotos = false
    @State private var notice: String?
    @State private var problem: String?
    @AccessibilityFocusState private var feedback: Bool
    let room: RoomProjection
    let moveId: UUID
    private let roomTitle: String

    init(proposal: InventoryProposal, room: RoomProjection, moveId: UUID) {
        _batch = State(initialValue: proposal.id)
        self.room = room
        self.moveId = moveId
        roomTitle = room.name
    }

    init(resuming link: UnfinishedReviews.Link, title: String) {
        _batch = State(initialValue: link.id)
        room = link.room
        moveId = link.moveID
        roomTitle = title
    }
    private var active: StoredInventory? {
        guard app.household?.id == room.householdId, let basis else { return nil }
        return try? basis.stored(batch)
    }
    var body: some View {
        NavigationStack {
            Group {
                if let active {
                    list(active)
                } else if !loaded {
                    ProgressView("Opening review…")
                } else {
                    ContentUnavailableView(
                        "Review unavailable", systemImage: "photo.badge.exclamationmark",
                        description: Text("The room or its sources changed. Return to the room to check current scans.")
                    )
                }
            }
            .homerScreen()
            .navigationTitle("Review items")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("history.done")
                }
            }
            .openSheet(item: $intent) { request in
                if let active { decision(request, active) }
            }
            .openSheet(isPresented: $choosingPhotos) {
                InventoryScanSheet(room: room, moveID: moveId, continuing: true) { fresh in
                    notice = nil
                    problem = nil
                    basis = nil
                    loaded = false
                    batch = fresh.id
                }
            }
        }
        .task(id: batch) {
            do {
                for try await current in app.store.observeRoomReviews(room, moveID: moveId) {
                    guard !Task.isCancelled else { return }
                    if basis != current && intent != nil {
                        intent = nil
                        problem = "The room changed. Review the current list before trying again."
                    }
                    loaded = true
                    basis = current
                    if current?.canAddItems != true { choosingPhotos = false }
                }
            } catch {
                guard !Task.isCancelled else { return }
                basis = nil
                loaded = true
                choosingPhotos = false
                intent = nil
            }
        }
        .onChange(of: app.household?.id) { _, id in
            if id != room.householdId {
                intent = nil
                choosingPhotos = false
                basis = nil
            }
        }
    }

    private func list(_ active: StoredInventory) -> some View {
        let proposal = active.proposal
        let pending = active.lines
        let canChange = basis?.canAddItems == true
        let ready = active.together
        let kept = active.confirmed
        return ScrollViewReader { proxy in
            List {
                Section {
                    HomerSectionHeading(
                        title: roomTitle, detail: "\(proposal.sourceName) · \(proposal.createdAt.formatted())")
                    Text(verbatim: proposal.reviewSummary).font(.headline).accessibilityIdentifier("history.summary")
                    if let problem {
                        Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning)
                            .accessibilityFocused($feedback).id("review-feedback")
                    } else if let notice {
                        Text(verbatim: notice).foregroundStyle(HomerTheme.accent)
                            .accessibilityFocused($feedback).id("review-feedback")
                    }
                    if let id = proposal.roomPlanCaptureId, let capture = basis?.roomSurvey(id: id) {
                        RoomSurveyLink(capture: capture, room: room, moveID: moveId)
                    }
                    if !canChange {
                        Label("This move is closed. You can read the original suggestions here.", systemImage: "book.closed")
                            .font(.subheadline).accessibilityIdentifier("history.closed")
                    } else if !pending.isEmpty {
                        Text("These suggestions stay on this device. Items you confirm join your household record.")
                            .font(.subheadline)
                    }
                    if canChange && !ready.isEmpty {
                        Button("Review \(ready.count) together") { intent = .confirm(ready) }
                            .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("history.batch")
                    }
                    if let notes = proposal.roomNotes, !notes.isEmpty, proposal.task != "walkthrough_step" {
                        Text(verbatim: notes).font(.subheadline)
                    }
                    if proposal.task == "inventory_from_capture" {
                        Text(
                            "Used \(proposal.images.count) of \(proposal.totalCapturesInRoom) room photos in this scan."
                        )
                        .font(.subheadline)
                        if canChange && app.onlineAvailable && proposal.images.count < proposal.totalCapturesInRoom {
                            Button("Choose more photos") { choosingPhotos = true }.frame(minHeight: 44)
                        }
                    }
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                ForEach(group(pending), id: \.category) { section in
                    Section(section.category.displayName) {
                        ForEach(section.lines) { line in
                            if canChange {
                                pendingRow(line, in: active)
                            } else {
                                ReviewDescription(candidate: line.candidate, line: line)
                                evidence(for: line.candidate, in: proposal)
                            }
                        }
                    }
                }
                if !kept.isEmpty {
                    Section("Saved in this review") {
                        ForEach(kept) { c in
                            VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
                                ReviewDescription(candidate: c)
                                evidence(for: c, in: proposal)
                                if active.changed.contains(c.id) {
                                    Text("Updated since this review. Check Rooms for the current entry.")
                                        .font(.subheadline).foregroundStyle(HomerTheme.warning)
                                } else if canChange {
                                    Button {
                                        intent = .edit(c)
                                    } label: {
                                        Text("Edit saved item").frame(minHeight: 44)
                                    }.accessibilityLabel(Text(verbatim: "Edit saved \(c.label)"))
                                }
                            }.buttonStyle(.borderless)
                        }
                    }
                }
                if active.skipped > 0 {
                    Text("Skipped or combined · \(active.skipped)").foregroundStyle(HomerTheme.secondaryInk)
                }
            }
            .scrollContentBackground(.hidden)
            .onChange(of: problem) { _, error in
                if error != nil {
                    proxy.scrollTo("review-feedback", anchor: .center)
                    feedback = true
                }
            }
        }
    }

    private func group(_ pending: [Line]) -> [(category: ItemCategory, lines: [Line])] {
        let groups = Dictionary(grouping: pending, by: \.candidate.category)
        return groups.keys.sorted { $0.rawValue < $1.rawValue }.map { ($0, groups[$0] ?? []) }
    }

    private func pendingRow(_ line: Line, in review: StoredInventory) -> some View {
        let c = line.candidate
        return VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            ReviewDescription(candidate: c, line: line)
            evidence(for: c, in: review.proposal)
            Button {
                intent = .confirm([line])
            } label: {
                Text("Review this line").frame(maxWidth: .infinity, minHeight: 44)
            }
            .accessibilityLabel(Text(verbatim: "Review \(line.title)")).disabled(!line.complete)
            if !line.matches.isEmpty {
                let targets = review.lines.filter { line.matches.contains($0.id) }
                DisclosureGroup {
                    ForEach(targets) { other in
                        Button {
                            intent =
                                c.origin == .measured && other.candidate.origin != .measured
                                ? .compare(other, line) : .compare(line, other)
                        } label: {
                            Text(verbatim: "Compare with \(other.title)").frame(maxWidth: .infinity, minHeight: 44)
                        }
                    }
                } label: {
                    Text("Compare similar lines (\(targets.count))").frame(minHeight: 44)
                }
            }
            Button {
                intent = .edit(c)
            } label: {
                Text("Edit").frame(maxWidth: .infinity, minHeight: 44)
            }
            .accessibilityLabel(Text(verbatim: "Edit \(line.title)"))
            Button(role: .destructive) {
                intent = .skip(line)
            } label: {
                Text("Skip").frame(maxWidth: .infinity, minHeight: 44)
            }.accessibilityLabel(Text(verbatim: "Skip \(line.title)"))
        }
        .buttonStyle(.bordered)
        .padding(.vertical, 8)
    }

    @ViewBuilder private func evidence(for c: Candidate, in proposal: InventoryProposal) -> some View {
        let samples = proposal.images.filter { photo in c.seenIn.contains(where: { $0.imageIndex == photo.index }) }
        if !samples.isEmpty {
            DisclosureGroup {
                ForEach(samples, id: \.index) { source in
                    ReviewPhotograph(source: source, owner: room.householdId, candidates: [c]) { _ in }
                }
            } label: {
                Text("Saved photos (\(samples.count))").frame(minHeight: 44)
            }
        }
    }

    @ViewBuilder private func decision(_ request: Intent, _ review: StoredInventory) -> some View {
        switch request {
        case .edit(let c):
            EditCandidateSheet(candidate: c) { name, category, quantity, notes in
                try decide(
                    .edit(c.id, label: name, category: category, quantity: quantity, notes: notes),
                    success: "Updated \(name).")
            }
        case .confirm(let selected):
            ReviewDecision(
                title: "What to add", proposal: review.proposal, lines: selected,
                confirm: {
                    try decide(.confirm(selected.map(\.id)), success: "Added \(selected.count) to your household.")
                })
        case .skip(let line):
            ReviewDecision(
                title: "Skip this line?", proposal: review.proposal, lines: [line],
                skip: { try decide(.skip(line.id), success: "Skipped this suggestion.") })
        case .compare(let a, let b):
            ReviewDecision(
                title: "Compare lines", proposal: review.proposal, lines: [a, b],
                combine: { option in
                    try decide(.combine(a.id, into: b.id, as: option), success: "Combined in this review.")
                })
        }
    }

    private func decide(_ action: StoredInventory.Action, success: String) throws {
        guard let basis, basis.canAddItems, active != nil, intent != nil else { throw GuidedIssue.changed }
        try app.decideInventory(action, batchID: batch, in: basis)
        intent = nil
        notice = success
        problem = nil
        UIAccessibility.post(notification: .announcement, argument: success)
    }
}

private struct ReviewDescription: View {
    let candidate: InventoryProposal.Candidate
    var line: GuidedInventory.Line? = nil
    var body: some View {
        let c = candidate
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            Text(verbatim: "\(c.label) · \(c.quantityIsEstimate ? "about " : "")\(c.quantity)")
                .font(.headline).accessibilityAddTraits(.isHeader)
            Text(verbatim: c.category.displayName).font(.subheadline)
            if c.origin == .measured { Label("RoomPlan dimensions · estimated weight", systemImage: "cube.transparent") }
            if let line {
                ForEach(Array(line.reasons.enumerated()), id: \.offset) { _, reason in
                    Text(verbatim: reason).foregroundStyle(HomerTheme.warning)
                }
                ForEach(Array(line.matchNames.enumerated()), id: \.offset) { _, match in
                    Text(verbatim: match).foregroundStyle(HomerTheme.warning)
                }
            } else {
                if c.evidenceMissing { Label("No linked photo", systemImage: "questionmark.square.dashed") }
                if c.basis == .inferred {
                    Text(verbatim: "Homer’s estimate · \(c.basisReason ?? "No direct view")")
                }
                if let odd = c.implausibilityReason { Text(verbatim: odd) }
            }
            if c.fragile { Text("Fragile") }
            if let notes = c.disassemblyNotes { Text(verbatim: notes) }
            ForEach(Array(c.groupEstimates.enumerated()), id: \.offset) { _, text in
                Text(verbatim: text).foregroundStyle(HomerTheme.secondaryInk)
            }
        }
        .font(.subheadline).fixedSize(horizontal: false, vertical: true)
    }
}

private struct ReviewDecision: View {
    typealias Source = InventoryProposal.SourceImage
    @Environment(\.dismiss) private var dismiss
    let title: String
    let proposal: InventoryProposal
    let lines: [GuidedInventory.Line]
    var confirm: (() throws -> Void)? = nil
    var skip: (() throws -> Void)? = nil
    var combine: ((GuidedInventory.Resolution) throws -> Void)? = nil
    @State private var problem: String?
    @State private var loaded: [UUID: Bool] = [:]
    private var sources: [Source] {
        let selected = Set(lines.flatMap(\.candidate.seenIn).map(\.imageIndex))
        return proposal.images.filter { selected.contains($0.index) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                    Text(verbatim: title).font(HomerTheme.display).accessibilityAddTraits(.isHeader)
                    ForEach(lines) { line in
                        ReviewDescription(candidate: line.candidate, line: line)
                        Divider()
                    }
                    if !sources.isEmpty {
                        Text("Saved room photos").font(HomerTheme.heading)
                        ForEach(sources, id: \.index) { source in
                            ReviewPhotograph(
                                source: source, owner: proposal.householdId, candidates: lines.map(\.candidate)
                            ) {
                                loaded[source.captureId] = $0
                            }
                        }
                    }
                    actions
                    if let problem {
                        Text(verbatim: problem).foregroundStyle(HomerTheme.danger)
                    }
                }.homerContent()
            }
            .homerScreen().navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Back") { dismiss() } } }
        }
    }

    @ViewBuilder private var actions: some View {
        if let confirm {
            let missing = loaded.values.contains(false)
            let checking = sources.contains { loaded[$0.captureId] == nil }
            if missing && lines.count > 1 {
                Text("Some photos are unavailable on this device. Go back and review the lines one at a time.")
                    .foregroundStyle(HomerTheme.warning)
            }
            if lines.contains(where: { !$0.existing.isEmpty || !$0.matches.isEmpty || $0.candidate.alreadyInInventory })
            {
                Text("Confirming adds another entry. Go back to compare or skip a repeat.")
                    .foregroundStyle(HomerTheme.warning)
            }
            Button(
                missing && lines.count == 1
                    ? "Confirm without seeing the photo"
                    : (lines.count == 1 ? "Confirm this line" : "Confirm \(lines.count) lines")
            ) {
                attempt(confirm)
            }
            .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("history.confirm")
            .disabled(checking || (missing && lines.count > 1))
        } else if let skip {
            Text(
                "The suggestion will leave the pending list. If it’s a measurement, this applies across reviews. Saved items and photos stay in the household."
            )
            Button("Skip suggestion", role: .destructive) { attempt(skip) }
                .buttonStyle(.bordered).controlSize(.large)
        } else if let combine, let a = lines.first, let b = lines.last {
            Text(
                "Keep the second line’s details. This changes only suggestions. Review the combined line before confirming."
            )
            Button("Same items · keep \(b.candidate.quantity)") { attempt { try combine(.same) } }
                .buttonStyle(HomerPrimaryButtonStyle())
            if let count = InventoryReviewPolicy.bothCounts(a.candidate, b.candidate) {
                Text(
                    "For different pieces you want to count together, add the counts. The total will be approximate and need new size estimates."
                )
                Button("Add counts · about \(count)") { attempt { try combine(.addCounts) } }
                    .buttonStyle(HomerPrimaryButtonStyle())
            }
            Button("Keep separate") { dismiss() }.frame(minHeight: 44)
        }
    }
    private func attempt(_ operation: () throws -> Void) {
        do { try operation() } catch {
            let issue = error as? GuidedIssue ?? .saving
            problem = issue.localizedDescription
            UIAccessibility.post(notification: .announcement, argument: issue.localizedDescription)
        }
    }
}

/// Use the stored capture’s authenticated bytes and the exact image area
/// for marks. The background remains visible regardless of aspect ratio.
private struct ReviewPhotograph: View {
    @Environment(AppEnvironment.self) private var app
    let source: InventoryProposal.SourceImage
    let owner: UUID
    let candidates: [InventoryProposal.Candidate]
    let result: (Bool) -> Void
    @State private var image: InspectionPhoto?
    @State private var finished: Request?
    private struct Request: Hashable {
        let source: UUID
        let account: UUID?
        let revision: UUID
        let pass: Int
    }

    var body: some View {
        let request = Request(
            source: source.captureId, account: app.household?.id, revision: app.fileRevision, pass: app.syncPassCount)
        let choices = candidates.filter { $0.seenIn.contains(where: { $0.imageIndex == source.index }) }
        let areas = choices.flatMap(\.seenIn).filter { $0.imageIndex == source.index }.compactMap(\.boundingBox)
        let names = choices.map(\.label).joined(separator: ", ")
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            if finished != request {
                ProgressView("Checking photo")
            } else if let image {
                Image(image.image, scale: 1, label: Text(verbatim: "Room photo for \(names)"))
                    .resizable().scaledToFit()
                    .overlay {
                        GeometryReader { proxy in
                            ForEach(Array(areas.enumerated()), id: \.offset) { _, box in
                                walkthroughBoundingBoxOverlay(box, in: proxy.size)
                            }
                        }
                        .allowsHitTesting(false)
                    }
            } else {
                Label("This photo isn’t available on this device.", systemImage: "photo.badge.exclamationmark")
                    .foregroundStyle(HomerTheme.warning)
            }
            Text(verbatim: "\(names) · \(source.takenAt.formatted(date:.abbreviated,time:.standard))")
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        }
        .task(id: request) {
            guard app.household?.id == owner, let photo = try? app.store.capture(id: source.captureId),
                photo.householdId == owner, photo.custodyPoint == .survey
            else {
                image = nil
                finished = request
                result(false)
                return
            }
            let picture = try? await app.captureBlobStore.previewForReview(photo)
            guard !Task.isCancelled else { return }
            let current = app.household?.id == owner && (try? app.store.capture(id: source.captureId)) == photo
            image = current ? picture : nil
            finished = request
            result(image != nil)
        }
    }
}

func walkthroughBoundingBoxOverlay(_ box: BoundingBox, in size: CGSize) -> some View {
    let valid =
        box.x >= 0 && box.y >= 0 && box.width > 0 && box.height > 0 && box.x + box.width <= 1 && box.y + box.height <= 1
    return Group {
        if valid {
            Rectangle().strokeBorder(.black.opacity(0.7), lineWidth: 4)
                .overlay { Rectangle().strokeBorder(.white, lineWidth: 2) }
                .frame(width: box.width * size.width, height: box.height * size.height)
                .position(x: (box.x + box.width / 2) * size.width, y: (box.y + box.height / 2) * size.height)
                .accessibilityHidden(true)
        }
    }
}
