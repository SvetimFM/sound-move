import HomerData
import HomerDomain
import SwiftUI
import UniformTypeIdentifiers

struct PhoneListButton: View {
    let work: MoveWorkspace
    @State private var open = false

    var body: some View {
        Button {
            open = true
        } label: {
            Label("Take a list to a computer", systemImage: "square.and.arrow.up")
                .frame(minHeight: 44)
        }
        .accessibilityIdentifier("belongings.takeList")
        .openSheet(isPresented: $open) { ComputerList(work: work) }
    }
}

/// This is a single sheet. A checklist never sits on top of a live
/// exporter, and returning creates a new observer and a blank selection.
private struct ComputerList: View {
    let work: MoveWorkspace
    @State private var target: PhoneListExport.MovingReview?
    @State private var reviewing = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let target, !target.allows(work.board, owner: work.app.household?.id) {
            NavigationStack {
                ContentUnavailableView {
                    Label("Check the move again", systemImage: "arrow.clockwise")
                } description: {
                    Text("Close this list and open the current move to continue.")
                } actions: {
                    Button("Close") { dismiss() }.frame(minHeight: 44)
                }
            }
        } else if reviewing {
            MovingListView(work: work) { reviewing = false }
        } else {
            TakePhoneList(work: work, reset: target) { review in
                target = review
                reviewing = true
            }
        }
    }
}

/// Only these protected bytes are available to the system file picker.
private struct ListDownload: Transferable {
    let file: PhoneListExport.Download
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { $0.file.data }
            .suggestedFileName("Sound Move list.json")
    }
}

private struct TakePhoneList: View {
    let work: MoveWorkspace
    let reset: PhoneListExport.MovingReview?
    let reviewMoving: (PhoneListExport.MovingReview) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var session: PhoneListExport?
    @State private var failed = false
    @State private var download: ListDownload?
    @State private var saving = false
    @State private var checking = false
    @State private var help: TruckGuideStart?
    private var owner: UUID? { work.app.household?.id }

    var body: some View {
        NavigationStack {
            Form {
                if let session, let list = session.review {
                    content(session, list)
                } else if failed || session != nil {
                    Label(PhoneListError.changed.localizedDescription, systemImage: "exclamationmark.triangle")
                } else {
                    ProgressView("Checking this inventory…")
                }
            }
            .id(session?.step)
            .privacySensitive()
            .scrollDismissesKeyboard(.interactively)
            .scrollContentBackground(.hidden).homerScreen()
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        session?.close()
                        dismiss()
                    }
                }
            }
        }
        .fileExporter(
            isPresented: $saving, item: download, contentTypes: [.json],
            defaultFilename: "Sound Move list.json"
        ) { [download] outcome in
            guard let id = download?.file.id, self.download?.file.id == id else { return }
            self.download = nil
            switch outcome {
            case .success(let url): session?.saved(id, at: url)
            case .failure: session?.cancel(id, failed: true)
            }
        } onCancellation: { [download] in
            guard let id = download?.file.id, self.download?.file.id == id else { return }
            self.download = nil
            session?.cancel(id)
        }
        .fileImporter(isPresented: $checking, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url): session?.check(url)
            case .failure(let error):
                if (error as? CocoaError)?.code != .userCancelled { session?.couldNotReadSelection() }
            }
        }
        .task(id: owner) { await observe() }
        .onChange(of: phase) { _, value in if value == .background { session?.pause() } }
        .onChange(of: owner) { _, _ in
            session?.close()
            download = nil
            saving = false
        }
        .onDisappear { if !saving && !checking && help == nil { session?.close() } }
        .openCover(item: $help) { PublicHelpSheet(spanish: $0.spanish, editing: true) }
    }

    private var title: String {
        switch session?.step {
        case .review: "Check the list"
        case .password: "Protect your list"
        case .ready, .saving, .saved, .verified: "Your protected list"
        default: "Take a list to a computer"
        }
    }

    private func observe() async {
        let store = work.app.store
        let expected = owner
        do {
            for try await board in store.observeHelperBoard(id: work.board.move.id, household: expected) {
                guard !Task.isCancelled, expected == owner else { return }
                if let session {
                    session.observe(board, owner: owner)
                    if session.step == .changed { return }
                } else if let board {
                    let list = await Task.detached(priority: .userInitiated) { PhoneList(board) }.value
                    guard !Task.isCancelled, expected == owner else { return }
                    if let reset {
                        guard let fresh = reset.restart(list, on: board, owner: owner) else {
                            failed = true
                            return
                        }
                        session = PhoneListExport(fresh)
                    } else {
                        session = PhoneListExport(list)
                    }
                } else {
                    failed = true
                    return
                }
            }
        } catch {
            if !Task.isCancelled {
                failed = true
                session?.close()
            }
        }
    }

    @ViewBuilder private func content(_ session: PhoneListExport, _ list: PhoneList) -> some View {
        switch session.step {
        case .choose: choices(session, list)
        case .review: preview(session, list)
        case .password: PhoneListPassword(session: session, store: work.app.store) { help = $0 }
        case .ready, .saving, .saved, .verified: export(session)
        case .changed: EmptyView()
        }
    }

    @ViewBuilder private func choices(_ session: PhoneListExport, _ list: PhoneList) -> some View {
        let summary = list.summary
        if list.canReviewMovingItems {
            Section {
                Text("Undecided items count toward the move but stay out of this file. Check quantities and sizes, then confirm what you’re taking.")
                Button {
                    guard phase == .active, work.board.move.householdId == owner else { return }
                    do {
                        try work.refresh()
                        if let target = session.leaveForMovingReview(on: work.board, owner: owner) {
                            reviewMoving(target)
                        }
                    } catch {
                        session.close()
                    }
                } label: {
                    Label("Review what’s moving", systemImage: "checklist").frame(minHeight: 44)
                }
                .accessibilityIdentifier("take.moving")
            } header: {
                Text(list.lines.isEmpty ? "Nothing ready to copy yet" : "Some items still need a decision")
            } footer: {
                Text("This opens your household checklist. When you come back, names are off and you’ll choose the lines again.")
            }
        }
        if reset != nil && !list.lines.isEmpty {
            Section {
                Label("Choose again for this file", systemImage: "checklist")
                    .font(.headline).accessibilityIdentifier("take.fresh")
                Text("We cleared the selection and turned names off when you returned. Only the lines you select will go into the file.")
            }
        }
        Section {
            Text(
                "Copy selected lines from your starting home into the free Homer Seattle guide. This move stays as it is."
            )
            Text(
                "Only names, quantities, type, plans and fragile marks can go. Keep photos, measurements, quotes, notes and pickup and delivery records on your phone."
            )
            .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            DisclosureGroup("Cómo llevar la lista a la computadora") {
                Text(
                    "Elige las líneas de tu vivienda de origen y revisa los nombres. El archivo solo incluye una lista para planificar. No conserva toda la mudanza ni acredita entregas. Usa una contraseña de 15 a 256 caracteres. Homer no podrá recuperarla."
                )
                Text(
                    "Guarda el archivo protegido en Archivos. En la guía Homer Seattle de la computadora, pulsa Abrir una copia. Revisa las líneas repetidas y las etiquetas nuevas antes de añadir nada."
                )
            }.environment(\.locale, Locale(identifier: "es"))
        }
        if !list.lines.isEmpty {
            Section {
                if list.rooms.count > 1 {
                    Picker("Room", selection: Binding(get: { list.roomID }, set: { session.chooseRoom($0) })) {
                        Text("All rooms").tag(UUID?.none)
                        ForEach(list.rooms) { room in Text(room.display).tag(Optional(room.id)) }
                    }
                }
                Toggle(
                    "Use my room names when possible",
                    isOn: Binding(get: { list.useRoomNames }, set: { session.names(rooms: $0, items: list.useLabels) })
                )
                .accessibilityIdentifier("take.rooms")
                Toggle(
                    "Use my item names when possible",
                    isOn: Binding(get: { list.useLabels }, set: { session.names(rooms: list.useRoomNames, items: $0) })
                )
                .accessibilityIdentifier("take.names")
            } header: {
                Text("Names in the file")
            } footer: {
                Text(
                    "Homer starts with short labels. Some names stay hidden even if you turn these on. Check every line for private information. Automatic checks can miss it."
                )
            }
            Section {
                Text(summary.text).font(HomerTheme.heading)
                Text("Selected here · \(summary.selected.count) of \(list.visible.count)")
                if list.visible.contains(where: { list.rendered($0).value.disposition == .move }) {
                    Button("Select moving lines only") { session.selectMoving() }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("take.movingOnly")
                }
                Button(list.allIncluded ? "Clear this selection" : "Select all here, including items set aside") {
                    session.selectVisible(!list.allIncluded)
                }.frame(minHeight: 44)
                reviewButton(session, summary)
            } footer: {
                Text(
                    "Each carton travels as one line. Its linked contents stay out of the loose count. Check for similar descriptions."
                )
            }
            Section("Choose lines") {
                ForEach(list.visible) { line in
                    let row = list.rendered(line)
                    Toggle(
                        isOn: Binding(get: { list.selected.contains(line.id) }, set: { session.select(line.id, $0) })
                    ) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(line.local).font(.headline)
                            Text(line.room.display).font(.subheadline)
                            Text("In the file · \(row.title)").font(.subheadline)
                            Text(row.detail).font(.footnote)
                            if line.linkedGroups > 0 {
                                Text(
                                    line.linkedGroups == 1
                                        ? "1 group inside · counted as one carton"
                                        : "\(line.linkedGroups) groups inside · counted as one carton"
                                ).font(.footnote)
                            }
                        }.fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        if !list.held.isEmpty {
            Section {
                DisclosureGroup("Left out for review · \(list.held.count)") {
                    ForEach(list.held.indices, id: \.self) { i in
                        let held = list.held[i]
                        VStack(alignment: .leading, spacing: 4) {
                            Text(held.local).font(.headline)
                            Text(held.reason)
                        }
                    }
                }
            } footer: {
                Text("Check these records separately in \(MoveDestination.rooms.label). Start another list after making changes.")
            }
        }
        if list.visible.count > 3 { Section { reviewButton(session, summary, id: "take.review.end") } }
    }

    @ViewBuilder private func reviewButton(
        _ session: PhoneListExport, _ summary: PhoneList.Summary, id: String = "take.review"
    ) -> some View {
        if let reason = summary.problem { Text(reason.localizedDescription).foregroundStyle(HomerTheme.warning) }
        Button("Review selected lines") { session.preview() }
            .disabled(summary.problem != nil).accessibilityIdentifier(id)
    }

    @ViewBuilder private func preview(_ session: PhoneListExport, _ list: PhoneList) -> some View {
        let summary = list.summary
        Section {
            Text(summary.text).font(HomerTheme.heading)
            Text(
                "These are the names and counts that will go into the file. The guide assigns new labels. “Phone carton” identifies the old box number."
            )
            Button("Change selection") { session.choose() }
        }
        Section("In the file · \(summary.selected.count)") {
            ForEach(summary.selected) { row in
                VStack(alignment: .leading, spacing: 5) {
                    Text(row.title).font(.headline)
                    Text(row.detail)
                    if row.maskedName || row.maskedRoom {
                        Text("Using a short label here.").font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                    }
                }.accessibilityElement(children: .combine)
            }
        }
        Section {
            Text(
                "Only a planning list travels. Keep your original move. Check the names for addresses, codes and other details to keep private."
            )
            Button("I checked these lines") { session.confirm() }
                .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("take.confirm")
        }
    }

    @ViewBuilder private func export(_ session: PhoneListExport) -> some View {
        Section {
            switch session.step {
            case .verified:
                Label("Saved list matches", systemImage: "checkmark.circle").font(HomerTheme.heading)
                    .accessibilityIdentifier("take.matched")
                Text(
                    "The selected file matches this protected list. Open it with your password before relying on it. Homer can’t tell if it will still be available later."
                )
            case .saved:
                if session.busy {
                    ProgressView("Checking the saved file…")
                } else {
                    Text("Check the saved file").font(HomerTheme.heading)
                    Button("Choose the list to check") { checking = true }
                        .accessibilityIdentifier("take.check")
                }
            case .saving: ProgressView("Waiting for Files…")
            default:
                Text("Ready to save").font(HomerTheme.heading)
                Text(
                    "The protected list hasn’t been saved yet. Choose a private folder in Files. Your file provider may sync it to other devices."
                )
            }
            if let issue = session.notice { Text(issue.localizedDescription).foregroundStyle(HomerTheme.warning) }
            if session.step == .ready && !session.busy {
                Button("Save protected list") {
                    guard phase == .active, let file = session.request(in: work.app.store, owner: owner) else { return }
                    download = .init(file: file)
                    saving = true
                }.accessibilityIdentifier("take.save")
            }
        } footer: {
            Text("Keep your password separate. Erasing this move can’t remove copies saved outside Sound Move.")
        }
        Section("On the computer") {
            Text(
                "Open Homer Seattle.html. Choose Open a copy and select the protected list. Enter your password. Check for duplicate names, skipped lines and new labels before adding. Save and check the updated plan."
            )
            Text(
                "En la guía de la computadora, elige Abrir una copia. Revisa las líneas y las etiquetas nuevas antes de pulsar «Add to belongings». Guarda y comprueba el plan actualizado."
            )
            .environment(\.locale, Locale(identifier: "es"))
        }
        if session.step != .saving && !session.busy {
            Section {
                Button("Start another list") { session.choose() }
            } footer: {
                Text("To save a new file, check the selection and set a password again. Your choices will be here.")
            }
        }
    }
}

private struct PhoneListPassword: View {
    let session: PhoneListExport
    let store: HouseholdStore
    let help: (TruckGuideStart) -> Void
    @Environment(\.scenePhase) private var phase
    @State private var first = ""
    @State private var second = ""
    private enum Entry { case first, second }
    @FocusState private var focus: Entry?

    var body: some View {
        Section {
            PublicHelpButton { request in
                clear()
                session.pause()
                help(request)
            }
        }
        Section {
            Text(
                "Use a unique password of 15 to 256 characters. Spaces and capitalization count. Keep it separate from the file. Homer can’t recover it."
            )
            SecureField("New file password", text: $first)
                .textContentType(.newPassword).textInputAutocapitalization(.never).autocorrectionDisabled()
                .focused($focus, equals: .first).submitLabel(.next).onSubmit { focus = .second }
                .disabled(session.busy).accessibilityIdentifier("take.password")
            SecureField("Repeat password", text: $second)
                .textContentType(.newPassword).textInputAutocapitalization(.never).autocorrectionDisabled()
                .focused($focus, equals: .second).submitLabel(.go).onSubmit(protect)
                .disabled(session.busy).accessibilityIdentifier("take.again")
            if let notice = session.notice { Text(notice.localizedDescription).foregroundStyle(HomerTheme.danger) }
            if session.busy {
                ProgressView("Protecting this list on your device…")
                Button("Stop") { session.pause() }
            } else {
                Button("Prepare protected list", action: protect)
                    .disabled(first.isEmpty || second.isEmpty).accessibilityIdentifier("take.prepare")
            }
            Button("Change selection") {
                clear()
                session.choose()
            }
        } header: {
            Text("Before saving")
        } footer: {
            Text(
                "La contraseña debe tener de 15 a 256 caracteres. Respeta espacios y mayúsculas. Guárdala por separado. Homer no puede recuperarla."
            )
            .environment(\.locale, Locale(identifier: "es"))
        }
        .onChange(of: phase) { _, value in if value == .background { clear() } }
        .onDisappear { clear() }
    }

    private func clear() {
        first = ""
        second = ""
        focus = nil
    }
    private func protect() {
        guard phase == .active, !first.isEmpty, !second.isEmpty, !session.busy else { return }
        session.protect(first, again: second, in: store)
        clear()
    }
}
