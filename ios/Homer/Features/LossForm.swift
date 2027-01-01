import HomerContracts
import HomerDomain
import SwiftUI

struct LossGuide: View {
    let desk: LossPresentation
    private var w: LossWords { desk.words }
    var body: some View {
        Text(verbatim: w[.intro])
        Label {
            Text(verbatim: w[.temporary])
        } icon: {
            Image(systemName: "clock")
        }
        .font(.subheadline).foregroundStyle(HomerTheme.warning)
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: w[.service]).font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(LossService.allCases, id: \.self) { service in
                let selected = service == desk.flow.letter.service
                Button {
                    desk.flow.choose(service)
                    desk.issue = nil
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .imageScale(.large).foregroundStyle(HomerTheme.accent)
                        Text(verbatim: w[service.heading]).multilineTextAlignment(.leading)
                            .foregroundStyle(HomerTheme.ink)
                        Spacer(minLength: 0)
                    }.contentShape(Rectangle()).frame(minHeight: 44)
                }.buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("claim.route." + service.rawValue)
            }
        }.homerSurface()
        if let service = desk.flow.letter.service {
            ForEach(service.before, id: \.self) { key in Text(verbatim: w[key]) }
            LossSources(words: w, service: service)
        }
        Text(verbatim: w[.contact])
        Text(verbatim: w[.preserve])
        Text(verbatim: w[.noFiling]).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
    }
}

struct LossSources: View {
    let words: LossWords
    let service: LossService
    var body: some View {
        if !service.links.isEmpty {
            DisclosureGroup(words[.sources]) {
                ForEach(service.links, id: \.self) { key in
                    if let url = LossWords.link(key) {
                        Link(destination: url) {
                            Label {
                                Text(verbatim: words[key])
                            } icon: {
                                Image(systemName: "arrow.up.right")
                            }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }.multilineTextAlignment(.leading)
                    }
                }
            }
        }
    }
}

private struct LossInput: View {
    let desk: LossPresentation
    let focus: FocusState<LossWords.Key?>.Binding
    let key: LossWords.Key
    var hint: LossWords.Key? = nil
    @State private var selection: TextSelection?
    private var w: LossWords { desk.words }
    private var keyboard: UIKeyboardType {
        switch key {
        case .missing, .damaged: .numberPad
        case .money: .decimalPad
        case .reference: .asciiCapable
        default: .default
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: w[key]).font(.headline)
            TextField(
                w[key], text: desk.text(key), selection: $selection, axis: key == .detail ? .vertical : .horizontal
            )
            .onChange(of: focus.wrappedValue) { _, focused in
                guard focused == key, key == .missing || key == .damaged else { return }
                let value = desk.flow.value(key)
                if value == "0" { selection = TextSelection(range: value.startIndex..<value.endIndex) }
            }
            .keyboard(keyboard)
            .textInputAutocapitalization(key == .reference ? .never : .sentences)
            .autocorrectionDisabled()
            .textFieldStyle(.roundedBorder)
            .accessibilityIdentifier("claim.field." + key.rawValue)
            .focused(focus, equals: key).frame(minHeight: 44)
            if desk.issue?.field == key, let issue = desk.issue {
                Text(verbatim: w[issue.reason]).foregroundStyle(HomerTheme.danger).font(.footnote)
            }
            if let hint {
                Text(verbatim: w[hint]).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
        }.id(key)
    }
}

struct LossShipment: View {
    let desk: LossPresentation
    let focus: FocusState<LossWords.Key?>.Binding
    private var w: LossWords { desk.words }
    private var day: Binding<Date> {
        Binding(
            get: { desk.flow.day.noon() },
            set: { value in
                desk.flow.date(.civil(value))
                desk.issue = nil
            })
    }
    var body: some View {
        let carriers = Set(desk.flow.letter.reports.compactMap { $0.blocked ? nil : $0.carrier })
        Text(verbatim: w[.instructions])
        if carriers.count == 1, let carrier = carriers.first {
            DetailPair(name: w[.carrierNote], value: carrier)
        }
        Text(verbatim: w[.noSecrets]).font(.subheadline).foregroundStyle(HomerTheme.warning)
        LossInput(desk: desk, focus: focus, key: .to)
        LossInput(desk: desk, focus: focus, key: .from)
        LossInput(desk: desk, focus: focus, key: .reference)
        DatePicker(w[.date], selection: day, displayedComponents: .date)
            .environment(\.calendar, Calendar(identifier: .gregorian))
            .accessibilityIdentifier("claim.day").id(LossWords.Key.date)
        Text(verbatim: w[.dateHelp]).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
    }
}

private struct AffectedCounts: View {
    let w: LossWords
    let missing: String
    let damaged: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            DetailPair(name: w[.missing], value: missing)
            DetailPair(name: w[.damaged], value: damaged)
        }.monospacedDigit()
    }
}

private struct ReportSummary: View {
    let w: LossWords
    let report: LossReport
    var body: some View {
        Text(verbatim: report.title(w)).font(.headline)
        if let carrier = report.carrier { DetailPair(name: w[.carrierNote], value: carrier) }
        if report.blocked {
            Text(verbatim: w[.uncertain]).foregroundStyle(HomerTheme.warning)
        } else {
            AffectedCounts(w: w, missing: String(report.missing), damaged: String(report.damaged))
        }
    }
}

struct LossProperty: View {
    let desk: LossPresentation
    @State private var removing: UUID?
    private var letter: LossLetter { desk.flow.letter }
    private var w: LossWords { desk.words }
    var body: some View {
        let available = letter.available
        Text(verbatim: w[letter.reports.isEmpty ? .sameLoss : .sourceCheck])
        if !letter.lines.isEmpty {
            Text(verbatim: w[.selection] + " · \(letter.lines.count)").font(HomerTheme.heading).accessibilityAddTraits(
                .isHeader)
            ForEach(letter.lines) { line in chosen(line) }
            DetailPair(name: w[.total], value: MoveMoney.usd(letter.total) + " USD")
                .font(.headline).monospacedDigit().accessibilityIdentifier("claim.total")
            if letter.moveID != nil {
                proof
            }
        }
        VStack(alignment: .leading, spacing: 6) {
            Button {
                desk.transition { session throws(LossProblem) in try session.include() }
            } label: {
                Label(w[.manual], systemImage: "plus.circle").frame(minHeight: 44)
            }.accessibilityIdentifier("claim.add")
            Text(verbatim: w[.manualHelp]).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }
        if !available.isEmpty {
            Text(verbatim: w[.reports]).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
            Text(verbatim: w[.sourceHelp]).font(.subheadline)
            if let preferred = available.first(where: { $0.id == desk.flow.preferred }) {
                source(preferred, first: true)
            }
            LazyVStack(alignment: .leading, spacing: 16) {
                ForEach(available.filter { $0.id != desk.flow.preferred }) { report in source(report, first: false) }
            }
        }
    }
    private func source(_ record: LossReport, first: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if first { Text(verbatim: w[.firstChoice]).font(.footnote).foregroundStyle(HomerTheme.secondaryInk) }
            ReportSummary(w: w, report: record)
            if !record.blocked {
                Button(w[.use]) {
                    desk.transition { session throws(LossProblem) in try session.include(record.id) }
                }.buttonStyle(.bordered).frame(minHeight: 44)
                    .accessibilityLabel(Text(verbatim: w[.use] + " · " + record.title(w)))
                    .accessibilityIdentifier(first ? "claim.include.first" : "claim.include")
            }
        }.homerSurface()
    }
    private func chosen(_ row: LossLine) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: row.piece).font(.headline)
            AffectedCounts(w: w, missing: row.missing, damaged: row.damaged)
            if !row.detail.isEmpty { Text(verbatim: row.detail) }
            if let price = row.cents { DetailPair(name: w[.dollars], value: MoveMoney.usd(price)) }
            Divider()
            Button(w[.editRow]) { desk.transition { session throws(LossProblem) in try session.edit(row.id) } }
                .frame(minHeight: 44).accessibilityIdentifier("claim.edit.line")
            Button(w[.remove], role: .destructive) { removing = row.id }
                .frame(minHeight: 44).accessibilityIdentifier("claim.remove")
                .alert(
                    w[.discardRow],
                    isPresented: Binding(get: { removing == row.id }, set: { if !$0 { removing = nil } })
                ) {
                    Button(w[.remove], role: .destructive) { desk.transition { $0.remove(row.id) } }
                    Button(w[.cancel], role: .cancel) {}
                } message: {
                    Text(verbatim: w[.notTouched])
                }
        }.homerSurface()
    }
    private var proof: some View {
        let selection = letter.evidence
        return VStack(alignment: .leading, spacing: 8) {
            if !letter.choices.isEmpty || selection.count > 0 {
                Button {
                    desk.transition { $0.evidence() }
                } label: {
                    Label(w[.optionalProof], systemImage: "paperclip").frame(minHeight: 44)
                }.accessibilityIdentifier("claim.evidence")
                if selection.count > 0 {
                    DetailPair(name: w[.selectedProof], value: String(selection.count))
                    Button(w[.clearProof], role: .destructive) { desk.transition { $0.clearEvidence() } }
                        .frame(minHeight: 44)
                }
            } else {
                Text(verbatim: w[.noEvidence]).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
        }
    }
}

struct LossItemEditor: View {
    let desk: LossPresentation
    let focus: FocusState<LossWords.Key?>.Binding
    private var w: LossWords { desk.words }
    var body: some View {
        if let row = desk.flow.editing {
            let source = desk.flow.letter.source(row)
            if let report = source {
                VStack(alignment: .leading, spacing: 10) {
                    Text(verbatim: w[.sourceLocal]).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                    ReportSummary(w: w, report: report)
                    Text(verbatim: w[.lockedCount]).font(.subheadline)
                    if let name = report.suggestedName {
                        Button(w[.sourceName]) {
                            desk.flow.write(.piece, name)
                            desk.issue = nil
                            focus.wrappedValue = .piece
                        }.frame(minHeight: 44).accessibilityIdentifier("claim.name")
                    }
                }.homerSurface()
            }
            LossInput(desk: desk, focus: focus, key: .piece, hint: .noSecrets)
            if source == nil {
                LossInput(desk: desk, focus: focus, key: .missing)
                LossInput(desk: desk, focus: focus, key: .damaged)
            }
            LossInput(desk: desk, focus: focus, key: .detail, hint: .detailHelp)
            Text(verbatim: w[.math]).font(.subheadline)
            if let request = source?.requested, let cents = LossField.cents(request) {
                Button(w[.sourceAmount] + " · " + MoveMoney.usd(cents)) {
                    desk.flow.write(.money, request)
                    desk.issue = nil
                    focus.wrappedValue = .money
                }.frame(minHeight: 44).accessibilityIdentifier("claim.amount")
            }
            LossInput(desk: desk, focus: focus, key: .money, hint: .dollars)
        }
    }
}
