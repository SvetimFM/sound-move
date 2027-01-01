import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

struct StatedSize: View {
    @Binding var volume: String
    @Binding var weight: String

    var body: some View {
        TextField("Volume in cubic feet", text: $volume)
            .keyboard(.decimalPad).accessibilityIdentifier("shipment.volume")
        TextField("Weight in pounds", text: $weight)
            .keyboard(.decimalPad).accessibilityIdentifier("shipment.weight")
        Text(
            "Use the figures the mover gave you for this document. Leave unknown units blank. Use a decimal point and up to two decimal places."
        )
        .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
    }
}

struct StatedSizeButton: View {
    let work: MoveWorkspace
    let entry: UUID
    let name: String
    @State private var editing: ShipmentEntry?

    var body: some View {
        let source = ShipmentEntry(work.board, entry: entry)
        VStack(alignment: .leading, spacing: 6) {
            DetailPair(name: name, value: source?.reading?.label ?? "Not recorded")
            if let source, source.householdID == work.app.household?.id {
                if let warning = source.correctionNotice {
                    Label(warning, systemImage: "exclamationmark.circle").foregroundStyle(HomerTheme.warning)
                }
                Button(source.hasFigures ? "Correct these figures" : "Add mover’s figures") { editing = source }
                    .accessibilityHint(Text(verbatim: name))
                    .accessibilityIdentifier(
                        work.board.offers.contains { $0.id == entry } ? "shipment.editOffer" : "shipment.editRequest"
                    )
                    .frame(minHeight: 44)
            }
        }
        .openSheet(item: $editing) { earlier in
            StatedSizeSheet(work: work, source: earlier, name: name)
        }
    }
}

private struct StatedSizeSheet: View {
    let work: MoveWorkspace
    let source: ShipmentEntry
    let name: String
    @State private var volume: String
    @State private var weight: String
    @State private var withdraw = false
    @State private var verified = false

    init(work: MoveWorkspace, source: ShipmentEntry, name: String) {
        self.work = work
        self.source = source
        self.name = name
        _volume = State(initialValue: source.reading?.volume.map(ShipmentReading.number) ?? "")
        _weight = State(initialValue: source.reading?.weight.map(ShipmentReading.number) ?? "")
    }

    private var current: Bool {
        work.app.household?.id == source.householdID && source.current(on: work.board)
    }

    var body: some View {
        MoveEditor(
            title: "Mover’s figures", button: withdraw ? "Remove" : "Save",
            enabled: current && (verified || source.correctionNotice == nil), save: save
        ) {
            if current {
                Section(name) {
                    if let problem = source.correctionNotice {
                        Label(problem, systemImage: "exclamationmark.circle").foregroundStyle(HomerTheme.warning)
                        Toggle("I checked the original record", isOn: $verified)
                    }
                    if !withdraw { StatedSize(volume: $volume, weight: $weight) }
                }
                if source.hasFigures {
                    Section {
                        Toggle("Remove both stated figures", isOn: $withdraw)
                            .accessibilityIdentifier("shipment.withdraw")
                        if withdraw {
                            Text(
                                "Remove the current figures from this comparison. The offer, request, payments and earlier entries in Activity stay on file."
                            )
                            .foregroundStyle(HomerTheme.warning)
                        } else {
                            Text(
                                "Correct your entry here. If the company gave you a new offer, keep a separate revision."
                            )
                        }
                    }
                }
            } else {
                Label(
                    "The record changed. Close this sheet and check the latest figures.",
                    systemImage: "exclamationmark.circle"
                ).foregroundStyle(HomerTheme.warning)
            }
        }
    }

    private func save() throws {
        guard current else { throw ShipmentEditError.stale }
        let correction = try source.edit(
            volume: withdraw ? "" : volume, weight: withdraw ? "" : weight,
            withdraw: withdraw, verified: verified)
        try work.app.store.saveShipment(correction, context: work.app.context())
        work.app.triggerSync()
        do { try work.refresh() } catch {
            work.problem = "Figures updated. Reopen the move to see the change."
        }
    }
}

struct ShipmentComparisonView: View {
    @Environment(\.dismiss) private var dismiss
    let work: MoveWorkspace
    let chargeID: UUID

    private struct Scope: Hashable {
        let move: UUID
        let owner: UUID?
        let request: UUID
    }

    private struct Opening: Identifiable {
        let id = UUID()
        let report: ShipmentComparison
        let includeRanges: Bool
    }
    private struct Prepared: Identifiable {
        let source: Opening
        let text: String
        var id: UUID { source.id }
    }

    @State private var result: ShipmentComparison?
    @State private var failed = false
    @State private var includeRanges = false
    @State private var opening: Opening?
    @State private var draft: Prepared?
    @State private var help = false
    @State private var notice: String?
    @AccessibilityFocusState private var focusNotice: Bool

    private var current: ShipmentComparison? {
        guard let result, result.householdID == work.app.household?.id, result.charge.id == chargeID,
            result.current(on: work.board)
        else { return nil }
        return result
    }

    var body: some View {
        let scope = Scope(move: work.board.move.id, owner: work.app.household?.id, request: chargeID)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                    if let live = current {
                        comparison(live)
                    } else if failed {
                        ContentUnavailableView(
                            "Can’t compare this entry", systemImage: "doc.questionmark",
                            description: Text("The request may have been removed. Close this view and check Activity."))
                    } else {
                        ProgressView("Checking the original list…")
                    }
                }.homerContent()
            }
            .homerScreen()
            .navigationTitle("Check the request")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("shipment.done")
                }
            }
            .task(id: scope) { await observe(scope) }
            .task(id: opening?.id) {
                if let opening { await prepare(opening) }
            }
            .openSheet(item: $draft, onDismiss: { includeRanges = false }) { prepared in
                if let live = current, live.sameEvidence(as: prepared.source.report) {
                    DraftSheet(
                        title: "Request an itemization", text: prepared.text,
                        note: prepared.source.includeRanges ? "Includes the inventory estimates you selected." : nil)
                } else {
                    ContentUnavailableView(
                        "The comparison changed", systemImage: "arrow.triangle.2.circlepath",
                        description: Text("Close this sheet and review the current figures before drafting again."))
                }
            }
            .openCover(isPresented: $help) { PublicHelpSheet(startPriceCheck: true) }
        }
    }

    private func reset() {
        opening = nil
        draft = nil
        includeRanges = false
        result = nil
    }

    private func observe(_ scope: Scope) async {
        reset()
        failed = false
        notice = nil
        guard let owner = scope.owner, owner == work.board.move.householdId else {
            failed = true
            return
        }
        do {
            for try await snapshot in work.app.store.observeShipment(
                moveID: scope.move, householdID: owner, chargeID: scope.request)
            {
                guard !Task.isCancelled else { return }
                guard let snapshot, snapshot.householdID == work.app.household?.id else {
                    reset()
                    failed = true
                    return
                }
                if !snapshot.current(on: work.board) { try work.refresh() }
                if let earlier = result, !earlier.sameEvidence(as: snapshot) {
                    let reviewing = draft != nil || opening != nil || includeRanges
                    reset()
                    if reviewing {
                        notice = "The comparison changed. Review the figures and choose what to include again."
                        focusNotice = true
                    }
                }
                if snapshot.current(on: work.board) {
                    result = snapshot
                    failed = false
                }
            }
        } catch {
            guard !Task.isCancelled else { return }
            reset()
            failed = true
        }
    }

    private func prepare(_ request: Opening) async {
        let store = work.app.store
        let report = request.report
        let include = request.includeRanges
        do {
            let text = try await Task.detached(priority: .userInitiated) {
                try store.shipmentDraft(report, includeRanges: include)
            }.value
            guard !Task.isCancelled, opening?.id == request.id else { return }
            guard let live = current, live.sameEvidence(as: report), include == includeRanges else {
                throw ShipmentEditError.stale
            }
            draft = Prepared(source: request, text: text)
            opening = nil
        } catch {
            guard !Task.isCancelled, opening?.id == request.id else { return }
            opening = nil
            includeRanges = false
            notice = "Couldn’t verify these figures. Check the latest entry before drafting again."
            focusNotice = true
        }
    }

    @ViewBuilder
    private func comparison(_ report: ShipmentComparison) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HomerEyebrow(title: "Additional request")
            Text(MoveMoney.display(report.charge.value.amount)).font(HomerTheme.display)
                .monospacedDigit().minimumScaleFactor(0.75)
            Text(verbatim: report.charge.value.reason)
            Text(report.charge.occurredAt.formatted()).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            Button {
                help = true
            } label: {
                Label("Check a price change", systemImage: "questionmark.circle").frame(minHeight: 44)
            }
            .accessibilityIdentifier("shipment.public")
            .accessibilityHint("Open public questions without your move or figures.")
        }
        VStack(alignment: .leading, spacing: 12) {
            HomerSectionHeading(title: "What the mover stated")
            if let offer = report.offer {
                Text(verbatim: work.board.reference(offer)).font(.headline)
                let summary = ReceiptSummary(work.board, for: offer.id)
                DetailPair(name: "Linked payments, net", value: summary.net)
                if let warning = summary.warning { ReceiptNotice(message: warning) }
                StatedSizeButton(work: work, entry: offer.id, name: "On the linked offer")
                Divider()
            } else {
                Text(work.board.offerLabel(report.charge.value.offerId))
            }
            StatedSizeButton(work: work, entry: report.charge.id, name: "At the additional request")
            if let change = report.change {
                DetailPair(name: "Difference in stated figures", value: change)
            }
            if let timing = report.timing { explanation(timing) }
            if let message = report.figures.missing.explanation, report.offer != nil {
                explanation(message)
            }
            Text(
                "A difference doesn’t establish what you owe. Ask for the measurements, rates, credits and authorization in writing."
            )
            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            WeightButton(work: work, request: chargeID)
        }.homerSurface()

        VStack(alignment: .leading, spacing: 14) {
            HomerSectionHeading(title: "Your inventory at the time")
            if let message = report.unavailable { explanation(message) }
            if let history = report.history {
                estimate("When the offer was saved", history.earlier)
                estimate("When the request was logged", history.later)
                if !history.revisions.isEmpty {
                    Text("What changed").font(.headline).accessibilityAddTraits(.isHeader)
                    ForEach(history.revisions, id: \.self) { text in
                        Text(verbatim: text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    }
                }
                if history.included.lines > 0 { estimate("Newly included lines", history.included) }
                if history.setAside.lines > 0 { estimate("Set aside since the offer", history.setAside) }
            }
            Text(report.note).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }
        VStack(alignment: .leading, spacing: 12) {
            if let notice {
                explanation(notice).accessibilityFocused($focusNotice)
            }
            if let label = report.history?.draftLabel {
                Toggle(isOn: $includeRanges) { Text(verbatim: label) }
                    .disabled(opening != nil).accessibilityIdentifier("shipment.ranges")
                Text(
                    "Only complete totals for matching units and general notes on list changes. Room and item names stay private."
                )
                .font(.footnote)
            }
            Button(opening == nil ? "Draft an itemization request" : "Checking the figures…") {
                guard opening == nil, draft == nil, current?.sameEvidence(as: report) == true else { return }
                notice = nil
                opening = Opening(report: report, includeRanges: includeRanges)
            }.buttonStyle(HomerPrimaryButtonStyle())
                .disabled(opening != nil)
                .accessibilityIdentifier("shipment.draft")
        }
    }

    private func explanation(_ text: String) -> some View {
        Label {
            Text(verbatim: text)
        } icon: {
            Image(systemName: "info.circle")
        }
        .foregroundStyle(HomerTheme.warning)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func estimate(_ label: String, _ point: ShipmentInventory) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(.headline).accessibilityAddTraits(.isHeader)
            Text(verbatim: point.description).font(.subheadline)
            if point.lines > 0 {
                ForEach(point.estimates) { unit in
                    VStack(alignment: .leading, spacing: 3) {
                        DetailPair(name: unit.unit.title, value: unit.range ?? "Incomplete")
                            .monospacedDigit()
                        Text(verbatim: unit.detail).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }.accessibilityElement(children: .combine)
                }
            }
        }.homerSurface()
    }
}
