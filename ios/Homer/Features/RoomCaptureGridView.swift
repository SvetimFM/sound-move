import HomerContracts
import HomerData
import HomerDomain
import SwiftUI
import UIKit

/// Keep room photos, add items by hand or open a separate recognition review.
struct RoomCaptureGridView: View {
    @Environment(AppEnvironment.self) private var environment
    let room: RoomProjection
    /// The move to record a "Find items" run's cost against (docs/briefs/
    /// phase-1c-inventory-review.md) - threaded in from `RoomsListView`.
    let moveId: UUID
    var moveOpen = true
    @Environment(\.scenePhase) private var activity

    @State private var captures: [CaptureProjection] = []
    @State private var roomItems: [ItemProjection] = []
    @State private var adding: RoomPhotoSession?
    @State private var counts: CountVisit?
    @State private var justSaved: UUID?
    private struct CountVisit: Identifiable {
        let id = UUID()
        let work: MoveWorkspace
    }
    @State private var captureToDelete: CaptureProjection?
    @State private var errorMessage: String?
    @State private var choosingPhotos = false
    @State private var scanned: InventoryProposal?
    @State private var reviewProposal: InventoryProposal?
    @State private var isShowingRoomPlanScan = false
    @State private var pendingSurvey: UUID?
    @State private var selectedSurvey: CaptureProjection?
    /// docs/briefs/core-2-3-packing.md Core 3: "a 'How to pack this' card... on room screens for
    /// the room's tricky items."
    @State private var packingGuidanceItem: ItemProjection?
    /// Core 1 (docs/briefs/core-1-guided-walkthrough.md).
    @State private var history:[InventoryProposal] = []
    @State private var historyFailed = false
    @State private var canCapture = false
    @State private var isShowingWalkthrough = false

    private let columns = [GridItem(.adaptive(minimum: 144), spacing: HomerTheme.Space.medium)]

    var body: some View {
        ScrollView {
            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(HomerTheme.danger).homerContent()
            }
            if let justSaved, captures.contains(where: { $0.id == justSaved }) {
                Label("Room photo saved", systemImage: "checkmark.circle.fill")
                    .font(.headline).foregroundStyle(HomerTheme.ink).homerContent()
                    .accessibilityIdentifier("room.saved")
            }
            if moveOpen && canCapture {
                startHere
            }
            earlierReviews
            if !captures.isEmpty && moveOpen && canCapture {
                HomerSectionHeading(title: "Room photos and records", detail: environment.onlineAvailable
                    ? "Choose Find items to review which photos to send for online recognition."
                    : "Your photos can sync with the household while recognition is off.")
                    .homerContent()
            }
            let moving = InventoryTotals.movingItems(roomItems)
            if let total = InventoryTotals.totalVolume(moving) {
                InfoCard(
                    icon: "shippingbox", title: "Estimated belongings \(rangeText(total))",
                    subtitle: "\(moving.count) moving lines in this room, including undecided items",
                )
                .padding(.horizontal)
                .padding(.top, 8)
            }
            if !trickyItems.isEmpty {
                trickyItemsSection
                    .padding(.horizontal)
                    .padding(.top, 8)
            }
            if captures.isEmpty {
                emptyState
            } else {
                let roomFiles = captures.filter { $0.custodyPoint == .survey }
                let other = captures.filter { $0.custodyPoint != .survey }
                let pictures = RoomPlanAvailability.photoCaptures(from: roomFiles)
                gallery(pictures, title: "Room photos (\(pictures.count))")
                gallery(roomFiles.filter { $0.mediaType == .roomplanSummary }, title: "Room measurements")
                gallery(other, title: "Other evidence", detail: "Box, pickup and delivery records stay out of recognition.")
                gallery(roomFiles.filter { ![.jpeg, .heic, .roomplanSummary].contains($0.mediaType) }, title: "Other files")
            }
        }
        .homerScreen()
        .navigationTitle(room.name)
        .navigationBarTitleDisplayMode(.inline)
        .openSheet(item: $adding) { session in
            RoomPhotoSheet(session: session) { id in
                justSaved = id
                errorMessage = nil
                AccessibilityNotification.Announcement("Room photo saved").post()
            }
        }
        .openSheet(item: $counts) { visit in
            RoomQuickPicks(work: visit.work, room: room)
                .task { await visit.work.observe() }
        }
        .onChange(of: environment.household?.id) { _, owner in
            guard owner != room.householdId else { return }
            stopCapturing()
            counts = nil
            selectedSurvey = nil
            reviewProposal = nil
            history = []
            justSaved = nil
            captures = []
            roomItems = []
        }
        .task(id: environment.household?.id) {
            do {
                for try await state in environment.store.observeRoomReviews(room, moveID: moveId) {
                    guard !Task.isCancelled else { return }
                    guard environment.household?.id == room.householdId else {
                        stopCapturing()
                        history = []
                        return
                    }
                    if state?.canAddItems == true {
                        canCapture = true
                    } else {
                        stopCapturing()
                    }
                    history = state?.reviews ?? []
                    historyFailed = state == nil
                }
            } catch {
                if !Task.isCancelled {
                    stopCapturing()
                    history = []
                    historyFailed = true
                }
            }
        }
        .openCover(isPresented: $isShowingWalkthrough) {
            WalkthroughView(room: room, moveId: moveId, debugScriptedStepCount:practiceSteps)
        }
        .openCover(isPresented: $isShowingRoomPlanScan, onDismiss: showSavedReview) {
            #if canImport(RoomPlan)
            RoomPlanScanScreen(room: room, moveID: moveId) { proposal in
                pendingSurvey = proposal?.id
                isShowingRoomPlanScan = false
            }
            #endif
        }
        .openSheet(isPresented: Binding(
            get: { selectedSurvey != nil }, set: { if !$0 { selectedSurvey = nil } }
        )) {
            if let selectedSurvey {
                SavedRoomSurvey(capture: selectedSurvey, room: room, moveID: moveId)
            }
        }
        .alert(
            "Delete this household file?", isPresented: deleteConfirmationBinding, presenting: captureToDelete,
        ) { capture in
            Button("Delete", role: .destructive) { delete(capture) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("This removes the file from your household and linked evidence on synced devices. Written reports and saved inventory items stay. Check whether you need this file for a claim.")
        }
        .task {
            do {
                for try await updated in environment.store.observeCaptures(roomId: room.id) {
                    if let selectedSurvey, !updated.contains(selectedSurvey) { self.selectedSurvey = nil }
                    guard !Task.isCancelled, environment.household?.id == room.householdId else { return }
                    captures = updated.filter { RoomPlanAvailability.includes($0, room: room, move: moveId) }
                }
            } catch {
                if !Task.isCancelled { errorMessage = "Couldn’t refresh the photos. Reopen the room before saving." }
            }
        }
        .task {
            do {
                for try await updated in environment.store.observeItems(roomId: room.id) {
                    guard !Task.isCancelled, environment.household?.id == room.householdId else { return }
                    roomItems = updated.filter { $0.householdId == room.householdId && $0.homeId == room.homeId }
                }
            } catch {
                if !Task.isCancelled { errorMessage = "Couldn’t refresh your items. Reopen the room to check the count." }
            }
        }
        .openSheet(isPresented: reviewSheetBinding) {
            if let reviewProposal {
                InventoryReviewView(proposal: reviewProposal, room: room, moveId: moveId)
            }
        }
        .openSheet(item: $packingGuidanceItem) { item in
            PackingGuidanceSheet(item: item, moveId: moveId)
        }
        .openSheet(isPresented: $choosingPhotos, onDismiss: {
            if let scanned, canCapture {
                reviewProposal = scanned
                self.scanned = nil
            }
        }) {
            InventoryScanSheet(room: room, moveID: moveId) { scanned = $0 }
        }
    }

    private func stopCapturing() {
        canCapture = false
        adding?.close()
        adding = nil
        scanned = nil
        pendingSurvey = nil
        choosingPhotos = false
        isShowingWalkthrough = false
        isShowingRoomPlanScan = false
    }

    private var startHere: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
            let canScan = RoomPlanDeviceSupport.isSupported
            if canScan { scanAction }
            Button(action: openPicks) {
                Label("Count with Quick picks", systemImage: "hand.tap")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("room.count")
            Text("Count by hand or tap each piece in a temporary photo. No picture is saved.")
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            Divider()
            Button(action: openPhoto) {
                Label("Keep a room photo", systemImage: "photo.badge.plus")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("room.photo")
            if environment.onlineAvailable {
                Button { isShowingWalkthrough = true } label: {
                    Label(practiceSteps == nil ? "Walk through this room" : "Practice walkthrough", systemImage: "figure.walk")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("room.walkthrough")
                if captures.contains(where: { capture in
                    capture.custodyPoint == .survey && [.jpeg, .heic].contains(capture.mediaType)
                }) {
                    Button { choosingPhotos = true } label: {
                        Label("Find items", systemImage: "sparkle.magnifyingglass")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }.buttonStyle(.bordered).accessibilityIdentifier("room.find")
                }
                Text("A walkthrough sends images as you go. With Find items, you choose photos and any measurements to send.")
                    .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            } else {
                OnlineToolsLink(manual: "You can count pieces and keep photos with online tools paused.")
            }
        }
        .homerContent()
    }

    private var scanAction: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            Button {
                pendingSurvey = nil
                isShowingRoomPlanScan = true
            } label: {
                Label(hasRoomPlanScan ? "Scan again with RoomPlan" : "Scan with RoomPlan", systemImage: "cube.transparent")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .buttonStyle(HomerPrimaryButtonStyle())
            .accessibilityIdentifier("room.scan")
            Text("Measure furniture offline with LiDAR. Choose what to save before adding items.")
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        }
    }

    private func showSavedReview() {
        defer { pendingSurvey = nil }
        guard let id = pendingSurvey, canCapture, activity == .active, environment.household?.id == room.householdId else { return }
        guard let basis = try? environment.store.walkthroughRoom(room, moveID: moveId),
            let proposal = basis.reviews.first(where: { $0.id == id && $0.moveId == moveId })
        else {
            errorMessage = "Couldn’t open the saved suggestions. Check Earlier reviews in this room."
            return
        }
        reviewProposal = proposal
    }

    private var practiceSteps: Int? {
        #if DEBUG && HOMER_REHEARSAL
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--homer-fake-gateway") else { return nil }
        if arguments.contains("--homer-practice-prompt") || arguments.contains("--homer-practice-answer") { return 2 }
        if arguments.contains("--homer-practice-walkthrough") { return 4 }
        #endif
        return nil
    }

    @ViewBuilder private var earlierReviews: some View {
        if historyFailed {
            Text("Couldn’t open earlier reviews. Return to this room to try again.")
                .foregroundStyle(HomerTheme.warning).homerContent()
        } else if !history.isEmpty && environment.household?.id == room.householdId {
            let unfinished = history.filter { $0.candidates.contains { $0.status == .pending } }
            DisclosureGroup {
                ForEach(history) { batch in
                    Button { reviewProposal = batch } label: {
                        HStack(alignment: .center, spacing: HomerTheme.Space.small) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(verbatim: batch.sourceName).font(.headline)
                                Text(verbatim: batch.createdAt.formatted(date:.abbreviated,time:.shortened))
                                Text(verbatim:batch.reviewSummary)
                                    .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                            }
                            .frame(maxWidth:.infinity,alignment:.leading)
                            Image(systemName:"chevron.right").accessibilityHidden(true)
                        }
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal:false,vertical:true)
                        .frame(minHeight:44).padding(.vertical,HomerTheme.Space.small)
                    }.accessibilityIdentifier("history.open")
                    Divider()
                }
            } label: {
                VStack(alignment:.leading,spacing:4) {
                    Text("Earlier reviews (\(history.count))").font(HomerTheme.heading)
                    if unfinished.isEmpty {
                        Text("Check the items and photos you kept.").font(.subheadline)
                    } else {
                        Text("Unfinished reviews · \(unfinished.count)").font(.subheadline)
                    }
                }
                .frame(minHeight:44)
                .accessibilityIdentifier("history.show")
            }
            .homerContent()
        }
    }

    @ViewBuilder private func gallery(_ files: [CaptureProjection], title: String, detail: String? = nil) -> some View {
        if !files.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(.headline)
                if let detail { Text(detail).font(.footnote).foregroundStyle(HomerTheme.secondaryInk) }
                LazyVGrid(columns: columns, spacing: HomerTheme.Space.medium) {
                    ForEach(files.sorted { $0.takenAt > $1.takenAt }, id: \.id) { capture in
                        VStack(alignment: .leading) {
                            CaptureThumbnailView(capture: capture, move: moveId) { captureToDelete = capture }
                            if capture.mediaType == .roomplanSummary, capture.custodyPoint == .survey {
                                Button("View measurements") { selectedSurvey = capture }
                                    .font(.subheadline).frame(minHeight: 44)
                                    .accessibilityHint(capture.takenAt.formatted())
                                    .accessibilityIdentifier("survey.read")
                            }
                            if capture.moveId == nil && capture.custodyPoint == .survey {
                                Text("No move listed").font(.caption.bold())
                            } else if capture.custodyPoint != .survey {
                                Text(capture.custodyPoint == .other ? "Box" : capture.custodyPoint.rawValue.replacingOccurrences(of: "_", with: " ").capitalized)
                                    .font(.caption.bold())
                            }
                            Text(capture.takenAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption).foregroundStyle(HomerTheme.secondaryInk)
                        }
                    }
                }
            }
            .padding(.horizontal, HomerTheme.Space.inset)
            .padding(.vertical, 8)
        }
    }

    private var hasRoomPlanScan: Bool {
        RoomPlanAvailability.currentRoomPlanCapture(in: captures.filter { $0.custodyPoint == .survey }) != nil
    }

    private var reviewSheetBinding: Binding<Bool> {
        Binding(get: { reviewProposal != nil }, set: { if !$0 { reviewProposal = nil } })
    }

    private func rangeText(_ total: InventoryVolumeTotal) -> String {
        "\(InventoryPrecision.range(total.lowCuFt, total.highCuFt)) ft³"
    }

    /// docs/briefs/core-2-3-packing.md Core 3: "room screens for the room's tricky items
    /// (fragile, large, or with disassembly notes)."
    private var trickyItems: [ItemProjection] {
        PackingTrickyItems.tricky(in: InventoryTotals.movingItems(roomItems))
    }

    private var trickyItemsSection: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            HomerSectionHeading(title: "Needs a little extra care", detail: "Fragile, large or needs taking apart.")
            ForEach(trickyItems) { item in
                HStack {
                    Text(item.label)
                        .font(.subheadline)
                    Spacer()
                    Button("How to pack this") { packingGuidanceItem = item }
                        .font(.caption)
                        .buttonStyle(.bordered)
                        .frame(minHeight: 44)
                }
            }
        }
        .homerSurface()
    }

    private var deleteConfirmationBinding: Binding<Bool> {
        Binding(get: { captureToDelete != nil }, set: { if !$0 { captureToDelete = nil } })
    }

    private var emptyState: some View {
        HomerSectionHeading(
            title: "No room photos yet",
            detail: moveOpen && canCapture
                ? "Photos are optional. If you keep one, use a different angle for each part of the room."
                : "There are no photos or measurements for this room."
        ).homerContent()
    }

    private func openPhoto() {
        do {
            guard activity == .active, environment.household?.id == room.householdId else { throw GuidedIssue.changed }
            let basis = try environment.store.roomSurveyBasis(room, moveID: moveId)
            errorMessage = nil
            justSaved = nil
            adding = RoomPhotoSession(in: basis)
        } catch { errorMessage = GuidedIssue.changed.localizedDescription }
    }

    private func openPicks() {
        do {
            guard activity == .active, environment.household?.id == room.householdId,
                let board = try environment.store.helperBoard(id: moveId, household: room.householdId)
            else { throw GuidedIssue.changed }
            try QuickRoomReview.requireDestination(room, on: board)
            errorMessage = nil
            justSaved = nil
            counts = CountVisit(work: MoveWorkspace(environment, board))
        } catch { errorMessage = GuidedIssue.changed.localizedDescription }
    }

    private func delete(_ capture: CaptureProjection) {
        do {
            try environment.deleteCapture(captureId: capture.id)
        } catch {
            errorMessage = "Couldn't delete that photo. Please try again."
        }
    }

}

/// One thumbnail: decrypts the capture's blob in memory to display it ("decrypt in memory only
/// to display"), with a small delete button overlay.
private struct CaptureThumbnailView: View {
    @Environment(AppEnvironment.self) private var environment
    let capture: CaptureProjection
    let move: UUID
    let onDeleteRequested: () -> Void
    @State private var image: InspectionPhoto?
    @State private var finished: Request?
    private struct Request: Hashable {
        let capture: CaptureProjection
        let pass: Int
        let revision: UUID
    }

    var body: some View {
        let request = Request(capture: capture, pass: environment.syncPassCount, revision: environment.fileRevision)
        let isPhoto = [.jpeg, .heic].contains(capture.mediaType)
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 10)
                .fill(.quaternary)
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    if !isPhoto {
                        if capture.mediaType == .roomplanSummary {
                            Label("Room scan", systemImage: "cube.transparent").font(.subheadline)
                        } else {
                            Label("Other file", systemImage: "doc").font(.subheadline)
                        }
                    } else if let image, finished?.capture == capture {
                        GeometryReader { geometry in
                            Image(image.image, scale: 1, label: Text("Saved photo")).resizable()
                                .scaledToFill()
                                .frame(width: geometry.size.width, height: geometry.size.height)
                                .clipped()
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    } else if finished == request {
                        Image(systemName: "photo.badge.exclamationmark")
                            .font(.title).foregroundStyle(HomerTheme.secondaryInk)
                            .accessibilityLabel("Photo unavailable")
                    } else {
                        ProgressView("Checking photo").labelsHidden()
                    }
                }
            Button(action: onDeleteRequested) {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.white, .black.opacity(0.6))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Delete \(capture.mediaType == .roomplanSummary ? "room scan" : "file") from \(capture.takenAt.formatted())")
            .padding(6)
        }
        .task(id: request) {
            guard isPhoto, environment.household?.id == capture.householdId else { return }
            if image != nil, finished?.capture == capture, finished?.revision == request.revision { return }
            let next = try? await environment.captureBlobStore.thumbnailForGrid(capture)
            guard !Task.isCancelled, environment.household?.id == capture.householdId,
                  (try? environment.store.capture(id: capture.id)) == capture else { return }
            image = next
            finished = request
        }
        if capture.mediaType == .roomplanSummary || (isPhoto && finished == request && image == nil) {
            OriginalAction(app: environment, target: .picture(capture.id, move: capture.moveId ?? move), title: "Check file")
                .font(.subheadline).buttonStyle(.borderless)
                .accessibilityHint("Saved \(capture.takenAt.formatted())")
        }
    }
}
