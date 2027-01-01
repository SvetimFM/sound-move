import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

/// Rank current concerns across quotes and any failed imports together.
/// Use the observed board so a remote edit clears a superseded warning.
struct MoveHomeAttentionSection: View {
    @Environment(AppEnvironment.self) private var environment
    let board: MoveBoard
    private var moveId: UUID { board.move.id }
    @State private var importUpdate: String?
    @State private var undeliverableImports: [UndeliverableImport] = []
    /// docs/briefs/phase-2c-questions-to-send.md: "'Questions to send'... on each 'Needs your
    /// attention' card that has questions" - which quote's sheet to open, identified
    /// (`AttentionCard.documentId`) rather than a plain `Bool`, since this section can show cards
    /// from more than one quote at once.
    @State private var questionsToSendDocumentId: UUID?

    @State private var readFailed = false
    @State private var loadedSession: UUID?
    @State private var expanded = false

    private var visibleWarnings: [UndeliverableImport] {
        guard environment.householdLookupStatus == .idle,
              environment.household?.id == board.move.householdId,
              loadedSession == environment.importSession else { return [] }
        return undeliverableImports.filter { $0.applies(to: board.move) }
    }

    var body: some View {
        Group {
            let warnings = visibleWarnings
            let overview = AttentionCardBuilder.overview(
                quarantineCards: warnings.map(\.card), flaggedDocuments: board.currentQuoteFlags(now: Date()))
            if !overview.summary.isEmpty || readFailed {
                VStack(alignment: .leading, spacing: 14) {
                    HomerSectionHeading(title: "Needs your attention")
                    if readFailed {
                        Label("Couldn’t check for failed imports. Unlock this device and check available storage.",
                              systemImage: "doc.questionmark")
                            .font(.subheadline)
                        Button("Check imports again") { refresh() }.frame(minHeight: 44)
                    }
                    if let label = overview.moreLabel {
                        DisclosureGroup(isExpanded: $expanded) {
                            cards(overview.remaining, warnings: warnings)
                                .padding(.vertical, 8)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                if let title = overview.criticalTitle {
                                    Label(title, systemImage: "exclamationmark.octagon.fill")
                                        .font(.headline).foregroundStyle(HomerTheme.danger)
                                }
                                Text(label).font(.subheadline.weight(.semibold))
                            }
                            .frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("attention.more")
                    }
                    cards(overview.summary, warnings: warnings)
                }
            } else {
                Color.clear.frame(width: 0, height: 0)
            }
        }
        .task(id: environment.inboxRevision) { refresh() }
        .onChange(of: moveId) { _, _ in refresh() }
        .alert("Import warning", isPresented: .constant(importUpdate != nil), presenting: importUpdate) { _ in
            Button("OK") { importUpdate = nil }
        } message: { Text($0) }
        .openSheet(isPresented: isShowingQuestionsToSend) {
            if let documentId = questionsToSendDocumentId {
                QuestionsToSendSheetView(documentId: documentId, moveId: moveId)
            }
        }
    }

    private var isShowingQuestionsToSend: Binding<Bool> {
        Binding(get: { questionsToSendDocumentId != nil }, set: { if !$0 { questionsToSendDocumentId = nil } })
    }

    private func refresh() {
        do {
            undeliverableImports = try environment.undeliverableImports(for: board.move)
            loadedSession = environment.importSession
            readFailed = false
        } catch {
            undeliverableImports = []
            loadedSession = nil
            readFailed = true
        }
    }

    @ViewBuilder
    private func cards(_ items: [AttentionCardBuilder.MoveHomeCard], warnings: [UndeliverableImport]) -> some View {
        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
            switch item {
            case .quarantine(let failed):
                if let index = warnings.firstIndex(where: { $0.documentId == failed.documentId }) {
                    let review = warnings[index]
                    quarantineCardView(review, index: index, total: warnings.count)
                        .id(review)
                }
            case .attention(let attention):
                attentionCardView(attention).id(attention)
            }
        }
    }

    private func quarantineCardView(_ review: UndeliverableImport, index: Int, total: Int) -> some View {
        let card = review.card
        let name = review.label(index: index, total: total)
        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(.subheadline.weight(.semibold))
                Text(review.date, format: .dateTime.month().day().year().hour().minute()).font(.footnote)
                if let count = review.byteCount {
                    Text(ByteCountFormatter.string(fromByteCount: Int64(count), countStyle: .file))
                        .font(.footnote)
                }
            }
            .foregroundStyle(HomerTheme.secondaryInk)
            .accessibilityElement(children: .combine)
            Label(card.title, systemImage: "doc.questionmark")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(HomerTheme.warning)
            Text(card.explanation)
                .font(.footnote)
                .foregroundStyle(HomerTheme.secondaryInk)
            VStack(alignment: .leading, spacing: 8) {
                if card.canRetry {
                    Button {
                        clear(review, retry: true)
                    } label: {
                        Text("Allow another try").frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .accessibilityLabel("Allow another try for \(name)")
                    .accessibilityIdentifier("attention.retry.\(index)")
                }
                Button { clear(review, retry: false) } label: {
                    Text("Dismiss warning").frame(maxWidth: .infinity, minHeight: 44)
                }
                .accessibilityLabel("Dismiss warning for \(name)")
                .accessibilityIdentifier("attention.dismiss.\(index)")
                Text("To discard a pending copy, open Shared items and review it first.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
            .buttonStyle(.bordered)
        }
        .homerSurface()
    }

    private func clear(_ review: UndeliverableImport, retry: Bool) {
        do {
            try environment.clearImportWarning(review, for: board.move, retry: retry)
            refresh()
            if retry { importUpdate = "Reopen the PDF in Shared items or Files to try again." }
        } catch {
            refresh()
            importUpdate = "Couldn’t change this warning. It may have changed. Check your move and available storage, then review the current list."
        }
    }

    // --- risk-flag attention cards (docs/briefs/phase-1d-diff-and-risk.md deliverable 5) -------

    private func attentionCardView(_ card: AttentionCard) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(card.title, systemImage: Self.icon(for: card.severity))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Self.color(for: card.severity))
            Text(card.explanation)
                .font(.footnote)
                .foregroundStyle(HomerTheme.secondaryInk)
            // "draft messages come in Phase 2, so for now show 'Questions to ask this mover' as a
            // static list derived from the flags" (brief deliverable 5).
            VStack(alignment: .leading, spacing: 4) {
                Text("Questions to ask this mover")
                    .font(.caption.weight(.semibold))
                ForEach(card.actions, id: \.self) { action in
                    Text("\u{2022} \(action)")
                        .font(.caption)
                        .foregroundStyle(HomerTheme.secondaryInk)
                }
            }
            // docs/briefs/phase-2c-questions-to-send.md: "'Questions to send'... on each 'Needs
            // your attention' card that has questions" - opens the same sheet the quote card's
            // own button does, for the specific quote this card came from (`card.documentId`).
            Button {
                questionsToSendDocumentId = card.documentId
            } label: {
                Label("Questions to send", systemImage: "envelope")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
        }
        .homerSurface()
    }

    private static func icon(for severity: QuoteRiskSeverity) -> String {
        switch severity {
        case .critical: "exclamationmark.octagon.fill"
        case .high: "exclamationmark.triangle.fill"
        case .medium: "exclamationmark.circle.fill"
        }
    }

    private static func color(for severity: QuoteRiskSeverity) -> Color {
        switch severity {
        case .critical: HomerTheme.danger
        case .high: HomerTheme.warning
        case .medium: HomerTheme.warning
        }
    }
}
