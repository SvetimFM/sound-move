import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

struct BelongingsView: View {
    let work: MoveWorkspace
    @State private var listRoom: RoomProjection?
    @State private var addingRoom = false
    @State private var editing: ItemProjection?

    var body: some View {
        let board = work.board
        let progress = InventoryProgress(board)
        VStack(alignment: .leading, spacing: 12) {
            HomerSectionHeading(title: progress.title, detail: progress.detail)
            if let counts = progress.counts {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: counts).font(.headline).accessibilityIdentifier("inventory.pieces")
                    if let coverage = progress.coverage {
                        Text(verbatim: coverage).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                    }
                }
            }
            if let target = UnfinishedReviews.Target(board, household: work.app.household?.id) {
                ResumeInventory(work: work, progress: progress, target: target)
            }
            if !board.items.isEmpty || !board.boxes.isEmpty {
                let check = PackingAttention(board)
                if !check.lines.isEmpty {
                    PackingReminders(attention: check)
                }
                BoxFinderLink(move: board.move.id, home: board.move.originHomeId)
                PhoneListButton(work: work)
            }
            MovingListButton(work: work)
            if board.stage != .closed {
                RoomListButton(work: work)
                if progress.startsWithList {
                    Button { addingRoom = true } label: {
                        Label("Add one room instead", systemImage: "plus").frame(minHeight: 44)
                    }
                } else {
                    Button { addingRoom = true } label: { Label("Add a room", systemImage: "plus") }
                        .buttonStyle(HomerPrimaryButtonStyle())
                }
                ScannerCheckButton()
            }
        }
        .openSheet(isPresented: $addingRoom) { NewRoomEditor(work: work) }
        .openSheet(item: $editing) { InventoryCorrectionView(work: work, item: $0) }
        .openSheet(item: $listRoom) { RoomQuickPicks(work: work, room: $0) }

        ForEach(progress.rooms) { section in
            let room = section.place
            VStack(alignment: .leading, spacing: 14) {
                HomerSectionHeading(title: section.title, detail: section.counts)
                NavigationLink {
                    RoomCaptureGridView(room: room, moveId: board.move.id, moveOpen: board.stage != .closed)
                } label: {
                    let scan = board.stage != .closed && RoomPlanDeviceSupport.isSupported
                    let title = board.stage == .closed ? "Room records"
                        : scan ? "Scan room & add photos" : work.app.onlineAvailable ? "Walkthrough & photos" : "Count & add photos"
                    Label(title, systemImage: board.stage == .closed ? "photo.stack" : scan ? "cube.transparent" : "camera")
                        .frame(minHeight: 44)
                }.accessibilityIdentifier("room.records")
                if board.stage != .closed {
                    Button { listRoom = room } label: {
                        Label("Quick picks", systemImage: "bolt").frame(minHeight: 44)
                    }.accessibilityLabel("Quick picks for \(section.title)")
                    RoomListButton(work: work, room: room)
                }
                if !section.items.isEmpty {
                    DisclosureGroup(section.disclosure) {
                        ForEach(section.items) { item in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(verbatim: InventoryProgress.line(item)).font(.headline)
                                if item.needsSizing {
                                    Label("Update size for this quantity", systemImage: "ruler").foregroundStyle(HomerTheme.warning)
                                } else if let band = InventoryBand([item]) {
                                    Text(band.range)
                                    ForEach(item.inventoryBasis, id: \.self) { basis in
                                        Text(verbatim: basis).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                                    }
                                }
                                if item.highValue { Text("Marked valuable").font(.caption) }
                                Button("Edit, resize or remove") { editing = item }
                                    .frame(minHeight: 44)
                                    .accessibilityLabel("Edit, resize or remove \(item.label)")
                                Menu {
                                    ForEach(ItemDisposition.allKnown, id: \.self) { choice in
                                        Button(choice == .discard ? "Discard before moving" : choice.rawValue.capitalized) {
                                            do {
                                                try work.record(.item, sync: false) {
                                                    try work.app.setItemDisposition(item, disposition: choice)
                                                }
                                            }
                                            catch { work.problem = MoveWorkspace.message(error) }
                                        }
                                    }
                                } label: {
                                    Label(item.disposition == .discard ? "Discard before moving" : item.disposition.rawValue.capitalized, systemImage: "chevron.down").frame(minHeight: 44)
                                }
                                .accessibilityHint("Choose what moves. Setting an item aside keeps its history.")
                                if ![.move, .undecided].contains(item.disposition) {
                                    Text("Set aside. Its record stays here and its size is excluded from moving totals.")
                                        .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                                    ForEach(board.boxes.filter { $0.itemIds.contains(item.id) }) { box in
                                        NavigationLink {
                                            BoxDetailView(boxId: box.id, homeId: box.homeId, moveID: board.move.id)
                                        } label: {
                                            Label("Check box \(box.number) before loading", systemImage: "shippingbox")
                                                .frame(minHeight: 44)
                                        }
                                    }
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                            Divider()
                        }
                    }
                }
            }.homerSurface()
        }
        MoveHomeFitSection(work: work)
        if !board.items.isEmpty { MoveRowLink(work: work, destination: .packing) }
    }
}

struct NewRoomEditor: View {
    let work: MoveWorkspace
    var initial = false
    @State private var kind = RoomKind.living
    @State private var name = ""
    var body: some View {
        MoveEditor(title: "Add a room", save: {
            try work.refresh()
            guard work.board.stage != .closed, !initial || work.board.rooms.isEmpty else { throw MoveInputError.reference }
            let value = name.trimmedValue ?? kind.rawValue.capitalized
            guard ClassERedaction.redactClassE(value) == value else { throw MoveInputError.access }
            try work.record(.room, sync: false) {
                try work.app.addRoom(homeId: work.board.move.originHomeId, name: value, kind: kind)
            }
        }) {
            Picker("Room", selection: $kind) {
                ForEach(RoomKind.allKnown, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
            }
            TextField("Name (optional)", text: $name).writingToolsBehavior(.disabled).privacySensitive()
                .accessibilityIdentifier("room.name")
        }
    }
}

struct PackingDesk: View {
    let work: MoveWorkspace
    @State private var planning = false
    @State private var onlinePlan = false
    @State private var findBox = false
    @State private var guidance: ItemProjection?
    var body: some View {
        let board = work.board
        VStack(alignment: .leading, spacing: 14) {
            let check = PackingAttention(board)
            let crew = board.plan?.packing == .mover
            let unassigned = board.needsPacking
            HomerSectionHeading(title: "From rooms to boxes", detail: crew
                ? "Use this list to check the crew’s work. Confirm materials, packing day and labor costs in writing."
                : "Review a packing suggestion before creating labels. Keep large pieces separate.")
            PackingReminders(attention: check)
            if !check.lines.isEmpty {
                MoveRowLink(work: work, destination: .rooms, title: "Review names and notes in Rooms")
            }
            CleanoutButton()
            if board.moving.isEmpty && board.boxes.isEmpty {
                MoveRowLink(work: work, destination: .rooms)
            } else if unassigned.contains(where: { $0.packingReasons.isEmpty }) {
                Button("Plan boxes on this device") { planning = true }.buttonStyle(HomerPrimaryButtonStyle())
                if board.stage != .planning {
                    Text(PackingPlanError.handoff.localizedDescription).font(.subheadline)
                } else if work.app.onlineAvailable {
                    Button { onlinePlan = true } label: {
                        Label(AppEnvironment.usesSampleGateway ? "Practice an online box plan" : "Ask for an online box plan", systemImage: "network").frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("packing.plan.review")
                } else {
                    OnlineToolsLink(manual: "Use the local box plan or record a box by hand.")
                }
            } else if !unassigned.isEmpty {
                Text("Every unassigned line needs a separate check. You can still record actual contents or mark items packed separately.")
                    .font(.subheadline)
            }
            if !board.loosePieces.isEmpty {
                DisclosureGroup("Packed separately · \(board.loosePieces.count - board.needsPacking.count) of \(board.loosePieces.count)") {
                    Text("Check a piece once it’s packed separately. Unchecking it returns an eligible item to box planning. This records what happened. Confirm pickup and delivery separately.")
                        .font(.footnote).foregroundStyle(.secondary)
                    ForEach(board.loosePieces) { item in
                        let key = MoveBoard.packedKey(item.id)
                        Toggle(isOn: .init(get: { work.board.done.contains(key) },
                                           set: { work.perform(.task(key, done: $0)) })) {
                            Text("\(item.label) × \(item.quantity)")
                        }.frame(minHeight: 44)
                        if !item.packingReasons.isEmpty {
                            Text("Review restrictions and essentials before making a plan for this piece.")
                                .font(.footnote).foregroundStyle(HomerTheme.warning)
                        }
                    }
                }
            }
            if !board.boxes.isEmpty {
                Button { findBox = true } label: {
                    Label(check.lines.isEmpty ? "Scan or choose a box to pack" : "Review a box by number", systemImage: "qrcode.viewfinder").frame(minHeight: 44)
                }
            }
            MoveHomeBoxesSection(homeId: board.move.originHomeId, moveId: board.move.id)
            NavigationLink { CrewBriefingView(moveId: board.move.id) } label: {
                Label("Prepare a crew briefing", systemImage: "person.2").frame(minHeight: 44)
            }
        }
        .openSheet(isPresented: $planning) { CartonReview(work: work) }
        .openSheet(isPresented: $findBox) { FindCartonSheet(work: work) }
        .openSheet(isPresented: $onlinePlan) { OnlinePlanSheet(work: work) }
        MoveHomePackingSection(work: work)
            .openSheet(item: $guidance) { item in
                PackingGuidanceSheet(item: item, moveId: board.move.id)
            }
        if !board.moving.isEmpty {
            HomerSectionHeading(title: "How to pack an item", detail: "Select an item to get packing guidance.")
            ForEach(board.moving) { item in
                Button { guidance = item } label: {
                    Label(item.label, systemImage: !item.packingReasons.isEmpty ? "exclamationmark.triangle" : item.fragile ? "wineglass" : "shippingbox").frame(minHeight: 44)
                        .accessibilityHint(item.packingReasons.isEmpty ? "Packing checklist" : "Check this first")
                        .accessibilityIdentifier("packing.item.\(item.id)")
                }
            }
        }
    }
}

struct CartonReview: View {
    let work: MoveWorkspace
    var approval: ReviewedPackingPlan?
    var roomID: UUID?
    var body: some View {
        LivePacking(app: work.app, move: work.board.move.id, owner: work.board.move.householdId) { board in
            CartonEditor(work: work, board: board, approval: approval, roomID: roomID)
        }
    }
}

private struct CartonEditor: View {
    let work: MoveWorkspace
    let board: MoveBoard
    let approval: ReviewedPackingPlan?
    @State private var plan: BoxPlanner
    @State private var labels: BoxLabelPlan
    @State private var reviewed = false
    @Environment(\.dismiss) private var dismiss
    init(work: MoveWorkspace, board: MoveBoard, approval: ReviewedPackingPlan?, roomID: UUID?) {
        self.work = work
        self.board = board
        self.approval = approval
        _labels = State(initialValue: BoxLabelPlan(board))
        _plan = State(initialValue: approval?.suggestion.plan ?? BoxPlanner(board, roomID: roomID))
    }

    var body: some View {
        if !plan.isCurrent(on: board) || approval?.matches(board, settings: work.app.onlineSettings) == false
            || labels.numbers(plan) != BoxLabelPlan(board).numbers(plan)
        {
            ContentUnavailableView {
                Label("Review the packing list again", systemImage: "shippingbox")
            } description: {
                Text("Your move, labels or online permission changed. Reopen the planner before creating boxes.")
            } actions: {
                Button("Close") { dismiss() }
            }
        } else {
            editor
        }
    }

    private var editor: some View {
        let warnings = plan.cartons.contains { !$0.warnings.isEmpty }
        let offered = labels.numbers(plan)
        let numbers = offered ?? []
        let confirm = approval != nil || warnings
        let canCreate =
            offered != nil && !plan.cartons.isEmpty && !plan.cartons.contains(where: \.tooManyItems)
            && (!confirm || reviewed)
        return MoveEditor(
            title: "Review boxes", button: "Create", enabled: canCreate,
            save: {
                try work.record(.carton) {
                    try work.app.store.saveBoxPlan(
                        plan, labels: labels, approval: approval, reviewed: reviewed, context: work.app.context())
                }
            }
        ) {
            if !plan.checkFirst.isEmpty {
                Section("Check separately") {
                    PackingReminders(attention: PackingAttention(items: plan.checkFirst))
                }
            }
            Section {
                Text(
                    "Create \(plan.cartons.count) boxes from moving items without a label. Fit warnings use the upper estimate for weight and volume. Check each box’s actual rating and fit."
                )
                if offered == nil {
                    Label(BoxLabelError.full.localizedDescription, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(HomerTheme.warning)
                }
                if plan.cartons.isEmpty && plan.loose.isEmpty {
                    Text(
                        plan.checkFirst.isEmpty
                            ? "No unassigned items in this selection."
                            : "Check the items above before deciding how they’ll move.")
                }
            }
            if let approval { PlanDetails(approval: approval, cartons: plan.cartons, numbers: numbers) }
            ForEach(Array(plan.cartons.enumerated()), id: \.element.id) { index, carton in
                Section(title(carton, index, numbers)) {
                    Picker("Type", selection: Binding(get: { carton.style }, set: { plan.resize(carton.id, to: $0) })) {
                        ForEach(CartonStyle.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    if let total = carton.inventoryWeight {
                        Text("\(InventoryPrecision.range(total.lowLb, total.highLb)) lb · \(carton.fragile ? "Fragile" : "Standard")")
                        Text("Sum of inventory ranges · \(carton.confidenceLabel)").font(.footnote)
                    } else {
                        Text("Weight unknown · \(carton.fragile ? "Fragile" : "Standard")")
                    }
                    if let weight = carton.proposedWeight {
                        PackingEstimate(
                            label: "Suggested weight · " + PackingEstimate.range(weight.lowLb, weight.highLb, "lb"),
                            confidence: weight.confidence, method: weight.method, basis: .suggestedWeight)
                    }
                    if let note = carton.packingNote { Text(note).font(.subheadline) }
                    ForEach(carton.contents) { item in itemMenu(item, current: carton.id, numbers: numbers) }
                    ForEach(carton.warnings, id: \.self) { Text($0).foregroundStyle(HomerTheme.warning) }
                    let others = plan.cartons.filter { $0.roomId == carton.roomId && $0.id != carton.id }
                    if !others.isEmpty {
                        Menu("Merge into another box") {
                            ForEach(others) { target in
                                Button(title(target, plan.cartons.firstIndex(of: target) ?? 0, numbers)) {
                                    plan.merge(carton.id, into: target.id)
                                }
                            }
                        }
                    }
                }
            }
            if !plan.loose.isEmpty {
                Section("Moves separately or needs review") {
                    ForEach(plan.loose) { item in itemMenu(item, current: nil, numbers: numbers) }
                }
            }
            if approval != nil && !plan.cartons.isEmpty {
                Section {
                    Toggle(
                        warnings
                            ? "I checked these labels, contents and warnings" : "I checked these labels and contents",
                        isOn: $reviewed
                    )
                    .accessibilityIdentifier("packing.plan.checked")
                } footer: {
                    Text("Creating these labels records your choices. Check actual contents and handoff separately.")
                }
            } else if warnings {
                Toggle("I reviewed the box warnings", isOn: $reviewed)
            }
        }
        .onChange(of: plan.cartons) { reviewed = false }
    }

    private func title(_ carton: Carton, _ index: Int, _ numbers: [Int]) -> String {
        let room = labels.room(carton.roomId)
        guard numbers.indices.contains(index) else { return "\(room) · Plan \(index + 1)" }
        return "\(room) · Box \(numbers[index])"
    }
    private func itemMenu(_ item: ItemProjection, current: UUID?, numbers: [Int]) -> some View {
        Menu {
            ForEach(Array(plan.cartons.enumerated()), id: \.element.id) { index, target in
                if target.roomId == item.roomId && target.id != current {
                    Button(title(target, index, numbers)) { plan.assign(item.id, to: target.id) }
                }
            }
            Button("New box") { plan.assign(item.id, to: nil, newStyle: .medium) }
            if current != nil { Button("Move separately") { plan.assign(item.id, to: nil) } }
        } label: {
            HStack {
                Text("\(item.quantityIsEstimate ? "About " : "")\(item.quantity) × \(item.label)")
                Spacer()
                Image(systemName: "arrow.right.arrow.left")
            }.frame(minHeight: 44)
        }
    }
}
