import HomerContracts
import HomerData
import HomerDomain
import PDFKit
import SwiftUI

/// One box: its label, its custody history, and a way to print or re-share the label and delete
/// the box (docs/briefs/phase-2d-diy-and-container-moves.md part 2d-2).
struct BoxDetailView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    let boxId: UUID
    let homeId: UUID
    let moveID: UUID

    private struct Watch: Hashable {
        let household: UUID?
        let move, home, carton: UUID
    }

    private var watch: Watch {
        Watch(household: environment.household?.id, move: moveID, home: homeId, carton: boxId)
    }

    private var currentBox: BoxProjection? {
        guard let board, let box, board.move.id == moveID,
              board.move.householdId == environment.household?.id,
              board.move.originHomeId == homeId, box.id == boxId else { return nil }
        return box
    }

    @State private var box: BoxProjection?
    @State private var board: MoveBoard?
    @State private var conflict: BoxNumberConflict?
    @State private var handoffs: BoxHandoffIndex?
    @State private var carton: BoxFinder.Carton?
    @State private var pending: BoxRelabel?
    @State private var relabeled: BoxRelabel?
    @State private var roomName: String?
    @State private var receivedBoard = false
    private struct LabelProof {
        let label: BoxLabelContent
        let data: Data
    }

    @State private var spanishLabel = false
    @State private var englishSticker: BoxLabelContent?
    @State private var spanishSticker: BoxLabelContent?
    @State private var proof: LabelProof?
    @State private var unavailableLabel: BoxLabelContent?
    @State private var sharingLabel: HelperShare?
    @State private var editor: CartonController?
    @State private var savedContents: BoxProjection?
    @State private var photos: [CaptureProjection] = []
    @State private var errorMessage: String?
    @State private var removal: BoxRemoval?
    @State private var removedFrom: Watch?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                if let box = currentBox {
                    header(box)
                    let reminders = box.packingReasons(items: board?.items ?? [])
                    if !reminders.isEmpty {
                        PackingReminders(reasons: reminders, detail: true)
                    }
                    if savedContents == box {
                        Label("Contents saved. Check the label below before printing.", systemImage: "checkmark.circle")
                            .font(.subheadline).accessibilityIdentifier("box.contents.saved")
                    }
                    if let conflict {
                        Label(conflict.warning, systemImage: "exclamationmark.triangle")
                            .font(.subheadline).foregroundStyle(HomerTheme.warning)
                        Button("Review a new number for this box") {
                            do {
                                guard let board else { throw BoxLabelError.stale }
                                pending = try BoxRelabel(on: board, boxID: boxId)
                            } catch { errorMessage = MoveWorkspace.message(error) }
                        }.buttonStyle(.bordered).accessibilityIdentifier("box.relabel")
                    }
                    if let relabeled, relabeled.replacement == box.number {
                        Label("Replace \(relabeled.original) with \(box.number) on this carton. Write the new number or print the updated label below. The QR code stays the same.",
                              systemImage: "printer").font(.subheadline)
                    }
                    if let carton {
                        BoxLinksSection(moveID: moveID, carton: carton, refresh: refresh)
                        if !carton.checkContentsFirst {
                            Button {
                                do { editor = try CartonController(app: environment, moveID: moveID, boxID: box.id) }
                                catch { errorMessage = MoveWorkspace.message(error) }
                            } label: {
                                Label(!reminders.isEmpty ? "Record contents by hand" : box.hasReached(.packed) ? "Review packed contents" : "Pack this box", systemImage: "shippingbox")
                            }.buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("box.pack")
                        }
                    }
                    labelPreview
                    if !photos.isEmpty { contentsPhotos }
                    if let board, let handoffs, let row = handoffs[box.id] {
                        BoxHandoffPanel(board: board, index: handoffs, row: row, refresh: refresh)
                    }
                    deleteSection
                } else if !receivedBoard {
                    ProgressView("Checking this box…")
                } else {
                    Text("This box is no longer here.")
                        .foregroundStyle(HomerTheme.secondaryInk)
                }
                if let errorMessage {
                    Text(errorMessage).font(.footnote).foregroundStyle(HomerTheme.danger)
                }
            }
            .homerContent()
        }
        .homerScreen()
        .navigationTitle(currentBox.map { "Box \($0.number)" } ?? "Box")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: watch) {
            let scope = watch
            if currentBox == nil {
                show(nil)
                receivedBoard = false
                errorMessage = nil
            }
            do {
                for try await value in environment.store.observeHelperBoard(id: scope.move, household: scope.household) {
                    guard !Task.isCancelled, watch == scope else { return }
                    show(value)
                }
            } catch {
                if !Task.isCancelled, watch == scope {
                    show(nil)
                    errorMessage = "Open the box again to see recent updates."
                }
            }
        }
        .openSheet(item: $pending) { change in
            BoxRelabelSheet(review: change) { _ in
                relabeled = change
                errorMessage = nil
                refresh()
            }
        }
        .openSheet(item: $editor, onDismiss: { refresh() }) { sheet in
            PackBoxSheet(controller: sheet) {
                refresh()
                savedContents = box
            }
        }
        .openSheet(item: $removal, onDismiss: removalClosed) { choice in
            BoxRemovalView(review: choice) {
                removedFrom = watch
                removal = nil
            }
        }
    }

    private func removalClosed() {
        let removed = removedFrom == watch
        removedFrom = nil
        if removed { dismiss() } else { refresh() }
    }

    private func refresh() {
        show(try? environment.store.helperBoard(id: moveID, household: environment.household?.id))
    }

    private func show(_ value: MoveBoard?) {
        receivedBoard = true
        guard let value, value.move.id == moveID, value.move.originHomeId == homeId,
              value.move.householdId == environment.household?.id,
              let current = value.boxes.first(where: { $0.id == boxId }) else {
            board = nil
            conflict = nil
            handoffs = nil
            carton = nil
            pending = nil
            relabeled = nil
            photos = []
            box = nil
            roomName = nil
            englishSticker = nil
            spanishSticker = nil
            proof = nil
            sharingLabel = nil
            savedContents = nil
            editor = nil
            removal = nil
            return
        }
        board = value
        let detail = BoxRecordIndex(value, boxID: boxId)
        carton = detail.box
        handoffs = detail.handoffs
        conflict = detail.handoffs[boxId]?.line.collision
        let room = value.rooms.first(where: { $0.id == current.roomId })?.name
        box = current
        roomName = room
        let previous = visibleSticker
        englishSticker = BoxLabelContent.reviewed(on: value, id: boxId)
        spanishSticker = BoxLabelContent.reviewed(on: value, id: boxId, spanish: true)
        if visibleSticker != previous {
            proof = nil
            sharingLabel = nil
        }
        let ids = Set(current.captureIds)
        photos = value.captures.filter { ids.contains($0.id) }
    }

    private func header(_ box: BoxProjection) -> some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            HomerEyebrow(title: roomName ?? "Unassigned")
            HomerSectionHeading(title: conflict?.title ?? "Box \(box.number)", detail: box.contentsSummary)
            if box.fragile || visibleSticker?.fragile == true {
                Label("Fragile", systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                    .foregroundStyle(HomerTheme.warning)
            }
        }
    }

    private var visibleSticker: BoxLabelContent? {
        spanishLabel ? spanishSticker : englishSticker
    }

    private var labelPreview: some View {
        let current = visibleSticker
        return VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            HomerSectionHeading(title: "Label")
            if let current {
                Picker("Label language", selection: $spanishLabel) {
                    Text("English").tag(false)
                    Text("Español").tag(true)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("box.label.language")
                Text(current.roomName + (current.fragile ? (spanishLabel ? " · Frágil" : " · Fragile") : ""))
                    .font(.headline).accessibilityIdentifier("box.label.room")
                Text(
                    spanishLabel
                        ? "Esta clave coincide con la lista de mudanza. El nombre privado de la habitación y el contenido no aparecen."
                        : "Use this room code with the crew briefing. Your custom room name and the contents stay off the label."
                )
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                if let proof, proof.label == current {
                    PDFKitPreview(data: proof.data).id(proof.label)
                        .frame(height: 300)
                        .clipShape(RoundedRectangle(cornerRadius: HomerTheme.cornerRadius))
                    Button {
                        shareLabel(proof)
                    } label: {
                        Label(
                            spanishLabel ? "Imprimir o compartir etiqueta" : "Print or share label",
                            systemImage: "square.and.arrow.up"
                        )
                        .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered).accessibilityIdentifier("box.print")
                } else if unavailableLabel == current {
                    Text(
                        spanishLabel
                            ? "No se pudo preparar la etiqueta. Vuelve a abrir la caja."
                            : "Couldn’t make the label. Reopen this box."
                    )
                    .foregroundStyle(HomerTheme.warning)
                } else {
                    ProgressView(spanishLabel ? "Preparando la etiqueta…" : "Preparing label…")
                }
            } else if conflict != nil {
                Text("Check the shared number before printing a label.").foregroundStyle(HomerTheme.warning)
            } else {
                Text("Check the room and box number before printing a label.").foregroundStyle(HomerTheme.warning)
            }
        }
        .task(id: current) {
            proof = nil
            unavailableLabel = nil
            guard let current else { return }
            do {
                let data = try await BoxLabelPDF.prepare(current)
                guard !Task.isCancelled, visibleSticker == current else { return }
                proof = LabelProof(label: current, data: data)
            } catch {
                if !Task.isCancelled { unavailableLabel = current }
            }
        }
        .openSheet(item: $sharingLabel) { copy in
            HelperActivity(share: copy) { if sharingLabel?.id == copy.id { sharingLabel = nil } }
        }
    }

    private func shareLabel(_ file: LabelProof) {
        let live = try? environment.store.helperBoard(id: moveID, household: environment.household?.id)
        guard let live, live.move.originHomeId == homeId,
            BoxLabelContent.reviewed(on: live, id: boxId, spanish: spanishLabel) == file.label
        else {
            show(live)
            errorMessage =
                spanishLabel ? "La caja ha cambiado. Revisa la etiqueta." : "The box changed. Check its label again."
            return
        }
        let name = spanishLabel ? "Etiqueta.pdf" : "Box label.pdf"
        sharingLabel = HelperShare(payload: .pdf(file.data, name: name))
    }

    private var contentsPhotos: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            HomerSectionHeading(title: "Contents photos")
            ForEach(photos, id: \.id) { photo in
                Text(photo.takenAt, style: .date).font(.footnote)
                if let data = environment.decryptedImage(captureId: photo.id), let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 260)
                        .accessibilityLabel("Box contents photo")
                } else {
                    Text("Photo unavailable on this device.")
                    OriginalAction(app: environment, target: .picture(photo.id, move: moveID))
                }
            }
            Text("Manage these photos in the room’s photo library.").font(.footnote)
        }
    }

    private var deleteSection: some View {
        Button(role: .destructive) {
            guard let currentBox else { return }
            do {
                removal = try environment.store.reviewBoxRemoval(currentBox, in: moveID)
                errorMessage = nil
            } catch {
                refresh()
                errorMessage = "Couldn’t verify the current box. Check its records again."
            }
        } label: {
            Label("Review box removal", systemImage: "trash")
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier("box.remove")
    }
}

struct PDFKitPreview: UIViewRepresentable {
    let data: Data

    func makeUIView(context: Context) -> PDFView {
        let view = ReadingPDFView.reader()
        view.document = PDFDocument(data: data)
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {}
}
