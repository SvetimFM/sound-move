import HomerContracts
import HomerData
import HomerDomain
import SwiftUI
import UIKit

/// A walkthrough stays in memory until the resident reviews a selection.
/// Once a batch has been saved, leaving the rest has no effect on it.
struct GuidedRoomReview: View {
    private typealias Line = GuidedInventory.Line
    private typealias Preview = GuidedInventory.Preview
    private typealias Candidate = InventoryProposal.Candidate
    private enum Decision: Identifiable {
        case leave
        case skip(Line)
        var id: String {
            switch self {
            case .leave: "leave"
            case .skip(let line): line.id.uuidString
            }
        }
    }
    private struct Comparison {
        let source: Line
        let target: Line
    }
    @Environment(AppEnvironment.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @Binding var review: GuidedReview
    @State private var editing: Candidate?
    @State private var comparing: Comparison?
    @State private var preview: Preview?
    @State private var saving: Preview?
    @State private var question: Decision?
    @State private var problem: GuidedIssue?
    @State private var notice: String?
    @AccessibilityFocusState private var lead: Bool
    @AccessibilityFocusState private var feedback: Bool

    private var inventory: GuidedInventory { review.inventory }
    private var busy: Bool { saving != nil }
    private var checking: Bool { preview != nil || comparing != nil }
    private var stale: Bool {
        app.household?.id != review.basis.room.householdId || problem == .changed
    }
    private var title: String {
        if stale { return "Review paused" }
        if preview != nil { return "What to keep" }
        if comparing != nil { return "One or two?" }
        if inventory.pending.isEmpty { return inventory.saved.isEmpty ? "No items to review" : "Room reviewed" }
        return "Review items"
    }
    private var observation: String { "\(inventory.saved.count)-\(busy)" }
    private var page: String { "\(title)-\(inventory.saved.count)" }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                        Text(verbatim: title).font(HomerTheme.display).accessibilityAddTraits(.isHeader)
                            .id("guided-start").accessibilityFocused($lead)
                        content
                        if let problem, !stale {
                            warning(problem.localizedDescription).accessibilityFocused($feedback).id("guided-error")
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .homerContent()
                }
                .homerScreen()
                .onChange(of: page) { _, _ in
                    proxy.scrollTo("guided-start", anchor: .top)
                    lead = true
                }
                .onChange(of: problem) { _, error in
                    if let error, error != .changed {
                        proxy.scrollTo("guided-error", anchor: .center)
                        feedback = true
                    }
                }
            }
            .navigationTitle(Text(verbatim: stale ? "Room review" : review.basis.room.name))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if checking && !stale {
                        Button("Back") { reset() }.accessibilityIdentifier("guided.back")
                    } else {
                        Button("Done") { leave() }.accessibilityIdentifier("guided.done")
                    }
                }
            }
            .disabled(busy)
            .alert(item: $question) { action in confirmation(action) }
            .openSheet(item: $editing) { item in
                EditCandidateSheet(candidate: item, temporary: true) { label, category, count, notes in
                    try review.edit(item.id, label: label, category: category, quantity: count, notes: notes)
                    notice = "Updated in this review."
                }
            }
        }
        .interactiveDismissDisabled(busy || (!inventory.pending.isEmpty && !stale))
        .task(id: saving?.id) { if let saving { await commit(saving) } }
        .task(id: observation) {
            guard !busy else { return }
            let basis = review.basis
            do {
                for try await current in app.store.observeWalkthrough(basis) {
                    guard !Task.isCancelled else { return }
                    if !current && !busy && review.basis == basis {
                        invalidate()
                        return
                    }
                }
            } catch {
                if !Task.isCancelled && !busy && review.basis == basis { invalidate() }
            }
        }
        .onChange(of: app.household?.id) { _, id in if id != review.basis.room.householdId { invalidate() } }
    }

    @ViewBuilder private var content: some View {
        if stale {
            warning(GuidedIssue.changed.localizedDescription)
            Button("Close review") { dismiss() }.buttonStyle(HomerPrimaryButtonStyle())
        } else if let preview {
            confirmationPage(preview)
        } else if let comparing {
            comparisonPage(comparing)
        } else {
            summary
        }
    }

    private func leave() {
        if !busy && (stale || inventory.pending.isEmpty) { dismiss() } else if !busy { question = .leave }
    }
    private func reset() {
        preview = nil
        comparing = nil
        if problem != .changed { problem = nil }
        notice = nil
    }
    private func invalidate() {
        reset()
        problem = .changed
        editing = nil
        question = nil
    }
    private func confirmation(_ action: Decision) -> Alert {
        switch action {
        case .leave:
            return Alert(
                title: Text("Leave unfinished items?"),
                message: Text(
                    "Unsaved suggestions, changes and photos will be discarded. Items you already saved stay in your household."
                ),
                primaryButton: .destructive(Text("Leave review")) { dismiss() },
                secondaryButton: .cancel(Text("Keep reviewing")))
        case .skip(let line):
            return Alert(
                title: Text("Skip this suggestion?"),
                message: Text(
                    verbatim: "\(line.title) will leave this review. Saved items and other scans stay as they are."),
                primaryButton: .destructive(Text("Skip item")) {
                    change {
                        try review.skip(line.id)
                        notice = "Skipped this suggestion."
                    }
                },
                secondaryButton: .cancel())
        }
    }

    private func change(_ apply: () throws -> Void) {
        guard !busy, !stale else { return }
        notice = nil
        problem = nil
        do { try apply() } catch { problem = error as? GuidedIssue ?? .selection }
    }
    private func show(_ selection: GuidedInventory.Selection) {
        change { preview = try inventory.preview(selection) }
    }
    private func commit(_ selection: Preview) async {
        defer { saving = nil }
        do {
            review = try await app.confirmGuidedReview(review, selection: selection)
            reset()
            notice = "Added \(selection.itemCount) to your household."
            if let notice { UIAccessibility.post(notification: .announcement, argument: notice) }
        } catch GuidedIssue.changed { invalidate() } catch is CancellationError { return } catch {
            problem = error as? GuidedIssue ?? .saving
        }
    }

    private func title(_ text: String) -> some View {
        Text(verbatim: text).font(HomerTheme.heading).fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
    private func caption(_ text: String) -> some View {
        Text(verbatim: text).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
    }
    private func warning(_ text: String) -> some View {
        Label {
            Text(verbatim: text)
        } icon: {
            Image(systemName: "exclamationmark.triangle")
        }
        .fixedSize(horizontal: false, vertical: true).foregroundStyle(HomerTheme.warning)
    }

    @ViewBuilder private var summary: some View {
        let lines = inventory.lines
        let ready = lines.filter(\.ready)
        let needs = lines.filter { !$0.ready }
        if let notice { Text(verbatim: notice).font(.headline).foregroundStyle(HomerTheme.accent) }
        if lines.isEmpty {
            if inventory.saved.isEmpty {
                Text("No items were added. You can count this room by hand or choose photos later.")
            } else {
                Text("Your saved items are in Rooms. You can correct their details there.")
            }
            Button("Back to room") { dismiss() }.buttonStyle(HomerPrimaryButtonStyle())
                .accessibilityIdentifier("guided.finish")
        } else {
            Text("\(lines.count) to review · \(inventory.saved.count) saved")
                .font(.headline).accessibilityIdentifier("guided.progress")
            caption("Changes stay here until you add items. Review one line to decide whether to keep its photo.")
            if !ready.isEmpty {
                Button("Review \(min(ready.count,GuidedInventory.batchSize)) together") { show(.batch) }
                    .buttonStyle(HomerPrimaryButtonStyle())
                    .accessibilityIdentifier("guided.batch")
                if ready.count > GuidedInventory.batchSize {
                    caption("Review up to \(GuidedInventory.batchSize) lines at a time.")
                }
            }
            if !needs.isEmpty {
                title("Check one at a time")
                ForEach(needs) { line in row(line, all: lines) }
            }
            if !ready.isEmpty {
                title("Ready to review")
                ForEach(ready) { line in row(line, all: lines) }
            }
        }
        if !inventory.saved.isEmpty {
            DisclosureGroup {
                ForEach(inventory.saved) { c in
                    Text(verbatim: "\(c.label) · \(c.quantity)").padding(.vertical, 4)
                }
            } label: {
                Text("Saved in this review (\(inventory.saved.count))").frame(minHeight: 44)
            }
        }
    }

    @ViewBuilder private func row(_ line: Line, all: [Line]) -> some View {
        let c = line.candidate
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            Divider()
            Text(verbatim: line.title).font(.headline).accessibilityAddTraits(.isHeader)
            caption("\(c.category.displayName) · \(line.source)")
            ForEach(Array(line.reasons.enumerated()), id: \.offset) { _, reason in warning(reason) }
            ForEach(Array(line.matchNames.enumerated()), id: \.offset) { _, match in caption(match) }
            if !line.matches.isEmpty {
                duplicates(line, all: all)
            }
            Button {
                show(.single(c.id, keepPhoto: true))
            } label: {
                Text("Review this line").frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel(Text(verbatim: "Review \(line.title)"))
            .disabled(!line.complete)
            let layout =
                type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
            layout {
                Button {
                    editing = c
                } label: {
                    Text("Edit").frame(maxWidth: .infinity, minHeight: 44)
                }
                .accessibilityLabel(Text(verbatim: "Edit \(line.title)"))
                Button(role: .destructive) {
                    question = .skip(line)
                } label: {
                    Text("Skip").frame(maxWidth: .infinity, minHeight: 44)
                }
                .accessibilityLabel(Text(verbatim: "Skip \(line.title)"))
            }
            .buttonStyle(.borderless)
        }
        .accessibilityElement(children: .contain)
    }

    private func duplicates(_ line: Line, all: [Line]) -> some View {
        DisclosureGroup {
            let matches = all.filter { line.matches.contains($0.id) }
            ForEach(Array(matches.enumerated()), id: \.element.id) { index, other in
                Button {
                    if line.candidate.origin == .measured && other.candidate.origin != .measured {
                        comparing = Comparison(source: other, target: line)
                    } else {
                        comparing = Comparison(source: line, target: other)
                    }
                } label: {
                    VStack(alignment: .leading) {
                        Text(verbatim: "Compare \(index+1) · \(other.title)")
                        caption(other.source)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
            }
        } label: {
            Text("Compare similar lines (\(line.matches.count))").frame(minHeight: 44)
        }
    }

    private func details(_ line: Line) -> some View {
        let c = line.candidate
        return VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            title(line.title)
            caption("\(c.category.displayName) · \(line.source)")
            ForEach(Array(line.reasons.enumerated()), id: \.offset) { _, reason in warning(reason) }
            ForEach(Array(line.matchNames.enumerated()), id: \.offset) { _, match in caption(match) }
            if c.fragile { Text("Fragile").font(.headline) }
            if let notes = c.disassemblyNotes { Text(verbatim: notes) }
            ForEach(Array(c.groupEstimates.enumerated()), id: \.offset) { _, estimate in caption(estimate) }
        }
    }

    @ViewBuilder private func photo(_ id: UUID, for lines: [Line]) -> some View {
        let targets = lines.filter { $0.candidate.pendingKeyframeId == id }
        let names = targets.map { $0.candidate.label }.joined(separator: ", ")
        if let frame = review.image(id), let image = UIImage(data: frame.jpegData) {
            VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
                Image(uiImage: image).resizable().scaledToFit()
                    .overlay {
                        GeometryReader { proxy in
                            ForEach(targets) { target in
                                if let box = target.candidate.pendingBoundingBox {
                                    walkthroughBoundingBoxOverlay(box, in: proxy.size)
                                }
                            }
                        }.allowsHitTesting(false)
                    }
                    .accessibilityLabel(
                        Text(verbatim: "Whole room photo including the background. Suggested items include \(names)."))
                caption("\(names) · \(frame.takenAt.formatted(date:.abbreviated,time:.standard))")
            }
        } else {
            warning("This photo is unavailable. Go back and review the line without it.")
        }
    }

    @ViewBuilder private func comparisonPage(_ pair: Comparison) -> some View {
        let a = pair.source
        let b = pair.target
        Text("Compare what you saw. Keep separate items on their own lines if you’re unsure.")
        details(a)
        if let id = a.candidate.pendingKeyframeId { photo(id, for: [a]) }
        Divider()
        details(b)
        if let id = b.candidate.pendingKeyframeId { photo(id, for: [b]) }
        Text(
            "Combining keeps the second line and its details, including any photo link. The first line leaves this review."
        )
        Button("Same items · keep \(b.candidate.quantity)") { resolve(pair, as: .same) }
            .buttonStyle(HomerPrimaryButtonStyle())
        if let count = inventory.combinedCount(a.id, into: b.id) {
            caption(
                "For different pieces you want to count together, adding the counts gives an approximate total with no size estimate."
            )
            Button("Add counts · about \(count)") { resolve(pair, as: .addCounts) }
                .buttonStyle(HomerPrimaryButtonStyle())
        }
        Button("Keep separate") { reset() }.frame(minHeight: 44)
    }

    private func resolve(_ pair: Comparison, as action: GuidedInventory.Resolution) {
        change {
            try review.resolve(pair.source.id, into: pair.target.id, as: action)
            reset()
            notice = "Combined in this review. Check the remaining line before saving."
        }
    }

    @ViewBuilder private func confirmationPage(_ draft: Preview) -> some View {
        Text(verbatim: "\(draft.itemCount) · \(draft.remaining)").font(.headline)
        ForEach(draft.lines) { line in
            Divider()
            details(line)
        }
        if draft.lines.contains(where: {
            !$0.matches.isEmpty || !$0.existing.isEmpty || $0.candidate.alreadyInInventory
        }) {
            warning("Adding this creates a separate entry. If you already counted it, go back to compare or skip it.")
        }
        if case .single(let id, _) = draft.selection, let first = draft.lines.first,
            first.candidate.pendingKeyframeId != nil
        {
            Toggle(isOn: Binding(get: { draft.keepingPhoto }, set: { show(.single(id, keepPhoto: $0)) })) {
                Text(first.photoSaved ? "Link the saved photo" : "Save the whole photo").font(.headline)
            }
            .frame(minHeight: 44).accessibilityIdentifier("guided.photo")
        }
        if let note = draft.photoNote { caption(note) }
        if !draft.newFrames.isEmpty {
            title("Photos to save")
            ForEach(draft.newFrames, id: \.self) { id in photo(id, for: draft.lines) }
        }
        if !draft.knownFrames.isEmpty {
            title("Already saved")
            ForEach(draft.knownFrames, id: \.self) { id in photo(id, for: draft.lines) }
        }
        if !draft.newRuns.isEmpty {
            caption(
                "This also saves the service name, version, token counts, processing time and operating cost for the selected checks. This does not change your moving bill."
            )
        }
        caption(
            "Saved items and photos join your household record and can sync with your household. No more images go to the model from this review."
        )
        if busy {
            ProgressView("Saving to this household…").frame(maxWidth: .infinity, minHeight: 52)
                .accessibilityIdentifier("guided.saving")
        } else {
            Button {
                guard !busy, !stale, draft == preview else { return }
                problem = nil
                saving = draft
            } label: {
                Text(verbatim: draft.saveTitle).fixedSize(horizontal: false, vertical: true)
            }
            .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("guided.save")
            .disabled(
                (draft.newFrames + draft.knownFrames).contains { id in
                    guard let frame = review.image(id) else { return true }
                    return UIImage(data: frame.jpegData) == nil
                })
        }
    }
}
