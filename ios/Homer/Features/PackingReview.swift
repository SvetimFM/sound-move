import HomerDomain
import SwiftUI

/// Reusable in a private move or before setup. No persistence, matching
/// notes, telemetry, camera inputs, share action or address-dependent URL.
struct PackingReviewButton: View {
    var attention: PackingAttention?
    var reasons: [PackingReason] = []
    var spanish = false
    @State private var showing = false
    @AccessibilityFocusState private var entry: Bool

    var body: some View {
        Button {
            showing = true
        } label: {
            Label {
                Text(verbatim: PackingWords(spanish: spanish)[.early])
            } icon: {
                Image(systemName: "list.clipboard")
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
        }
        .accessibilityIdentifier("packing.check")
        .accessibilityFocused($entry)
        .openCover(isPresented: $showing, onDismiss: { entry = true }) {
            PackingReview(attention: attention, reasons: reasons, spanish: spanish)
        }
    }
}

/// Keep the first useful action outside any disclosure, including when an
/// unconfirmed camera suggestion is the source of the reminder.
struct PackingReminders: View {
    var attention: PackingAttention?
    var reasons: [PackingReason] = []
    var detail = false

    var body: some View {
        let words = PackingWords()
        let matches = PackingReason.ordered((attention?.lines.flatMap(\.reasons) ?? []) + reasons)
        VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
            if !matches.isEmpty {
                Label(words[.title], systemImage: "exclamationmark.triangle")
                    .font(.headline).foregroundStyle(HomerTheme.warning)
                    .accessibilityAddTraits(.isHeader)
                if matches.contains(.urgent) {
                    Text(verbatim: words.advice(.urgent)).font(.headline)
                        .accessibilityIdentifier("packing.urgent")
                }
                if detail {
                    ForEach(matches.filter { $0 != .urgent }, id: \.self) { reason in
                        Text(verbatim: words.title(reason)).font(.headline).accessibilityAddTraits(.isHeader)
                        Text(verbatim: words.advice(reason))
                    }
                } else if let attention {
                    Text(verbatim: "\(words[.count]) · \(attention.lines.count)")
                        .font(.headline).accessibilityIdentifier("packing.matches")
                    Text(
                        "Review these items and existing boxes separately. They stay on your inventory. Automatic box plans skip these items."
                    )
                    .font(.subheadline)
                }
            }
            if matches.isEmpty || detail { Text(verbatim: words[.general]).font(.subheadline) }
            PackingReviewButton(attention: attention, reasons: reasons)
        }.fixedSize(horizontal: false, vertical: true)
    }
}

struct PackingReview: View {
    let attention: PackingAttention?
    let matches: [PackingReason]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var spanish: Bool
    @State private var showingNames = false
    @AccessibilityFocusState private var heading: Bool

    init(attention: PackingAttention?, reasons: [PackingReason], spanish: Bool) {
        self.attention = attention
        matches = PackingReason.ordered((attention?.lines.flatMap(\.reasons) ?? []) + reasons)
        _spanish = State(initialValue: spanish)
    }

    private var words: PackingWords { PackingWords(spanish: spanish) }
    private func title(_ phrase: String) -> some View {
        Text(verbatim: phrase).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
    }
    private func note(_ key: PackingWords.Key) -> some View {
        Text(verbatim: words[key]).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
    }
    private func advice(_ reason: PackingReason) -> some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            Label(words.title(reason), systemImage: "exclamationmark.triangle")
                .font(.headline).accessibilityAddTraits(.isHeader)
                .foregroundStyle(reason == .urgent ? HomerTheme.danger : HomerTheme.ink)
                .accessibilityIdentifier("packing.reason." + reason.rawValue)
            Text(verbatim: words.advice(reason))
        }.homerSurface()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                    Text(verbatim: words[.title]).font(HomerTheme.display)
                        .accessibilityAddTraits(.isHeader).accessibilityFocused($heading)
                    if matches.contains(.urgent) { advice(.urgent) }
                    Button {
                        spanish.toggle()
                    } label: {
                        Text(verbatim: words[.change]).frame(minHeight: 44)
                            .environment(\.locale, Locale(identifier: spanish ? "en_US" : "es_US"))
                    }
                    .accessibilityIdentifier("packing.language")
                    if let attention { privateList(attention) }
                    Text(verbatim: words[.general])
                    note(.limitations)
                    ForEach(matches.filter { $0 != .urgent }, id: \.self) { reason in advice(reason) }
                    VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
                        title(words[.call])
                        Text(verbatim: words[.ask]).textSelection(.enabled)
                    }.homerSurface()
                    categories
                    title(words[.contacts])
                    Text(verbatim: words[.onlyLocal])
                    CleanoutButton(spanish: spanish)
                    note(.openInfo)
                    ForEach(sources, id: \.self) { source in
                        if let url = PackingWords.links[source].flatMap({ URL(string: $0) }) {
                            Link(destination: url) {
                                Label(words[source], systemImage: "arrow.up.right.square")
                                    .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
                            }
                        }
                    }
                }
                .homerContent()
                .multilineTextAlignment(.leading)
            }
            .homerScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(words[.close]) { dismiss() }.accessibilityIdentifier("packing.close")
                }
            }
        }
        .environment(\.locale, Locale(identifier: spanish ? "es_MX" : "en_US"))
        .onChange(of: phase) { _, current in
            if current != .active { showingNames = false }
        }
    }

    private var sources: [PackingWords.Key] {
        var seen = Set<PackingWords.Key>()
        let ordered = matches.flatMap(\.sources) + [.state, .federal] + PackingWords.Key.allCases
        return ordered.filter { PackingWords.links[$0] != nil && seen.insert($0).inserted }
    }

    @ViewBuilder private func privateList(_ attention: PackingAttention) -> some View {
        if attention.lines.isEmpty {
            title(words[.noMatches])
        } else {
            title("\(words[.count]) · \(attention.lines.count)")
            note(.why)
            Text(
                verbatim: spanish
                    ? "Se revisan nombres, notas de desmontaje, artículos marcados como valiosos y rótulos de cajas en este dispositivo. Si hay un error, revisa el artículo en la habitación o el contenido de la caja."
                    : "This device checks names, disassembly notes, items marked valuable and box labels. For a false match, check the item in Rooms or review the box contents."
            )
            .font(.subheadline)
            Button {
                showingNames.toggle()
            } label: {
                let show = spanish ? "Ver nombres privados y cajas" : "Show private names and boxes"
                let hide = spanish ? "Ocultar nombres y cajas" : "Hide names and boxes"
                Label(showingNames ? hide : show, systemImage: showingNames ? "eye.slash" : "eye")
                    .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
            }
            .accessibilityIdentifier("packing.names")
            if showingNames && phase == .active {
                ForEach(attention.lines) { line in
                    VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
                        Text(verbatim: subject(line)).font(.headline).privacySensitive()
                        Text(verbatim: line.reasons.map { words.title($0) }.joined(separator: " · "))
                            .font(.subheadline)
                    }.accessibilityElement(children: .combine)
                }
            }
        }
    }
    private func subject(_ line: PackingAttention.Line) -> String {
        switch line.id {
        case .item: "\(words[.item]) · \(line.title)"
        case .box: "\(words[.box]) \(line.title)"
        }
    }
    @ViewBuilder private var categories: some View {
        let others = PackingReason.allCases.filter { !matches.contains($0) }
        if !others.isEmpty {
            title(matches.isEmpty ? words[.choose] : words[.categories])
            ForEach(others, id: \.self) { reason in
                DisclosureGroup {
                    Text(verbatim: words.advice(reason)).padding(.vertical, 6)
                } label: {
                    Text(verbatim: words.title(reason)).font(.headline)
                        .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
                }.accessibilityIdentifier("packing.category." + reason.rawValue)
                Divider()
            }
        }
    }
}
