import CoreTransferable
import HomerData
import HomerDomain
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

private struct PickedRoomPhoto: Transferable {
    let draft: RoomPhotoDraft
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { file in
            Self(draft: try await RoomPhotoDraft.fromPicker(file.file))
        }
    }
}

/// Keeping a household record, counting and sending are separate actions.
/// Nothing is stored until the resident reviews the processed picture.
struct RoomPhotoSheet: View {
    let session: RoomPhotoSession
    let saved: (UUID) -> Void
    @Environment(AppEnvironment.self) private var app
    @Environment(\.scenePhase) private var phase
    @Environment(\.dismiss) private var dismiss
    @State private var picked: PhotosPickerItem?
    @State private var camera: Shutter?
    @State private var job: Task<Void, Never>?
    @AccessibilityFocusState private var attention: Bool

    private struct Shutter: Identifiable { let id: UUID }
    private var room: RoomProjection { session.basis.room }
    private var ownerMatches: Bool { room.householdId == app.household?.id }
    private var saving: Bool {
        if case .saving = session.phase { return true }
        return false
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                    if ownerMatches {
                        if let notice = session.notice {
                            Label(notice, systemImage: "exclamationmark.triangle")
                                .foregroundStyle(HomerTheme.danger)
                                .accessibilityFocused($attention)
                        }
                        switch session.phase {
                        case .empty: choose
                        case .reading(let id, _):
                            ProgressView("Opening the photo…")
                            Button("Stop") { reset(id) }.frame(minHeight: 44)
                        case .review(let id):
                            if let draft = session.draft, id == draft.id { review(draft) }
                        case .saving: ProgressView("Saving the room photo…")
                        case .closed: EmptyView()
                        }
                    }
                }
                .homerContent()
            }
            .id(session.phase)
            .homerScreen()
            .opacity(phase == .active ? 1 : 0)
            .accessibilityHidden(phase != .active)
            .navigationTitle("Room photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(session.draft == nil ? "Close" : "Discard") { close() }
                        .barButton(off: saving).accessibilityIdentifier("record.close")
                }
            }
        }
        .interactiveDismissDisabled()
        .task(id: camera?.id) {
            guard camera == nil else { return }
            await app.store.waitForCaptureEnd(session.basis)
            if !Task.isCancelled, camera == nil, !saving { close() }
        }
        .openCover(item: $camera) { ticket in
            CameraCaptureView { bytes in
                guard camera?.id == ticket.id else { return }
                camera = nil
                if let bytes { prepare(bytes, token: ticket.id) } else { reset(ticket.id) }
            }
            .ignoresSafeArea()
            .task {
                await app.store.waitForCaptureEnd(session.basis)
                if !Task.isCancelled, camera?.id == ticket.id { close() }
            }
        }
        .onChange(of: picked) { _, selected in
            guard let selected else { return }
            picked = nil
            guard ownerMatches, phase != .background, let token = session.begin(.library) else { return }
            job = Task {
                do {
                    guard let value = try await selected.loadTransferable(type: PickedRoomPhoto.self)
                    else { throw PhotoReviewError.unreadable }
                    session.receive(.success(value.draft), for: token)
                } catch { session.receive(.failure(.reading(error)), for: token) }
            }
        }
        .onChange(of: session.notice) { _, next in attention = next != nil }
        .onChange(of: ownerMatches) { _, matches in if !matches { close() } }
        .onChange(of: phase) { _, next in
            // An explicit Save may already have committed. Let it finish
            // and hide the review while the app is in the background.
            if next == .background && !saving { close() }
        }
        .onChange(of: session.phase) { _, next in
            if phase == .background && !saving && next != .closed { close() }
        }
    }

    @ViewBuilder private var choose: some View {
        Text("Keep a photo of \(room.name)?")
            .font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
        Text("Review one picture before saving. Keep people, addresses, keys and paperwork out of view.")
        Text("To count without keeping a picture, close this sheet and use Quick picks.")
            .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        #if HOMER_REHEARSAL
        #if DEBUG && targetEnvironment(simulator)
        if practice {
            Text("Practice only. Camera and Photos are off.")
            Button("Preview a practice picture") { sample(readable: true) }
                .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("record.sample")
            Button("Try an unreadable file") { sample(readable: false) }
                .frame(minHeight: 44).accessibilityIdentifier("record.broken")
        } else { Text("Camera and Photos are off during rehearsal.") }
        #else
        Text("Camera and Photos are off during rehearsal.")
        #endif
        #else
        Button {
            if let token = session.begin(.camera) { camera = Shutter(id: token) }
        } label: {
            Label("Take a photo", systemImage: "camera")
        }.buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("record.camera")
        PhotosPicker(selection: $picked, matching: .images, preferredItemEncoding: .compatible) {
            Label("Choose from Photos", systemImage: "photo.on.rectangle")
                .frame(maxWidth: .infinity, minHeight: 44)
        }.accessibilityIdentifier("record.library")
        Text("Photos may download a copy from iCloud. The original stays in your library.")
            .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        #endif
    }

    @ViewBuilder private func review(_ draft: RoomPhotoDraft) -> some View {
        Text("Check the picture for \(room.name)")
            .font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
        Image(draft.preview.image, scale: 1, label: Text("Reduced room photo to save"))
            .resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 420)
        Text("Homer saves this smaller copy for this move. Your household can sync it. The date shown is when you save it.")
        Label("Saving adds no items. Online recognition is a separate choice.", systemImage: "hand.raised")
            .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        Button("Save room photo") { save(draft.id) }
            .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("record.save")
        Button("Choose another picture") { reset(draft.id) }
            .frame(maxWidth: .infinity, minHeight: 44).accessibilityIdentifier("record.another")
    }

    private func prepare(_ bytes: Data, token: UUID) {
        guard ownerMatches, session.phase == .reading(token, .camera) else { return }
        job = Task {
            do { session.receive(.success(try await RoomPhotoDraft.fromCamera(bytes)), for: token) }
            catch { session.receive(.failure(.reading(error)), for: token) }
        }
    }

    private func save(_ id: UUID) {
        guard phase == .active, ownerMatches,
              let draft = try? session.requestSave(id, owner: app.household?.id) else { return }
        job = Task {
            do {
                let file = try await app.store.saveRoomPhoto(
                    draft, in: session.basis, files: app.captureBlobStore, context: app.context())
                guard ownerMatches else { close(); return }
                app.triggerSync()
                if session.phase == .saving(id) { saved(file); close() }
            } catch { session.failed(id, error: error) }
        }
    }

    private func reset(_ token: UUID) {
        job?.cancel()
        job = nil
        session.reset(token)
    }

    private func close() {
        job?.cancel()
        job = nil
        session.close()
        picked = nil
        camera = nil
        dismiss()
    }

    #if DEBUG && HOMER_REHEARSAL && targetEnvironment(simulator)
    private var practice: Bool {
        let args = ProcessInfo.processInfo.arguments
        return args.contains("--homer-practice-roomphoto") && args.contains("--homer-fake-gateway")
            && args.contains("--homer-fake-sync")
    }
    private func sample(readable: Bool) {
        guard practice, let token = session.begin(.camera) else { return }
        let data = readable ? (try? SeattleDemo.tabletop(marked: true)) : nil
        prepare(data ?? Data(), token: token)
    }
    #endif
}
