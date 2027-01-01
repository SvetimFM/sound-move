import HomerContracts
import HomerDomain
import SwiftUI

/// Also available before there is a household. A quick check has no write
/// callback, persistent input, address lookup or network requirement.
struct RateCalculatorButton: View {
    var route = MoveRoute.unknown
    @State private var checking = false

    var body: some View {
        Button {
            checking = true
        } label: {
            Label("Check an hourly or mileage rate", systemImage: "function").frame(minHeight: 44)
        }
        .accessibilityIdentifier("rates.open")
        .openSheet(isPresented: $checking) { RateCalculator(route: route) }
    }
}

struct RateCalculator: View {
    @Environment(\.dismiss) private var dismiss
    @State private var input: CostLineInput
    @State private var route: MoveRoute
    @State private var spanish: Bool
    @State private var miles = ""
    @FocusState private var focused: Bool
    @AccessibilityFocusState private var outcome: Bool
    private let initial: MoveRoute
    private let apply: ((MoveCostLine) -> Void)?
    private let editing: Bool
    private var words: RateWords { RateWords(spanish: spanish) }

    init(route: MoveRoute, spanish: Bool = false, line: MoveCostLine? = nil, apply: ((MoveCostLine) -> Void)? = nil) {
        var state = line.map(CostLineInput.init) ?? CostLineInput()
        if apply == nil {
            state.basis = .crewTime
            state.category = .labor
        }
        _input = State(initialValue: state)
        _route = State(initialValue: route)
        initial = route
        _spanish = State(initialValue: apply == nil && spanish)
        self.apply = apply
        editing = line != nil
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                Form {
                    if apply != nil {
                        Section("What does this cover?") {
                            Picker("Cost", selection: $input.category) {
                                ForEach(MoveCostCategory.allKnown, id: \.self) { Text($0.label).tag($0) }
                            }
                            Picker("Stage", selection: $input.part) {
                                ForEach(MoveCostLinePart.allKnown, id: \.self) { Text($0.label).tag($0) }
                            }
                        }
                    } else {
                        Section {
                            Button(words(.language)) {
                                focused = false
                                spanish.toggle()
                            }
                            .accessibilityIdentifier("rates.language")
                        } footer: {
                            Text(words(.privacy))
                        }
                    }

                    choices
                    values
                    Section {
                        result
                    } header: {
                        Text(words(.result)).id("rate.answer").accessibilityFocused($outcome)
                    } footer: {
                        Text(words(.explain))
                    }
                    if apply == nil {
                        Section {
                            Button(words(.clear)) {
                                focused = false
                                var blank = CostLineInput()
                                blank.basis = .crewTime
                                blank.category = .labor
                                input = blank
                                miles = ""
                                route = initial
                            }.accessibilityIdentifier("rates.clear")
                        } footer: {
                            Text(words(.openOptions))
                        }
                    }
                    questions
                }
                .scrollDismissesKeyboard(.interactively)
                .scrollContentBackground(.hidden)
                .homerScreen()
                .navigationTitle(apply == nil ? words(.title) : editing ? "Edit price" : "Add a price")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(apply == nil ? words(.close) : "Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button(words(.total)) {
                            focused = false
                            scroll.scrollTo("rate.answer", anchor: .top)
                            outcome = true
                        }.accessibilityIdentifier("rates.jump")
                    }
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button(words(.done)) { focused = false }
                    }
                }
            }
        }
    }
    private var choices: some View {
        Section {
            Picker(words(.choice), selection: $input.basis) {
                ForEach(MoveCostLineBasis.billingUnits, id: \.self) { unit in
                    Text(words.label(unit)).tag(unit)
                }
            }.accessibilityIdentifier("rates.basis")
            Text(words.instructions(input.basis)).font(.subheadline)
            if input.basis.isTime {
                Picker(words(.timeRule), selection: $input.recording) {
                    ForEach(HourlyRecording.allCases, id: \.self) { rule in Text(words.recording(rule)).tag(rule) }
                }.accessibilityIdentifier("rates.recording")
                Text(words.help(input.recording)).font(.subheadline)
            }
        } footer: {
            Text(words(.changing))
        }
    }
    private var values: some View {
        Section {
            Text(words(.rateFormat)).font(.subheadline)
            field(words(.lowPrice), "rates.rateLow", $input.rate.low, currency: true)
            field(words(.highPrice), "rates.rateHigh", $input.rate.high, currency: true, optional: true)
            if input.basis.isTime { Text(words(.times)).font(.subheadline) }
            ForEach(input.fields, id: \.self) { key in
                field(
                    words.field(key, input.basis), "rates.\(String(describing: key))",
                    Binding(get: { input.values[key] ?? "" }, set: { input.values[key] = $0 }), optional: key.optional)
            }
        } header: {
            Text(words.label(input.basis))
        } footer: {
            Text(words(.optionalHigh) + (input.fields.isEmpty ? "" : " " + words(.unitsHint)))
        }
    }
    @ViewBuilder private var result: some View {
        switch Result(catching: { try input.calculate() }) {
        case .success(let result):
            Text(result.display).font(.title2).monospacedDigit()
                .accessibilityIdentifier("rates.result")
            Text(result.method(words)).textSelection(.enabled).accessibilityIdentifier("rates.method")
            if let apply {
                Button(editing ? "Update line" : "Add to option") {
                    apply(result.line)
                    dismiss()
                }
                .buttonStyle(HomerPrimaryButtonStyle())
                .accessibilityIdentifier("rates.apply")
            }
        case .failure(let error):
            if input.rate.low.isEmpty && input.rate.high.isEmpty {
                Text(words(.initial))
            } else {
                Label(words.issue(error, input: input), systemImage: "info.circle")
                    .foregroundStyle(HomerTheme.warning)
                    .accessibilityIdentifier("rates.problem")
            }
        }
    }
    private func field(
        _ name: String, _ id: String, _ value: Binding<String>, currency: Bool = false, optional: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.subheadline)
            TextField(optional ? words(.optional) : currency ? "USD" : words(.integer), text: value)
                .keyboard(
                    currency
                        ? (spanish || Locale.current.decimalSeparator == "," ? .numbersAndPunctuation : .decimalPad)
                        : .numberPad
                )
                .focused($focused)
                .monospacedDigit().frame(minHeight: 44)
                .accessibilityLabel(name + (optional ? ", " + words(.optionalValue) : ""))
                .accessibilityIdentifier(id)
        }
    }

    @ViewBuilder private var questions: some View {
        let distance = Int(miles)
        let valid =
            distance.map { (1...100_000).contains($0) } == true && miles.utf8.count <= 6
            && miles.utf8.allSatisfy { (48...57).contains($0) }
        let note = RateQuestions(route, miles: valid ? distance : nil, words: words)
        Section(words(.questions)) {
            Picker(words(.shipment), selection: $route) {
                Text(words(.unknown)).tag(MoveRoute.unknown)
                Text(words(.washington)).tag(MoveRoute.washington)
                Text(words(.interstate)).tag(MoveRoute.interstate)
                Text(words(.otherState)).tag(MoveRoute.otherState)
            }
            if route == .washington {
                field(words(.distance), "rates.distance", $miles, optional: true)
                if !miles.isEmpty && !valid {
                    Text(words(.badDistance)).foregroundStyle(HomerTheme.warning)
                }
            }
            Text(note.note)
            if let link = note.localTimeGuide {
                Link(words(.waTariff) + " ↗", destination: link).frame(minHeight: 44).accessibilityHint(words(.online))
            }
            if let link = note.guide {
                Link(words(route == .washington ? .waGuide : .usGuide) + " ↗", destination: link).frame(minHeight: 44)
                    .accessibilityHint(words(.online))
            }
        }
    }
}
