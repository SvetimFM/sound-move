import HomerContracts
import HomerDomain
import SwiftUI

/// The box manifest (docs/briefs/phase-2d-diy-and-container-moves.md part 2d-2 "Scanning": "Room
/// totals and the box manifest show what's still unaccounted for at each custody point"). Lists
/// every box, grouped by room, with a summary of how many haven't reached each custody point yet -
/// `BoxManifest` (HomerDomain) decides every count here; this view only renders them.
struct BoxManifestView: View {
    @Environment(AppEnvironment.self) private var environment
    let homeId: UUID
    let moveId: UUID

    @State private var boxes: [BoxProjection] = []
    @State private var roomsById: [UUID: RoomProjection] = [:]
    @State private var isAddingBox = false
    @State private var isScanning = false
    @State private var conflicts: [UUID: BoxNumberConflict] = [:]
    @State private var problem: String?

    var body: some View {
        Group {
            if let problem {
                ContentUnavailableView("Reopen this move", systemImage: "arrow.clockwise",
                                       description: Text(problem))
            } else if boxes.isEmpty {
                emptyState
            } else {
                List {
                    Section {
                        BoxFinderLink(move: moveId, home: homeId)
                            .listRowBackground(Color.clear)
                        unaccountedSummary
                            .padding(.vertical, HomerTheme.Space.small)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                    if !duplicateNumberGroups.isEmpty {
                        Section {
                            ForEach(Array(duplicateNumberGroups.enumerated()), id: \.offset) { _, group in
                                duplicateNumberCard(group)
                                    .padding(.vertical, HomerTheme.Space.small)
                                    .listRowInsets(EdgeInsets())
                                    .listRowBackground(Color.clear)
                                    .listRowSeparator(.hidden)
                            }
                        }
                    }
                    ForEach(sortedRoomIds, id: \.self) { roomId in
                        Section(roomsById[roomId]?.name ?? "Unassigned") {
                            ForEach(groupedByRoom[roomId] ?? [], id: \.id) { box in
                                NavigationLink(value: box) {
                                    boxRow(box)
                                }
                                .listRowBackground(HomerTheme.surface)
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
        }
        .homerScreen()
        .navigationTitle("Box manifest")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: BoxProjection.self) { box in
            BoxDetailView(boxId: box.id, homeId: homeId, moveID: moveId)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        isAddingBox = true
                    } label: {
                        Label("Add a box", systemImage: "plus")
                    }
                    Button {
                        isScanning = true
                    } label: {
                        Label("Record handoffs by QR or number", systemImage: "qrcode.viewfinder")
                    }
                    NavigationLink(destination: CrewBriefingView(moveId: moveId)) {
                        Label("Crew briefing", systemImage: "doc.text")
                    }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
            }
        }
        .openSheet(isPresented: $isAddingBox) {
            AddBoxSheet(moveID: moveId, roomsById: roomsById)
        }
        .openSheet(isPresented: $isScanning) {
            BoxCustodyScanView(moveID: moveId, homeId: homeId)
        }
        .task(id: moveId) {
            do {
                for try await value in environment.store.observeMoveBoard(id: moveId) {
                    guard !Task.isCancelled else { return }
                    guard let board = value, board.move.originHomeId == homeId,
                          board.move.householdId == environment.household?.id else { throw BoxLabelError.stale }
                    roomsById = Dictionary(board.rooms.map { ($0.id, $0) }, uniquingKeysWith: { room, _ in room })
                    boxes = board.boxes
                    conflicts = BoxNumberConflict.index(board.boxes)
                    problem = nil
                }
            } catch {
                guard !Task.isCancelled else { return }
                boxes = []
                roomsById = [:]
                conflicts = [:]
                problem = "The current box list is unavailable."
            }
        }
    }

    private var groupedByRoom: [UUID: [BoxProjection]] {
        BoxManifest.byRoom(boxes)
    }

    private var sortedRoomIds: [UUID] {
        groupedByRoom.keys.sorted { (roomsById[$0]?.name ?? "") < (roomsById[$1]?.name ?? "") }
    }

    /// Fix round 1 finding 2 - sorted by number so the manifest's own warning cards show in the
    /// same order a reader scanning the room sections below would expect.
    private var duplicateNumberGroups: [[BoxProjection]] {
        BoxManifest.duplicateNumberGroups(boxes).sorted { ($0.first?.number ?? 0) < ($1.first?.number ?? 0) }
    }

    private func duplicateNumberCard(_ group: [BoxProjection]) -> some View {
        let number = group.first?.number ?? 0
        return VStack(alignment: .leading, spacing: 8) {
            Label("\(group.count) boxes use number \(number).", systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold)).foregroundStyle(HomerTheme.warning)
            Text("Compare the records or tap a QR code in the lookup. Open the matching box record to give it another number.")
                .font(.footnote)
            BoxFinderLink(move: moveId, home: homeId, label: "Compare boxes numbered \(number)", query: "Box \(number)")
                .buttonStyle(.borderless)
        }.homerSurface()
    }

    private var unaccountedSummary: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            HomerSectionHeading(title: "What's still moving", detail: "How many boxes haven't reached each point yet.")
            ForEach(BoxCustodyPoint.allKnown, id: \.self) { point in
                let count = BoxManifest.unaccountedCount(boxes, at: point)
                HStack(spacing: 10) {
                    Image(systemName: point.displayIcon)
                        .foregroundStyle(HomerTheme.accent)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                    Text("\(count) box\(count == 1 ? "" : "es") not yet \(point.displayName.lowercased())")
                        .font(.subheadline)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .homerSurface()
    }

    private func boxRow(_ box: BoxProjection) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(conflicts[box.id]?.title ?? "Box \(box.number)").font(.headline)
                    if box.fragile {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(HomerTheme.warning)
                            .accessibilityLabel("Fragile")
                    }
                }
                if let description = box.contentsSummary { Text(description).font(.subheadline).lineLimit(2) }
                Text(latestCustodyDescription(box))
                    .font(.caption)
                    .foregroundStyle(HomerTheme.secondaryInk)
            }
            Spacer()
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private func latestCustodyDescription(_ box: BoxProjection) -> String {
        let reached = BoxCustodyPoint.allKnown.filter { box.hasReached($0) }
        guard let last = reached.last else { return "Not packed yet" }
        return last.displayName
    }

    private var emptyState: some View {
        ScrollView {
            HomerEmptyState(
                icon: "shippingbox",
                title: "Label your boxes.",
                detail: "Add a box, print its label, and scan it at each stage of the move so nothing goes missing."
            ) {
                Button("Add your first box") { isAddingBox = true }
                    .buttonStyle(HomerPrimaryButtonStyle())
            }
            .homerSurface()
            .homerContent()
            .padding(.top, HomerTheme.Space.section)
        }
    }
}

/// A sheet for creating a new labeled box - room, an optional contents summary, and fragile.
struct AddBoxSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    let moveID: UUID
    let roomsById: [UUID: RoomProjection]

    @State private var roomId: UUID?
    @State private var contentsSummary = ""
    @State private var fragile = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Room") {
                    Picker("Room", selection: $roomId) {
                        ForEach(sortedRooms, id: \.id) { room in
                            Text(room.name).tag(Optional(room.id))
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                Section("Contents (optional)") {
                    TextField("For example \u{201c}Books, picture frames\u{201d}", text: $contentsSummary, axis: .vertical)
                }
                Section {
                    Toggle("Fragile", isOn: $fragile)
                }
                if let errorMessage {
                    Text(errorMessage).font(.footnote).foregroundStyle(HomerTheme.danger)
                }
            }
            .scrollContentBackground(.hidden)
            .homerScreen()
            .navigationTitle("Add a box")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: addBox)
                        .barButton(off: roomId == nil)
                }
            }
            .task {
                if roomId == nil { roomId = sortedRooms.first?.id }
            }
        }
    }

    private var sortedRooms: [RoomProjection] {
        roomsById.values.sorted { $0.name < $1.name }
    }

    private func addBox() {
        guard let roomId, let room = roomsById[roomId] else { return }
        let summary = contentsSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            _ = try environment.addBox(moveID: moveID, room: room, contentsSummary: summary.isEmpty ? nil : summary, fragile: fragile)
            dismiss()
        } catch {
            errorMessage = MoveWorkspace.message(error)
        }
    }
}
