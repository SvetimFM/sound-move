import HomerData
import HomerDomain
import SwiftUI

struct LossEvidencePicker: View {
    let desk: LossPresentation
    let work: MoveWorkspace
    private var w: LossWords { desk.words }
    private var pick: LossSelection { desk.flow.letter.evidence }

    var body: some View {
        let choices = desk.flow.letter.choices
        Text(verbatim: w[.proofHelp])
        Text(verbatim: w[.proofLimits]).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        DetailPair(name: w[.attachments], value: String(pick.count))
            .monospacedDigit().accessibilityIdentifier("claim.attachment.count")
        if pick.count > 0 {
            Button(w[.clearProof], role: .destructive) { desk.transition { $0.clearEvidence() } }
                .frame(minHeight: 44)
        }
        if choices.isEmpty { Text(verbatim: w[.noEvidence]) }
        if !choices.photos.isEmpty {
            Text(verbatim: w[.photoChoices]).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
            LazyVStack(alignment: .leading, spacing: 18) {
                ForEach(choices.photos) { proof in
                    LossPhotoChoice(desk: desk, work: work, proof: proof)
                    Divider()
                }
            }
        }
        if !choices.papers.isEmpty {
            Text(verbatim: w[.papers]).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
            LazyVStack(alignment: .leading, spacing: 18) {
                ForEach(Array(choices.papers.enumerated()), id: \.element.id) { index, paper in
                    document(paper, index: index + 1, linked: choices.linked.contains(paper.id))
                    Divider()
                }
            }
        }
    }
    private func document(_ paper: ClaimPaper, index: Int, linked: Bool) -> some View {
        let selected = pick.pages.filter { $0.paper == paper }.sorted { $0.number < $1.number }
        let title = paper.heading(spanish: w.spanish) + " · \(index)"
        return VStack(alignment: .leading, spacing: 8) {
            if linked { Label(w[.sourceDocument], systemImage: "link").font(.subheadline) }
            Text(verbatim: title).font(.headline)
            Text(paper.receivedAt, format: .dateTime.year().month().day().hour().minute())
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            Button(w[.replacePaper] + " · \(paper.pageCount)") { desk.paper = paper }
                .accessibilityLabel(
                    Text(verbatim: [w[.replacePaper], title, String(paper.pageCount)].joined(separator: " · "))
                )
                .buttonStyle(.bordered).frame(minHeight: 44)
                .accessibilityIdentifier("claim.pages")
            if !selected.isEmpty {
                Text(verbatim: w[.selectedProof]).font(.subheadline)
                ForEach(selected, id: \.number) { page in
                    let caption = w[.remove] + " · " + w[.pageName] + " \(page.number)"
                    Button(role: .destructive) {
                        var next = pick
                        next.pages.remove(page)
                        do { try desk.selection(next) } catch { desk.show(LossPresentation.failure(error)) }
                    } label: {
                        Label(caption, systemImage: "minus.circle")
                            .multilineTextAlignment(.leading).frame(minHeight: 44)
                    }.accessibilityHint(title)
                }
            }
        }
    }
}

/// Bind the pixels to the reviewed capture, including its fingerprint.
/// Removing a choice never depends on restoring the missing photo.
private struct LossPhotoChoice: View {
    let desk: LossPresentation
    let work: MoveWorkspace
    let proof: ProofPhoto
    @State private var preview: InspectionPhoto?
    @State private var loaded: Request?
    private struct Request: Hashable {
        let photo: ProofPhoto
        let pass: Int
        let revision: UUID
    }
    private var w: LossWords { desk.words }
    private var request: Request {
        Request(photo: proof, pass: work.app.syncPassCount, revision: work.app.fileRevision)
    }
    private var active: Bool {
        desk.open && desk.owner == proof.capture.householdId && desk.flow.step == .evidence
            && desk.flow.letter.choices.photos.contains(proof)
    }
    private var selection: Binding<Bool> {
        Binding(
            get: { desk.flow.letter.evidence.photos.contains(proof.id) },
            set: { on in
                var next = desk.flow.letter.evidence
                if on {
                    guard active, loaded == request, preview != nil else { return }
                    next.photos.insert(proof.id)
                } else {
                    next.photos.remove(proof.id)
                }
                do { try desk.selection(next) } catch { desk.show(LossPresentation.failure(error)) }
            })
    }
    var body: some View {
        let now = request
        let pick = desk.flow.letter.evidence
        let selected = pick.photos.contains(proof.id)
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: proof.caption).font(.headline)
            Text(proof.capture.takenAt, format: .dateTime.year().month().day().hour().minute())
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            if loaded != now {
                ProgressView(w[.viewing])
            } else if active, let preview {
                Image(preview.image, scale: 1, label: Text(verbatim: proof.caption))
                    .resizable().scaledToFit().frame(maxHeight: 300)
            } else {
                Text(verbatim: w[.proofFailure]).foregroundStyle(HomerTheme.warning)
            }
            Toggle(w[.selectPhoto], isOn: selection)
                .accessibilityLabel(Text(verbatim: w[.selectPhoto] + " · " + proof.caption))
                .frame(minHeight: 44)
                .disabled(!selected && (!pick.canAddPhoto() || loaded != now || preview == nil))
                .accessibilityIdentifier("claim.include.photo")
        }
        .task(id: now) {
            loaded = nil
            preview = nil
            guard active, (try? work.app.store.household()?.id) == proof.capture.householdId else { return }
            let sample = try? await work.app.captureBlobStore.previewForReview(proof.capture)
            guard !Task.isCancelled, now == request, active,
                (try? work.app.store.household()?.id) == proof.capture.householdId
            else { return }
            preview = sample
            loaded = now
        }
    }
}
