import HomerContracts
import HomerDomain
import SwiftUI

struct CostEditor: View {
    let work: MoveWorkspace
    @State var draft: CostDraft
    @State private var pricing: PriceTarget?
    @State private var removing: Int?

    private struct PriceTarget: Identifiable {
        let id = UUID()
        var index: Int?
        var line: MoveCostLine?
    }

    var body: some View {
        let board = work.board
        let changes = draft.differences(on: board)
        let editing = !draft.copy && draft.source != nil
        MoveEditor(title: editing ? "Revise option" : "New cost option",
                   enabled: draft.title.trimmedValue != nil && changes.isEmpty && (!draft.resolving || draft.reviewedAlternatives),
                   save: { try work.save(.saveCost(draft)) }) {
            if draft.resolving, let group = draft.source {
                Section {
                    Text("Start with one version. Include the parts you want to keep from the others. Saving will replace all versions below in the comparison.")
                    ForEach(group.heads) { version in
                        if version.id == draft.versionID { Text("Starting version").font(.headline) }
                        CostVersionView(version: version, board: board)
                    }
                    Toggle("I reviewed the competing versions", isOn: $draft.reviewedAlternatives)
                } header: { Text("Household changes") }
            }
            if !changes.isEmpty {
                Section {
                    ForEach(changes, id: \.self) { text in
                        Label(text, systemImage: "arrow.clockwise").foregroundStyle(HomerTheme.warning)
                    }
                    if let date = board.pickup { DetailPair(name: "Pickup", value: date.dates(showYear: true)) }
                    if let date = board.delivery { DetailPair(name: "Delivery", value: date.dates(showYear: true)) }
                    DetailPair(name: "Moving inventory lines", value: String(board.moving.count))
                    ForEach(board.requirements?.value.locations ?? [], id: \.self) { Text($0) }
                    Button("Use current move and recheck costs") { draft.recheck(board) }
                        .accessibilityIdentifier("costs.recheck")
                } header: { Text("Inputs changed") } footer: {
                    Text("Review your written prices again. Rechecking clears coverage checks and keeps your own rates. You choose which offers and reservations to keep.")
                }
            }
            Section {
                TextField("Name this option", text: $draft.title)
                    .accessibilityLabel("Option name").accessibilityIdentifier("costs.title")
                Picker("Method", selection: $draft.method) {
                    ForEach(MoveCostSheetMethod.allKnown, id: \.self) { Text($0.label).tag($0) }
                }.pickerStyle(.inline)
                Text(draft.method.tradeoff).font(.subheadline)
            } header: { Text("Option") } footer: {
                Text("For example, Weekend van. Leave out addresses, phone numbers and codes. Save unfinished options to check later.")
            }
            sourceFields(board)
            priceFields
            if changes.isEmpty {
                summary(board)
                coverage
            }
        }
        .openSheet(item: $pricing) { target in
            RateCalculator(route: board.route, line: target.line) { line in
                if let i = target.index {
                    if draft.lines.indices.contains(i) { draft.lines[i] = line }
                } else { draft.lines.append(line) }
            }
        }
    }

    @ViewBuilder private func sourceFields(_ board: MoveBoard) -> some View {
        let offers = board.latestCostOffers
        if !offers.isEmpty || draft.offerID != nil {
            Section {
                if let id = draft.offerID, !offers.contains(where: { $0.id == id }) {
                    Text("Earlier or unavailable · " + board.reference(for: id)).foregroundStyle(HomerTheme.warning)
                    Button("Remove earlier offer") { draft.offerID = nil }
                }
                ForEach(offers) { row in
                    let review = ScopeReview(board, offer: row)
                    Toggle(isOn: Binding(get: { draft.offerID == row.id }, set: { selected in
                        draft.offerID = selected ? row.id : nil
                    })) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(board.reference(row))
                            Text("With known service charges · " + review.arithmetic).font(.subheadline)
                        }
                    }
                }
            } header: { Text("Include one offer") } footer: {
                Text("Select an offer to include its price and separately priced services. A deposit credited to the price stays inside that total.")
            }
        }
        let missing = draft.reservations.subtracting(board.reservations.map(\.id))
        if !board.reservations.isEmpty || !missing.isEmpty {
            Section {
                if !missing.isEmpty {
                    Label("\(missing.count) selected bookings are earlier versions or unavailable.", systemImage: "exclamationmark.circle")
                        .foregroundStyle(HomerTheme.warning)
                    Button("Remove unavailable bookings") { draft.reservations.subtract(missing) }
                }
                ForEach(board.reservations) { row in
                    let t = row.value.terms
                    Toggle(isOn: Binding(get: { draft.reservations.contains(row.id) }, set: { yes in
                        if yes { draft.reservations.insert(row.id) } else { draft.reservations.remove(row.id) }
                    })) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(t.vendor + " · " + t.kind.label)
                            Text([MoveMoney.display(t.total), t.startWindow?.dates(showYear: true)]
                                .compactMap { $0 }.joined(separator: " · ")).font(.subheadline)
                        }
                    }
                }
            } header: { Text("Include reservations") } footer: {
                Text("Check what each booking covers. Leave out anything already in the offer.")
            }
        }
    }

    private var priceFields: some View {
        Section {
            ForEach(Array(draft.lines.enumerated()), id: \.offset) { index, line in
                VStack(alignment: .leading, spacing: 4) {
                    if let result = try? CostCalculation(line) {
                        DetailPair(name: result.heading, value: result.display)
                        Text(result.method).font(.subheadline)
                    } else { Text("Review this price.").foregroundStyle(HomerTheme.warning) }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 18) { editControls(line, index) }
                        VStack(alignment: .leading) { editControls(line, index) }
                    }.buttonStyle(.borderless)
                }
            }
            if draft.lines.count < 30 {
                Button { pricing = PriceTarget() } label: {
                    Label("Add a price or rate", systemImage: "plus")
                }.accessibilityIdentifier("costs.add-price")
            }
        } header: { Text("Prices outside those totals") } footer: {
            Text("Use one entry per shift or billing rule. Include unloading, returns and other extras. Use a written zero for free help.")
        }
        .confirmationDialog("Remove this line from the option?", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { i in
                Button("Remove line", role: .destructive) {
                    if draft.lines.indices.contains(i) { draft.lines.remove(at: i) }
                }
                Button("Cancel", role: .cancel) {}
            }
    }

    @ViewBuilder private func editControls(_ line: MoveCostLine, _ index: Int) -> some View {
        Button("Edit") { pricing = PriceTarget(index: index, line: line) }
            .frame(minHeight: 44).accessibilityLabel("Edit price \(index + 1)")
        if draft.lines.count < 30 {
            Button("Use again") { pricing = PriceTarget(line: line) }
                .frame(minHeight: 44).accessibilityLabel("Use price \(index + 1) for another line")
        }
        Button("Remove", role: .destructive) { removing = index }
            .frame(minHeight: 44).accessibilityLabel("Remove price \(index + 1)")
    }

    @ViewBuilder private func summary(_ board: MoveBoard) -> some View {
        Section("Your figures") {
            switch Result(catching: { try CostSubtotal(draft.sheet, board: board) }) {
            case .failure(let error):
                Text(MoveWorkspace.message(error)).foregroundStyle(HomerTheme.warning)
            case .success(let subtotal):
                CostTotalView(subtotal: subtotal)
                ForEach(Array(subtotal.open.enumerated()), id: \.offset) { _, item in
                    Text(item).font(.subheadline).foregroundStyle(HomerTheme.warning)
                }
            }
        }
    }

    private var coverage: some View {
        Section {
            Text("Check a cost area only when you have counted it once, confirmed it’s included or established it doesn’t apply.")
            ForEach(MoveCostCategory.allKnown, id: \.self) { area in
                Toggle(area.label, isOn: Binding(get: { draft.checked.contains(area) }, set: { yes in
                    if yes { draft.checked.insert(area) } else { draft.checked.remove(area) }
                })).accessibilityIdentifier("costs.coverage." + area.rawValue)
            }
            if draft.allChecked {
                Toggle("I checked the same belongings, access, dates and services without counting anything twice.",
                       isOn: $draft.aligned).accessibilityIdentifier("costs.aligned")
            }
        } header: { Text("Check coverage") } footer: {
            Text("Unchecked costs stay open. Changing a rate or a selected source reopens its checks.")
        }
    }
}
