import HomerData
import HomerDomain
import SwiftUI

/// The PDF gets its own reading area. Even in landscape with large
/// text, every action below the page can scroll into view.
struct LossReadingArea<Reader: View, Controls: View>: View {
    @ViewBuilder let reader: Reader
    @ViewBuilder let controls: Controls
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        GeometryReader { geo in
            let height = geo.size.height
            let panel = min(height * 0.52, size.isAccessibilitySize ? 360 : 244)
            VStack(spacing: 0) {
                reader.frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) { controls }.homerContent()
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
                .frame(height: panel)
            }
        }
    }
}

struct LossPageSheet: View {
    let desk: LossPresentation
    let work: MoveWorkspace
    let paper: ClaimPaper
    @Environment(\.dismiss) private var dismiss
    @State private var number = 1
    @State private var jump = ""
    @FocusState private var editing: Bool
    @State private var loaded: (request: Request, bytes: Data)?
    @State private var problem: LossProblem?
    @AccessibilityFocusState private var notice: Bool
    private struct Request: Hashable {
        let page: ClaimPage
        let revision: UUID
        let pass: Int
    }
    private var w: LossWords { desk.words }
    private var page: ClaimPage { ClaimPage(paper: paper, number: number) }
    private var request: Request { Request(page: page, revision: work.app.fileRevision, pass: work.app.syncPassCount) }
    private var active: Bool {
        desk.open && desk.paper == paper && desk.flow.step == .evidence
            && desk.flow.letter.choices.papers.contains(paper)
    }
    private var position: String { w[.pageName] + " \(number) / \(paper.pageCount)" }
    private var pick: LossSelection { desk.flow.letter.evidence }
    var body: some View {
        let now = request
        NavigationStack {
            Group {
                if !active {
                    Text(verbatim: w[.missingStore])
                } else {
                    LossReadingArea {
                        if let loaded, loaded.request == now {
                            InMemoryPDF(data: loaded.bytes, page: 1).id(now)
                        } else if let problem {
                            ScrollView { Text(verbatim: problem.message(w)).padding() }
                        } else {
                            ProgressView(w[.viewing])
                        }
                    } controls: {
                        navigation
                        if let problem {
                            Text(verbatim: problem.message(w)).foregroundStyle(HomerTheme.danger)
                                .accessibilityFocused($notice).accessibilityIdentifier("claim.page.problem")
                        }
                        Toggle(w[.selectedPage], isOn: choice).frame(minHeight: 44)
                            .accessibilityHint(position)
                            .disabled(
                                !jump.isEmpty
                                    || (!pick.pages.contains(page) && (loaded?.request != now || !pick.canAddPage()))
                            )
                            .accessibilityIdentifier("claim.page.include")
                        DetailPair(name: w[.attachments], value: String(pick.count))
                        Text(verbatim: w[.proofHelp]).font(.subheadline)
                        Text(verbatim: w[.proofLimits]).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                    }
                }
            }
            .homerScreen().navigationTitle(paper.heading(spanish: w.spanish)).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(w[.doneProof]) { dismiss() }.accessibilityIdentifier("claim.page.done")
                }
            }
        }.privacySensitive()
            .environment(\.locale, desk.language)
            .task(id: now) { await review(now) }
    }
    private var choice: Binding<Bool> {
        Binding(
            get: { pick.pages.contains(page) },
            set: { on in
                guard jump.isEmpty else { return }
                var next = pick
                if on {
                    guard loaded?.request == request, active else { return }
                    next.pages.insert(page)
                } else {
                    next.pages.remove(page)
                }
                do {
                    try desk.selection(next)
                    if loaded?.request == request { problem = nil }
                } catch {
                    problem = LossPresentation.failure(error)
                    notice = true
                }
            })
    }
    @ViewBuilder private var navigation: some View {
        if paper.pageCount > 1 {
            HStack(spacing: 12) {
                Button {
                    move(number - 1)
                } label: {
                    Image(systemName: "chevron.backward").frame(minWidth: 44, minHeight: 44)
                }.accessibilityLabel(w[.pageBack]).disabled(number == 1)
                Text(verbatim: position).monospacedDigit().font(.headline)
                    .frame(maxWidth: .infinity).accessibilityIdentifier("claim.page.number")
                Button {
                    if number < paper.pageCount { move(number + 1) }
                } label: {
                    Image(systemName: "chevron.forward").frame(minWidth: 44, minHeight: 44)
                }.accessibilityLabel(w[.pageNext]).disabled(number >= paper.pageCount)
            }
            if paper.pageCount > 6 {
                HStack(spacing: 10) {
                    TextField(w[.pageName], text: $jump).keyboard(.numberPad)
                        .textFieldStyle(.roundedBorder).focused($editing)
                        .frame(minWidth: 66, minHeight: 44)
                        .onSubmit(go)
                        .onChange(of: jump) { _, _ in
                            if problem?.reason == .pageRange { problem = nil }
                        }
                    Button(w[.firstPage], action: go).frame(minHeight: 44)
                }
            }
        } else {
            Text(verbatim: position).font(.headline)
        }
    }
    private func go() {
        editing = false
        guard let value = Int(jump.trimmingCharacters(in: .whitespaces)), value > 0, value <= paper.pageCount else {
            problem = .init(.pageRange)
            notice = true
            return
        }
        move(value)
    }
    private func move(_ target: Int) {
        guard target > 0, target <= paper.pageCount else { return }
        editing = false
        jump = ""
        if target != number || loaded != nil { problem = nil }
        number = target
    }
    private func review(_ target: Request) async {
        loaded = nil
        problem = nil
        guard desk.live() != nil, active, let owner = desk.owner else { return }
        do {
            let bytes = try await LossPacket.page(
                target.page, owner: owner, documents: work.app.documentBlobStore, spanish: w.spanish)
            try Task.checkCancellation()
            guard request == target, desk.live() != nil, active, owner == desk.owner else { return }
            loaded = (target, bytes)
        } catch {
            if !Task.isCancelled, request == target, active {
                problem = LossPresentation.failure(error)
                notice = true
            }
        }
    }
}
