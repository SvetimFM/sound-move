import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

/// Consent applies to the visible selection for this request alone.
struct InventoryScanSheet: View {
    @Environment(AppEnvironment.self) private var app
    @Environment(\.dismiss) private var dismiss
    let room: RoomProjection
    let moveID: UUID
    var continuing = false
    let finished: (InventoryProposal) -> Void
    @State private var review: InventoryScanReview?
    @State private var selected = Set<UUID>()
    @State private var measured = false
    @State private var sending = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Select up to \(CaptureSelection.maxCapturesPerRun) room photos.")
                    Text(OnlineDisclosure.inventory.message(practice: AppEnvironment.usesSampleGateway))
                    Text("Check for people, keys, codes, mail and private papers. Choose a different photo if anything sensitive is visible.")
                    if continuing {
                        Text("This opens a new review. You can return to the previous one under Earlier reviews in this room.")
                            .foregroundStyle(HomerTheme.warning)
                    }
                } header: { Text(room.name) }
                if let review {
                    if let measurement = review.measured {
                        Section {
                            if measurement.moveId == nil { LegacyRoomRecord() }
                            Toggle("Include room measurements", isOn: $measured)
                            RoomSurveyLink(capture: measurement, room: room, moveID: moveID)
                            if review.sensitive.contains(measurement.id) { sensitiveWarning }
                        } footer: {
                            Text("This includes object types, sizes and any room layout saved on \(measurement.takenAt.formatted()).")
                        }
                    }
                    if review.photos.isEmpty {
                        Text("No survey photos are available for this move. Box, pickup and delivery photos stay out of recognition.")
                    } else {
                        let new = review.photos.filter { !review.used.contains($0.id) && !review.sensitive.contains($0.id) }
                        let prior = review.photos.filter { review.used.contains($0.id) && !review.sensitive.contains($0.id) }
                        let privateFiles = review.photos.filter { review.sensitive.contains($0.id) }
                        photoRows(new, title: "New room photos")
                        photoRows(prior, title: "Previously used")
                        photoRows(privateFiles, title: "Linked to a removed item", warning: true)
                    }
                } else if problem == nil {
                    ProgressView("Checking room photos…")
                }
            }
            .disabled(sending)
            .scrollContentBackground(.hidden)
            .homerScreen()
            .navigationTitle("Choose what to send")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(sending ? "Stop waiting" : "Cancel") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 8) {
                    if let problem { Text(problem).font(.footnote).foregroundStyle(HomerTheme.danger) }
                    if !app.onlineAvailable {
                        OnlineToolsLink(manual: "Return to the room to add items by hand.")
                    } else if sending {
                        ProgressView("Finding items…").frame(maxWidth: .infinity)
                        Text("Stopping cannot recall a request that has already left your device.").font(.footnote)
                    } else {
                        Button("Send selected photos (\(selected.count))") { sending = true }
                            .buttonStyle(HomerPrimaryButtonStyle()).disabled(selected.isEmpty || review == nil)
                    }
                }.padding().background(.regularMaterial)
            }
        }
        .task {
            do { review = try app.store.scanReview(room: room, moveID: moveID) }
            catch { problem = MoveWorkspace.message(error) }
        }
        .task(id: sending) {
            guard sending, let review else { return }
            do {
                problem = nil
                let scan = try review.choose(selected, includeMeasurement: measured)
                let result = try await app.findItems(scan)
                try Task.checkCancellation()
                finished(result)
                dismiss()
            } catch {
                if !Task.isCancelled {
                    problem = (error as? MoveInputError)?.errorDescription
                        ?? "Couldn’t complete this scan. Check your connection and that all selected photos are available. You can enter a list in \(MoveDestination.rooms.label)."
                    sending = false
                }
            }
        }
    }

    private var sensitiveWarning: some View {
        Label("This file may show something you removed. Sending it can create new suggestions.", systemImage: "exclamationmark.triangle")
            .font(.footnote).foregroundStyle(HomerTheme.warning)
    }

    @ViewBuilder private func photoRows(_ photos: [CaptureProjection], title: String, warning: Bool = false) -> some View {
        if !photos.isEmpty {
            Section(title) {
                if warning { sensitiveWarning }
                ForEach(photos, id: \.id) { capture in
                    ScanPhotoRow(capture: capture, selected: Binding(
                        get: { selected.contains(capture.id) },
                        set: { included in
                            if included { selected.insert(capture.id) } else { selected.remove(capture.id) }
                        }
                    ), full: selected.count == CaptureSelection.maxCapturesPerRun)
                }
            }
        }
    }
}

private struct LegacyRoomRecord: View {
    var body: some View {
        Label("No move listed. Check that this record belongs to this move before sharing.",
              systemImage: "calendar.badge.exclamationmark")
            .font(.footnote).foregroundStyle(HomerTheme.warning)
    }
}

private struct ScanPhotoRow: View {
    @Environment(AppEnvironment.self) private var app
    let capture: CaptureProjection
    @Binding var selected: Bool
    let full: Bool
    private struct Request: Hashable {
        let photo: CaptureProjection
        let owner: UUID?
        let pass: Int
        let files: UUID
    }
    @State private var thumbnail: InspectionPhoto?
    @State private var loaded: Request?

    var body: some View {
        let request = Request(photo: capture, owner: app.household?.id, pass: app.syncPassCount, files: app.fileRevision)
        let ready = loaded == request && thumbnail != nil && capture.householdId == request.owner
        VStack(alignment: .leading, spacing: 8) {
            if capture.moveId == nil { LegacyRoomRecord() }
            if ready, let thumbnail {
                Image(thumbnail.image, scale: 1, label: Text("Survey photo"))
                    .resizable().scaledToFit().frame(maxHeight: 260)
            } else if loaded == request {
                Text("This picture isn’t available. Check the original before sharing.").font(.footnote)
            } else { ProgressView("Checking photo…") }
            Toggle(capture.takenAt.formatted(date: .abbreviated, time: .standard), isOn: $selected)
                .disabled(!selected && (!ready || full))
                .accessibilityHint("Include this photo in the online scan")
        }
        .task(id: request) {
            guard capture.householdId == request.owner else { return }
            let photo = try? await app.captureBlobStore.previewForReview(capture)
            guard !Task.isCancelled, capture.householdId == app.household?.id else { return }
            thumbnail = (try? app.store.capture(id: capture.id)) == capture ? photo : nil
            loaded = request
            if thumbnail == nil { selected = false }
        }
    }
}
