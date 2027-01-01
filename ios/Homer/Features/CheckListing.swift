import HomerDomain
import SwiftUI

/// Only a deliberate system paste starts this proposal. Neither the
/// household nor the separate, private checker owns the selection.
struct CheckListing: View {
    let work: MoveWorkspace
    @Binding var draft: CompanyCheckDraft
    private let words = MoverWords(spanish: false)
    @State private var expanded = false
    @State private var ticket = UUID()
    @State private var filled: Int?
    private var notice: String? {
        guard let filled else { return nil }
        return filled > 0
            ? draft.filledNotice(filled) : "Copy set aside. Enter details by hand or paste another record."
    }
    @AccessibilityFocusState private var copied: Bool
    @AccessibilityFocusState private var finished: Bool

    private var washington: Bool { draft.route == .washington }
    var body: some View {
        if ListedFields.supported(draft.route) {
            VStack(alignment: .leading, spacing: 12) {
                if let selection = draft.listing, let review = draft.listedReview {
                    preview(selection, review)
                } else {
                    control
                    if let notice {
                        Text(verbatim: notice)
                            .font(.footnote)
                            .accessibilityFocused($finished)
                            .accessibilityIdentifier("check.directory.status")
                            .onAppear { finished = true }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onDisappear { ticket = UUID() }
        }
    }

    private var disclosure: Binding<Bool> {
        Binding(
            get: { expanded },
            set: { show in
                ticket = UUID()
                expanded = show
                if show { filled = nil }
            })
    }

    private var control: some View {
        let revision = ticket
        let session = draft.sessionID
        return DisclosureGroup(isExpanded: disclosure) {
            VStack(alignment: .leading, spacing: 10) {
                Text(verbatim: words[washington ? .selectWA : .selectUS])
                Text(
                    "Use the English listing you found yourself. Review it before filling anything. Saving the check keeps the public name, registration and your answers. The original copy and phone digits stay out of the check."
                )
                .font(.footnote)
                PasteButton(payloadType: String.self) { parts in
                    guard expanded, revision == ticket, session == draft.sessionID,
                        draft.isCurrent(on: work.board), draft.listing == nil
                    else { return }
                    ticket = UUID()
                    if draft.pasteListing(parts.count == 1 ? parts[0] : "") {
                        expanded = false
                    }
                }
                .disabled(!draft.isCurrent(on: work.board))
                .tint(HomerTheme.accent)
                .frame(minHeight: 44)
                .accessibilityLabel(Text(verbatim: words[.target]))
                .accessibilityIdentifier("check.directory.paste")
            }.frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text(verbatim: words[washington ? .pasteWA : .pasteUS])
                .multilineTextAlignment(.leading).frame(minHeight: 44)
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("check.directory")
    }

    private func detail(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: label).font(.caption).foregroundStyle(.secondary)
            Text(verbatim: value).font(.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
        }.accessibilityElement(children: .combine)
    }

    private func warning(_ text: String) -> some View {
        Label {
            Text(verbatim: text)
        } icon: {
            Image(systemName: "exclamationmark.triangle")
        }
        .foregroundStyle(HomerTheme.warning)
    }

    @ViewBuilder private func preview(_ selection: ListedFields, _ review: ListedFields.Assessment) -> some View {
        let title = if selection.multiple != nil {
            words[.several]
        } else {
            selection.record == nil ? "Check the original page" : words[.preview]
        }
        Text(verbatim: title).font(.headline)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($copied).onAppear { copied = true }
            .accessibilityIdentifier("check.directory.preview")
        if let permits = selection.multiple {
            PermitRowsView(review: permits, paper: draft.writtenNumber, words: words)
        } else if let stop = review.stop {
            warning(stop.explanation)
        }
        if let item = selection.record, let number = selection.number {
            if let permit = item.permit {
                Text(
                    verbatim: [
                        words[item.kind], words[permit.status], words[permit.temporary ? .temporary : .permanent],
                    ].joined(separator: " · "))
                if permit.temporary, review.stop != nil {
                    warning(ListedFields.Note.temporary.explanation)
                }
            } else {
                Text(verbatim: words[item.kind])
            }
            if let stamp = item.stamp {
                if stamp.kind == .impossible, review.stop != .date {
                    warning(words[.dataInvalid])
                } else {
                    ListingDateNote(stamp: stamp, words: words)
                }
            }
            detail("Legal name", item.name)
            detail(washington ? "Permit" : "USDOT", number)
            if let phone = item.phone {
                detail("Office", phone)
                if draft.officialPhone.trimmingCharacters(in: .whitespaces).isEmpty,
                    review.stop == nil || review.stop == .compare || review.stop == .filled
                {
                    Toggle("Use the listed phone for comparison", isOn: $draft.includeListedPhone)
                        .accessibilityIdentifier("check.directory.phone")
                }
            }
        }
        ForEach(review.notes, id: \.rawValue) { item in warning(item.explanation) }
        if review.stop == nil, review.count > 0 {
            Text(
                "Check the live page before filling in \(review.fields). A copy can be out of date. Typed entries stay as you wrote them."
            ).font(.footnote)
            Button(review.count == 1 ? "Fill 1 blank" : "Fill \(review.count) blanks") {
                guard draft.isCurrent(on: work.board), let count = draft.fillListing(id: selection.id) else { return }
                filled = count
            }
            .buttonStyle(.bordered)
            .disabled(!draft.isCurrent(on: work.board))
            .frame(minHeight: 44)
            .accessibilityIdentifier("check.directory.fill")
        }
        Button("Set copy aside") {
            guard draft.discardListing(id: selection.id) else { return }
            filled = 0
        }.buttonStyle(.borderless)
            .frame(minHeight: 44)
            .accessibilityIdentifier("check.directory.remove")
    }
}
