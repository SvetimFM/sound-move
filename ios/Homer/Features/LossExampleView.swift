import HomerDomain
import SwiftUI

/// Independent even when presented from an unsubmitted quote or a
/// revision. Never fill the calculator from a shipment or vice versa.
struct ProtectionButton: View {
    @State private var presenting = false
    var body: some View {
        Button {
            presenting = true
        } label: {
            Label(ProtectionWords()[.openGuide], systemImage: "shippingbox.circle")
                .multilineTextAlignment(.leading).frame(minHeight: 44)
        }
        .accessibilityIdentifier("protection.open")
        .openSheet(isPresented: $presenting) { LossExampleView() }
    }
}

struct LossExampleView: View {
    typealias Phrase = ProtectionWords.Phrase
    @Environment(\.dismiss) private var dismiss
    @State private var review = ProtectionReview()
    @State private var spanish = false
    @State private var displayed: ProtectionReview?
    @FocusState private var editing: String?
    @AccessibilityFocusState private var resultFocused: Bool

    init(spanish: Bool = false) {
        _spanish = State(initialValue: spanish)
    }

    private var text: ProtectionWords { ProtectionWords(spanish: spanish) }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                Form {
                    Section {
                        Button(spanish ? "English" : "En español") {
                            editing = nil
                            spanish.toggle()
                        }
                        .frame(minHeight: 44).accessibilityIdentifier("protection.language")
                        Text(text[.intro]).font(.subheadline)
                        select(.route, current: review.route.phrase) {
                            ForEach(ProtectionReview.Route.allCases, id: \.self) { route in
                                Button(text[route.phrase]) { review.route = route }
                            }
                        }
                        ForEach(review.route.steps, id: \.self) { key in
                            Text(text[key]).fixedSize(horizontal: false, vertical: true)
                        }
                    } header: {
                        Text(text[.subtitle])
                    }
                    Section {
                        select(.kind, current: review.kind.phrase) {
                            ForEach(ProtectionReview.Kind.allCases, id: \.self) { kind in
                                Button(text[kind.phrase]) { review.kind = kind }
                            }
                        }
                        Text(text[review.kind.question])
                    } footer: {
                        Text(text[.recordNote])
                    }
                    if review.eligible {
                        Section(text[.optional]) {
                            Text(text[.oneHint]).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                            Toggle(text[.one], isOn: $review.one).accessibilityIdentifier("protection.one")
                            field(
                                .rate, entry: $review.rate, id: "rate",
                                tip: review.route == .interstate ? .centsTip : .waUnits)
                            Toggle(text[.range], isOn: $review.range).accessibilityIdentifier("protection.range")
                            field(review.range ? .light : .exact, entry: $review.low, id: "low")
                            if review.range { field(.heavy, entry: $review.high, id: "high") }
                            field(.price, entry: $review.price, id: "price", tip: .decimal)
                            Button(text[.calculate]) {
                                editing = nil
                                displayed = review
                                Task { @MainActor in
                                    await Task.yield()
                                    guard displayed == review else { return }
                                    scroll.scrollTo("illustration", anchor: .top)
                                    resultFocused = true
                                }
                            }
                            .buttonStyle(HomerPrimaryButtonStyle())
                            .accessibilityIdentifier("protection.calculate")
                            if displayed == review {
                                answer.id("illustration").accessibilityFocused($resultFocused)
                            }
                        }
                    }
                    Section {
                        ForEach(review.route.links, id: \.self) { key in
                            if let url = ProtectionWords.link(key) {
                                Link(destination: url) {
                                    Label(text[key], systemImage: "arrow.up.right").frame(minHeight: 44)
                                }
                            }
                        }
                    } header: {
                        Text(text[.links])
                    } footer: {
                        Text(text[.privacy])
                    }
                }
                .scrollDismissesKeyboard(.immediately)
                .onChange(of: review) { displayed = nil }
                .homerScreen()
            }
            .navigationTitle(text[.title]).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(text[.done]) { dismiss() }.accessibilityIdentifier("protection.close")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(text[.done]) { editing = nil }
                }
            }
        }
        .environment(\.locale, Locale(identifier: spanish ? "es_US" : "en_US"))
    }

    private func select<Options: View>(_ name: Phrase, current: Phrase, @ViewBuilder options: () -> Options)
        -> some View
    {
        Menu {
            options()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(text[name]).foregroundStyle(HomerTheme.ink).font(.subheadline.weight(.semibold))
                Label(text[current], systemImage: "chevron.up.chevron.down")
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
        }
        .accessibilityLabel(text[name]).accessibilityValue(text[current])
        .accessibilityIdentifier("protection." + name.rawValue)
    }

    private func field(_ label: Phrase, entry: Binding<String>, id: String, tip: Phrase? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text[label]).font(.subheadline.weight(.medium))
            TextField(text[label], text: entry).keyboard(.decimalPad)
                .textFieldStyle(.roundedBorder).focused($editing, equals: id)
                .accessibilityIdentifier("protection." + id)
            if let tip { Text(text[tip]).font(.footnote).foregroundStyle(HomerTheme.secondaryInk) }
        }
    }

    @ViewBuilder private var answer: some View {
        switch review.decision {
        case .check(let key):
            Label(text[key], systemImage: "magnifyingglass").foregroundStyle(HomerTheme.warning)
        case .example(let x):
            VStack(alignment: .leading, spacing: 10) {
                Text(text[.example]).font(.headline)
                Text(text[.formula]).font(.footnote)
                Text(x.inputs).font(.subheadline)
                Text(x.amount).font(.title2.bold()).monospacedDigit()
                if x.rounded { Text(text[.rounding]).font(.footnote) }
                if let price = x.price {
                    Text(String(text[.price].prefix(while: { $0 != "·" })) + MoveMoney.usd(price))
                    if let gap = x.difference {
                        Text(text[.gap]).font(.subheadline)
                        Text(gap).font(.headline).monospacedDigit()
                    } else {
                        Text(text[.reaches])
                    }
                } else {
                    Text(text[.priceNone])
                }
                Text(text[.limits]).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
            .fixedSize(horizontal: false, vertical: true)
        case .guide: EmptyView()
        }
    }
}
