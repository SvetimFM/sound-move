import CoreTransferable
import HomerData
import HomerDomain
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

private struct CountingPicture: Transferable {
    let preview: InspectionPhoto
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { file in
            Self(preview: try await InspectionPhoto.forCounting(file.file))
        }
    }
}

/// Only the reviewed quantities can return to Quick picks. This screen
/// has no permission to attach the picture to an item or ask for analysis.
struct PhotoTallyView: View {
    let work: MoveWorkspace
    let session: PhotoTallySession
    @Binding var draft: QuickRoom
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    private struct Shutter: Identifiable { let id: UUID }
    @State private var camera: Shutter?
    @State private var choice: PhotosPickerItem?
    @State private var loading: Task<Void, Never>?
    @State private var alert: Notice?
    @AccessibilityFocusState private var heading: Bool

    private enum Notice: Identifiable {
        case discard(Bool), error(String)
        var id: String {
            switch self {
            case .discard: "discard"
            case .error(let text): text
            }
        }
    }

    private var owner: UUID? { work.app.household?.id }
    private var current: Bool { session.current(work.board, owner: owner, draft: draft) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                    if current {
                        bodyForPhase
                    } else if session.phase != .closed {
                        Text(PhotoTallyError.changed.localizedDescription)
                    }
                }
                .homerContent()
            }
            .id(session.phase)
            .homerScreen()
            .opacity(phase == .active ? 1 : 0)
            .accessibilityHidden(phase != .active)
            .navigationTitle("Count in a photo").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { request(close: true) }.accessibilityIdentifier("tally.close")
                }
                if case .checking = session.phase {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Back") { session.back() }.accessibilityIdentifier("tally.back")
                    }
                }
            }
        }
        .interactiveDismissDisabled()
        .openCover(item: $camera) { ticket in
            CameraCaptureView { bytes in
                guard camera?.id == ticket.id else { return }
                camera = nil
                if let bytes { process(bytes, token: ticket.id) } else { finish(close: false) }
            }.ignoresSafeArea()
        }
        .onChange(of: choice) { _, selected in
            guard let selected else { return }
            choice = nil
            load(selected)
        }
        .onChange(of: phase) { _, next in
            if next == .background { finish(close: true) }
        }
        .onChange(of: session.phase) { _, next in
            if next == .closed { loading?.cancel(); camera = nil }
            heading = true
        }
        .alert(item: $alert) { notice in
            switch notice {
            case .error(let text):
                Alert(title: Text("Check the count"), message: Text(text), dismissButton: .default(Text("OK")))
            case .discard(let close):
                Alert(title: Text("Discard this photo count?"),
                      message: Text("Your earlier Quick picks will stay as they are."),
                      primaryButton: .destructive(Text("Discard count")) { finish(close: close) },
                      secondaryButton: .cancel(Text("Keep counting")))
            }
        }
    }

    @ViewBuilder private var bodyForPhase: some View {
        switch session.phase {
        case .empty: instructions
        case .loading:
            ProgressView("Opening the photo…")
            Button("Stop") { finish(close: false) }.frame(minHeight: 44)
        case .counting:
            if let count = session.tally, let picture = session.image {
                counting(count, image: picture.image)
            }
        case .checking(let revision):
            if let count = session.tally { review(count, revision: revision) }
        case .closed: EmptyView()
        }
    }

    private func title(_ value: String) -> some View {
        Text(value).font(HomerTheme.heading).accessibilityAddTraits(.isHeader).accessibilityFocused($heading)
    }

    @ViewBuilder private var instructions: some View {
        title("What’s going from \(draft.room.name)?")
        Text("Take or choose a picture. Pick an item, then tap each one you’re taking. You can also count with a button.")
        VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
            Label("You count each piece. No automatic recognition or upload.", systemImage: "hand.tap")
            Label("Homer keeps no photo or marks. Leaving the app clears this count.", systemImage: "eye.slash")
            Label("Photos may download the picture from iCloud.", systemImage: "icloud.and.arrow.down")
        }
        .homerSurface()
        if let text = session.notice {
            Label(text, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.danger)
        }
        #if HOMER_REHEARSAL
        #if DEBUG && targetEnvironment(simulator)
        if practice {
            Text("Practice picture only. Camera and Photos are off.")
            Button("Use practice chairs") { sample() }
                .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("tally.sample")
        } else { Text("Camera and Photos are off during rehearsal.") }
        #else
        Text("Camera and Photos are off during rehearsal.")
        #endif
        #else
        Button {
            do {
                guard phase == .active else { return }
                let token = try session.begin(work.board, owner: owner, draft: draft)
                camera = Shutter(id: token)
            } catch { report(error) }
        } label: {
            Label("Take a counting photo", systemImage: "camera")
        }.buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("tally.camera")
        PhotosPicker(selection: $choice, matching: .images, preferredItemEncoding: .compatible) {
            Label("Choose from Photos", systemImage: "photo").frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered).accessibilityIdentifier("tally.pick")
        #endif
        Text("Check the totals before adding them to Quick picks. Only saved belongings can sync with the household.")
            .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
    }

    @ViewBuilder private func counting(_ count: PhotoTally, image: CGImage) -> some View {
        title(count.status)
        Menu {
            ForEach(count.choices) { pick in
                Button(count.label(pick)) { apply(.choose(pick), count) }
                    .accessibilityIdentifier("tally.pick.\(pick.id)")
            }
        } label: {
            HStack {
                Text(count.selected.map { "Counting · " + count.label($0) } ?? "Choose an item")
                    .font(.headline).multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: "chevron.up.chevron.down").accessibilityHidden(true)
            }
            .frame(minHeight: 44)
        }
        .accessibilityIdentifier("tally.kind")
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            PictureMarks(image: image, marks: count.marks) { pt, size in
                apply(.tap(pt.x, pt.y, size.width, size.height), count)
            }
            Text("Tap each piece once. Add one counts a piece without placing a mark.")
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        }
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 20) { controls(count) }
            VStack(alignment: .leading, spacing: 6) { controls(count) }
        }
        if !count.marks.isEmpty {
            summary(count)
            Button("Check these counts") { check(count) }
                .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("tally.check")
            DisclosureGroup("See or remove individual pieces") {
                ForEach(count.marks) { mark in
                    let description = mark.spot == nil ? "No mark" : "On photo"
                    HStack {
                        Text("\(mark.id). \(mark.name) · \(description)")
                        Spacer()
                        Button {
                            apply(.remove(mark.id), count)
                        } label: {
                            Image(systemName: "minus.circle").frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Remove \(mark.id), \(mark.name), \(description)")
                        .accessibilityIdentifier("tally.remove.\(mark.id)")
                    }
                }
            }.frame(minHeight: 44)
        }
        Button("Choose another photo") { request(close: false) }
            .frame(minHeight: 44).accessibilityIdentifier("tally.another")
    }

    @ViewBuilder private func controls(_ count: PhotoTally) -> some View {
        Button {
            apply(.add, count)
        } label: {
            Label("Add one", systemImage: "plus").frame(minHeight: 44)
        }
        .disabled(count.selected == nil)
        .accessibilityLabel(count.selected.map { "Add one " + count.label($0) } ?? "Add one")
        .accessibilityIdentifier("tally.add")
        Button {
            apply(.undo, count)
        } label: {
            Label("Undo", systemImage: "arrow.uturn.backward").frame(minHeight: 44)
        }
        .disabled(count.marks.isEmpty)
        .accessibilityLabel(count.marks.last.map { "Undo \($0.name) number \($0.id)" } ?? "Undo")
        .accessibilityIdentifier("tally.undo")
    }

    private func summary(_ count: PhotoTally) -> some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            Text("Earlier count + this photo").font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            ForEach(count.changes) { change in
                Text(change.summary).font(.headline.monospacedDigit())
                    .accessibilityLabel(change.spoken).accessibilityIdentifier("tally.result.\(change.id)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).homerSurface()
    }

    @ViewBuilder private func review(_ count: PhotoTally, revision: UUID) -> some View {
        title("Check \(count.room.name)")
        summary(count)
        Text("Quick picks after this change").font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        Text(count.summary).font(.headline)
        Label("Check for pieces you already counted. Count a packed box or its contents once.", systemImage: "square.on.square")
        Text("The photo and marks will clear. You’ll check your list again before saving.")
        Button("Use counts in Quick picks") { use(revision) }
            .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("tally.use")
        Button("Return to photo") { session.back() }
            .frame(minHeight: 44).accessibilityIdentifier("tally.change")
    }

    private func process(_ bytes: Data, token: UUID) {
        guard current, phase != .background, session.tally?.photo == token else { return }
        loading = Task {
            do { session.receive(.success(try await InspectionPhoto.forCounting(bytes)), for: token) }
            catch { session.receive(.failure((error as? PhotoReviewError) ?? .unreadable), for: token) }
        }
    }

    private func load(_ selected: PhotosPickerItem) {
        do {
            let token = try session.begin(work.board, owner: owner, draft: draft)
            loading = Task {
                do {
                    guard let value = try await selected.loadTransferable(type: CountingPicture.self)
                    else { throw PhotoReviewError.unreadable }
                    session.receive(.success(value.preview), for: token)
                } catch {
                    session.receive(.failure((error as? PhotoReviewError) ?? .unreadable), for: token)
                }
            }
        } catch { report(error) }
    }

    private func apply(_ action: PhotoTallySession.Action, _ count: PhotoTally) {
        guard phase == .active, current else { return }
        do {
            try session.apply(action, photo: count.photo, on: work.board)
            if let updated = session.tally {
                let message: String
                switch action {
                case .choose(let pick): message = "Counting " + updated.label(pick)
                default: message = updated.status
                }
                AccessibilityNotification.Announcement(message).post()
            }
        } catch { report(error) }
    }

    private func check(_ count: PhotoTally) {
        guard phase == .active, current else { return }
        do {
            try work.refresh()
            try session.check(work.board, owner: owner, draft: draft, photo: count.photo)
        } catch { report(error) }
    }

    private func use(_ revision: UUID) {
        guard phase == .active, current else { return }
        do {
            try work.refresh()
            draft = try session.use(work.board, owner: owner, draft: draft, revision: revision)
            dismiss()
        } catch { report(error) }
    }

    private func report(_ error: Error) { alert = .error(MoveWorkspace.message(error)) }

    private func request(close: Bool) {
        if current && session.tally?.marks.isEmpty == false { alert = .discard(close) }
        else { finish(close: close) }
    }

    private func finish(close: Bool) {
        loading?.cancel()
        loading = nil
        choice = nil
        camera = nil
        if close {
            session.close()
            dismiss()
        } else {
            session.reset()
        }
    }

    #if DEBUG && HOMER_REHEARSAL && targetEnvironment(simulator)
    private var practice: Bool {
        let args = ProcessInfo.processInfo.arguments
        return args.contains("--homer-practice-tally") && args.contains("--homer-fake-gateway")
            && args.contains("--homer-fake-sync")
    }

    private func sample() {
        guard practice, let token = try? session.begin(work.board, owner: owner, draft: draft) else { return }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 540), format: format)
        let data = renderer.pngData { context in
            UIColor(white: 0.95, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 900, height: 540))
            let pieces = ["chair.fill", "chair.fill", "shippingbox.fill"]
            for (i, name) in pieces.enumerated() {
                let icon = UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 150))
                icon?.withTintColor(.darkGray, renderingMode: .alwaysOriginal)
                    .draw(in: CGRect(x: 45 + 300 * i, y: 160, width: 210, height: 220))
            }
        }
        do {
            let preview = try InspectionPhoto.rehearsalPreview(data)
            session.receive(.success(preview), for: token)
        } catch { session.receive(.failure(.unreadable), for: token) }
    }
    #endif
}

/// The overlay belongs to the image's fitted rectangle. Neither the
/// screen width nor the camera's pixel dimensions describe a tap.
private struct PictureMarks: View {
    let image: CGImage
    let marks: [PhotoTally.Mark]
    let place: (CGPoint, CGSize) -> Void

    var body: some View {
        Image(decorative: image, scale: 1)
            .resizable().scaledToFit()
            .overlay {
                GeometryReader { proxy in
                    let size = proxy.size
                    ZStack(alignment: .topLeading) {
                        Color.clear
                        ForEach(marks) { mark in
                            if let spot = mark.spot { marker(mark.id, spot: spot, in: size) }
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { point in place(point, size) }
                }
            }
            .privacySensitive()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Room photo. Choose an item and use Add one to count without tapping the picture.")
            .accessibilityAddTraits(.isImage)
            .accessibilityIdentifier("tally.image")
            .frame(maxWidth: .infinity, maxHeight: 460)
    }

    @ViewBuilder private func marker(_ number: Int, spot: PhotoTally.Spot, in size: CGSize) -> some View {
        let x = spot.x * size.width
        let y = spot.y * size.height
        let labelX = max(min(14, size.width / 2), min(size.width - 14, x))
        let labelY = max(min(14, size.height / 2), min(size.height - 14, y))
        Circle().fill(.white).overlay(Circle().stroke(.black, lineWidth: 1))
            .frame(width: 8, height: 8).position(x: x, y: y)
        Text(String(number))
            .font(.system(size: 14, weight: .bold, design: .rounded)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.55).foregroundStyle(.white)
            .frame(width: 24, height: 24)
            .background(.black, in: Circle())
            .overlay(Circle().stroke(.white, lineWidth: 2))
            .position(x: labelX, y: labelY)
    }
}
