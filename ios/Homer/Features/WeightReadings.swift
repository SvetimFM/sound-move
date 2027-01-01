import HomerDomain
import SwiftUI

struct WeightReadings: View {
    let desk: WeightPresentation
    let focus: FocusState<WeightField?>.Binding
    @State private var remove = false
    @State private var paste: WeightTicket?
    @State private var token = UUID()
    private var w: WeightWords { desk.w }
    private var flow: WeightSession { desk.session }
    var body: some View {
        Text(verbatim: w[.twoWays])
        Text(verbatim: w[.format]).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        section(.first)
        if flow.second { section(.second) }
        Button(w[flow.second ? .dropSecond : .addSecond]) {
            if flow.second {
                remove = true
            } else {
                paste = nil
                desk.change(.againGross) { $0.reweigh(true) }
            }
        }.buttonStyle(.bordered).frame(minHeight: 44).accessibilityIdentifier("weight.toggleSecond")
            .alert(w[.forgetSecond], isPresented: $remove) {
                Button(w[.dropSecond], role: .destructive) {
                    paste = nil
                    desk.change(.offer) { $0.reweigh(false) }
                }
                Button(w[.cancel], role: .cancel) {}
            }
        VStack(alignment: .leading, spacing: 16) {
            header(.optional)
            Text(verbatim: w[.countOnly])
            if !flow.sources.isEmpty { Text(verbatim: w[.useHelp]) }
            if flow.noPounds {
                Text(verbatim: w[.noPounds]).font(.headline)
                Text(verbatim: w[.volume])
            }
            field(.offer)
            field(.bill)
        }
        DisclosureGroup(w[.seeSlip]) {
            VStack(alignment: .leading, spacing: 10) {
                Text(verbatim: w[.whyTare])
                Text(verbatim: w[.common])
                Text(verbatim: w[.volume])
            }.padding(.top, 10)
        }
        Toggle(
            w[.samePair],
            isOn: Binding(
                get: { desk.session.confirmed },
                set: {
                    focus.wrappedValue = nil
                    desk.issue = nil
                    desk.session.confirmPairs($0)
                })
        )
        .accessibilityIdentifier("weight.confirmPairs")
        Text(verbatim: w[.temporary]).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
    }
    private func header(_ k: WeightWords.Key) -> some View {
        Text(verbatim: w[k]).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
    }
    private func section(_ ticket: WeightTicket) -> some View {
        let revision = flow.revision
        let active = token
        return VStack(alignment: .leading, spacing: 14) {
            header(ticket.key)
            DisclosureGroup(
                isExpanded: Binding(
                    get: { paste == ticket },
                    set: { open in
                        token = UUID()
                        focus.wrappedValue = nil
                        paste = open ? ticket : nil
                    })
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(verbatim: w[.pasteHint]).padding(.top, 8)
                    Text(verbatim: w[.onDevice]).font(.subheadline)
                    PasteButton(payloadType: String.self) { items in
                        guard active == token, paste == ticket else { return }
                        token = UUID()
                        paste = nil
                        desk.paste(items, ticket: ticket, revision: revision)
                    }.tint(HomerTheme.accent)
                        .frame(minHeight: 44)
                        .accessibilityLabel(w[.pasteAction] + " · " + w[ticket.key])
                        .accessibilityIdentifier("weight.paste.\(ticket.rawValue)")
                }
            } label: {
                Text(verbatim: w[.scan]).frame(minHeight: 44)
                    .accessibilityLabel(w[.scan] + " · " + w[ticket.key])
            }
            ForEach(ticket.fields, id: \.self) { k in field(k, ticket: ticket) }
        }.homerSurface()
    }

    private func field(_ key: WeightField, ticket: WeightTicket? = nil) -> some View {
        let label = w[key.key] + " (lb)"
        let name = ticket.map { w[$0.key] + " · " + label } ?? label
        let issue = desk.issue.flatMap { $0.field == key ? w[$0.reason] : nil }
        return VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: label).font(.subheadline.weight(.medium)).accessibilityHidden(true)
            TextField("", text: desk.entry(key), axis: .vertical)
                .lineLimit(1...2)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .keyboard(.numbersAndPunctuation)
                .monospacedDigit().textFieldStyle(.roundedBorder)
                .frame(minHeight: 44)
                .focused(focus, equals: key)
                .accessibilityLabel(name).accessibilityHint(issue ?? w[.format])
                .accessibilityIdentifier("weight.\(key.rawValue)")
            if let issue {
                Text(verbatim: issue).font(.subheadline.weight(.medium)).foregroundStyle(HomerTheme.danger)
                    .accessibilityIdentifier("weight.invalid")
            }
            if let n = flow.sources[key] {
                Button(w[key == .offer ? .usePrevious : .useReported] + " · " + WeightNumber.digits(n) + " lb") {
                    desk.change(key) { session throws(WeightProblem) in try session.use(key) }
                }.frame(minHeight: 44).accessibilityIdentifier("weight.use.\(key.rawValue)")
            }
        }.id(key)
    }
}
