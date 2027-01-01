import HomerContracts
import HomerDomain
import SwiftUI

struct CrewComparisonView: View {
    let review: CrewReview
    var details = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HomerSectionHeading(title: review.time == nil ? "Before comparing" : "Time charge")
            if details, review.log.bill != .blank {
                DisclosureGroup("Entered terms and bill") {
                    ForEach(review.termsFields, id: \.title) { field in
                        DetailPair(name: field.title, value: field.value).padding(.vertical, 3)
                    }
                }
            }
            ForEach(review.breakdown, id: \.title) { field in
                DetailPair(name: field.title, value: field.value).monospacedDigit()
            }
            if review.price != nil { Text(review.writtenRate).font(.subheadline) }
            if !review.questions.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(review.questions, id: \.self) { Label($0, systemImage: "questionmark.circle") }
                }.font(.subheadline).foregroundStyle(HomerTheme.warning)
            }
            Text(CrewReview.caution).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }.homerSurface()
    }
}

struct CrewTermsEditor: View {
    let work: MoveWorkspace
    let series: CrewSeries
    let log: CrewShift
    let rate: CrewRate?
    @State private var checked = false
    @State private var part: CrewShiftPart
    @State private var offer: UUID?
    @State private var values: CrewBillInput

    init(work: MoveWorkspace, series: CrewSeries, review: CrewReview, rate: CrewRate? = nil) {
        self.rate = rate
        self.work = work
        self.series = series
        let s = review.log
        log = s
        _part = State(initialValue: s.part)
        _offer = State(initialValue: s.offerId)
        _values = State(initialValue: rate?.draft(for: s) ?? .init(s.bill))
    }

    private func revision() throws -> CrewChange {
        .details(part, offer: offer, terms: try values.terms())
    }

    var body: some View {
        let preview = Result {
            guard series.matches(work.board) else { throw CrewError.stale }
            if let rate, !work.board.crewRates(for: log).contains(rate) { throw CrewError.changedRate }
            return try CrewReview(log.applying(revision()))
        }
        MoveEditor(
            title: "Time charge", enabled: canSave(preview),
            save: {
                if let rate {
                    try work.save(.crew(.reuse(series, rate: rate, terms: values.terms(), checked: checked)))
                } else {
                    try work.save(.crew(.edit(series, revision())))
                }
            }
        ) {
            if let rate {
                Section("From planning") {
                    Text(rate.title).font(.headline)
                    Text(rate.detail)
                    if let offer { Text(work.board.crewOffer(offer)).font(.subheadline) }
                    Text(
                        "Only the hourly rate, time rule and minimum carry over. Check them against the original. Saving keeps an independent entry even if the plan changes."
                    ).font(.footnote)
                    if case .failure(let error) = preview, let cause = error as? CrewError,
                        cause == .changedRate || cause == .stale
                    {
                        Text(cause.localizedDescription).foregroundStyle(HomerTheme.warning)
                    } else {
                        Toggle("I checked these terms for this shift.", isOn: $checked).accessibilityIdentifier(
                            "crew.checkedRate")
                    }
                }
            } else {
                Section {
                    Text(
                        "Use one base rate for this shift. Leave anything unknown blank. For time, enter whole minutes, 3:30 or 3.5 h."
                    )
                    .font(.subheadline)
                    Picker("Part of the job", selection: $part) {
                        ForEach(CrewShiftPart.allKnown, id: \.self) { Text($0.label).tag($0) }
                    }
                    if offer != nil || !work.board.offers.isEmpty {
                        Picker("Link this version", selection: $offer) {
                            Text("No link").tag(UUID?.none)
                            ForEach(work.board.offers) { row in
                                if row.value.kind != .proposed {
                                    Text(work.board.crewOffer(row.id))
                                        .tag(Optional(row.id))
                                }
                            }
                            if let offer, !work.board.offers.contains(where: { $0.id == offer }) {
                                Text("Version removed · review").tag(Optional(offer))
                            }
                        }.pickerStyle(.navigationLink)
                    }
                } footer: {
                    Text("Linking keeps the exact offer. Check these terms against your own copy.")
                }
            }
            Section {
                if rate == nil {
                    Picker("Time rule", selection: $values.recording) {
                        ForEach(CrewBillRecording.allKnown, id: \.self) { Text($0.label).tag($0) }
                    }.accessibilityIdentifier("crew.rule")
                    if values.recording == .up {
                        field("Increment in minutes", "increment", $values.increment, .numberPad)
                    }
                    if values.recording != .unknown {
                        Text(values.recording.rule.note).font(.footnote)
                    }
                    field("Minimum time", "minimum", $values.minimum)
                } else {
                    Text("For time, use whole minutes, 3:30 or 3.5 h. Leave anything unknown blank.").font(.subheadline)
                }
                field("Extra travel outside this log", "outside", $values.outside)
            } header: {
                Text("Written terms")
            } footer: {
                Text(
                    "Use 0 for none. Exclude drive minutes already in your log. Keep separate trip prices out of this calculation."
                )
            }
            Section {
                Picker("Driving", selection: $values.drive) {
                    ForEach(CrewBillDrive.allKnown, id: \.self) { Text($0.label).tag($0) }
                }.accessibilityIdentifier("crew.drive")
                Picker("Waiting", selection: $values.wait) {
                    ForEach(CrewBillWait.allKnown, id: \.self) { Text($0.label).tag($0) }
                }.accessibilityIdentifier("crew.wait")
            } header: {
                Text("Inside this log")
            } footer: {
                Text(
                    "Crew breaks are excluded. Uncertain driving or waiting shows a range. Missed intervals require a time record before comparing."
                )
            }
            if rate == nil || values.basis == .worker {
                Section {
                    if rate == nil {
                        Picker("Who does it cover?", selection: $values.basis) {
                            ForEach(CrewBillBasis.allKnown, id: \.self) { Text($0.label).tag($0) }
                        }.accessibilityIdentifier("crew.basis")
                        field("Hourly rate in USD", "rate", $values.rate, .decimalPad)
                    }
                    if values.basis == .worker {
                        Toggle("Crew size changed", isOn: $values.varies)
                        if !values.varies { field("Workers at this rate", "workers", $values.workers, .numberPad) }
                    }
                } header: {
                    Text(rate == nil ? "Hourly rate" : "Crew size")
                } footer: {
                    Text(
                        rate == nil
                            ? "Changing the rate basis clears the hourly price and count. Varying per-person work needs an itemized bill."
                            : "Enter the actual worker count at this rate. Ask for a breakdown if the crew changed."
                    )
                }
            }
            Section {
                field("Billed time", "minutes", $values.chargedMinutes)
                field("Base time charge in USD", "amount", $values.chargedAmount, .decimalPad)
            } header: {
                Text("As shown on the bill")
            } footer: {
                Text("Leave out tips, fees and separate charges. Saving these figures does not record a payment.")
            }
            Section("Preview") {
                switch preview {
                case .success(let check):
                    CrewComparisonView(review: check, details: false)
                case .failure(let error):
                    Text(MoveWorkspace.message(error)).foregroundStyle(HomerTheme.danger)
                }
            }
        }
    }

    private func canSave(_ preview: Result<CrewReview, Error>) -> Bool {
        if rate != nil && !checked { return false }
        if case .success(let value) = preview { return value.log != log }
        return false
    }

    private func field(_ label: String, _ key: String, _ text: Binding<String>, _ keyboard: UIKeyboardType = .default)
        -> some View
    {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.caption).foregroundStyle(HomerTheme.secondaryInk)
            TextField("Unknown", text: text)
                .keyboard(keyboard).autocorrectionDisabled().textInputAutocapitalization(.never)
                .accessibilityLabel(label).accessibilityIdentifier("crew." + key)
        }
    }
}
