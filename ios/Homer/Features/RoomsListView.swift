import HomerContracts
import HomerDomain
import SwiftUI

/// "Scan my home" (docs/briefs/phase-1c-capture-and-encrypted-blobs.md): the rooms list for one
/// home. Add a room (name and kind), then tap in to photograph it.
struct RoomsListView: View {
    @Environment(AppEnvironment.self) private var environment
    let homeId: UUID
    /// Threaded through to `RoomCaptureGridView` so "Find items" (docs/briefs/
    /// phase-1c-inventory-review.md) has a move to record `task.run_recorded` against - rooms
    /// and captures don't carry their own moveId (docs/architecture/domain-model.md: items and
    /// their observations outlive any one move), but a review run's cost still needs to be
    /// attributed to the move the user is actually working on.
    let moveId: UUID

    @State private var rooms: [RoomProjection] = []
    @State private var isAddingRoom = false

    var body: some View {
        Group {
            if rooms.isEmpty {
                emptyState
            } else {
                List {
                    Section {
                        HomerSectionHeading(title: "Make a little progress.", detail: "Choose a room to add photos and review your belongings.")
                            .padding(.vertical, 12)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                    ForEach(rooms, id: \.id) { room in
                        NavigationLink(value: room) {
                            roomRow(room)
                        }
                        .listRowBackground(HomerTheme.surface)
                    }
                }
                .scrollContentBackground(.hidden)
            }
        }
        .homerScreen()
        .navigationTitle("Rooms")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: RoomProjection.self) { room in
            RoomCaptureGridView(room: room, moveId: moveId)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isAddingRoom = true
                } label: {
                    Label("Add room", systemImage: "plus")
                }
            }
        }
        .openSheet(isPresented: $isAddingRoom) {
            AddRoomSheet(homeId: homeId)
        }
        .task {
            do {
                for try await updated in environment.store.observeRooms(homeId: homeId) {
                    rooms = updated
                }
            } catch {
                // `ValueObservation` only fails if the database itself becomes unreadable;
                // there's nothing more specific to do here than stop updating.
            }
        }
    }

    private func roomRow(_ room: RoomProjection) -> some View {
        HStack(spacing: 12) {
            Image(systemName: room.kind.displayIcon)
                .font(.title2)
                .frame(width: 32)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(room.name).font(.headline)
                Text(room.kind.displayName)
                    .font(.caption)
                    .foregroundStyle(HomerTheme.secondaryInk)
            }
        }
        .padding(.vertical, 12)
    }

    private var emptyState: some View {
        ScrollView {
            HomerEmptyState(
                icon: "door.left.hand.open",
                title: "Start with one room.",
                detail: "Give it a name, take a few clear photos, and we'll help you build an inventory. You review every item before it's added."
            ) {
                Button("Add your first room") { isAddingRoom = true }
                    .buttonStyle(HomerPrimaryButtonStyle())
            }
            .homerSurface()
            .homerContent()
            .padding(.top, HomerTheme.Space.section)
        }
    }
}

/// A sheet for naming a new room and choosing its kind.
struct AddRoomSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    let homeId: UUID

    @State private var name = ""
    @State private var kind: RoomKind = .living
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("For example \u{201c}Primary bedroom\u{201d}", text: $name)
                }
                Section("Kind") {
                    Picker("Kind", selection: $kind) {
                        ForEach(RoomKind.allKnown, id: \.self) { kind in
                            Label(kind.displayName, systemImage: kind.displayIcon).tag(kind)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                if let errorMessage {
                    Text(errorMessage).font(.footnote).foregroundStyle(HomerTheme.danger)
                }
            }
            .scrollContentBackground(.hidden)
            .homerScreen()
            .navigationTitle("Add room")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: addRoom)
                        .barButton(off: trimmedName.isEmpty)
                }
            }
        }
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func addRoom() {
        do {
            _ = try environment.addRoom(homeId: homeId, name: trimmedName, kind: kind)
            dismiss()
        } catch {
            errorMessage = "Couldn't add that room. Please try again."
        }
    }
}
