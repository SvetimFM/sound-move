import HomerContracts
import HomerDomain
import SwiftUI

/// An in-memory comparison until the resident chooses a method and saves.
/// All options use the same dated snapshot. Saving checks it a second time.
struct PlanSheet: View {
    let work: MoveWorkspace
    @State private var choice: MethodChoice
    @State private var showingLimits: Bool

    init(work: MoveWorkspace) {
        self.work = work
        let draft = MethodChoice(work.board, now: Date())
        _choice = State(initialValue: draft)
        _showingLimits = State(initialValue: draft.recheckPlacement || work.board.plan?.preferences != nil)
    }

    var body: some View {
        let advice = choice.comparison
        MoveEditor(
            title: "Ways to move", button: "Save plan", enabled: choice.canApply,
            save: {
                try work.save(.chooseMethod(choice))
            }
        ) {
            priorities
            summary(advice)
            ForEach(advice.options) { option in
                PlanOptionSection(
                    option: option, method: $choice.method,
                    suggested: option.id == advice.focus, compare: choice.hasPrices)
            }
            if choice.dropsOffer { changingMethod }
            if !advice.unresolved.isEmpty {
                Section("Review versions in Compare moving costs") {
                    ForEach(advice.unresolved) { issue in Text(issue.name) }
                }
            }
            Section {
                if let method = choice.method {
                    if choice.methodAllowed {
                        Label(method.label, systemImage: "checkmark.circle")
                    } else {
                        Label("Choose another method or review your answers.", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(HomerTheme.warning)
                    }
                    if choice.dropsOffer && !choice.releaseOffer {
                        Text("Confirm the change to your selected mover above.").foregroundStyle(HomerTheme.warning)
                    }
                } else {
                    Text("Choose a method above, then tap Save plan.")
                }
            } header: {
                Text("Your choice")
            } footer: {
                Text(
                    "Saving keeps your answers, updates the timeline and leaves existing records intact. It doesn’t contact a provider, book or cancel a service."
                )
            }
        }
    }

    private var priorities: some View {
        Section {
            Picker("What matters most?", selection: $choice.answers.priority) {
                Text("Lower cost").tag(MovePlanSelectedPriority.cost)
                Text("Less work").tag(MovePlanSelectedPriority.convenience)
                Text("Timing").tag(MovePlanSelectedPriority.timing)
            }.accessibilityIdentifier("methods.priority")
            Picker("Who packs?", selection: $choice.answers.packing) {
                Text("My household").tag(MovePlanSelectedPacking.household)
                Text("Hired help").tag(MovePlanSelectedPacking.mover)
                Text("We split it").tag(MovePlanSelectedPacking.shared)
            }.accessibilityIdentifier("methods.packing")
            DisclosureGroup(isExpanded: $showingLimits) {
                answer("Can you or a helper drive the load?", "driver", $choice.answers.canDrive)
                answer("Have a suitable vehicle you could use?", "vehicle", $choice.answers.vehicle)
                answer("Room and permission for a container at both homes?", "placement", $choice.answers.placement)
                if choice.recheckPlacement && choice.answers.placement == nil {
                    Text("At least one address changed. Check both locations again.")
                        .font(.footnote).foregroundStyle(HomerTheme.warning)
                }
                answer("Need paid loading and unloading?", "loading", $choice.answers.hiredLoading)
                answer("Need specific pickup and delivery days?", "dates", $choice.answers.firmDays)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Spending limit in USD").font(.subheadline)
                    TextField("Optional", text: $choice.answers.budgetText)
                        .keyboard(.decimalPad)
                        .accessibilityLabel("Spending limit in dollars")
                        .accessibilityIdentifier("methods.limit")
                    if !choice.answers.budgetIsValid {
                        Text("Use dollars and up to two decimal places.").font(.footnote).foregroundStyle(
                            HomerTheme.warning)
                    }
                }
            } label: {
                Label("Driver, loading, dates and budget", systemImage: "slider.horizontal.3")
            }
            .accessibilityElement(children: .contain).accessibilityIdentifier("methods.limits")
        } header: {
            Text("Your priorities")
        } footer: {
            Text("Answer what you know. Compare the work even if you don’t have prices yet.")
        }
    }

    private func answer(_ label: String, _ key: String, _ value: Binding<Bool?>) -> some View {
        Picker(label, selection: value) {
            Text("Unsure").tag(Bool?.none)
            Text("Yes").tag(Bool?.some(true))
            Text("No").tag(Bool?.some(false))
        }.accessibilityIdentifier("methods." + key)
    }

    private func summary(_ advice: MethodComparison) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text(advice.title).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("methods.reason")
                Text(advice.explanation)
                Text(choice.dates).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            }
            ForEach(Array(advice.priorWarnings.prefix(3).enumerated()), id: \.offset) { _, concern in
                Label(concern, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning)
            }
            if choice.hasReservations {
                Text("Your existing reservations stay on the timeline. Check them separately if you switch.")
                    .font(.footnote)
            }
        } footer: {
            Text(
                choice.hasPrices
                    ? "Only reviewed, comparable figures appear here. See Compare moving costs for each calculation and any open checks."
                    : "Use Compare moving costs to add actual quotes, rates and charges.")
        }
    }

    private var changingMethod: some View {
        Section {
            if let dates = choice.newDates {
                Text("Dates without this offer").font(.headline)
                Text(dates)
            }
            Toggle("Clear my selected mover and keep the offer on file", isOn: $choice.releaseOffer)
                .accessibilityIdentifier("methods.release")
        } header: {
            Text("If you switch")
        } footer: {
            Text(
                "This only changes the plan in Sound Move. Your agreement, payments and reservations stay on file. Check deadlines with the provider."
            )
        }
    }
}

private struct PlanOptionSection: View {
    let option: MethodOption
    @Binding var method: MovePlanSelectedMethod?
    let suggested: Bool
    let compare: Bool

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                if suggested { HomerEyebrow(title: "Check first") }
                Text(option.id.label).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
                Text(option.work)
                if let price = option.display {
                    Text(price).font(.headline).monospacedDigit()
                    Text(
                        option.prices.count == 1
                            ? option.prices[0].name : "Range across \(option.prices.count) reviewed options"
                    )
                    .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                } else if compare {
                    Text(option.prices.isEmpty ? "No cost option yet" : "Cost review needed")
                        .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                }
                if let limit = option.limit.detail {
                    Text(limit).font(.subheadline)
                        .foregroundStyle(option.limit == .within ? HomerTheme.secondaryInk : HomerTheme.warning)
                }
                ForEach(option.blocked, id: \.self) { problem in
                    Label(problem, systemImage: "minus.circle").foregroundStyle(HomerTheme.warning)
                }
                ForEach(option.unknown, id: \.self) { question in
                    Label(question, systemImage: "questionmark.circle").font(.subheadline)
                }
            }
            DisclosureGroup("What to check") {
                ForEach(option.checks, id: \.self) { question in
                    Text(question).font(.subheadline)
                }
                ForEach(option.prices) { price in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(price.name).font(.headline)
                        if let amount = price.amount {
                            Text(TransportBudget.Comparison.display(amount)).monospacedDigit()
                        }
                        if let gap = price.gap { Text(gap).foregroundStyle(HomerTheme.warning) }
                    }.font(.subheadline)
                }
            }
            if option.available {
                Button {
                    method = option.id
                } label: {
                    Label(
                        method == option.id ? "Selected" : "Choose this method",
                        systemImage: method == option.id ? "checkmark.circle.fill" : "circle"
                    )
                    .frame(minHeight: 44)
                }
                .accessibilityLabel((method == option.id ? "Selected · " : "Choose · ") + option.id.label)
                .accessibilityIdentifier("methods.choose." + option.id.rawValue)
                .accessibilityAddTraits(method == option.id ? .isSelected : [])
            }
        }
    }
}
