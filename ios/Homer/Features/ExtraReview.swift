import HomerContracts
import HomerDomain
import SwiftUI

/// This sheet offers no switch to a payment, expense or refund. A later
/// actual payment needs its own separate entry in Charges & payments.
struct ExtraReview: View {
    let work: MoveWorkspace
    let hint: IncomingExtra
    let commit: MessageCommit
    @State private var amount: String
    @State private var volume: String
    @State private var weight: String
    @State private var offerID: UUID?
    @State private var accepted: ExtraDecision?

    init(work: MoveWorkspace, hint: IncomingExtra, commit: MessageCommit) {
        self.work = work
        self.hint = hint
        self.commit = commit
        _amount = State(initialValue: MoveMoney.input(hint.amount))
        _volume = State(initialValue: hint.volume)
        _weight = State(initialValue: hint.weight)
    }

    private func review() throws -> ExtraDecision {
        guard let amount = try MoveMoney.parse(amount), amount.amountCents > 0 else { throw MoveInputError.noAmount }
        return hint.decision(on: work.board, amount: amount, offerID: offerID,
                             measurement: try ShipmentReading.parse(volume: volume, weight: weight))
    }

    var body: some View {
        let preview = try? review()
        MoveEditor(title: "Extra request", button: "Log request", enabled: accepted != nil && accepted == preview, save: {
            guard let accepted, accepted == (try review()) else { throw MessageInputError.stale }
            try commit.verify(work)
            try work.save(accepted.action, measurement: accepted.measurement)
            commit.saved()
        }) {
            Section {
                Text("Line \(hint.line) · \(MoveMoney.display(hint.amount))").font(.headline)
                TextField("Extra amount in USD", text: $amount).keyboard(.decimalPad)
                Picker("Applies to", selection: $offerID) {
                    Text("No linked offer").tag(UUID?.none)
                    ForEach(work.board.offers.filter { $0.value.kind != .proposed }) { row in
                        Text(work.board.reference(row)).tag(Optional(row.id))
                    }
                }
            } footer: {
                Text("Check that this is the additional amount. Leave out deposits, balances, totals and payments.")
            }
            Section("New size claimed, if any") {
                if let line = hint.volumeLine { Text("Line \(line) · \(hint.volume) ft³").font(.footnote) }
                if let line = hint.weightLine { Text("Line \(line) · \(hint.weight) lb").font(.footnote) }
                StatedSize(volume: $volume, weight: $weight)
            }
            if let preview {
                if !preview.similar.isEmpty {
                    Section("Already recorded for this amount") {
                        ForEach(work.board.charges.filter { preview.similar.contains($0.id) }) { charge in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(charge.value.reason)
                                Text(work.board.reference(for: charge.value.offerId))
                                Text(charge.occurredAt, format: .dateTime.month().day().year().hour().minute()).font(.subheadline)
                            }
                        }
                        Text("Cancel if this is the same request. Logging it again creates another issue.")
                            .foregroundStyle(HomerTheme.warning)
                    }
                }
                Section {
                    DetailPair(name: "New request", value: MoveMoney.display(preview.amount))
                    Toggle(preview.similar.isEmpty ? "I checked this extra request" : "This is a separate request for the same amount",
                           isOn: Binding(get: { accepted == preview }, set: { accepted = $0 ? preview : nil }))
                        .accessibilityIdentifier("message.extra.confirm")
                } footer: {
                    Text("This opens an issue. You can ask for an itemization from Charges & payments. The amount you paid stays the same.")
                }
            } else if case .failure(let error) = Result(catching: { try review() }) {
                Section { Text(MoveWorkspace.message(error)).foregroundStyle(HomerTheme.warning) }
            }
        }
        .onChange(of: preview) { accepted = nil }
    }
}
