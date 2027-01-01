import HomerDomain
import SwiftUI

struct DeliveryBillButton: View {
    var work: MoveWorkspace?
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            Label("Check a bill against receipts", systemImage: "list.bullet.rectangle")
                .frame(minHeight: 44)
        }
        .accessibilityIdentifier("bill.open")
        .openSheet(isPresented: $showing) { DeliveryBillView(work: work) }
    }
}

private struct DeliveryBillView: View {
    let work: MoveWorkspace?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scene
    @State private var review: DeliveryReview
    @State private var result: BillComparison?
    @State private var problem: String?
    @State private var invalidated = false
    @FocusState private var editing: String?
    @AccessibilityFocusState private var focusResult: Bool

    init(work: MoveWorkspace?) {
        self.work = work
        _review = State(initialValue: DeliveryReview(.init(work?.board, now: Date())))
    }

    private func check() {
        editing = nil
        result = nil
        problem = nil
        do {
            try work?.refresh()
            result = try review.comparison(on: .init(work?.board, now: Date()))
        } catch { problem = MoveWorkspace.message(error) }
        focusResult = true
    }

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 60)) { _ in
                let current = DeliveryContext(work?.board, now: Date())
                ScrollViewReader { scroll in
                    ScrollView {
                        VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                            if current != review.original || invalidated {
                                block(.stale)
                            } else {
                                HomerSectionHeading(title: "Read the bill back", detail: PaymentGuide.receipt)
                                if let warning = current.receiptWarning { ReceiptNotice(message: warning) }
                                field("Full bill before payments", "bill.full", $review.input.bill)
                                field("Credits shown on the bill", "bill.credit", $review.input.credit)
                                field("Payment requested now", "bill.now", $review.input.requested)
                                Text(PaymentGuide.receiptLimit).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                                Button("Check figures") {
                                    check()
                                    scroll.scrollTo("check", anchor: .top)
                                }
                                .disabled(review.input.isEmpty)
                                .buttonStyle(HomerPrimaryButtonStyle())
                                .id("check")
                                if let problem {
                                    Label(problem, systemImage: "exclamationmark.triangle")
                                        .foregroundStyle(HomerTheme.warning).accessibilityFocused($focusResult)
                                }
                                if let result { figures(result, in: current) }
                                if let reason = current.block { block(reason) }
                                else if result?.entry == .consistent { reviewQuestions(current) }
                                if let text = current.routeNote, current.block != nil || result?.entry != .consistent {
                                    Text(text).font(.subheadline)
                                }
                                if let url = current.source {
                                    Link("Official estimate guidance ↗", destination: url).frame(minHeight: 44)
                                }
                            }
                            Text(PaymentGuide.ask).textSelection(.enabled).homerSurface()
                            PaymentHelpButton(work: work)
                        }.homerContent()
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: current) { _, updated in
                        if updated != review.original { invalidate() }
                    }
                }
            }
            .homerScreen()
            .navigationTitle("Check a bill")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { TruckGuideShortcut() }
            }
        }
        .onChange(of: review.input) { _, _ in
            result = nil
            problem = nil
        }
        .onChange(of: scene) { _, phase in
            if phase != .active { review.checks.removeAll() }
            if phase == .active {
                do { try work?.refresh() } catch { invalidate() }
            }
        }
    }

    private func invalidate() {
        result = nil
        review.checks.removeAll()
        invalidated = true
    }

    private func field(_ label: String, _ name: String, _ value: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.subheadline.weight(.medium))
            TextField("USD", text: value)
                .keyboard(.decimalPad).textFieldStyle(.roundedBorder).frame(minHeight: 44)
                .focused($editing, equals: name)
                .accessibilityLabel(label).accessibilityIdentifier(name)
        }
    }

    @ViewBuilder private func figures(_ value: BillComparison, in current: DeliveryContext) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HomerSectionHeading(title: "Your figures").accessibilityFocused($focusResult)
            if let net = value.net, let name = value.netTitle { DetailPair(name: name, value: MoveMoney.usd(abs(net))) }
            if let paid = current.linked { DetailPair(name: "Linked payments, net", value: MoveMoney.usd(paid)) }
            if current.excluded > 0 {
                Text("\(current.excluded) other payments or refunds left out.").font(.footnote)
            }
            ForEach(value.checks, id: \.self) { note in Text(note).fixedSize(horizontal: false, vertical: true) }
            DisclosureGroup("Read back to the office") {
                Text(value.readBack).textSelection(.enabled).padding(.vertical, 8)
            }.frame(minHeight: 44)
        }.homerSurface()
    }

    private func block(_ reason: DeliveryBlock) -> some View {
        HomerSectionHeading(title: reason.name, detail: reason.action)
    }

    @ViewBuilder private func reviewQuestions(_ current: DeliveryContext) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HomerSectionHeading(title: "Release at delivery",
                detail: "Only check the statements you can confirm. If you’re unsure, ask the regulator before using this comparison.")
            if let route = current.routeNote { Text(route).font(.subheadline) }
            if let offer = current.offer {
                Text(verbatim: offer.value.terms.vendor).font(.headline)
                DetailPair(name: "Nonbinding estimate", value: MoveMoney.display(offer.value.terms.total))
            }
            ForEach(DeliveryQuestion.allCases, id: \.self) { question in
                Toggle(isOn: Binding(get: { review.checks.contains(question) }, set: { yes in
                    if yes { review.checks.insert(question) } else { review.checks.remove(question) }
                })) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(question.name).font(.body.weight(.medium))
                        Text(question.action).font(.subheadline)
                    }.fixedSize(horizontal: false, vertical: true)
                }.frame(minHeight: 44)
                Divider()
            }
            if let example = review.example(on: current) {
                Text(PaymentGuide.release)
                DetailPair(name: "110% arithmetic", value: example.formatted)
                Text(example.explanation)
                Text(PaymentGuide.releaseLimit).font(.subheadline).foregroundStyle(HomerTheme.warning)
            }
        }.homerSurface()
    }
}
