import HomerDomain
import SwiftUI

struct LossFinalReview: View {
    let desk: LossPresentation
    let review: LossReview
    private var w: LossWords { desk.words }
    private var busy: Bool { desk.request != nil }
    private var allowed: Bool { !busy && desk.flow.consent?.ready == true && desk.open }
    var body: some View {
        Text(verbatim: review.text).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .homerSurface().accessibilityIdentifier("claim.letter")
        if review.attachmentCount > 0 {
            DetailPair(name: w[.attachments], value: String(review.attachmentCount))
            Text(verbatim: w[.forPacket])
        } else {
            Text(verbatim: w[.actual])
        }
        if !review.differentCarriers.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Label(w[.carrierDiff], systemImage: "exclamationmark.triangle")
                    .font(.headline).foregroundStyle(HomerTheme.warning).accessibilityAddTraits(.isHeader)
                DetailPair(name: w[.carrierOnLetter], value: review.recipient)
                ForEach(review.differentCarriers, id: \.self) { name in DetailPair(name: w[.carrierNote], value: name) }
                Text(verbatim: w[.carrierWhy])
                confirmation(.carrierCheck)
            }.homerSurface()
        }
        confirmation(.intent)
        confirmation(.privateCopy)
        Text(verbatim: w[.privacyPaper]).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        Button {
            desk.prepare()
        } label: {
            Label(w[.makePacket], systemImage: "doc.richtext")
        }.buttonStyle(HomerPrimaryButtonStyle()).disabled(!allowed)
            .accessibilityIdentifier("claim.prepare")
        if busy { ProgressView(w[.viewing]) }
        Button {
            desk.shareText()
        } label: {
            Label(w[.textOnly], systemImage: "square.and.arrow.up").frame(minHeight: 44)
        }.disabled(!allowed).accessibilityIdentifier("claim.share.text")
        Divider()
        Text(verbatim: w[.next]).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
        Text(verbatim: w[.send])
        if let service = desk.flow.letter.service {
            ForEach(service.before, id: \.self) { key in Text(verbatim: w[key]) }
            Text(verbatim: w[.later]).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
            Text(verbatim: w[.laterHelp])
            ForEach(service.after, id: \.self) { key in Text(verbatim: w[key]) }
            LossSources(words: w, service: service)
        }
        Text(verbatim: w[.noFiling]).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
    }
    private func confirmation(_ key: LossWords.Key) -> some View {
        Toggle(isOn: desk.check(key)) {
            Text(verbatim: w[key]).fixedSize(horizontal: false, vertical: true)
        }.frame(minHeight: 44).disabled(busy)
            .accessibilityIdentifier("claim." + key.rawValue)
    }
}

/// Only this exact, second-reviewed set of PDF bytes can reach the share
/// sheet. No file URL is reused and no background job writes to the move.
struct LossPacketSheet: View {
    let desk: LossPresentation
    let packet: LossPresentation.Packet
    @Environment(\.dismiss) private var dismiss
    @State private var checked = false
    @State private var requested: UUID?
    @State private var share: HelperShare?
    @State private var problem: LossProblem?
    @AccessibilityFocusState private var notice: Bool
    private var w: LossWords { desk.words }
    private var active: Bool { desk.open && desk.packet?.id == packet.id && desk.flow.step == .preview }
    private var blocked: Bool { problem != nil || requested != nil || share != nil }
    var body: some View {
        let job = requested
        NavigationStack {
            Group {
                if active {
                    LossReadingArea {
                        InMemoryPDF(data: packet.data, page: 1).id(packet.id)
                    } controls: {
                        if let problem {
                            Text(verbatim: problem.message(w)).foregroundStyle(HomerTheme.danger)
                                .accessibilityFocused($notice).accessibilityIdentifier("claim.packet.problem")
                        } else {
                            Toggle(isOn: $checked) {
                                Text(verbatim: w[.readEvery]).fixedSize(horizontal: false, vertical: true)
                            }.frame(minHeight: 44).disabled(blocked)
                                .accessibilityIdentifier("claim.checked.pdf")
                            Text(verbatim: w[.privacyPaper]).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                            if job != nil { ProgressView(w[.viewing]) }
                            Button {
                                requested = UUID()
                            } label: {
                                Label(w[.shareFile], systemImage: "square.and.arrow.up")
                            }.buttonStyle(HomerPrimaryButtonStyle()).disabled(!checked || blocked)
                                .accessibilityIdentifier("claim.share.pdf")
                        }
                        Button(w[.goBack], action: back).frame(minHeight: 44)
                    }
                } else {
                    Text(verbatim: w[.missingStore])
                }
            }.homerScreen()
                .navigationTitle(w[.packet]).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(w[.back], action: back).accessibilityIdentifier("claim.packet.back")
                    }
                }
        }.privacySensitive()
            .environment(\.locale, desk.language)
            .task(id: desk.owner) { await desk.observe() }
            .task(id: job) { if let job { await checkAndShare(job) } }
            .openSheet(item: $share, onDismiss: { checked = false }) { item in
                if active { HelperActivity(share: item) { share = nil } }
            }
    }
    private func back() {
        requested = nil
        share = nil
        checked = false
        dismiss()
    }
    private func checkAndShare(_ id: UUID) async {
        guard checked, active, requested == id else { return }
        defer { if requested == id { requested = nil } }
        do {
            try await desk.recheck(packet)
            guard !Task.isCancelled, checked, active, requested == id else { return }
            let name = w.spanish ? "Reclamo de mudanza.pdf" : "Moving claim.pdf"
            share = HelperShare(payload: .pdf(packet.data, name: name))
        } catch {
            if !Task.isCancelled, active, requested == id {
                checked = false
                problem = LossPresentation.failure(error)
                notice = true
            }
        }
    }
}
