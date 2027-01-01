import HomerContracts
import HomerDomain
import PhotosUI
import SwiftUI

private struct TruckJump: Equatable {
    let id = UUID()
    let unchecked: Bool
}

struct TruckView: View {
    let work: MoveWorkspace
    let reader: ScrollViewProxy?
    @State private var recording = false
    @State private var scanning = false
    @State private var transition: TruckStageReview?
    @State private var showAfterDismissal: TruckStageReview?
    @State private var jump: TruckJump?
    @State private var review: ConditionReview?
    @State private var stickers = false
    @State private var tagging: StickerReview?
    @State private var inspection: BoxInspection?
    @State private var money = false

    var body: some View {
        let board = work.board
        let stage = board.stage
        let index = TruckListIndex(board)
        let cargo = index.householdTags.cargo
        let arrival = stage.isArrival
        VStack(alignment: .leading, spacing: 8) {
            HomerEyebrow(title: stage.label)
            if !cargo.lines.isEmpty {
                Text(arrival ? cargo.deliverySummary : cargo.pickupSummary)
                    .font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader).accessibilityIdentifier("truck.count")
            } else {
                HomerSectionHeading(title: "No belongings on the list yet")
                MoveRowLink(work: work, destination: .rooms, title: "Add your first belongings")
            }
            PublicHelpButton(work: work)
            if let offer = board.selected, stage != .closed { HandoffNotice(work: work, offer: offer) }
            CrewLink(work: work, resume: true, onlyUnfinished: true)
            TruckCheckButton(work: work)
            OvernightButton(work: work)
            if arrival && !cargo.lines.isEmpty { UnpackingLink(work: work) }
            stageActions(board)
            if stage == .closed { MoveRowLink(work: work, destination: .household) }
            Divider()
            MoveToolGroup(title: "Charges, weight & delivery problems", id: "truck.problems") {
                Button {
                    money = true
                } label: {
                    Label("Record an unexpected charge", systemImage: "receipt").frame(minHeight: 44)
                }
                WeightButton(work: work)
                ReleaseButton(work: work)
                if arrival && (cargo.missing > 0 || cargo.damaged > 0) {
                    LossButton(work: work)
                }
                MoveRowLink(work: work, destination: .issues, detail: board.summary(for: .issues))
            }
            MoveToolGroup(title: "Crew, notes & files", id: "truck.files") {
                CrewLink(work: work)
                Button {
                    recording = true
                } label: {
                    Label("Log crew, paperwork or a promise", systemImage: "square.and.pencil").frame(minHeight: 44)
                }
                PaperScanButton(work: work)
                OfflineFilesLink(work: work)
                CustodyEvidenceLink(work: work)
                MoveRowLink(work: work, destination: .history)
            }
        }
        .toolbar {
            if !cargo.lines.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        jump = TruckJump(unchecked: false)
                    } label: {
                        Label("Find a box or item", systemImage: "magnifyingglass")
                            .frame(minWidth: 44, minHeight: 44)
                    }.accessibilityIdentifier("truck.search")
                }
            }
        }
        .openSheet(isPresented: $money) { MoneySheet(work: work) }
        .openSheet(isPresented: $recording) { JournalSheet(work: work) }
        .openSheet(isPresented: $scanning) {
            BoxCustodyScanView(
                moveID: board.move.id, homeId: board.move.originHomeId, point: arrival ? .delivered : .loaded)
        }
        .openSheet(isPresented: $stickers) { StickerDesk(work: work) }
        .openSheet(item: $tagging) { StickerEditor(work: work, review: $0) }
        .openSheet(item: $review) { ConditionSheet(work: work, review: $0) }
        .openSheet(item: $inspection) { InspectionSheet(work: work, review: $0) }
        .openSheet(item: $transition, onDismiss: showRemaining) { request in
            TruckStageSheet(work: work, review: request) { showAfterDismissal = request }
        }
        if !cargo.lines.isEmpty {
            TruckChecklist(
                work: work, board: board, index: index, reader: reader, jump: jump,
                scanning: $scanning, stickers: $stickers, review: $review, inspection: $inspection, tagging: $tagging
            )
            .id(board.move.id)
        }
    }

    private func stageActions(_ board: MoveBoard) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 18) { stepButtons(board) }.fixedSize()
            VStack(alignment: .leading, spacing: 4) { stepButtons(board) }
        }
        .multilineTextAlignment(.leading)
    }

    @ViewBuilder private func stepButtons(_ board: MoveBoard) -> some View {
        let stage = board.stage
        Button {
            advance(board)
        } label: {
            Text(stage.actionTitle).frame(minHeight: 44)
        }
        .accessibilityIdentifier("truck.stage")
        if stage == .planning || stage == .pickup {
            Button {
                advance(board, skipping: true)
            } label: {
                Text("Already at delivery?").frame(minHeight: 44)
            }
            .accessibilityIdentifier("truck.skip")
        }
    }

    private func advance(_ displayed: MoveBoard, skipping: Bool = false) {
        do {
            let request = try TruckStageReview(displayed, alreadyAtDelivery: skipping)
            if request.asksBeforeSaving {
                transition = request
            } else if try !work.saveStage(request) {
                work.problem = MoveWorkspace.stageRefreshMessage
            }
        } catch {
            work.problem = MoveWorkspace.message(error)
            try? work.refresh()
        }
    }

    private func showRemaining() {
        guard let requested = showAfterDismissal else { return }
        showAfterDismissal = nil
        guard requested.moveID == work.board.move.id, requested.from == work.board.stage else {
            work.problem = TruckStageError.changed.localizedDescription
            return
        }
        jump = TruckJump(unchecked: true)
    }
}

/// Keep typing and filtering local. Rebuild the two indexes only
/// when a new board arrives or the outer view changes.
private struct TruckChecklist: View {
    let work: MoveWorkspace
    let board: MoveBoard
    let index: TruckListIndex
    let reader: ScrollViewProxy?
    let jump: TruckJump?
    @Binding var scanning: Bool
    @Binding var stickers: Bool
    @Binding var review: ConditionReview?
    @Binding var inspection: BoxInspection?
    @Binding var tagging: StickerReview?
    @State private var separateOnly = false
    @State private var pendingOnly = false
    @State private var priorities = false
    @State private var search = ""
    @FocusState private var finding: Bool
    @AccessibilityFocusState private var searchFocus: Bool
    @AccessibilityFocusState private var filterFocus: Bool

    var body: some View {
        let finder = index.householdTags
        let tags = index.carrierStickers
        let reconciliation = finder.cargo
        let stage = board.stage
        let arrival = stage.isArrival
        let hasSeparate = reconciliation.lines.contains(where: \.reviewSeparate)
        VStack(alignment: .leading, spacing: 10) {
            TextField("Find a box, item or room", text: $search).textFieldStyle(.roundedBorder)
                .controlSize(.large).frame(minHeight: 44).autocorrectionDisabled()
                .focused($finding).submitLabel(.search).onSubmit { finding = false }
                .accessibilityFocused($searchFocus).accessibilityIdentifier("truck.find")
                .id("truck.find")
            Toggle("Only unchecked", isOn: $pendingOnly)
                .frame(minHeight: 44)
                .accessibilityFocused($filterFocus).accessibilityIdentifier("truck.pending")
                .onChange(of: pendingOnly) { _, on in if on { separateOnly = false } }
            if hasSeparate {
                Toggle("Only lines kept off the load", isOn: $separateOnly)
                    .frame(minHeight: 44).accessibilityIdentifier("truck.separate")
                    .onChange(of: separateOnly) { _, on in
                        if on { pendingOnly = false; priorities = false }
                    }
            }
            if !search.isEmpty || pendingOnly || priorities || separateOnly {
                Button("Clear search and filters") {
                    search = ""
                    pendingOnly = false
                    separateOnly = false
                    priorities = false
                }.frame(minHeight: 44).accessibilityIdentifier("truck.clear")
            }
            Button {
                stickers = true
            } label: {
                Label("Look up mover stickers", systemImage: "tag").frame(minHeight: 44)
            }
            if !tags.conflicts.isEmpty {
                Text("\(tags.conflicts.count) lines need a sticker check.")
                    .font(.subheadline).foregroundStyle(HomerTheme.warning)
            }
            if !board.boxes.isEmpty {
                Button {
                    scanning = true
                } label: {
                    Label("Record handoffs by QR or number", systemImage: "qrcode.viewfinder").frame(minHeight: 44)
                }.accessibilityIdentifier("truck.handoffs")
                Text("Check each item separately after a box scan.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                BoxFinderLink(
                    move: board.move.id, home: board.move.originHomeId,
                    label: "Find box contents without recording", query: search)
            }
        }
        .onChange(of: jump) { _, target in
            guard let target else { return }
            separateOnly = false
            if target.unchecked {
                finding = false
                search = ""
                priorities = false
                pendingOnly = true
                filterFocus = true
            } else {
                finding = true
                searchFocus = true
            }
            reader?.scrollTo("truck.find", anchor: .top)
        }
        .onChange(of: arrival) { _, _ in priorities = false }
        .onChange(of: hasSeparate) { _, any in if !any { separateOnly = false } }
        let showPriorities = [.planning, .pickup].contains(stage) && !reconciliation.needsBeforePhotos.isEmpty
        if showPriorities {
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Focus on before photos (\(reconciliation.needsBeforePhotos.count))", isOn: $priorities)
                    .onChange(of: priorities) { _, on in if on { separateOnly = false } }
                Text(
                    "Before handoff, consider a photo of each flagged or fragile piece. Keep numbers, faces and access codes out of the frame."
                )
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }.homerSurface()
        }
        let entries = finder.truck(search, arrival: arrival, pendingOnly: pendingOnly)
            .filter { !separateOnly || $0.reviewSeparate }
            .filter { !(showPriorities && priorities) || $0.priorityPhoto }
        if entries.isEmpty {
            Text(
                search.isEmpty && !priorities
                    ? "No unchecked lines at this stage." : "No matches. Clear the search or filters to see more."
            )
            .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        }
        if !entries.isEmpty && (pendingOnly || separateOnly || !search.isEmpty || (showPriorities && priorities)) {
            Text("Showing \(entries.count) of \(reconciliation.lines.count) lines")
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        }
        LazyVStack(alignment: .leading, spacing: 14) {
            ForEach(entries, id: \.key) { entry in
                TruckLine(
                    work: work, board: board, entry: entry, finder: finder,
                    tags: tags, review: $review, inspection: $inspection, tagging: $tagging)
                Divider()
            }
        }
    }
}

private struct TruckLine: View {
    let work: MoveWorkspace
    let board: MoveBoard
    let entry: LoadLine
    let finder: BoxFinder
    let tags: StickerIndex
    @Binding var review: ConditionReview?
    @Binding var inspection: BoxInspection?
    @Binding var tagging: StickerReview?

    var body: some View {
        let arrival = board.stage.isArrival
        VStack(alignment: .leading, spacing: 8) {
            Text(entry.room + (entry.addedLater ? " · Added after pickup began" : ""))
                .font(.caption).foregroundStyle(HomerTheme.secondaryInk)
            Text(entry.collision?.title ?? entry.label).font(.headline)
            if let contents = entry.contents { Text("Description · " + contents).font(.subheadline) }
            if entry.subject == .item, let piece = finder.item(entry.id), !piece.links.isEmpty {
                if piece.needsReview {
                    Label(piece.explanation, systemImage: "exclamationmark.triangle")
                        .font(.footnote).foregroundStyle(HomerTheme.warning)
                }
                ForEach(piece.links) { location in
                    BoxFinderLink(move: finder.move, home: finder.home, box: location.id, label: "Listed in " + location.title)
                        .font(.subheadline)
                }
            }
            if entry.subject == .box, let carton = finder.box(entry.id), carton.needsReview {
                Label(carton.location.ambiguous ? "Another box uses this number. Check the QR label first."
                                               : "Check the item links before relying on this list.",
                      systemImage: "exclamationmark.triangle")
                    .font(.subheadline).foregroundStyle(HomerTheme.warning)
                BoxFinderLink(move: finder.move, home: finder.home, box: carton.id,
                              label: "Check " + carton.location.title)
            }
            if entry.fragile { Label("Fragile", systemImage: "wineglass").foregroundStyle(HomerTheme.warning) }
            if entry.approximate { Text("Estimated quantity · check the inventory if it differs.").font(.footnote) }
            Text(arrival ? entry.deliveryText : entry.pickupText).font(.subheadline)
            if let stickers = tags[StickerSubject(entry)] {
                Button { tagging = StickerReview(stickers, index: tags) } label: {
                    Label(stickers.summary, systemImage: stickers.needsReview ? "exclamationmark.triangle" : "tag")
                        .font(.subheadline).frame(minHeight: 44)
                        .foregroundStyle(stickers.needsReview ? HomerTheme.warning : HomerTheme.ink)
                }.accessibilityHint(entry.label)
            }
            if entry.subject == .box, !entry.reviewSeparate, entry.collision == nil, let carton = finder.box(entry.id), !carton.pieces.isEmpty {
                Button {
                    do {
                        try work.refresh()
                        inspection = try BoxInspection(work.board, boxID: entry.id)
                    } catch { work.problem = MoveWorkspace.message(error) }
                } label: {
                    Label("Check contents (\(carton.pieces.count))", systemImage: "checklist").frame(minHeight: 44)
                }.accessibilityHint(entry.label).accessibilityIdentifier("truck.inside.\(carton.location.number)")
            }
            if let state = entry.quickAction(arrival: arrival) {
                Button(arrival ? "Mark received" : "Mark loaded") {
                    var edit = ConditionEdit(ConditionReview(entry, on: board))
                    edit.select(state)
                    edit.detail = ""
                    do {
                        if try !work.saveObservation(edit) { work.problem = MoveWorkspace.observationRefreshMessage }
                    } catch { work.problem = MoveWorkspace.message(error) }
                }.buttonStyle(.bordered).accessibilityHint(entry.label)
            }
            Button { review = ConditionReview(entry, on: board) } label: {
                if entry.reviewSeparate {
                    Label(entry.separateConflict ? "Review pickup and handoff" : "Review off-load choice", systemImage: "house")
                        .frame(minHeight: 44)
                } else if entry.isGroup {
                    Label("Count pieces or add a photo", systemImage: "list.number").frame(minHeight: 44)
                } else {
                    Label(arrival ? "Condition, loss or photo" : entry.canRecordBefore && board.stage != .transit ?
                          "Before photo or pickup note" : "Pickup photo or correction", systemImage: "camera")
                        .frame(minHeight: 44)
                }
            }.accessibilityHint(entry.label)
                .accessibilityIdentifier(entry.reviewSeparate ? "truck.separate.review" : "truck.condition")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }
}

struct JournalSheet: View {
    let work: MoveWorkspace
    @State private var kind = MoveJournalRecordedKind.crew
    @State private var detail = ""

    var body: some View {
        MoveEditor(title: "Add to activity", save: {
            try work.save(.journal(kind, detail.trimmedValue ?? kind.label, capture: nil))
        }) {
            Picker("Record", selection: $kind) {
                ForEach(MoveJournalRecordedKind.allKnown, id: \.self) { Text($0.label).tag($0) }
            }
            TextField("Driver, carrier, truck number or other details", text: $detail, axis: .vertical).lineLimit(3...8)
            Text("A device timestamp is saved automatically. Keep access codes out of your notes.").font(.footnote)
        }
    }
}
