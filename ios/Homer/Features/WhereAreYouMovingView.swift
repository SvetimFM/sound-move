import HomerContracts
import HomerDomain
import SwiftUI

/// First-time flow. No address lookup until the person chooses it. A customer
/// at the truck can save a request before entering any other part of the move.
struct WhereAreYouMovingView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let householdID: UUID?
    let onMoveCreated: (UUID) -> Void

    @State private var origin = RouteDraft()
    @State private var destination = RouteDraft()
    @State private var days = OpeningDays()
    @State private var plan = OpeningPlan()
    @State private var choice: FirstStep = .inventory
    @State private var recording = false
    @State private var deliveryProblem = false
    @State private var timing = false
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    private enum FirstStep: String, CaseIterable {
        case inventory, plan, review, scan, estimate
        var option: (String, String, String) {
            switch self {
            case .inventory:
                ("Use my own list", "Scan a printed list, type, paste or import a file.", "list.bullet.clipboard")
            case .plan:
                ("Plan my move", "Build a checklist around how you’ll move.", "calendar")
            case .review:
                ("Keep a mover’s offer", "Save a PDF or written price, then compare it with others.", "doc.text")
            case .scan: ("Walk through my home", "Count from a photo or measure furniture on a supported LiDAR device.", "camera.viewfinder")
            case .estimate: ("Get a quick estimate", "Count common items for rough size and weight ranges.", "bolt")
            }
        }
        func start(_ plan: OpeningPlan) throws -> MoveOpening.Start {
            switch self {
            case .inventory: .inventory(.haveInventory)
            case .plan: try plan.start()
            case .review: .reviewMover
            case .scan: .inventory(.scanHome)
            case .estimate: .inventory(.quickEstimate)
            }
        }
    }

    @State private var isEditingRoute = false
    @State private var showTools = false
    @AccessibilityFocusState private var showProblem: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Check the mover. Plan the move.")
                        .font(HomerTheme.display).accessibilityAddTraits(.isHeader)
                    Text("Get prices in writing, and know what to do if they change.")
                        .foregroundStyle(HomerTheme.secondaryInk)
                }
                .fixedSize(horizontal: false, vertical: true)
                MoverCheckCard()
                UrgentHelpCard()
                SharedFileButton()
                VStack(alignment: .leading, spacing: 12) {
                    HomerSectionHeading(title: "Where are you moving?",
                                        detail: "Start with what you have. Both places and your date can wait.")
                    Divider()
                    intentMenu
                    if choice == .plan { firstPlan }
                    Divider()
                    route
                    if let errorMessage {
                        Text(errorMessage).font(.footnote).foregroundStyle(HomerTheme.danger)
                            .accessibilityFocused($showProblem)
                    }
                    Button(action: submit) {
                        if isSubmitting {
                            ProgressView("Creating your move…").tint(HomerTheme.surface)
                        } else {
                            Text(
                                choice == .plan
                                    ? "Make my plan" : choice == .review ? "Start with movers" : "Start my move"
                            ).frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(HomerPrimaryButtonStyle())
                    .accessibilityIdentifier("move.create")
                    .disabled(isSubmitting || (choice == .plan && plan.method == nil))
                    if choice == .inventory || choice == .scan || choice == .estimate {
                        ScannerCheckButton().disabled(isSubmitting)
                    }
                }
                .homerSurface()
                VStack(alignment: .leading, spacing: 6) {
                    HomerEyebrow(title: "Start with a record")
                    Button {
                        recording = true
                    } label: {
                        Label("Log an unexpected charge now", systemImage: "receipt").frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("move.quick-charge")
                    Button {
                        deliveryProblem = true
                    } label: {
                        Label("Record a delivery problem", systemImage: "shippingbox").frame(minHeight: 44)
                    }.accessibilityIdentifier("move.quick-release")
                    Button {
                        timing = true
                    } label: {
                        Label("Time the crew", systemImage: "clock").frame(minHeight: 44)
                    }.accessibilityIdentifier("move.quick-crew")
                    SeattleImportButton(hasSetup: hasSetup, onMoveCreated: onMoveCreated)
                    Divider()
                    Button {
                        showTools.toggle()
                    } label: {
                        expandable("More moving tools · Más herramientas", expanded: showTools)
                    }
                    .accessibilityIdentifier("move.tools")
                    .accessibilityValue(showTools ? "Expanded" : "Collapsed")
                    if showTools {
                        MovingHelpButton(spanish: true)
                        ChargeCheckButton()
                        ChargeCheckButton(spanish: true)
                        RateCalculatorButton()
                        TripButton()
                        StreetButton()
                        UtilitiesButton()
                        MailButton()
                        MailButton(spanish: true)
                        OvernightButton()
                        OvernightButton(spanish: true)
                        RentalWalkButton()
                        PackingReviewButton()
                        CleanoutButton()
                        WeightButton()
                        LossButton()
                        ProtectionButton()
                        HousingButton(spanish: false)
                        HousingButton(spanish: true)
                    }
                    PaperGuide()
                    OnlineToolsLink()
                }.multilineTextAlignment(.leading)
            }
            .homerContent()
        }
        .scrollDismissesKeyboard(.interactively)
        .homerScreen()
        .navigationTitle("Sound Move")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MovingHelpButton()
            }
        }
        .onChange(of: origin) { errorMessage = nil }
        .onChange(of: destination) { errorMessage = nil }
        .onChange(of: choice) { errorMessage = nil }
        .onChange(of: days) { errorMessage = nil }
        .openSheet(isPresented: $timing) {
            let first = origin.forRequest
            let last = destination.forRequest
            let omitted = first.omitted || last.omitted ? " · Incomplete details omitted" : ""
            let reviewed = days
            let route = "\(first.label) → \(last.label)" + (reviewed.summary.map { " · " + $0 } ?? "") + omitted
            CrewStartSheet(opening: route) { mark, part in
                let id = try environment.openMove(
                    in: householdID,
                    from: first.address(), to: last.address(), when: reviewed, start: .crew(mark, part: part))
                onMoveCreated(id)
            }
        }
        .openSheet(isPresented: $deliveryProblem) {
            QuickReportSheet(
                householdID: householdID,
                origin: origin.forRequest, destination: destination.forRequest, days: days,
                deliveryProblem: true, onMoveCreated: onMoveCreated)
        }
        .openSheet(isPresented: $recording) {
            QuickReportSheet(
                householdID: householdID,
                origin: origin.forRequest, destination: destination.forRequest,
                days: days, onMoveCreated: onMoveCreated)
        }
    }

    private var intentMenu: some View {
        let (title, detail, icon) = choice.option
        return VStack(alignment: .leading, spacing: 6) {
            HomerEyebrow(title: "First step")
            Menu {
                ForEach(FirstStep.allCases, id: \.self) { option in
                    Button {
                        choice = option
                    } label: {
                        Label(option.option.0, systemImage: choice == option ? "checkmark" : option.option.2)
                    }.accessibilityIdentifier("move.intent.\(option.rawValue)")
                }
            } label: {
                HStack(spacing: 12) {
                    Label(title, systemImage: icon).font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down").accessibilityHidden(true)
                }
                .multilineTextAlignment(.leading)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("First step")
            .accessibilityValue(title)
            .accessibilityHint("Choose a list, plan, mover review, room walkthrough or rough estimate.")
            .accessibilityIdentifier("move.first")
            Text(detail).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var firstPlan: some View {
        VStack(alignment: .leading, spacing: 4) {
            answer(
                "How will you move?", $plan.method,
                MovePlanSelectedMethod.allKnown.map { (Optional($0), $0.label) }, "move.method")
            if plan.method != nil {
                answer(
                    "Who packs?", $plan.packing,
                    [(.household, "My household"), (.mover, "Hired help"), (.shared, "We split it")], "move.packing")
                answer(
                    "What matters most?", $plan.priority,
                    [(.cost, "Lower cost"), (.convenience, "Less work"), (.timing, "Timing")], "move.priority")
                Text("Change these anytime in Timeline. No service is booked.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            } else {
                Text("Pick a method to start. You can compare options later.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
        }
    }

    private func answer<Value: Hashable & Sendable>(
        _ label: String, _ value: Binding<Value>,
        _ options: [(Value, String)], _ id: String
    ) -> some View {
        let selected = options.first { $0.0 == value.wrappedValue }?.1 ?? "Choose…"
        return Menu {
            ForEach(options.indices, id: \.self) { i in
                let option = options[i]
                Button {
                    value.wrappedValue = option.0
                } label: {
                    if option.0 == value.wrappedValue {
                        Label(option.1, systemImage: "checkmark")
                    } else {
                        Text(option.1)
                    }
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.subheadline).foregroundStyle(HomerTheme.ink)
                HStack(spacing: 8) {
                    Text(selected).font(.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down").accessibilityHidden(true)
                }
            }
            .frame(minHeight: 52)
            .multilineTextAlignment(.leading)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .accessibilityValue(selected)
        .accessibilityIdentifier(id)
    }

    private func expandable(_ title: String, expanded: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: expanded ? "chevron.up" : "chevron.down").accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private var hasSetup: Bool {
        origin != RouteDraft() || destination != RouteDraft() || days.hasDate || choice != .inventory
            || plan != OpeningPlan()
    }

    private var unfinishedAddress: Bool {
        origin.full && origin.address == nil || destination.full && destination.address == nil
    }

    private var pair: RouteSuggestion? {
        guard !origin.full, !destination.full else { return nil }
        return RouteSuggestion(
            from: origin.city, state: origin.state, to: destination.city, destinationState: destination.state)
    }

    @ViewBuilder private var route: some View {
        Button {
            isEditingRoute.toggle()
        } label: {
            expandable("Places and dates (optional)", expanded: isEditingRoute)
        }
        .disabled(unfinishedAddress)
        .accessibilityIdentifier("move.route")
        .accessibilityValue(isEditingRoute ? "Expanded" : "Collapsed")
        if isEditingRoute {
            Text("Use a city and state, or paste both in Moving from, like Seattle, WA → Tacoma, WA.")
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            RouteFields(label: "Moving from", draft: $origin)
            Divider()
            RouteFields(label: "Moving to", draft: $destination)
            if unfinishedAddress {
                Text("Finish the full address or choose city and state to close this section.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
        }
        if let pair {
            Text("\(pair.from.label) → \(pair.to.label)").font(.headline)
            Button("Use both cities") {
                guard pair == self.pair else { return }
                origin = RouteDraft(pair.from)
                destination = RouteDraft(pair.to)
                errorMessage = nil
            }
            .frame(minHeight: 44)
            .accessibilityIdentifier("move.accept-cities")
        } else if let from = try? origin.value(), let to = try? destination.value() {
            if origin != RouteDraft() || destination != RouteDraft() {
                Text("\(from.shortLabel) → \(to.shortLabel)").font(.subheadline.weight(.medium))
                    .privacySensitive()
            }
            if isEditingRoute {
                Text(MoveRoute(from: from, to: to).firstCheck)
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
        } else if !unfinishedAddress {
            Text("Check the cities and states. Enter one city per field or leave it open.")
                .font(.footnote).foregroundStyle(HomerTheme.warning)
        }
        if isEditingRoute {
            Divider()
            whenSection
        } else if let summary = days.summary {
            Label(summary, systemImage: "calendar")
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        }
    }

    private var whenSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("I have a pickup day", isOn: $days.hasDate).accessibilityIdentifier("move.wants-day")
            if days.hasDate {
                DatePicker(
                    "Pickup day",
                    selection: Binding(
                        get: { days.selected.noon() }, set: { days.selected = .civil($0) }), displayedComponents: .date
                )
                .accessibilityIdentifier("move.pickup")
                if dynamicTypeSize.isAccessibilitySize {
                    flexibilityPicker.pickerStyle(.menu)
                } else {
                    flexibilityPicker.pickerStyle(.segmented)
                }
                if let date = days.exactDay {
                    Toggle("Delivery on \(date.human) too", isOn: $days.sameDay)
                        .accessibilityIdentifier("move.same-day")
                    Text(
                        days.sameDay
                            ? "For planning only. You can change either day later in Timeline."
                            : "Delivery stays open. You can set a different day in Timeline."
                    )
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                } else {
                    Text("Delivery stays open. Choose Exact to plan both for one day.")
                        .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }
            }
        }
    }

    private var flexibilityPicker: some View {
        Picker("Pickup flexibility", selection: $days.flexibility) {
            Text("Around this date").tag(DateWindowFlexibility.flexible)
            Text("Exact").tag(DateWindowFlexibility.exact)
        }
    }

    private func submit() {
        guard !isSubmitting else { return }
        guard pair == nil else {
            isEditingRoute = true
            errorMessage = "Choose Use both cities or enter one city per field."
            showProblem = true
            return
        }
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            errorMessage = nil
            let id = try environment.openMove(
                in: householdID,
                from: origin.value(), to: destination.value(), when: days, start: choice.start(plan))
            onMoveCreated(id)
        } catch {
            if error is MoveAddressError || unfinishedAddress { isEditingRoute = true }
            errorMessage = MoveWorkspace.message(error)
            showProblem = true
        }
    }
}

private struct QuickReportSheet: View {
    @Environment(AppEnvironment.self) private var app
    let householdID: UUID?
    let onMoveCreated: (UUID) -> Void
    @State private var amount = ""
    @State private var reason = ""
    @State private var entry = ReleaseInput()
    let deliveryProblem: Bool
    @State private var from: RouteDraft
    @State private var to: RouteDraft
    @State private var useDate = true
    let omitted: Bool
    let days: OpeningDays

    init(
        householdID: UUID?, origin: RequestStop, destination: RequestStop, days: OpeningDays,
        deliveryProblem: Bool = false,
        onMoveCreated: @escaping (UUID) -> Void
    ) {
        self.householdID = householdID
        self.deliveryProblem = deliveryProblem
        self.onMoveCreated = onMoveCreated
        self.days = days
        omitted = origin.omitted || destination.omitted
        _from = State(initialValue: RouteDraft(origin))
        _to = State(initialValue: RouteDraft(destination))
    }

    var body: some View {
        let first = from.forRequest
        let last = to.forRequest
        MoveEditor(
            title: deliveryProblem ? "Delivery problem" : "Unexpected charge",
            button: deliveryProblem ? "Save report" : "Log request",
            enabled: deliveryProblem ? entry.kind != nil : !amount.isEmpty,
            save: {
                let start: MoveOpening.Start
                if deliveryProblem {
                    start = .release(try entry.report())
                } else {
                    guard let value = try MoveMoney.parse(amount) else { throw MoveInputError.noAmount }
                    start = .extra(value, reason: reason)
                }
                let id = try app.openMove(
                    in: householdID,
                    from: first.address(), to: last.address(), when: useDate ? days : OpeningDays(), start: start)
                onMoveCreated(id)
            }
        ) {
            if deliveryProblem {
                ReleaseFields(entry: $entry, offers: [])
            } else {
                Section {
                    TextField("Extra requested in USD", text: $amount).keyboard(.decimalPad)
                        .accessibilityIdentifier("request.amount")
                    TextField("What did they say? (optional)", text: $reason, axis: .vertical)
                        .accessibilityIdentifier("request.note")
                } footer: {
                    Text(
                        "This logs a request with the current time in a new move. Record any payment separately. Leave out payment details and access codes."
                    )
                }
            }
            Section("Route to save") {
                Text("\(first.label) → \(last.label)").accessibilityIdentifier("request.route")
                if first.omitted || last.omitted {
                    Label(
                        "Some entries are incomplete. Only the route shown above will be saved.",
                        systemImage: "info.circle"
                    )
                    .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                } else if omitted {
                    Text("Only recognized city and state details carried over. You can add missing details later.")
                        .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                }
                DisclosureGroup("Edit city or state") {
                    RouteFields(label: "Moving from", draft: $from, cityOnly: true)
                    RouteFields(label: "Moving to", draft: $to, cityOnly: true)
                }
                if let summary = days.summary { Toggle("Keep · \(summary)", isOn: $useDate) }
                Text("No street address or coordinates are saved here.").font(.footnote).foregroundStyle(
                    HomerTheme.secondaryInk)
            }
            if deliveryProblem {
                Text(
                    "This creates a new move. Open Issues to add a response or prepare a written request. Nothing is sent or filed."
                )
            }
            Section("Ask for a written explanation") {
                Text(TruckGuide()[deliveryProblem ? .heldRequest : .higherRequest])
                    .textSelection(.enabled)
            }
        }
    }
}

extension AppEnvironment {
    fileprivate func openMove(
        in expected: UUID?, from: Address, to: Address, when: OpeningDays, start: MoveOpening.Start
    ) throws -> UUID {
        guard householdLookupStatus == .idle, let h = try store.household()?.id, h == expected, h == household?.id
        else {
            throw SeattleFileError.account
        }
        let result = try MoveOpening(
            household: h, origin: from, destination: to, date: when.pickup, sameDay: when.delivery, start: start,
            context: context())
        try store.saveOpening(result)
        triggerSync()
        return result.id
    }
}
