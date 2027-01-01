import HomerContracts
import HomerDomain
import SwiftUI

/// "Compare quotes" (docs/briefs/phase-2a-compare-quotes.md): side by side, evaluated for *this*
/// move. Every row's value, state and derivation comes from `QuoteComparisonBuilder` - this view
/// only renders what that returns and decides the one trivial thing the brief leaves to the UI
/// layer: table at normal text sizes, stacked per-quote cards (same rows) at accessibility sizes.
struct QuoteComparisonView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let moveId: UUID

    @State private var comparison: QuoteComparison?
    @State private var sheetTarget: SheetTarget?

    private static let labelColumnWidth: CGFloat = 116
    private static let valueColumnWidth: CGFloat = 148

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                header
                content
            }
            .homerContent()
        }
        .homerScreen()
        .navigationTitle("Compare quotes")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: moveId) {
            if let board = try? environment.store.moveBoard(id: moveId) { refresh(board) }
            #if DEBUG
            // No UI automation in this environment to tap a cell open by hand (the same note on
            // QuoteCardView's own `--homer-screenshot-quote-source`) - opens a real derived cell
            // from whatever just got built, never fabricated text, so the "explains a derived
            // value" sheet is screenshottable too.
            if ProcessInfo.processInfo.arguments.contains("--homer-screenshot-compare-quotes-source"), let first = comparison?.columns.first {
                let cell = first.cell(for: .expectedFinal)
                open(cell, row: .expectedFinal, documentId: first.documentId)
            }
            #endif
            do {
                for try await updated in environment.store.observeMoveBoard(id: moveId) {
                    guard !Task.isCancelled else { return }
                    guard let updated else { comparison = nil; sheetTarget = nil; return }
                    refresh(updated)
                }
            } catch {
                if !Task.isCancelled { comparison = nil; sheetTarget = nil }
            }
        }
        .openSheet(item: $sheetTarget) { target in
            sheetView(for: target)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            HomerEyebrow(title: "Evaluated for this move")
            HomerSectionHeading(
                title: "Compare your quotes",
                detail: "Compare roles, price terms and inventory. Columns follow the midpoint of each planning scenario. Check the actual fees and services before deciding.",
            )
        }
    }

    @ViewBuilder
    private var content: some View {
        if let comparison, comparison.columns.count >= 2 {
            if dynamicTypeSize.isAccessibilitySize {
                stackedCards(comparison)
            } else {
                VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
                    // The table is wider than the screen: say so, so the second and third quote
                    // aren't missed.
                    Label("\(comparison.columns.count) quotes. Scroll sideways to see each one.", systemImage: "arrow.left.and.right")
                        .font(.footnote)
                        .foregroundStyle(HomerTheme.secondaryInk)
                    table(comparison)
                }
            }
        } else {
            Text("Add at least two quotes to compare them here.")
                .font(.subheadline)
                .foregroundStyle(HomerTheme.secondaryInk)
        }
    }

    private func refresh(_ board: MoveBoard) {
        let updated = QuoteComparisonBuilder.build(quotes: environment.quoteComparisonInputs(board: board))
        if let previous = comparison, previous != updated, case .derived = sheetTarget {
            sheetTarget = nil
        }
        comparison = updated
    }

    // MARK: - Horizontally scrolling table (normal text sizes)

    private func table(_ comparison: QuoteComparison) -> some View {
        ScrollView(.horizontal, showsIndicators: true) {
            Grid(alignment: .leading, horizontalSpacing: HomerTheme.Space.inset, verticalSpacing: HomerTheme.Space.medium) {
                ForEach(QuoteComparisonRowKind.allCases, id: \.self) { row in
                    GridRow(alignment: .top) {
                        Text(row.label)
                            .font(.subheadline.weight(.semibold))
                            .frame(width: Self.labelColumnWidth, alignment: .leading)
                        ForEach(comparison.columns) { column in
                            cellButton(column.cell(for: row), row: row, documentId: column.documentId)
                                .frame(width: Self.valueColumnWidth, alignment: .leading)
                        }
                    }
                    if row != QuoteComparisonRowKind.allCases.last {
                        Divider().gridCellColumns(comparison.columns.count + 1)
                    }
                }
            }
            .padding(.vertical, HomerTheme.Space.small)
        }
    }

    // MARK: - Stacked per-quote cards, same rows (accessibility text sizes)

    private func stackedCards(_ comparison: QuoteComparison) -> some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
            ForEach(comparison.columns) { column in
                VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
                    ForEach(QuoteComparisonRowKind.allCases, id: \.self) { row in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.label)
                                .font(.caption)
                                .foregroundStyle(HomerTheme.secondaryInk)
                            cellButton(column.cell(for: row), row: row, documentId: column.documentId)
                        }
                    }
                }
                .homerSurface()
            }
        }
    }

    // MARK: - One cell, shared by both layouts

    private func cellButton(_ cell: QuoteComparisonCell, row: QuoteComparisonRowKind, documentId: UUID) -> some View {
        Button {
            open(cell, row: row, documentId: documentId)
        } label: {
            cellLabel(cell)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(cell.detail == .none)
        .accessibilityLabel(accessibilityLabel(for: cell, row: row))
    }

    private func cellLabel(_ cell: QuoteComparisonCell) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if cell.isEmphasized {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(HomerTheme.warning)
                        .accessibilityHidden(true)
                }
                Text(Self.displayText(for: cell))
                    .font(.body)
                    .foregroundStyle(Self.textColor(for: cell.state))
                    .multilineTextAlignment(.leading)
                if cell.detail != .none {
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            if cell.state == .checkThis {
                Label("Check this", systemImage: "exclamationmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .labelStyle(.titleAndIcon)
                    .foregroundStyle(HomerTheme.warning)
            }
        }
    }

    private static func displayText(for cell: QuoteComparisonCell) -> String {
        guard cell.value.isEmpty else { return cell.value }
        switch cell.state {
        case .notStated: return "Not stated"
        case .stillReading: return "Still reading\u{2026}"
        case .verified, .checkThis: return ""
        }
    }

    private static func textColor(for state: QuoteComparisonCellState) -> Color {
        switch state {
        case .verified, .checkThis: HomerTheme.ink
        case .notStated, .stillReading: HomerTheme.secondaryInk
        }
    }

    private func accessibilityLabel(for cell: QuoteComparisonCell, row: QuoteComparisonRowKind) -> String {
        var parts = ["\(row.label): \(Self.displayText(for: cell))"]
        if cell.state == .checkThis { parts.append("Check this") }
        if cell.isEmphasized { parts.append("Worth a closer look") }
        return parts.joined(separator: ". ")
    }

    // MARK: - Tapping a cell: its source, or a derived explanation

    private func open(_ cell: QuoteComparisonCell, row: QuoteComparisonRowKind, documentId: UUID) {
        switch cell.detail {
        case .factPath(let factPath):
            sheetTarget = .source(documentId: documentId, factPath: factPath)
        case .derived(let explanation):
            sheetTarget = .derived(title: row.label, explanation: explanation)
        case .none:
            break
        }
    }

    private enum SheetTarget: Identifiable {
        case source(documentId: UUID, factPath: String)
        case derived(title: String, explanation: String)

        var id: String {
            switch self {
            case .source(let documentId, let factPath): "source-\(documentId.uuidString)-\(factPath)"
            case .derived(let title, let explanation): "derived-\(title)-\(explanation)"
            }
        }
    }

    @ViewBuilder
    private func sheetView(for target: SheetTarget) -> some View {
        switch target {
        case .source(let documentId, let factPath):
            QuoteSourceSheetView(documentId: documentId, factPath: factPath, displayTitle: QuoteCardView.title(for: factPath))
        case .derived(let title, let explanation):
            derivedExplanationSheet(title: title, explanation: explanation)
        }
    }

    /// "Explains a derived value (method and inputs)" (brief) - a cost range, an inventory-match
    /// percentage, a risk level or an FMCSA-resolved role: none of these rest on one quote fact,
    /// so there is no source sheet to open; this just shows the explanation
    /// `QuoteComparisonBuilder` already wrote.
    private func derivedExplanationSheet(title: String, explanation: String) -> some View {
        NavigationStack {
            ScrollView {
                Text(explanation)
                    .font(.body)
                    .padding(HomerTheme.Space.inset)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .homerScreen()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { sheetTarget = nil }
                }
            }
        }
    }
}
