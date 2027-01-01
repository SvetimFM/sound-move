import Combine
import PDFKit
import SwiftUI

/// A local PDF may have price changes on pages without a text layer.
/// Keep the cited line and the visible page distinct. The user can
/// scroll, step through the pages or return to the cited passage.
struct QuotePageReader: View {
    let document: PDFDocument
    let citation: Int?
    let selection: PDFSelection?
    let height: CGFloat
    var viewedPage: Binding<Int?>? = nil
    var householdPages: [Int] = []

    @StateObject private var position = ReadingPosition()
    @State private var choosing = false
    private var count: Int { document.pageCount }
    private var start: Int {
        if let citation, citation > 0 && citation <= count { return citation }
        return 1
    }
    private var current: Int { position.visible ?? start }

    var body: some View {
        VStack(spacing: 4) {
            if count > 1 {
                HStack(spacing: 4) {
                    step(-1)
                    Spacer(minLength: 0)
                    Button {
                        choosing = true
                    } label: {
                        HStack(spacing: 6) {
                            Text("Page \(current) of \(count)").monospacedDigit().multilineTextAlignment(.center)
                            Image(systemName: "chevron.up.chevron.down").imageScale(.small)
                        }
                        .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                    }
                    .accessibilityHint("Choose a page in the original")
                    .accessibilityIdentifier("quote.pdf.pages")
                    Spacer(minLength: 0)
                    step(1)
                }.padding(.horizontal, 12)
            }
            PageView(document: document, start: start, selection: selection, position: position)
                .frame(height: height)
            if !householdPages.isEmpty {
                if householdPages.count == 1, let page = householdPages.first {
                    if page == current {
                        Label("Household entry · page \(page)", systemImage: "bookmark")
                            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                    } else {
                        Button("Open household page \(page)") { position.go(to: page) }
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("quote.pdf.household.\(page)")
                    }
                } else {
                    Menu {
                        ForEach(householdPages, id: \.self) { page in
                            Button("Page \(page)") { position.go(to: page) }
                                .accessibilityIdentifier("quote.pdf.household.\(page)")
                        }
                    } label: {
                        Label("Pages your household marked", systemImage: "bookmark")
                            .frame(minHeight: 44)
                    }.accessibilityIdentifier("quote.pdf.household")
                }
            }
            if count > 1, current != start, citation != nil {
                Button {
                    position.go(to: start, highlight: selection)
                } label: {
                    Label("Back to cited page \(start)", systemImage: "arrow.uturn.backward")
                        .font(.subheadline).frame(minHeight: 44).multilineTextAlignment(.leading)
                }.accessibilityIdentifier("quote.pdf.citation")
            }
        }
        .onChange(of: position.visible, initial: true) { _, newPage in
            // Only the actual selection reported by PDFKit can be linked.
            viewedPage?.wrappedValue = newPage
        }
        .openSheet(isPresented: $choosing) {
            NavigationStack {
                List {
                    ForEach(1...count, id: \.self) { page in
                        Button {
                            position.go(to: page, highlight: page == start ? selection : nil)
                            choosing = false
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text("Page \(page)").monospacedDigit()
                                    if page == citation {
                                        Text("Cited passage").font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                                    }
                                }
                                Spacer()
                                if page == current { Image(systemName: "checkmark").accessibilityHidden(true) }
                            }.frame(minHeight: 44)
                        }
                        .accessibilityAddTraits(page == current ? .isSelected : [])
                        .accessibilityIdentifier("quote.pdf.go.\(page)")
                    }
                }
                .navigationTitle("Choose a page")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { choosing = false } }
                    if count > 6 {
                        ToolbarItem(placement: .primaryAction) {
                            Button("Last page") {
                                position.go(to: count)
                                choosing = false
                            }
                        }
                    }
                }
            }
        }
    }

    private func step(_ amount: Int) -> some View {
        let target = current + amount
        return Button {
            position.go(to: target, highlight: target == start ? selection : nil)
        } label: {
            Image(systemName: amount < 0 ? "chevron.backward" : "chevron.forward").frame(minWidth: 44, minHeight: 44)
        }
        .disabled(target < 1 || target > count)
        .accessibilityLabel(amount < 0 ? "Previous page" : "Next page")
        .accessibilityIdentifier(amount < 0 ? "quote.pdf.previous" : "quote.pdf.next")
    }
}

@MainActor private final class ReadingPosition: NSObject, ObservableObject {
    @Published private(set) var visible: Int?
    private weak var reader: PDFView?

    func connect(_ view: PDFView) {
        if reader === view { return }
        NotificationCenter.default.removeObserver(self)
        reader = view
        NotificationCenter.default.addObserver(
            self, selector: #selector(changed(_:)), name: .PDFViewPageChanged, object: view)
    }

    // PDFKit can post while SwiftUI is attaching the view. Sample its
    // final page on the main actor, after that update has completed.
    @objc private nonisolated func changed(_ source: Notification) { refresh() }

    private nonisolated func refresh() {
        Task { @MainActor [weak self] in
            guard let self, let reader, let file = reader.document, let page = reader.currentPage else { return }
            let index = file.index(for: page)
            if index >= 0, index < file.pageCount, visible != index + 1 { visible = index + 1 }
        }
    }

    func go(to number: Int, highlight: PDFSelection? = nil) {
        guard let reader, let file = reader.document, number > 0, number <= file.pageCount,
            let page = file.page(at: number - 1)
        else { return }
        reader.go(to: page)
        if let highlight {
            reader.setCurrentSelection(highlight, animate: false)
            reader.highlightedSelections = [highlight]
            reader.scrollSelectionToVisible(nil)
        }
        refresh()
    }
}

private struct PageView: UIViewRepresentable {
    let document: PDFDocument
    let start: Int
    let selection: PDFSelection?
    let position: ReadingPosition

    func makeUIView(context: Context) -> PDFView {
        let view = ReadingPDFView.reader()
        view.displayMode = .singlePageContinuous
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        guard view.document !== document else { return }
        position.connect(view)
        view.document = document
        position.go(to: start, highlight: selection)
    }
}
