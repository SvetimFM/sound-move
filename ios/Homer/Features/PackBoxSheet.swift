import HomerContracts
import HomerData
import HomerDomain
import SwiftUI
import VisionKit

struct PackBoxSheet: View {
    @Bindable var controller: CartonController
    let onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var consent = false
    @State private var startWithPlan: Bool?
    @State private var camera = false
    @State private var live: CartonRun?
    @State private var recorded: CartonFrame?
    @State private var inspect: CartonFrame?
    @State private var problem: String?
    @State private var discard = false
    @State private var reset = false
    @AccessibilityFocusState private var feedback: Bool

    private var session: BoxPackingSession { controller.session }
    private var reminders: [PackingReason] { session.reasons(for: controller.choice) }
    private var preview: String { session.label(controller.choice) }
    private var warnings: [String] { session.reviewWarnings(controller.choice) }
    private var changed: Bool {
        controller.choice != session.startReview() || controller.evidence != nil || session.stepIndex > 0
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
                Form {
                    if let problem {
                        Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.danger)
                            .accessibilityFocused($feedback).id("pack.problem")
                    }
                    opening
                    planned
                    descriptions
                    if reminders.isEmpty || controller.evidence != nil || !controller.frames.isEmpty { photos }
                    check
                }
                .onChange(of: problem) { _, message in
                    if message != nil {
                        reader.scrollTo("pack.problem", anchor: .top)
                        feedback = true
                    }
                }
                .disabled(controller.saving)
                .scrollDismissesKeyboard(.interactively)
                .scrollContentBackground(.hidden)
                .homerScreen()
            }
            .navigationTitle("Pack box \(session.box.number)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if changed { discard = true } else { dismiss() }
                    }.barButton(off: controller.saving).accessibilityIdentifier("pack.cancel")
                }
            }
        }
        .interactiveDismissDisabled(controller.saving || changed)
        .confirmationDialog("Discard the unsaved contents?", isPresented: $discard, titleVisibility: .visible) {
            Button("Discard changes", role: .destructive) { dismiss() }
            Button("Stay here", role: .cancel) {}
        } message: {
            Text("The current box record will stay as it is.")
        }
        .confirmationDialog("Clear the camera suggestions?", isPresented: $reset, titleVisibility: .visible) {
            Button("Clear camera suggestions", role: .destructive) {
                do {
                    try controller.startOver()
                    problem = nil
                } catch { problem = CartonController.message(error) }
            }
            Button("Keep reviewing", role: .cancel) {}
        } message: {
            Text(
                "This removes the suggestions, answers and camera views from this review. It keeps your inventory choices, typed description and any separate records photo."
            )
        }
        .openSheet(isPresented: $consent, onDismiss: openCamera) {
            PackCameraConsent(session: session, practice: controller.practice) { startWithPlan = $0 }
        }
        .openCover(item: $live) { run in
            PackLiveView(run: run, practice: controller.practice, app: controller.work.app) { pass in
                do {
                    try controller.review(pass)
                    problem = nil
                } catch { problem = CartonController.message(error) }
            }
        }
        .openCover(
            isPresented: $camera,
            onDismiss: {
                if let recorded {
                    inspect = recorded
                    self.recorded = nil
                }
            }
        ) {
            CameraCaptureView { bytes in
                recorded = bytes.map { CartonFrame(recordsPhoto: $0) }
                camera = false
            }.ignoresSafeArea()
        }
        .openSheet(item: $inspect) { photo in
            CartonPhotoSheet(photo: photo, selected: controller.evidence?.id == photo.id) {
                controller.evidence = photo
            }
        }
    }

    @ViewBuilder private var opening: some View {
        if !reminders.isEmpty {
            Section {
                PackingReminders(reasons: reminders, detail: true)
                Text("Use your written record. A suggestion can be wrong. Never approach a hazard for a picture.")
                    .font(.subheadline).accessibilityIdentifier("pack.separate")
            }
        }
        if let conflict = session.collision {
            Section(conflict.title) {
                Label(conflict.warning, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning)
                Toggle("I matched the carton to this record", isOn: $controller.choice.matchedCarton)
                    .accessibilityIdentifier("pack.match")
                Text(
                    "Use the manual list or change one of the repeated numbers before using this label."
                )
                .font(.footnote)
            }
        }
        Section {
            Text("Only the lines you select will be linked to this box.")
            if let earlier = session.box.contentsSummary, !earlier.isEmpty {
                DisclosureGroup("Current label") { Text(verbatim: earlier).textSelection(.enabled) }
            }
            if session.collision == nil && reminders.isEmpty {
                if !controller.work.app.onlineAvailable && !controller.practice {
                    OnlineToolsLink(manual: "Choose what’s inside and save the label by hand.")
                } else if session.canRequest {
                    Button {
                        problem = nil
                        consent = true
                    } label: {
                        Label(
                            controller.practice
                                ? "Practice packing"
                                : session.stepIndex == 0 ? "Pack with camera suggestions" : "Continue with camera",
                            systemImage: "video"
                        ).frame(minHeight: 44)
                    }
                    .disabled(controller.pace.busy).accessibilityIdentifier("pack.camera")
                    if controller.pace.busy { Text("Finishing an earlier check…").font(.footnote) }
                } else {
                    Text("All \(BoxPackingSession.limit) views checked. Finish the label by hand.").font(.subheadline)
                }
            }
            if session.stepIndex > 0 {
                Text("\(session.stepIndex) views checked · \(session.findings.count) suggestions")
                    .font(.subheadline).accessibilityIdentifier("pack.reviewed")
                if let estimate = session.viewEstimate {
                    Text(verbatim: estimate).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                }
                Button("Clear camera suggestions", role: .destructive) { reset = true }
                    .accessibilityIdentifier("pack.clear").frame(minHeight: 44)
            }
        }
    }

    @ViewBuilder private var planned: some View {
        if !session.planned.isEmpty {
            Section {
                ForEach(session.planned) { item in
                    row(item)
                    if let seen = session.findings.first(where: { $0.itemID == item.id }) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(verbatim: "Suggested · \(seen.label)").font(.subheadline.weight(.medium))
                            Text(verbatim: session.note(for: seen)).font(.footnote).foregroundStyle(
                                HomerTheme.secondaryInk)
                            if seen.countDiffers || seen.nameDiffers {
                                Text(
                                    "For a description only, leave this item unchecked. Choose the suggestion in Loose contents."
                                )
                                .font(.footnote).foregroundStyle(HomerTheme.warning)
                            }
                        }
                    }
                }
                if session.planned.count > 1 {
                    Button("Select every planned line") { controller.choice.itemIDs.formUnion(session.plannedIDs) }
                        .frame(minHeight: 44)
                }
            } header: {
                Text("On the plan")
            } footer: {
                Text("Selecting a line links the full quantity. A camera suggestion doesn’t check it for you.")
            }
        }
        if !session.available.isEmpty {
            Section {
                DisclosureGroup("Other unboxed items in \(session.room.name)") {
                    ForEach(session.available) { row($0) }
                }
            }
        }
    }

    private var descriptions: some View {
        Section {
            ForEach(Array(session.descriptionChoices.enumerated()), id: \.element.id) { index, entry in
                Toggle(isOn: selection(entry.id, in: $controller.choice.looseIDs)) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: entry.label)
                        Text(verbatim: "Suggested · \(session.note(for:entry))").font(.footnote)
                    }
                }.frame(minHeight: 44)
                    .accessibilityIdentifier("pack.loose.\(index)")
            }
            TextField("Other contents, e.g. two towels", text: $controller.choice.extra, axis: .vertical)
                .lineLimit(2...5).accessibilityIdentifier("pack.description")
        } header: {
            Text("Loose contents")
        } footer: {
            Text(
                "Descriptions appear on the label. Use Rooms for separate inventory records. Leave out addresses, contact details and access codes."
            )
        }
    }
    private func row(_ item: ItemProjection) -> some View {
        Toggle(isOn: selection(item.id, in: $controller.choice.itemIDs)) {
            Text(verbatim: "\(item.quantity) × \(item.label)")
            if item.fragile { Text("Fragile").font(.footnote) }
        }.frame(minHeight: 44).accessibilityIdentifier("pack.item.\(item.id)")
    }
    private func selection(_ id: UUID, in values: Binding<Set<UUID>>) -> Binding<Bool> {
        Binding(
            get: { values.wrappedValue.contains(id) },
            set: { selected in
                if selected { values.wrappedValue.insert(id) } else { values.wrappedValue.remove(id) }
            })
    }

    private var photos: some View {
        Section {
            if let selected = controller.evidence {
                if let image = UIImage(data: selected.data) {
                    Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 260)
                        .accessibilityLabel("Photo chosen for the label")
                }
                Button {
                    inspect = selected
                } label: {
                    Label("Inspect \(selected.name.lowercased())", systemImage: "viewfinder")
                }.accessibilityIdentifier("pack.inspect")
                Text(selected.takenAt.formatted(date: .abbreviated, time: .standard)).font(.footnote)
                Button("Remove selection") { controller.evidence = nil }.accessibilityIdentifier("pack.photo.remove")
            }
            if !reminders.isEmpty {
                Text("Use only an existing view if appropriate. Photos can show private information.")
                    .font(.footnote)
            } else if controller.practice {
                Text(
                    controller.frames.isEmpty
                        ? "Practice uses drawings. You can choose a view after a camera exercise."
                        : "Choose a drawing from the recent views below."
                )
                .font(.footnote)
            } else {
                Button("Take a photo for your records") { camera = true }
                    .frame(minHeight: 44).accessibilityIdentifier("pack.recordsPhoto")
            }
            if !controller.frames.isEmpty {
                DisclosureGroup {
                    ForEach(controller.frames.reversed()) { frame in
                        Button {
                            inspect = frame
                        } label: {
                            HStack(spacing: HomerTheme.Space.medium) {
                                if let photo = UIImage(data: frame.data) {
                                    Image(uiImage: photo).resizable().scaledToFit().frame(width: 88, height: 80)
                                        .accessibilityHidden(true)
                                }
                                VStack(alignment: .leading) {
                                    Text("Review \(frame.name.lowercased())")
                                    Text(frame.takenAt.formatted(date: .omitted, time: .standard)).font(.footnote)
                                }
                                if controller.evidence?.id == frame.id { Image(systemName: "checkmark") }
                            }.frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                                .contentShape(Rectangle())
                        }.buttonStyle(.borderless).accessibilityIdentifier("pack.view.\(frame.step ?? -1)")
                    }
                } label: {
                    Text("Compare recent views").frame(minHeight: 44)
                }.accessibilityElement(children: .contain).accessibilityIdentifier("pack.views")
                if session.stepIndex > controller.frames.count {
                    Text("The picker holds the last eight views. A photo you’ve selected stays available here.").font(
                        .footnote)
                }
            }
        } header: {
            Text("One optional photo")
        } footer: {
            Text(
                "Only a chosen photo is kept. It includes the background and may sync with your household. A separate records photo stays out of online recognition."
            )
        }
    }

    @ViewBuilder private var check: some View {
        Section("Label preview") {
            if !reminders.isEmpty {
                let words = PackingWords()
                ForEach(reminders, id: \.self) { reason in
                    Label(words.title(reason), systemImage: "exclamationmark.triangle")
                        .font(.headline).foregroundStyle(HomerTheme.warning)
                    Text(verbatim: words.advice(reason))
                }
            }
            Text(verbatim: preview.isEmpty ? "No contents selected" : preview).font(.headline)
                .textSelection(.enabled).accessibilityIdentifier("pack.label")
            if let issue = session.selectionIssue(controller.choice) {
                Text(verbatim: issue).foregroundStyle(HomerTheme.warning)
            }
            if session.selectedItems(controller.choice).contains(where: \.fragile) {
                Label("Fragile item included", systemImage: "wineglass")
            } else {
                Toggle("Mark fragile", isOn: $controller.choice.fragile).frame(minHeight: 44)
            }
            if session.box.hasReached(.packed) {
                Text("Already marked packed. This keeps the earlier entry.").font(.footnote)
            } else if session.canSeal {
                Toggle("This box was packed and sealed", isOn: $controller.choice.sealed)
                    .frame(minHeight: 44).accessibilityIdentifier("pack.sealed")
            }
        }
        let removed = session.removedPlan(controller.choice)
        if !removed.isEmpty {
            Section("Leaving this box") {
                ForEach(removed) { item in
                    Text(verbatim: "\(item.quantity) × \(item.label)")
                }
            }
        }
        if !warnings.isEmpty {
            Section("Check before saving") {
                ForEach(warnings, id: \.self) { warning in
                    Label(warning, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning)
                }
                Toggle("I reviewed these changes", isOn: $controller.acknowledged)
                    .frame(minHeight: 44).accessibilityIdentifier("pack.acknowledged")
            }
        }
        Section {
            let reports = session.contributingChecks(controller.choice)
            if !reports.isEmpty {
                Text(
                    "The household record will include the service name, version, timing, token counts and processing cost for the selected checks. This leaves the moving bill unchanged."
                ).font(.footnote)
            }
            if let photo = controller.evidence {
                Label("\(photo.name) will be saved with the box.", systemImage: "photo")
                    .font(.subheadline)
            }
            Button("Save contents and review label") { save() }
                .disabled(!controller.canSave).accessibilityIdentifier("pack.save")
                .buttonStyle(HomerPrimaryButtonStyle())
            if controller.saving { ProgressView("Saving box…") }
        } footer: {
            Text("You choose whether to print or share the label. Nothing is printed automatically.")
        }
    }

    private func openCamera() {
        guard let scope = startWithPlan else { return }
        startWithPlan = nil
        do { live = try controller.run(includingPlan: scope) } catch { problem = CartonController.message(error) }
    }
    private func save() {
        guard controller.canSave else { return }
        problem = nil
        Task {
            do {
                try await controller.save()
                onSaved()
                dismiss()
            } catch { problem = CartonController.message(error) }
        }
    }
}

private struct CartonPhotoSheet: View {
    let photo: CartonFrame
    let selected: Bool
    let choose: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                    if let image = UIImage(data: photo.data) {
                        Image(uiImage: image).resizable().scaledToFit()
                            .accessibilityLabel(Text(verbatim: "Whole photo for \(photo.name.lowercased())"))
                        Text(photo.takenAt.formatted(date: .abbreviated, time: .standard)).font(.subheadline)
                        Text(
                            "Inspect the edges and background for private details. The entire picture will be saved if you keep it and save the box."
                        )
                        if selected {
                            Label("Chosen for this review", systemImage: "checkmark")
                        } else {
                            Button("Use this whole photo") {
                                choose()
                                dismiss()
                            }
                            .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("pack.view.choose")
                        }
                    } else {
                        Text("This photo couldn’t be read. Choose another view or continue without it.")
                    }
                }.homerContent()
            }.homerScreen()
                .navigationTitle(photo.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Back") { dismiss() } } }
        }
    }
}

/// Resolving a QR label during packing never records a change in custody.
/// A live list of the boxes for this household. Reuse the finder’s
/// disambiguation, read-only QR scanner and local search semantics.
struct FindCartonSheet: View {
    let work: MoveWorkspace
    @State private var index = FindSession()
    @State private var selected: UUID?
    @State private var scanned: UUID?
    @State private var scanning = false
    @State private var search = ""
    @FocusState private var typing: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let move = work.board.move
        NavigationStack {
            Group {
                if let current = index.current, current.household == work.app.household?.id,
                    current.move == move.id, current.home == move.originHomeId
                {
                    if let selected, current.box(selected) != nil {
                        BoxDetailView(boxId: selected, homeId: current.home, moveID: current.move)
                    } else if selected != nil {
                        ContentUnavailableView("This box is unavailable", systemImage: "shippingbox")
                    } else {
                        list(current)
                    }
                } else if index.unavailable || index.current != nil {
                    ContentUnavailableView("Reopen this move", systemImage: "arrow.clockwise")
                } else {
                    ProgressView("Checking your moving list…")
                }
            }
            .homerScreen()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                if selected != nil {
                    ToolbarItem(placement: .primaryAction) { Button("Box list") { selected = nil } }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Hide keyboard") { typing = false }
                }
            }
            .openSheet(
                isPresented: $scanning,
                onDismiss: {
                    if let scanned { selected = scanned }
                    scanned = nil
                }
            ) {
                FindLabel(session: index) { id in
                    guard scanning, scanned == nil else { return }
                    scanned = id
                    scanning = false
                }
            }
        }
        .task(id: move.id) { await index.update(from: work.app, move: move.id, home: move.originHomeId) }
    }

    private func list(_ index: BoxFinder) -> some View {
        let query = PieceSearch(search)
        let choices = index.forPacking(query)
        return List {
            Section {
                TextField("Box 07, kettle, room", text: $search)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .focused($typing).submitLabel(.search).onSubmit { typing = false }
                    .frame(minHeight: 44).accessibilityLabel("Find a box by number, linked item or room")
                    .accessibilityIdentifier("pack.query")
                if !search.isEmpty {
                    Button("Clear search") {
                        search = ""
                        typing = false
                    }
                    .frame(minHeight: 44).accessibilityIdentifier("pack.search.clear")
                }
                if DataScannerViewController.isSupported && !index.boxes.isEmpty {
                    Button {
                        typing = false
                        scanning = true
                    } label: {
                        Label("Scan a QR label", systemImage: "qrcode.viewfinder").frame(minHeight: 44)
                    }.accessibilityIdentifier("pack.scanQR")
                }
            } footer: {
                Text(
                    "A number finds a box label. A name can also find a linked item. Opening a record won’t mark it packed."
                )
            }
            Section("Choose a box") {
                if choices.isEmpty {
                    Text(
                        query.isInvalid
                            ? "Check the box number or shorten your search."
                            : "No matching boxes. Try another name, room or box number.")
                }
                ForEach(choices) { row in
                    Button {
                        typing = false
                        selected = row.id
                    } label: {
                        label(row)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Check the physical carton before changing its contents")
                    .accessibilityIdentifier("pack.choose." + row.selectionKey)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollContentBackground(.hidden).navigationTitle("Find a box")
    }

    private func label(_ row: BoxFinder.PackingMatch) -> some View {
        let box = row.carton
        return VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: box.location.title).font(.headline)
            Text(verbatim: box.location.explanation).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            if box.location.ambiguous {
                Label(
                    "Repeated number. Match the QR label, photo or contents.", systemImage: "exclamationmark.triangle"
                )
                .font(.subheadline).foregroundStyle(HomerTheme.warning)
            }
            if let note = box.note { Text(verbatim: note) }
            if let name = row.linkedExample {
                let extra = box.pieces.count - 1
                Text(verbatim: "Linked · " + name + (extra > 0 ? " and \(extra) more" : "")).font(.subheadline)
            }
            if box.checkContentsFirst {
                Label("Check the item links", systemImage: "exclamationmark.circle")
                    .font(.subheadline).foregroundStyle(HomerTheme.warning)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}
