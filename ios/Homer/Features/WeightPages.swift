import HomerDomain
import SwiftUI

extension WeightWorkspace {
    private func choices<T: Hashable>(
        _ title: Key, _ choices: [T], current: T, key: KeyPath<T, Key>, pick: @escaping (T) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            heading(title).padding(.bottom, 4)
            ForEach(choices, id: \.self) { k in
                let label = k[keyPath: key]
                let selected = k == current
                Button {
                    pick(k)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle").accessibilityHidden(true)
                        Text(verbatim: w[label]).fontWeight(selected ? .semibold : .regular)
                            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 9).padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .background(
                        selected ? HomerTheme.accentSurface : Color.clear, in: RoundedRectangle(cornerRadius: 12)
                    )
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("weight.\(title.rawValue).\(label.rawValue)")
            }
        }
    }
    var timing: some View {
        let guide = flow.guide
        return Group {
            Text(verbatim: w[.lead])
            choices(.trip, WeightTrip.allCases, current: guide.trip, key: \.key) { desk.session.choose($0) }
            hint(.typeHelp)
            VStack(alignment: .leading, spacing: 10) {
                ForEach(guide.trip.tips, id: \.self) { key in Text(verbatim: w[key]) }
            }.padding(.leading, 12)
                .overlay(alignment: .leading) { Rectangle().fill(HomerTheme.warning).frame(width: 3) }
            if !guide.trip.methods.isEmpty {
                choices(.method, guide.trip.methods, current: guide.method, key: \.key) { desk.session.choose($0) }
            }
            if !guide.trip.moments.isEmpty {
                choices(.timing, guide.trip.moments, current: guide.moment, key: \.key) { desk.session.choose($0) }
            }
            VStack(alignment: .leading, spacing: 10) {
                heading(flow.prompt.heading)
                Text(verbatim: w[flow.prompt.key]).accessibilityIdentifier("weight.prompt")
                if let note = flow.procedure { hint(note) }
            }.homerSurface()
            DisclosureGroup(w[.check]) {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(guide.trip.checks, id: \.self) { key in Text(verbatim: w[key]) }
                }.padding(.top, 8)
            }
            DisclosureGroup(w[.official]) {
                VStack(alignment: .leading, spacing: 8) {
                    hint(.checkedOn)
                    ForEach(guide.trip.links, id: \.self) { key in
                        if let url = WeightWords.link(key) {
                            Link(destination: url) {
                                Label {
                                    Text(verbatim: w[key])
                                } icon: {
                                    Image(systemName: "arrow.up.right")
                                }
                                .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading).frame(
                                    minHeight: 44)
                            }
                        }
                    }
                }.padding(.top, 8)
            }
        }
    }
    @ViewBuilder var matching: some View {
        if let target = flow.target {
            heading(target.key)
            Text(verbatim: w[.onDevice])
            ForEach(target.fields, id: \.self) { k in
                if let n = flow.candidates[k] {
                    let label = w[k.key] + " · " + WeightNumber.digits(n) + " lb"
                    if flow.values[k] != nil {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: label).monospacedDigit()
                            hint(.keepExisting)
                        }
                    } else {
                        Toggle(
                            label,
                            isOn: Binding(
                                get: { desk.session.chosen.contains(k) },
                                set: {
                                    desk.issue = nil
                                    desk.session.select(k, $0)
                                })
                        )
                        .accessibilityIdentifier("weight.take.\(k.rawValue)")
                    }
                }
            }
        }
    }
    @ViewBuilder
    private func pair(_ key: Key, _ value: Int?, signed: Bool = false) -> some View {
        if let value {
            DetailPair(name: w[key], value: WeightNumber.digits(value, signed: signed) + " lb")
                .monospacedDigit().accessibilityIdentifier("weight.value.\(key.rawValue)")
        }
    }
    private func reading(_ title: Key, _ t: Weighing) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            heading(title)
            if t.gross != nil {
                pair(.gross, t.gross)
                pair(.tare, t.tare)
                Divider()
                pair(.computed, t.net).font(.headline)
                pair(.printed, t.printed)
                pair(.netGap, t.netGap, signed: true)
            } else {
                pair(.onlyNet, t.net)
            }
        }.homerSurface()
    }
    @ViewBuilder func comparison(_ report: WeightComparison) -> some View {
        Text(verbatim: w[report.outcome.key]).font(.headline)
            .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("weight.outcome")
        reading(.first, report.first)
        if let later = report.next { reading(.second, later) }
        if !report.gaps.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                heading(.gaps)
                hint(.uses)
                pair(.offer, report.offer)
                pair(.bill, report.bill)
                ForEach(report.gaps, id: \.label) { gap in pair(gap.label, gap.difference, signed: true) }
            }
        }
        if !report.gaps.isEmpty || report.first.netGap != nil { hint(.gapHelp) }
        Text(verbatim: w[.limits])
        if flow.canKeep {
            Button(w[.reviewNote]) { desk.change { $0.reviewNote() } }
                .buttonStyle(.bordered).frame(minHeight: 44).accessibilityIdentifier("weight.note")
        }
    }

    @ViewBuilder var preview: some View {
        if flow.step == .question {
            Text(verbatim: w[.noSending])
            if flow.result != nil {
                Toggle(
                    w[.include], isOn: Binding(get: { desk.session.include }, set: { desk.session.includeFigures($0) })
                )
                .accessibilityIdentifier("weight.include")
            }
        } else {
            Text(verbatim: w[.privateNote])
        }
        if let text = flow.preview {
            Text(verbatim: text).monospacedDigit().fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .homerSurface().accessibilityIdentifier("weight.preview")
            Toggle(
                w[flow.consent],
                isOn: Binding(
                    get: { desk.session.approved },
                    set: {
                        desk.issue = nil
                        desk.session.approve($0)
                    })
            )
            .accessibilityIdentifier("weight.approve")
        }
    }
}
