import HomerData
import HomerDomain
import SwiftUI

/// The same control is reachable before a move, from the home and beside
/// a paused feature. Keep urgent help and the local action independent.
struct OnlineToolsLink: View {
    @Environment(AppEnvironment.self) private var app
    @State private var showing = false
    var manual: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let manual {
                Text(manual).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            }
            Button {
                showing = true
            } label: {
                Label(title, systemImage: app.onlineSettings?.paused == true ? "pause.circle" : "lock.shield")
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("privacy.open")
            .buttonStyle(.borderless)
        }
        .openSheet(isPresented: $showing) { OnlineToolsView() }
    }

    private var title: String {
        switch app.onlineSettings?.paused {
        case true: "Online tools paused · Privacy"
        case false: app.onlineTools.configured ? "Privacy and online tools" : "Online tools unavailable · Privacy"
        case nil: "Check privacy settings"
        }
    }
}

private struct OnlineToolsView: View {
    @Environment(AppEnvironment.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var preview: AllowedDocument?
    @State private var resume: OnlineSettings?
    @State private var problem: String?
    @State private var notice: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                    publicInformation
                    if let settings = app.onlineSettings {
                        controls(settings)
                        if let problem {
                            Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.danger)
                        } else if let notice {
                            Label(notice, systemImage: "checkmark").font(.subheadline)
                        }
                        if !settings.needsReview.isEmpty {
                            Text("Older PDF permissions are inactive. To request another analysis, open that document and review the current sharing details.")
                                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                        }
                        documentList(settings)
                    } else {
                        HomerSectionHeading(
                            title: "Check unavailable",
                            detail:
                                "Homer needs to read your preferences before sending a request. You can continue using local tools."
                        )
                        Button("Check settings again") { app.refreshOnlineTools() }.frame(minHeight: 44)
                    }
                    otherServices
                    ScannerBuildLabel()
                }.homerContent()
            }
            .homerScreen()
            .navigationTitle("Privacy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .task { app.refreshOnlineTools() }
            // An alert, since iOS leaves the refusal out of a confirmation dialog.
            .alert(
                "Resume Homer’s online tools?",
                isPresented: Binding(
                    get: { resume != nil }, set: { if !$0 { resume = nil } }
                ), presenting: resume
            ) { previous in
                Button("Resume on this device") { update(false, from: previous) }
                    .accessibilityIdentifier("privacy.confirmResume")
                Button("Stay paused", role: .cancel) {}
            } message: { _ in
                Text(
                    "You can request new suggestions and registration checks. Every PDF stays off until you allow it again."
                )
            }
            .openSheet(item: $preview) { file in
                NavigationStack {
                    SavedPDFContents(
                        app: app, documentID: file.id, page: 1,
                        available: app.onlineSettings?.documents.contains(file) == true
                    )
                    .navigationTitle("Original PDF")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { preview = nil } } }
                }
            }
        }
    }

    private var publicInformation: some View {
        let info = Bundle.main
        let links = PublicationLinks(
            policy: info.object(forInfoDictionaryKey: "HomerPrivacyPolicyURL") as? String,
            support: info.object(forInfoDictionaryKey: "HomerSupportURL") as? String)
        return VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            if let policy = links.policy {
                Link(destination: policy) {
                    Label("Privacy policy", systemImage: "hand.raised").frame(minHeight: 44)
                }.accessibilityIdentifier("privacy.policy")
            }
            if let support = links.support {
                Link(destination: support) {
                    Label("Sound Move support", systemImage: "questionmark.circle").frame(minHeight: 44)
                }.accessibilityIdentifier("privacy.support")
            }
            if links.policy == nil || links.support == nil {
                Text("This build has limited public links. See where your information goes below.")
                    .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                    .accessibilityIdentifier("privacy.local")
            }
        }
    }

    private func controls(_ settings: OnlineSettings) -> some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
            HomerEyebrow(title: "This device · All moves")
            if !app.onlineTools.configured {
                HomerSectionHeading(
                    title: settings.paused ? "Online tools paused" : "Online tools unavailable",
                    detail: "This build has no connection to Homer’s online service. You can still read a PDF, check written terms and plan your move on this device."
                )
                if !settings.documents.isEmpty {
                    Text("A later build with the service connected could retry an allowed PDF. You can turn off permission for a file below or pause all online tools.")
                        .font(.subheadline)
                }
            } else {
                HomerSectionHeading(
                    title: settings.paused ? "Online tools paused" : "Homer’s online tools",
                    detail: settings.paused
                        ? "New AI requests and federal registration lookups through Homer are off. Local planning, paperwork and move-day records still work."
                        : "You choose when to request suggestions or check a mover. A PDF you allow may retry when you open Sound Move."
                )
            }
            if settings.paused {
                if app.onlineTools.canResume {
                    Button("Resume online tools") { resume = settings }
                        .buttonStyle(.bordered).frame(minHeight: 44)
                        .accessibilityIdentifier("privacy.resume")
                }
            } else {
                Text(
                    "Pausing also turns off future analysis for every allowed PDF. Your files and saved work stay in place."
                )
                .font(.subheadline)
                Button("Pause online tools") { update(true, from: settings) }
                    .buttonStyle(HomerPrimaryButtonStyle())
                    .accessibilityIdentifier("privacy.pause")
            }
            Text(
                "A request already sent can’t be recalled. iCloud, Apple Maps, external links and other devices are separate."
            )
            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }
        .padding(HomerTheme.Space.inset)
        .background(HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: HomerTheme.cornerRadius))
    }

    @ViewBuilder
    private func documentList(_ settings: OnlineSettings) -> some View {
        if !settings.documents.isEmpty
            && (app.householdLookupStatus != .idle || app.household?.id != settings.householdID)
        {
            Text("Review individual files once this household opens. You can still pause all online tools now.")
        } else {
            VStack(alignment: .leading, spacing: 12) {
                HomerSectionHeading(
                    title: "Allowed PDFs · \(settings.documents.count)",
                    detail: settings.documents.isEmpty
                        ? "No document can retry online. Reading saved files on this device is still available."
                        : "Turn off future requests for one file without removing its original, terms or review history."
                )
                ForEach(settings.documents) { file in
                    Divider()
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(file.origin ?? "Origin") → \(file.destination ?? "Destination")")
                            .font(.headline)
                        Text(
                            "Added \(file.receivedAt.formatted(date: .abbreviated, time: .shortened)) · \(file.pageCount) pages"
                        )
                        .font(.subheadline)
                        Text("Move \(file.moveID.uuidString.prefix(8)) · PDF \(file.id.uuidString.prefix(8))")
                            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                        Button("View original PDF") { preview = file }
                            .accessibilityHint("Open the local copy for \(file.destination ?? "this move")")
                            .frame(minHeight: 44)
                        Button("Turn off for this PDF") { revoke(file) }
                            .buttonStyle(.bordered).frame(minHeight: 44)
                            .accessibilityIdentifier("privacy.revoke")
                    }.accessibilityElement(children: .contain)
                }
            }
        }
    }

    private var otherServices: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
            Divider()
            HomerSectionHeading(title: "Where your information goes")
            ScannerCheckButton()
            DisclosureGroup("Counting in a photo") {
                Text("In Quick picks, take a counting photo or choose one. Tap each piece or use Add one. Photos may download the picture from iCloud. Homer keeps no picture or marks. Only the counts you choose return to Quick picks. Saved items follow your household’s sync settings.")
                    .explanation()
            }
            DisclosureGroup("Keeping a room photo") {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Review the smaller copy before saving. It can show faces, keys and papers. Keep private details out of view.")
                    Text("A saved photo can sync with your household. Saving it does not start online recognition. Older photos with no move listed can appear in another move from the same room.")
                }.explanation()
            }
            DisclosureGroup("Printed inventories") {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Apple Vision reads the page on this device. Homer keeps no copy of this photo or full transcript. Photos may download your original from iCloud.")
                    Text("You choose each line for the list editor. Once saved, those belongings follow the household’s sync settings.")
                }.explanation()
            }
            DisclosureGroup("Room scans and saved measurements") {
                VStack(alignment: .leading, spacing: 12) {
                    Text("RoomPlan uses a supported device’s camera and LiDAR. You choose the pieces and whether to include the room layout. This scan keeps no photos or 3D model.")
                    Text("Saving creates an encrypted measurement file that can sync and a review on this device. You confirm inventory items separately.")
                    Text("Online recognition can include saved measurements only when you choose. Check the original scan first. It may still include things you removed from the list.")
                }.explanation()
            }
            DisclosureGroup("Online analysis and mover checks") {
                VStack(alignment: .leading, spacing: 12) {
                    Text(
                        "Homer checks the app’s credentials. Live AI requests go through Homer’s service to \(OnlineDisclosure.provider), a third-party AI provider. Depending on the tool, a request can include document text, selected booking lines, room photos, measurements, camera frames, answers or details about belongings and packing."
                    )
                    Text(
                        "Keep people, codes, keys and private papers out of photos. Text filters can miss personal details and access codes. Keep sensitive files out of online review."
                    )
                    Text(
                        "A federal check uses a public USDOT or MC number. Homer can also check a number from an approved interstate quote. Service logs and provider retention are separate from your household."
                    )
                }.explanation()
            }
            DisclosureGroup("This device and iCloud") {
                VStack(alignment: .leading, spacing: 12) {
                    SyncStatusBadge(status: app.syncStatus, blockedFiles: app.uploadProblems.count)
                    if let owner = app.localOnlyHouseholdID {
                        LocalOnlyHouseholdNoticeView(household: owner)
                    }
                    if !app.uploadProblems.isEmpty {
                        Text("Open Check files for offline use in the affected move. A missing file or a locked device can hold up an upload.")
                    }
                    Text(
                        "Homer saves locally. A linked household can sync move records, photos and PDFs through your private iCloud account. If sync is off, this device may hold your only copy. Keep originals separately."
                    )
                    Text(
                        "Homer encrypts photos, room scans and PDFs before upload. Your iCloud protection settings matter because the file key and records also sync. Apple’s Advanced Data Protection adds end-to-end protection for encrypted CloudKit fields and assets."
                    )
                    Link(
                        "Apple’s iCloud security overview",
                        destination: URL(string: "https://support.apple.com/en-us/102651")!
                    )
                    .frame(minHeight: 44)
                }.explanation()
            }
            DisclosureGroup("Maps, reminders and sharing") {
                Text(
                    "Apple Maps receives places you submit for search or driving estimates. Optional reminders are scheduled on this device. Opening a link, Mail or the share sheet uses other services. Check the recipient and content before you share."
                )
                .explanation()
            }
            DisclosureGroup("Erasing a move") {
                Text(
                    "Open Your moves, select the move, then return to Your moves to review erasure. Synced copies update when sync succeeds. A file in another app, a printed guide or a copy already sent remains separate."
                )
                .explanation()
            }
        }
    }

    private func update(_ paused: Bool, from settings: OnlineSettings) {
        do {
            try app.updatePause(paused, from: settings)
            problem = nil
            notice =
                paused ? "Paused. All PDF permissions are off." : "Online tools available. No PDF permissions restored."
        } catch {
            problem = "Couldn’t confirm the change. Check the current setting before you continue."
        }
    }

    private func revoke(_ file: AllowedDocument) {
        do {
            try app.allowDocumentNetwork(false, for: file.id)
            problem = nil
            notice = "Online review is off for PDF \(file.id.uuidString.prefix(8))."
        } catch {
            problem = "Couldn’t confirm the change for this PDF. Check the list again."
        }
    }
}

extension View {
    fileprivate func explanation() -> some View {
        font(.subheadline).foregroundStyle(HomerTheme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 10)
    }
}
