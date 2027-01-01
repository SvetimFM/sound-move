import HomerDomain
import SwiftUI

/// An independent route into a temporary check, including during household
/// discovery. The presenter only receives the requested display language.
struct QuickMoverStart: Identifiable {
    let id = UUID()
    let spanish: Bool
}

struct QuickMoverButtons: View {
    var present: ((QuickMoverStart) -> Void)?
    @State private var launch: QuickMoverStart?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 20))
        layout {
            Button {
                show(false)
            } label: {
                Label("Check a mover", systemImage: "person.text.rectangle")
                    .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
            }
            .accessibilityIdentifier("identity.open")
            Button {
                show(true)
            } label: {
                Text(verbatim: "En español").fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
            }
            .accessibilityLabel(Text(verbatim: "Verificar una empresa de mudanzas en español"))
            .environment(\.locale, Locale(identifier: "es_US"))
            .accessibilityIdentifier("identity.spanish")
        }
        .multilineTextAlignment(.leading)
        .openCover(item: $launch) { MoverCheckDoor(spanish: $0.spanish) }
    }

    private func show(_ spanish: Bool) {
        let item = QuickMoverStart(spanish: spanish)
        if let present { present(item) } else { launch = item }
    }
}

/// The first thing on the first screen: who are you about to pay? Same
/// identifiers as the smaller buttons, because it is the same way in.
struct MoverCheckCard: View {
    @State private var launch: QuickMoverStart?

    var body: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
            VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
                HomerEyebrow(title: "Before you pay")
                HomerSectionHeading(
                    title: "Is this mover who they say?",
                    detail: "Give Homer their estimate or message. See their federal record, what to ask, and the number to call.")
            }
            Button {
                launch = .init(spanish: false)
            } label: {
                Label("Check a mover", systemImage: "doc.text.magnifyingglass")
            }
            .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("identity.open")
            Button {
                launch = .init(spanish: true)
            } label: {
                Text(verbatim: "Revisar una empresa en español").frame(maxWidth: .infinity, minHeight: 44)
            }
            .environment(\.locale, Locale(identifier: "es_US")).accessibilityIdentifier("identity.spanish")
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(HomerTheme.Space.inset)
        .padding(.bottom, -HomerTheme.Space.small)
        .background(HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: HomerTheme.cornerRadius))
        .openCover(item: $launch) { MoverCheckDoor(spanish: $0.spanish) }
    }
}

/// Local value semantics only. No AppEnvironment, URL construction, callbacks
/// carrying fields, sharing, registration lookup or move storage.
struct QuickMoverView: View {
    typealias Key = MoverWords.Phrase
    typealias Detail = MoverWords.Detail
    @Environment(\.dismiss) private var dismiss
    @State private var spanish: Bool
    @State private var draft = QuickMoverCheck()
    @State private var step = 0
    @FocusState private var writing: Detail?
    @AccessibilityFocusState private var reading: Bool
    @AccessibilityFocusState private var reviewCopy: Bool
    @State private var showPaste = false
    @State private var pasteRevision = UUID()

    init(spanish: Bool) {
        _spanish = State(initialValue: spanish)
    }

    private var words: MoverWords { .init(spanish: spanish) }
    private var heading: Key { [Key.agency, .compare, .call, .follow][step] }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                    Text(verbatim: words[heading]).font(HomerTheme.display)
                        .accessibilityAddTraits(.isHeader).accessibilityFocused($reading)
                    switch step {
                    case 0: agency
                    case 1: compare
                    case 2: call
                    default: follow
                    }
                    Button {
                        if step == 3 { close() } else { go(step + 1) }
                    } label: {
                        Text(verbatim: words[step == 3 ? .close : step == 2 ? .review : .next])
                    }
                    .buttonStyle(HomerPrimaryButtonStyle())
                    .accessibilityIdentifier("identity.next")
                    if step == 3 {
                        Button {
                            draft = QuickMoverCheck()
                            go(0)
                        } label: {
                            Text(verbatim: words[.another]).frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("identity.restart")
                    }
                }.homerContent()
            }
            .id(step)
            .onAppear { reading = true }
            .scrollDismissesKeyboard(.interactively)
            .homerScreen()
            .navigationTitle("\(step + 1) / 4")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        close()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel(Text(verbatim: words[.close])).accessibilityIdentifier("identity.close")
                }
                if step > 0 {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            go(step - 1)
                        } label: {
                            Image(systemName: "chevron.backward")
                        }
                        .accessibilityLabel(Text(verbatim: words[.back])).accessibilityIdentifier("identity.back")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        writing = nil
                        spanish.toggle()
                        reading = true
                    } label: {
                        Text(verbatim: spanish ? "English" : "Español")
                    }.accessibilityIdentifier("identity.language")
                }
            }
            // Not a keyboard toolbar: that one floats over the page, and the field
            // being typed in could end up behind it.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if writing != nil {
                    Button {
                        writing = nil
                    } label: {
                        Image(systemName: "keyboard.chevron.compact.down").font(.title3).frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel(Text(verbatim: spanish ? "Ocultar teclado" : "Hide keyboard"))
                    .frame(maxWidth: .infinity, alignment: .trailing).padding(.horizontal, HomerTheme.Space.inset)
                    .background(HomerTheme.canvas)
                }
            }
        }
        .environment(\.locale, Locale(identifier: spanish ? "es_US" : "en_US"))
        .onDisappear {
            pasteRevision = UUID()
            draft = QuickMoverCheck()
        }
    }

    private func close() {
        pasteRevision = UUID()
        writing = nil
        draft = QuickMoverCheck()
        dismiss()
    }
    private func go(_ index: Int) {
        pasteRevision = UUID()
        showPaste = false
        reviewCopy = false
        writing = nil
        reading = false
        step = index
    }

    @ViewBuilder private var agency: some View {
        Text(verbatim: words[.intro])
        note(.privacy)
        warningSigns
        question(.route)
        question(.role)
        note(.separate)
        sources(full: true)
    }

    private var warningSigns: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 14) {
                prompt(.officeFlag, .officeAsk)
                prompt(.priceFlag, .priceAsk)
                prompt(.advanceFlag, .advanceAsk)
                prompt(.insuranceFlag, .insuranceAsk)
            }
            .padding(.vertical, 8)
        } label: {
            Text(verbatim: words[.signs])
                .font(.headline).fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44, alignment: .leading)
        }
        .tint(HomerTheme.accent)
        .accessibilityIdentifier("identity.signs")
    }

    private func prompt(_ question: Key, _ action: Key) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: words[question]).font(.headline)
            Text(verbatim: words[action])
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private func question(_ key: MoverWords.Question) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: words[key.label]).font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(key.options, id: \.self) { option in
                let selected = draft[key] == option
                Button {
                    draft.answer(key, option)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selected ? HomerTheme.accent : HomerTheme.secondaryInk)
                            .accessibilityHidden(true)
                        Text(verbatim: words[option]).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }
                .multilineTextAlignment(.leading)
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("identity.\(key.rawValue).\(option.rawValue)")
            }
        }.homerSurface()
    }

    @ViewBuilder private var compare: some View {
        Text(verbatim: words[.optional])
        fields(offer: true)
        fields(offer: false)
        if draft[.route] == .wa {
            VStack(alignment: .leading, spacing: 10) {
                field(.row, label: .row, side: nil)
                note(.rowHint)
                if let row = draft.row {
                    rowPreview(row)
                } else if draft.report.tasks.contains(.invalidRow) {
                    Text(verbatim: words[.invalidRow]).foregroundStyle(HomerTheme.warning)
                }
            }.homerSurface()
        }
        sources(full: false)
    }

    private func fields(offer: Bool) -> some View {
        let side: Key = offer ? .offer : .registry
        return VStack(alignment: .leading, spacing: 14) {
            HomerSectionHeading(title: words[side])
            if !offer { pasteControl }
            field(offer ? .offerName : .registryName, label: .name, side: side)
            if let label = draft.numberLabel {
                field(offer ? .offerNumber : .registryNumber, label: label, side: side)
            }
            field(offer ? .offerPhone : .registryPhone, label: .phone, side: side)
        }.homerSurface()
    }

    @ViewBuilder private var pasteControl: some View {
        if let number = draft.numberLabel {
            let revision = pasteRevision
            DisclosureGroup(isExpanded: $showPaste) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(verbatim: words[number == .permit ? .selectWA : .selectUS])
                    note(.recordHint)
                    // A system paste control lets the resident request just the
                    // text representation. Nothing polls the general clipboard.
                    PasteButton(payloadType: String.self) { items in
                        guard revision == pasteRevision, step == 1, showPaste else { return }
                        writing = nil
                        pasteRevision = UUID()
                        draft.pasteListing(items.count == 1 ? items[0] : "")
                        showPaste = false
                        reviewCopy = true
                    }
                    .tint(HomerTheme.accent)
                    .frame(minHeight: 44)
                    .accessibilityLabel(Text(verbatim: words[.target]))
                    .accessibilityIdentifier("identity.paste")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } label: {
                Text(verbatim: words[number == .permit ? .pasteWA : .pasteUS])
                    .frame(minHeight: 44).multilineTextAlignment(.leading)
            }
            .accessibilityElement(children: .contain).accessibilityIdentifier("identity.listing")
            .onChange(of: showPaste) { _, _ in
                writing = nil
                pasteRevision = UUID()
            }
            if draft.pasted {
                VStack(alignment: .leading, spacing: 12) {
                    if let listing = draft.listing {
                        Text(verbatim: words[.preview]).font(.headline).accessibilityAddTraits(.isHeader)
                            .accessibilityFocused($reviewCopy)
                        listingNote(listing)
                        pastedField(.name, listing.name)
                        pastedField(number, listing.number)
                        if let phone = listing.phone { pastedField(.phone, phone) } else { note(.noOffice) }
                        ForEach(draft.previewIssues, id: \.self) { key in
                            Text(verbatim: words[key]).foregroundStyle(HomerTheme.warning)
                        }
                        if listing.stamp?.kind != .impossible {
                            Toggle(
                                isOn: Binding(
                                    get: { draft.usingListing },
                                    set: { value in
                                        pasteRevision = UUID()
                                        draft.useListing(value)
                                    })
                            ) {
                                Text(verbatim: words[.useListing]).fixedSize(horizontal: false, vertical: true)
                            }
                            .accessibilityIdentifier("identity.useListing")
                        }
                    } else if let rows = draft.multiple {
                        Text(verbatim: words[.several]).font(.headline).accessibilityAddTraits(.isHeader)
                            .accessibilityFocused($reviewCopy)
                        PermitRowsView(review: rows, paper: draft[.offerNumber], words: words)
                    } else {
                        Text(verbatim: words[.noListing]).foregroundStyle(HomerTheme.warning)
                            .accessibilityFocused($reviewCopy)
                    }
                    Button {
                        writing = nil
                        pasteRevision = UUID()
                        draft.removeListing()
                        reviewCopy = false
                    } label: {
                        Text(verbatim: words[.forgetListing]).frame(minHeight: 44)
                    }.accessibilityIdentifier("identity.removeListing")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func pastedField(_ key: Key, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            note(key)
            Text(verbatim: value).font(.headline)
        }.privacySensitive().accessibilityElement(children: .combine)
    }

    private func listingNote(_ item: QuickMoverCheck.Listing) -> some View {
        var contents = [words[item.kind]]
        if let permit = item.permit {
            contents.append(words[permit.status])
            contents.append(words[permit.temporary ? .temporary : .permanent])
        }
        return VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: contents.joined(separator: " · ")).font(.subheadline)
            if let stamp = item.stamp { ListingDateNote(stamp: stamp, words: words) }
        }
    }
    private func comparedName(_ key: Key) -> String {
        let field: Detail = key == .name ? .registryName : key == .phone ? .registryPhone : .registryNumber
        return draft.fromListing(field) == nil ? words[key] : words[key] + " · " + words[.pasted]
    }

    private func field(_ key: Detail, label: Key, side: Key?) -> some View {
        let title = words[label]
        let accessible = side.map { words[$0] + " · " + title } ?? title
        return VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: title).font(.subheadline).accessibilityHidden(true)
            TextField(
                "",
                text: Binding(
                    get: { draft[key] },
                    set: { value in
                        // Never turn a truncated paste into a plausible identifier.
                        let limited =
                            value.utf8.count > 4096
                            ? String(decoding: value.utf8.prefix(1024), as: UTF8.self) + "�" : value
                        pasteRevision = UUID()
                        draft.enter(key, limited)
                    }), axis: .vertical
            )
            .lineLimit(key == .row ? 2...6 : 1...3)
            .textFieldStyle(.roundedBorder).keyboard(label == .phone ? .phonePad : .default)
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            .writingToolsBehavior(.disabled).privacySensitive().focused($writing, equals: key)
            .frame(minHeight: 44)
            .accessibilityLabel(Text(verbatim: accessible)).accessibilityIdentifier("identity.\(key.rawValue)")
            if let value = draft.fromListing(key) {
                Text(verbatim: words[.pasted] + " · " + value)
                    .foregroundStyle(HomerTheme.accent).font(.subheadline.weight(.medium)).privacySensitive()
            }
        }
    }

    @ViewBuilder private var call: some View {
        comparison(final: false)
        Toggle(isOn: Binding(get: { draft.source }, set: { draft.confirmSource($0) })) {
            Text(verbatim: words[.source])
        }.accessibilityIdentifier("identity.source")
        question(.authority)
        question(.complaints)
        script
        question(.response)
        sources(full: false)
    }

    @ViewBuilder private var follow: some View {
        comparison(final: true)
        Text(verbatim: words[.reminder]).font(.headline)
        warningSigns
        script
        sources(full: false)
    }
    private var script: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: words[.safeCall]).font(.headline)
            Text(verbatim: words[.script]).font(.body)
        }.homerSurface()
    }

    @ViewBuilder private func comparison(final: Bool) -> some View {
        let report = draft.report
        if !report.alerts.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label(words[.pause], systemImage: "exclamationmark.triangle").font(.headline)
                    .accessibilityAddTraits(.isHeader)
                ForEach(report.alerts, id: \.self) { key in Text(verbatim: words[draft.displayAlert(key)]) }
            }.foregroundStyle(HomerTheme.warning).homerSurface()
        }
        if final && !report.tasks.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HomerSectionHeading(title: words[.questions])
                ForEach(report.tasks, id: \.self) { key in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: "circle").font(.caption).accessibilityHidden(true)
                        Text(verbatim: words[key])
                    }
                }
            }
        }
        if !final && draft.changed { note(.changed) }
        VStack(alignment: .leading, spacing: 12) {
            HomerSectionHeading(title: words[.pairHeading])
            ForEach(report.pairs) { pair in
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: comparedName(pair.id)).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                    Text(verbatim: words[pair.result]).font(.headline)
                }.accessibilityElement(children: .combine)
            }
            if let row = report.row { rowPreview(row) }
            if let listing = draft.listing {
                VStack(alignment: .leading, spacing: 4) {
                    note(.pasted)
                    listingNote(listing)
                }.accessibilityElement(children: .combine)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).homerSurface()
    }

    private func rowPreview(_ row: QuickMoverCheck.Row) -> some View {
        Text(
            verbatim: [words[.pasted], row.permit, words[row.status], words[row.temporary ? .temporary : .permanent]]
                .joined(separator: " · ")
        )
        .font(.subheadline).privacySensitive()
    }

    private func note(_ key: Key) -> some View {
        Text(verbatim: words[key]).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
    }

    private func sources(full: Bool) -> some View {
        let route = draft[.route]
        return VStack(alignment: .leading, spacing: 10) {
            if full { Text(verbatim: words[.independent]).font(.headline) }
            if route == .other || (route == .unknown && full) { note(.guidance) }
            if route == .wa || route == .unknown {
                if full { note(.useWA) }
                Text(verbatim: words[.phoneWA])
                link(.waList)
                link(.waHelp)
            }
            if route == .us || route == .unknown {
                if full { note(.useUS) }
                link(.federalList)
                link(.federalHelp)
                if full { link(.federalFlags) }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).homerSurface()
    }
    @ViewBuilder private func link(_ key: Key) -> some View {
        if let url = MoverWords.link(key) {
            Link(destination: url) {
                Label(words[key], systemImage: "arrow.up.right.square")
                    .frame(minHeight: 44).multilineTextAlignment(.leading)
            }.accessibilityHint(Text(verbatim: words[.external]))
        }
    }
}
