import HomerContracts
import HomerDomain
import HomerData
import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import CoreTransferable

struct ConditionSheet: View {
    let work: MoveWorkspace
    let review: ConditionReview

    var body: some View {
        if review.line.reviewSeparate {
            SeparateArrivalSheet(work: work, review: SeparateReview(review.line, on: work.board))
        } else {
            OrdinaryConditionSheet(work: work, review: review)
        }
    }
}

private struct OrdinaryConditionSheet: View {
    let work: MoveWorkspace
    @State private var edit: ConditionEdit
    @State private var camera = false
    @State private var choice: PhotosPickerItem?
    @State private var picture: ConditionDraftPhoto?
    @State private var inputPhoto: (bytes: Data, source: CaptureAddedSource)?
    @State private var loadingID: UUID?
    @State private var saving = false
    @State private var committed = false
    @State private var loading = false
    @State private var problem: String?
    @Environment(\.dismiss) private var dismiss

    init(work: MoveWorkspace, review: ConditionReview) {
        self.work = work
        _edit = .init(initialValue: ConditionEdit(review))
    }

    private var ready: Bool {
        guard !committed, !saving, !loading, !edit.needsCartonMatch, !edit.changesLoss || edit.correctionConfirmed else { return false }
        guard edit.review.options.contains(edit.status) else { return false }
        if edit.usesCounts, (try? edit.counts.checked()) == nil { return false }
        if edit.status == .beforeLoading { return picture != nil || edit.detail.trimmedValue != nil }
        return true
    }

    var body: some View {
        let line = edit.review.line
        let arrival = edit.review.arrival
        NavigationStack {
            Form {
                if let clash = line.collision {
                    Section(clash.title) {
                        Label(clash.warning, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(HomerTheme.warning)
                        Text(line.room)
                        if let summary = line.contents { Text(summary) }
                        BoxFinderLink(move: edit.review.moveID, home: work.board.move.originHomeId, box: line.id,
                                      label: "Compare contents or photos")
                        Toggle("I matched the carton to this record", isOn: $edit.matchedCarton)
                            .accessibilityIdentifier("condition.match")
                    }
                }
                Section(line.label) {
                    if line.pickupRecount || line.deliveryRecount {
                        Label("The group size changed. Count again against the current inventory.", systemImage: "arrow.clockwise")
                            .font(.subheadline).foregroundStyle(HomerTheme.warning)
                    }
                    if edit.review.options.count > 1 || !edit.review.options.contains(edit.status) {
                        Picker("Status", selection: .init(get: { edit.status }, set: { edit.select($0) })) {
                            if !arrival && line.restored && !line.isGroup && !line.loaded {
                                Text("Choose a pickup status").tag(MoveConditionRecordedStatus.unchecked)
                            }
                            ForEach(edit.review.options, id: \.self) { Text($0.label).tag($0) }
                        }.pickerStyle(.inline)
                    }
                    if edit.status == .beforeLoading {
                        Text("Add a photo or note before handoff. Loading will stay unchecked.").font(.footnote)
                    }
                    if edit.status == .withheld && line.isGroup {
                        Text("Only choose this if every piece stays off the load.").font(.footnote)
                    }
                    if !arrival && line.restored {
                        Text("Back on the shipment list. Record only what you saw at pickup.").font(.footnote)
                    }
                    if arrival && edit.status == .unchecked {
                        Text("A note or photo alone leaves this line unchecked.").font(.footnote)
                    }
                }
                if edit.usesCounts { CountFields(draft: $edit.counts, approximate: line.approximate) }
                Section {
                    TextField("Describe the condition or what is missing", text: $edit.detail, axis: .vertical)
                        .lineLimit(2...6)
                } footer: {
                    Text("Skip access codes and other private details.")
                }
                if edit.changesLoss {
                    Section {
                        Text(line.deliveryText)
                        Toggle("Replace the loss report", isOn: $edit.correctionConfirmed)
                    } footer: {
                        Text("The previous report and remedy will stay in activity. A different loss starts its own report. To record a settlement instead, update the issue.")
                    }
                }
                photo
                if edit.review.arrival, line.pickupPhotoID != nil, line.deliveryPhotoID != nil || picture != nil, !loading {
                    Section("Look closer") {
                        InspectionButtons(work: work, review: edit.review, draft: picture)
                    }
                }
                if line.beforeNote != nil || line.pickupNote != nil || line.deliveryNote != nil {
                    Section("Already on file") {
                        ConditionHistory(work: work, line: line)
                        if !loading, picture == nil, edit.canKeepDeliveryPhoto {
                            Toggle("Use the current delivery photo for this report", isOn: $edit.keepDeliveryPhoto)
                                .accessibilityIdentifier("compare.keep")
                            Text("Only use it if the photo shows this piece and the damage you’re reporting. The original photo and time stay the same.")
                                .font(.footnote)
                        }
                    }
                }
            }
            .disabled(saving || committed)
            .scrollDismissesKeyboard(.interactively)
            .scrollContentBackground(.hidden)
            .homerScreen()
            .navigationTitle(arrival ? "Delivery record" : "Pickup record")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.barButton(off: saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }.barButton(off: !ready)
                }
            }
            .interactiveDismissDisabled(saving)
            .alert(committed ? "Check saved" : "Check this entry", isPresented: .constant(problem != nil), presenting: problem) { _ in
                Button("OK") {
                    problem = nil
                    if committed { dismiss() }
                }
            } message: { Text($0) }
            .openCover(isPresented: $camera) {
                CameraCaptureView { data in
                    camera = false
                    if let data {
                        choice = nil
                        inputPhoto = (data, .camera)
                        beginLoad()
                    }
                }.ignoresSafeArea()
            }
            .onChange(of: choice) {
                guard choice != nil else { return }
                inputPhoto = nil
                beginLoad()
            }
            .task(id: loadingID) { [ticket = loadingID] in
                guard let ticket else { return }
                defer {
                    if ticket == loadingID {
                        inputPhoto = nil
                        choice = nil
                        loading = false
                        loadingID = nil
                    }
                }
                do {
                    let draft: ConditionDraftPhoto
                    if let inputPhoto {
                        draft = try await ConditionDraftPhoto.prepare(inputPhoto.bytes, source: inputPhoto.source)
                    } else if let value = try await choice?.loadTransferable(type: PickedConditionPhoto.self) {
                        draft = value.photo
                    } else {
                        throw PhotoReviewError.unreadable
                    }
                    guard !Task.isCancelled, ticket == loadingID else { return }
                    picture = draft
                } catch {
                    guard !Task.isCancelled, ticket == loadingID else { return }
                    problem = (error as? PhotoReviewError ?? .unreadable).localizedDescription
                }
            }
        }
    }

    private func beginLoad() {
        problem = nil
        picture = nil
        edit.keepDeliveryPhoto = false
        loading = true
        loadingID = UUID()
    }

    private var photo: some View {
        Section {
            if let picture {
                Image(decorative: picture.display.image, scale: 1)
                    .resizable().scaledToFit().frame(maxHeight: 240)
                    .accessibilityHidden(true)
                Text(picture.source.sourceLabel).font(.subheadline)
                Button("Remove selection") { self.picture = nil }
            }
            photoActions
            if loading { ProgressView() }
        } footer: {
            Text("Homer saves the photo to the household record. The time is when you save it. It stays out of room recognition.")
        }
    }

    @ViewBuilder private var photoActions: some View {
        #if DEBUG && HOMER_REHEARSAL
        if practice {
            Text("Practice pictures only. No camera or library access.")
            Button("Use practice camera photo") { sample(.camera) }
                .disabled(loading).accessibilityIdentifier("condition.sample.camera")
            Button("Use practice library photo") { sample(.photoLibrary) }
                .disabled(loading).accessibilityIdentifier("condition.sample.library")
        } else {
            choosePhoto
        }
        #else
        choosePhoto
        #endif
    }

    @ViewBuilder private var choosePhoto: some View {
        Button("Take photo") { camera = true }.disabled(loading)
        PhotosPicker("Choose a photo", selection: $choice, matching: .images, preferredItemEncoding: .compatible)
            .disabled(loading)
    }

    #if DEBUG && HOMER_REHEARSAL
    private var practice: Bool {
        let args = ProcessInfo.processInfo.arguments
        return args.contains("--homer-practice-condition") && args.contains("--homer-fake-sync")
            && args.contains("--homer-fake-gateway")
    }

    private func sample(_ source: CaptureAddedSource) {
        guard practice, !loading else { return }
        do {
            let image = try SeattleDemo.tabletop(marked: source == .camera)
            choice = nil
            inputPhoto = (image, source)
            beginLoad()
        } catch {
            problem = "Couldn’t make the practice image."
        }
    }
    #endif

    private func save() async {
        guard ready else { return }
        saving = true
        defer { saving = false }
        do {
            try work.refresh()
            try edit.review.check(on: work.board)
            let refreshed: Bool
            if let picture {
                refreshed = try await work.saveObservation(edit, with: picture)
            } else {
                refreshed = try work.saveObservation(edit)
            }
            committed = true
            if refreshed { dismiss() } else { problem = MoveWorkspace.observationRefreshMessage }
        } catch PhotoReviewError.locked {
            problem = "Can’t save this photo yet. Check your device and sync status, or remove the selection and save the note without it."
        } catch {
            problem = MoveWorkspace.message(error)
        }
    }
}

private struct PickedConditionPhoto: Transferable {
    let photo: ConditionDraftPhoto
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            let selected = try await ConditionDraftPhoto.fromPicker(received.file)
            return Self(photo: selected)
        }
    }
}

private struct CountFields: View {
    @Binding var draft: CountDraft
    let approximate: Bool
    private var summary: String {
        do {
            let count = try draft.checked()
            return draft.delivery ? count.arrivalLabel : count.loadingLabel
        } catch { return MoveWorkspace.message(error) }
    }

    var body: some View {
        Section {
            Button("All \(draft.expected) are here") { draft.allPresent() }
            number(draft.delivery ? "Received, including damaged" : "Loaded", text: $draft.present)
            if draft.delivery {
                number("Of those, damaged", text: $draft.damaged)
                number("Reported missing", text: $draft.missing)
            }
            Text(summary).font(.subheadline).monospacedDigit()
                .foregroundStyle((try? draft.checked()) == nil ? HomerTheme.danger : HomerTheme.ink)
        } header: {
            Text(approximate ? "Estimated group of \(draft.expected)" : "Group of \(draft.expected)")
        } footer: {
            Text("Enter the totals you’ve checked so far. Each save replaces the previous count. Leave the rest unchecked.")
        }
    }

    private func number(_ label: String, text: Binding<String>) -> some View {
        LabeledContent(label) {
            TextField("0", text: text)
                .keyboard(.numberPad).multilineTextAlignment(.trailing).monospacedDigit()
                .frame(minWidth: 52, maxWidth: 98, minHeight: 44).accessibilityLabel(label)
        }
    }
}

struct ConditionHistory: View {
    let work: MoveWorkspace
    let line: LoadLine

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            record("Before loading", line.beforeNote, photo: line.beforePhotoID)
            record("At pickup", line.pickupNote, photo: line.loadingPhotoID)
            record("At delivery", line.deliveryNote, photo: line.deliveryPhotoID)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func record(_ label: String, _ note: HomerDomain.Condition?, photo: UUID?) -> some View {
        if let note {
            VStack(alignment: .leading, spacing: 6) {
                Text(label).font(.headline)
                Text(note.occurredAt, format: .dateTime.month().day().year().hour().minute())
                    .font(.caption).foregroundStyle(HomerTheme.secondaryInk)
                if note.value.status != .beforeLoading { Text(note.value.summary).font(.subheadline) }
                if let detail = note.value.detail { Text(detail) }
                if let photo {
                    ProofThumbnail(work: work, id: photo)
                } else if note.value.captureId != nil {
                    Text("The recorded photo is no longer available for this line.").font(.footnote)
                }
            }
        }
    }
}

struct ProofThumbnail: View {
    let work: MoveWorkspace
    let id: UUID
    @State private var image: InspectionPhoto?
    @State private var finished: Request?

    private struct Request: Hashable {
        let capture: CaptureProjection?
        let pass: Int
        let revision: UUID
    }

    var body: some View {
        let capture = work.board.captures.first(where: { $0.id == id })
        let request = Request(capture: capture, pass: work.app.syncPassCount, revision: work.app.fileRevision)
        VStack(alignment: .leading, spacing: 5) {
            if let capture {
                Text("\(capture.proofSource) · saved \(capture.takenAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
            if finished != request {
                ProgressView("Checking local photo")
            } else if capture != nil, let image {
                Image(image.image, scale: 1, label: Text("Evidence photo"))
                    .resizable().scaledToFit().frame(maxHeight: 290)
            } else {
                Text("No matching photo available on this device.").font(.footnote)
                if let capture {
                    OriginalAction(app: work.app, target: .picture(capture.id, move: work.board.move.id))
                        .buttonStyle(.borderless)
                }
            }
        }.task(id: request) {
            image = nil
            finished = nil
            guard let capture, (try? work.app.store.household()?.id) == capture.householdId else {
                finished = request
                return
            }
            let result = try? await work.app.captureBlobStore.previewForReview(capture)
            guard !Task.isCancelled, work.board.captures.contains(capture),
                (try? work.app.store.household()?.id) == capture.householdId else { return }
            image = result
            finished = request
        }
    }
}
