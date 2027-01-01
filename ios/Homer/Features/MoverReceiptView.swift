import HomerDomain
import SwiftUI
import UIKit

/// A receipt read from top to bottom: what to do, who they are, what a rule
/// stopped, what else to stop at, who to call, what to ask.
struct MoverReceiptView: View {
    let receipt: MoverReceipt
    let request: MoverCheckRequest
    let words: MoverCheckWords
    let approve: (Int) -> Void
    let addNumber: () -> Void
    let another: () -> Void
    @State private var open: MoverPassageSelection?

    var body: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
            verdict
            if let hero = receipt.hero { StoppedStep(stop: hero, words: words, see: see, approve: approve).id("stopped") }
            record.id("record")
            if !receipt.flags.isEmpty { flags.id("flags") }
            if !receipt.questions.isEmpty { questions.id("ask") }
            if !receipt.steps.isEmpty || !receipt.otherStops.isEmpty { steps.id("steps") }
            footer.id("footer")
        }
        .openSheet(item: $open) { PassageSheet(selection: $0, request: request, words: words) }
    }

    private func see(_ passage: MoverPassage, _ title: String, _ detail: String?) {
        open = .init(passage: passage, title: title, detail: detail)
    }

    // MARK: - What to do

    private var tone: Color {
        switch receipt.verdict {
        case .stop: HomerTheme.danger
        case .ask, .half: HomerTheme.warning
        case .clear, .record: HomerTheme.accent
        }
    }
    private var symbol: String {
        switch receipt.verdict {
        case .stop: "hand.raised.fill"
        case .ask: "questionmark.bubble.fill"
        case .half: "circle.lefthalf.filled"
        case .clear: "doc.text.magnifyingglass"
        case .record: "building.columns.fill"
        }
    }

    private var verdict: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: symbol).font(.title).foregroundStyle(tone).accessibilityHidden(true)
            Text(verbatim: receipt.headline).font(HomerTheme.display)
                .foregroundStyle(receipt.verdict == .stop ? HomerTheme.danger : HomerTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader).accessibilityIdentifier("mover.verdict")
            Text(verbatim: receipt.summary).font(.title3).foregroundStyle(HomerTheme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Who they are, and the one number

    @ViewBuilder private var record: some View {
        VStack(alignment: .leading, spacing: 16) {
            HomerEyebrow(title: words[.recordTitle])
            if let company = receipt.company {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: company.name).font(HomerTheme.heading).fixedSize(horizontal: false, vertical: true)
                    if let other = company.otherName { Text(verbatim: other).font(.subheadline) }
                    Text(verbatim: ([company.number, company.background].compactMap { $0 }).joined(separator: " · "))
                        .font(.subheadline.monospacedDigit()).foregroundStyle(HomerTheme.secondaryInk)
                }
                .accessibilityElement(children: .combine)
                VStack(alignment: .leading, spacing: 10) { ForEach(company.facts, content: factRow) }
                Divider()
                call
            } else if let note = receipt.recordNote {
                factRow(note)
                Button(action: addNumber) {
                    Text(verbatim: words[.number]).frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.bordered).accessibilityIdentifier("mover.add-number")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .homerSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mover.record")
    }

    private func factRow(_ fact: MoverReceipt.Fact) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: fact.mark.symbol).font(.body.weight(.semibold)).frame(minWidth: 24)
                .foregroundStyle(fact.mark == .fine ? HomerTheme.accent : fact.mark == .concern ? HomerTheme.danger : HomerTheme.warning)
                .accessibilityHidden(true)
            Text(verbatim: fact.text).fixedSize(horizontal: false, vertical: true)
        }.accessibilityElement(children: .combine)
    }

    @ViewBuilder private var call: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: words[.callTitle]).font(.headline)
            if let call = receipt.call {
                Text(verbatim: call.display).font(.system(.title, design: .serif, weight: .semibold).monospacedDigit())
                    .accessibilityIdentifier("mover.phone")
                Text(verbatim: words[.callDetail]).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                if call.paperDiffers {
                    Label { Text(verbatim: words[.callDiffers]) } icon: { Image(systemName: "exclamationmark.triangle") }
                        .font(.subheadline).foregroundStyle(HomerTheme.warning)
                }
                if let url = call.url {
                    Link(destination: url) {
                        Label { Text(verbatim: words[.call]) } icon: { Image(systemName: "phone.fill") }
                    }
                    .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("mover.call")
                } else {
                    Text(verbatim: words[.callPractice]).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }
            } else {
                Text(verbatim: words[.callNone]).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - What to stop at

    private var flags: some View {
        VStack(alignment: .leading, spacing: 4) {
            HomerSectionHeading(title: words[.flagsTitle], detail: words[.flagsHint]).padding(.bottom, 8)
            ForEach(receipt.flags) { flag in
                if flag != receipt.flags.first { Divider() }
                Button { see(flag.passage, flag.title, flag.why + " " + flag.action) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Image(systemName: flag.serious ? "exclamationmark.octagon.fill" : "exclamationmark.triangle")
                            .foregroundStyle(flag.serious ? HomerTheme.danger : HomerTheme.warning).frame(minWidth: 24)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: flag.title).font(.headline)
                            Text(verbatim: flag.why).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                            Text(verbatim: flag.action).font(.subheadline.weight(.medium))
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.forward").font(.footnote.weight(.semibold))
                            .foregroundStyle(HomerTheme.secondaryInk).accessibilityHidden(true)
                    }
                    .multilineTextAlignment(.leading).padding(.vertical, 12).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(Text(verbatim: words[.seePassage])).accessibilityIdentifier("mover.flag.\(flag.code)")
            }
        }.homerSurface()
    }

    // MARK: - What to ask

    private var questions: some View {
        VStack(alignment: .leading, spacing: 14) {
            HomerSectionHeading(title: words[.askTitle], detail: words[.askHint])
            ForEach(Array(receipt.questions.enumerated()), id: \.offset) { index, question in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(verbatim: "\(index + 1)").font(.system(.headline, design: .serif)).foregroundStyle(HomerTheme.accent)
                        .frame(minWidth: 20, alignment: .leading)
                    Text(verbatim: question).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }.accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: - What Homer did

    private var steps: some View {
        VStack(alignment: .leading, spacing: 14) {
            HomerSectionHeading(title: words[.didTitle])
            ForEach(receipt.steps) { step in
                line(step.text, step.detail, step.outcome == .done ? "checkmark.circle" : step.outcome == .drafted ? "pencil.line" : "minus.circle",
                     HomerTheme.accent)
            }
            ForEach(receipt.otherStops) { stop in
                VStack(alignment: .leading, spacing: 4) {
                    line(words[.stoppedStamp] + ". " + stop.asked, words[.theRule] + ": " + stop.rule, "hand.raised.fill",
                         stop.warning ? HomerTheme.danger : HomerTheme.secondaryInk)
                    if let passage = stop.passage {
                        Button { see(passage, stop.asked, stop.rule) } label: { PassageLink(words: words) }
                            .buttonStyle(.plain).padding(.leading, 36)
                    }
                }
            }
        }
    }

    private func line(_ text: String, _ detail: String?, _ icon: String, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: icon).foregroundStyle(color).frame(minWidth: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: text)
                if let detail { Text(verbatim: detail).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk) }
            }.fixedSize(horizontal: false, vertical: true)
        }.accessibilityElement(children: .combine)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 14) {
            ShareLink(item: receipt.text(spanish: words.spanish)) {
                Label { Text(verbatim: words[.share]) } icon: { Image(systemName: "square.and.arrow.up") }
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.bordered).accessibilityIdentifier("mover.share")
            Button(action: another) { Text(verbatim: words[.another]) }
                .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("mover.again")
            VStack(alignment: .leading, spacing: 6) {
                if receipt.practice { Text(verbatim: words[.madeUpDetail]) }
                ForEach(receipt.footnotes, id: \.self) { Text(verbatim: $0) }
            }
            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Looks like something to tap without relying on its color.
private struct PassageLink: View {
    let words: MoverCheckWords
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(verbatim: words[.seePassage]).underline()
            Image(systemName: "chevron.forward").font(.caption.weight(.semibold)).accessibilityHidden(true)
        }
        .font(.subheadline.weight(.medium)).foregroundStyle(HomerTheme.accent)
        .frame(minHeight: 44).contentShape(Rectangle())
    }
}

// MARK: - The stopped step

/// The passage, torn from the paper, and the stamp that lands on it. The
/// stamp moves once. With Reduce Motion it only appears.
private struct StoppedStep: View {
    let stop: MoverReceipt.Stop
    let words: MoverCheckWords
    let see: (MoverPassage, String, String?) -> Void
    let approve: (Int) -> Void
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var stamped = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(verbatim: stop.asked).font(HomerTheme.heading).fixedSize(horizontal: false, vertical: true)
            if let passage = stop.passage {
                if typeSize.isAccessibilitySize {
                    torn(passage)
                    stamp
                } else {
                    torn(passage).padding(.bottom, 26)
                        .overlay(alignment: .bottomTrailing) { stamp.padding(.trailing, 14) }
                }
                Button { see(passage, stop.asked, stop.rule) } label: { PassageLink(words: words) }
                    .buttonStyle(.plain).accessibilityIdentifier("mover.stopped.passage")
            } else {
                stamp
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: words[.theRule].uppercased()).font(.caption.weight(.semibold)).tracking(1.6)
                    .foregroundStyle(HomerTheme.secondaryInk)
                Text(verbatim: stop.rule).font(.system(.title3, design: .serif, weight: .medium))
                    .environment(\.locale, Locale(identifier: stop.ruleIsEnglish || !words.spanish ? "en_US" : "es_US"))
                    .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("mover.rule")
            }
            if let cents = stop.approvable {
                VStack(alignment: .leading, spacing: 10) {
                    Text(verbatim: words[.approveDetail]).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                    Button { approve(cents) } label: { Text(verbatim: words.approveAmount(cents)).frame(maxWidth: .infinity, minHeight: 36) }
                        .buttonStyle(.bordered).accessibilityIdentifier("mover.approve")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(HomerTheme.Space.inset)
        .background(HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: HomerTheme.cornerRadius))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mover.stopped")
        .sensoryFeedback(.impact(weight: .heavy), trigger: stamped) { _, now in now }
        .task {
            guard !stamped else { return }
            try? await Task.sleep(for: .milliseconds(450))
            withAnimation(still ? .easeIn(duration: 0.25) : .spring(response: 0.32, dampingFraction: 0.58)) { stamped = true }
        }
    }

    private func torn(_ passage: MoverPassage) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: words[.fromPaper] + " · " + words.page(passage.page))
                .font(.caption).foregroundStyle(HomerTheme.paperInk.opacity(0.75))
            Text(verbatim: "“" + passage.quote + "”")
                .font(.system(.title3, design: .serif)).foregroundStyle(HomerTheme.paperInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 20).padding(.vertical, 26)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { TornPaper().fill(HomerTheme.paper).shadow(color: .black.opacity(0.16), radius: 5, y: 3) }
        .rotationEffect(.degrees(typeSize.isAccessibilitySize ? 0 : -1))
        .accessibilityElement(children: .combine)
    }

    private var waiting: Bool { !stop.warning }

    private var stamp: some View {
        let color = waiting ? HomerTheme.stampWait : HomerTheme.stampStop
        return Label { Text(verbatim: words[waiting ? .waitingTitle : .stoppedStamp].uppercased()).tracking(waiting ? 1 : 3) } icon: {
            Image(systemName: waiting ? "hourglass" : "hand.raised.fill")
        }
        .font(.system(waiting ? .headline : .title2, design: .serif, weight: .black))
        .foregroundStyle(color)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(HomerTheme.paper, in: RoundedRectangle(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(color, lineWidth: 3) }
        .rotationEffect(.degrees(typeSize.isAccessibilitySize ? 0 : -6))
        .scaleEffect(stamped || still ? 1 : 1.7)
        .opacity(stamped ? 1 : 0)
        .accessibilityIdentifier("mover.stamp")
    }
}

/// A strip of paper torn along the top and the bottom. The same tear every
/// time, so nothing flickers when the text or the size changes.
struct TornPaper: Shape {
    func path(in rect: CGRect) -> Path {
        let teeth = max(8, Int(rect.width / 11))
        let depth: [CGFloat] = [2, 7, 3, 8, 1, 6, 4, 9, 2, 5, 8, 3]
        let step = rect.width / CGFloat(teeth)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + depth[0]))
        for i in 1...teeth { path.addLine(to: CGPoint(x: rect.minX + CGFloat(i) * step, y: rect.minY + depth[i % depth.count])) }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - depth[3]))
        for i in (0..<teeth).reversed() {
            path.addLine(to: CGPoint(x: rect.minX + CGFloat(i) * step, y: rect.maxY - depth[(i * 5 + 4) % depth.count]))
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - The passage where it stands

struct MoverPassageSelection: Identifiable {
    let id = UUID()
    let passage: MoverPassage
    let title: String
    let detail: String?
}

private struct PassageSheet: View {
    @Environment(\.dismiss) private var dismiss
    let selection: MoverPassageSelection
    let request: MoverCheckRequest
    let words: MoverCheckWords

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                        HomerSectionHeading(title: selection.title, detail: selection.detail)
                        PaperText(request: request, highlight: selection.passage, words: words)
                        Text(verbatim: words[.paperNote]).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                    }.homerContent()
                }
                .homerScreen()
                .task {
                    try? await Task.sleep(for: .milliseconds(350))
                    withAnimation { scroll.scrollTo("passage", anchor: .center) }
                }
            }
            .navigationTitle(Text(verbatim: words[.paperTitle])).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text(verbatim: words[.close]) }.accessibilityIdentifier("mover.passage.close")
                }
            }
        }
        .environment(\.locale, Locale(identifier: words.spanish ? "es_US" : "en_US"))
        .presentationDetents([.medium, .large])
    }
}

/// The copy Homer sent, line by line, with one passage marked.
struct PaperText: View {
    let request: MoverCheckRequest
    let highlight: MoverPassage?
    let words: MoverCheckWords

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(request.pages, id: \.page) { page in
                VStack(alignment: .leading, spacing: 7) {
                    if request.pages.count > 1 {
                        Text(verbatim: words.page(page.page)).font(.caption).foregroundStyle(HomerTheme.paperInk.opacity(0.75))
                    }
                    let marked = highlight.flatMap { $0.page == page.page ? $0.range(in: page.text) : nil }
                    ForEach(Array(PaperLine.split(page.text, marking: marked).enumerated()), id: \.offset) { _, line in
                        if line.marked {
                            Text(line.text).padding(.leading, 10)
                                .overlay(alignment: .leading) { Rectangle().fill(HomerTheme.stampStop).frame(minWidth: 3) }
                                .id(line.first ? "passage" : "passage-more-\(line.id)")
                                .accessibilityIdentifier("mover.highlight")
                        } else {
                            Text(line.text)
                        }
                    }
                }
            }
        }
        .font(.system(.subheadline, design: .serif)).foregroundStyle(HomerTheme.paperInk)
        .fixedSize(horizontal: false, vertical: true)
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background { TornPaper().fill(HomerTheme.paper).shadow(color: .black.opacity(0.12), radius: 4, y: 2) }
        .privacySensitive()
    }
}

private struct PaperLine {
    let id: Int
    let text: AttributedString
    let marked: Bool
    let first: Bool

    static func split(_ page: String, marking range: Range<String.Index>?) -> [PaperLine] {
        var started = false
        return page.split(separator: "\n", omittingEmptySubsequences: true).enumerated().map { index, line in
            var text = AttributedString(line)
            guard let range, range.overlaps(line.startIndex..<line.endIndex) else {
                return PaperLine(id: index, text: text, marked: false, first: false)
            }
            let part = range.clamped(to: line.startIndex..<line.endIndex)
            let start = text.characters.index(text.startIndex, offsetBy: page.distance(from: line.startIndex, to: part.lowerBound))
            let end = text.characters.index(start, offsetBy: page.distance(from: part.lowerBound, to: part.upperBound))
            text[start..<end].font = .system(.subheadline, design: .serif, weight: .bold)
            text[start..<end].underlineStyle = .single
            defer { started = true }
            return PaperLine(id: index, text: text, marked: true, first: !started)
        }
    }
}
