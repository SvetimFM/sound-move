import HomerContracts
import HomerDomain
import SwiftUI

struct TransportView: View {
    let work: MoveWorkspace
    @State private var editPlan = false
    @State private var adding = false

    var body: some View {
        let board = work.board
        let sizing = EquipmentSizing(board)
        VStack(alignment: .leading, spacing: 12) {
            HomerSectionHeading(title: "Do it yourself or use containers", detail: sizing.guidance)
            if let band = sizing.band {
                Text(band.range).font(.title3).monospacedDigit()
                Text(band.basis).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                Text("Assumes 75–85% usable space. Low planning confidence. Check payload and clearances separately.")
                    .font(.footnote)
            }
            NavigationLink { EquipmentView(work: work) } label: {
                Label("Compare equipment", systemImage: "shippingbox")
            }.buttonStyle(HomerPrimaryButtonStyle())
            CostDeskLink(work: work)
            TripButton(work: work)
            NavigationLink { ProtectionView(work: work) } label: {
                Label("Check protection terms", systemImage: "doc.text.magnifyingglass").frame(minHeight: 44)
            }
            Button("Compare ways to move") { editPlan = true }
                .frame(minHeight: 44).accessibilityIdentifier("methods.open")
            AccessReviewButton(work: work)
            Text(board.planAdvice).font(.subheadline)
        }
        .homerSurface()
        .openSheet(isPresented: $editPlan) { PlanSheet(work: work) }

        VStack(alignment: .leading, spacing: 12) {
            HomerSectionHeading(title: "Reservations", detail: "Record a rental, container, storage or moving help. Nothing is booked, changed or canceled with the company.")
            Button { adding = true } label: {
                Label("Enter a reservation", systemImage: "plus")
            }.buttonStyle(HomerPrimaryButtonStyle())
            ReadMessageButton(work: work, preferBooking: true)
            NavigationLink { ScrollView { QuoteLibrary(work: work).homerContent() }.homerScreen().navigationTitle("Documents") } label: {
                Label("Add or read a PDF", systemImage: "doc.badge.plus").frame(minHeight: 44)
            }
            ForEach(board.reservationConflicts, id: \.self) { message in
                Label(message, systemImage: "calendar.badge.exclamationmark").foregroundStyle(HomerTheme.warning)
            }
            ForEach(board.reservations.reversed()) { row in
                Divider()
                NavigationLink {
                    ReservationView(work: work, id: row.id)
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HomerEyebrow(title: row.value.terms.kind.label)
                        Text(row.value.terms.vendor).font(HomerTheme.heading)
                        Text(row.value.terms.startWindow?.human ?? "Date open")
                        Text(MoveMoney.display(row.value.terms.total)).monospacedDigit()
                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
        .openSheet(isPresented: $adding) { ReservationEditor(work: work, draft: ReservationDraft()) }
        MoveRowLink(work: work, destination: .schedule, detail: "Set pickup, delivery, access and utility dates.")
    }
}

private struct EquipmentView: View {
    let work: MoveWorkspace
    @State private var choice = Equipment.Kind.truck
    @State private var space = ""
    @State private var payload = ""

    var body: some View {
        let plan = EquipmentSizing(work.board)
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                VStack(alignment: .leading, spacing: 12) {
                    HomerSectionHeading(title: plan.band?.range ?? "Size your load", detail: plan.guidance)
                    if let band = plan.band { Text(band.basis).font(.footnote) }
                    if !plan.unmeasured.isEmpty {
                        Label("Review sizes · " + plan.unmeasured.prefix(5).joined(separator: ", "), systemImage: "ruler")
                            .foregroundStyle(HomerTheme.warning)
                    }
                    if plan.boxesToReview > 0 { Text("\(plan.boxesToReview) boxes may include contents outside the list. Count each piece once.") }
                    if plan.missingRooms > 0 { Text("\(plan.missingRooms) rooms without inventory.") }
                    if plan.undecided > 0 { Text("\(plan.undecided) undecided lines counted as moving.") }
                    if plan.unknownDimensions > 0 { Text("\(plan.unknownDimensions) lines with no longest-side measurement.") }
                    MoveRowLink(work: work, destination: .rooms, title: "Review sizes and quantities")
                    Text(EquipmentSizing.method).font(.subheadline)
                    Text(EquipmentSizing.limits).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }
                Picker("Equipment", selection: $choice) {
                    ForEach(Equipment.Kind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.menu)
                .frame(minHeight: 44)
                if choice == .custom {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Use the published volume and cargo limit from the rental or equipment label.")
                        TextField("Volume in ft³", text: $space).keyboard(.decimalPad).textFieldStyle(.roundedBorder)
                        TextField("Cargo limit in lb", text: $payload).keyboard(.decimalPad).textFieldStyle(.roundedBorder)
                        if let model = try? Equipment.custom(volume: space, payload: payload) {
                            EquipmentRow(row: plan.result(for: model))
                        } else { Text("Check the numbers. Enter positive US units without unit labels.").foregroundStyle(HomerTheme.warning) }
                    }
                } else {
                    ForEach(plan.suggestions.filter { $0.model.family == choice }) { row in EquipmentRow(row: row) }
                }
                Text("These examples illustrate common sizes. Verify the model you receive and any route or building restrictions. Homer has no booking links or referral fees.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }.homerContent()
        }.homerScreen().navigationTitle("Equipment")
    }
}

private struct EquipmentRow: View {
    let row: EquipmentResult
    var body: some View {
        let model = row.model
        VStack(alignment: .leading, spacing: 10) {
            HomerEyebrow(title: model.name)
            Text(row.summary).font(HomerTheme.heading).fixedSize(horizontal: false, vertical: true)
            if let count = row.byVolume {
                DetailPair(name: "Loads by space", value: EquipmentResult.count(count))
            }
            if let count = row.byWeight {
                DetailPair(name: "Loads by weight", value: EquipmentResult.count(count))
            }
            if !row.checkWeight.isEmpty {
                Label("Check individual weight · " + row.checkWeight.prefix(5).joined(separator: ", "), systemImage: "scalemass")
                    .foregroundStyle(HomerTheme.warning)
            }
            if !row.checkLength.isEmpty {
                Label("May be too long · " + row.checkLength.prefix(5).joined(separator: ", "), systemImage: "ruler")
                    .foregroundStyle(HomerTheme.warning)
            }
            if let volume = model.capacity, let band = model.usable {
                DetailPair(name: model.approximate ? "Approx. volume" : "Listed volume", value: "\(ShipmentReading.number(volume)) ft³")
                DetailPair(name: "At 75–85%", value: "\(ShipmentReading.number(band.lowCuFt))–\(ShipmentReading.number(band.highCuFt)) ft³")
            }
            DetailPair(name: "Max cargo", value: model.payload.map { ShipmentReading.number($0) + " lb" } ?? "Unknown")
            if let door = model.door { DetailPair(name: "Opening (W × H)", value: door) }
            if let length = model.longSideIn { DetailPair(name: "Long side", value: "\(ShipmentReading.number(length)) in") }
            Text(model.note).font(.subheadline)
            if let date = model.checked {
                Text("Source checked \(date)").font(.caption).foregroundStyle(HomerTheme.secondaryInk)
            }
            ForEach(Array(model.references.enumerated()), id: \.offset) { index, link in
                Link(index == 0 ? "Check dimensions ↗" : "Check weight limits ↗", destination: link).frame(minHeight: 44)
            }
        }.homerSurface()
    }
}

struct ProtectionView: View {
    let work: MoveWorkspace
    @State private var product: CoverageProduct

    init(work: MoveWorkspace, product: CoverageProduct = .unknown) {
        self.work = work
        _product = .init(initialValue: product)
    }

    var body: some View {
        let review = CoverageReview(product, board: work.board)
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                HomerSectionHeading(title: "Where could there be a gap?", detail: CoverageReview.note)
                VStack(alignment: .leading, spacing: 6) {
                    Picker("Reference", selection: $product) {
                        ForEach(CoverageProduct.allCases) { p in Text(p.rawValue).tag(p) }
                    }.pickerStyle(.menu).frame(minHeight: 44)
                    Text("Exploring another product here leaves your booking unchanged.")
                        .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }
                if let ref = product.reference {
                    VStack(alignment: .leading, spacing: 12) {
                        HomerSectionHeading(title: product.rawValue, detail: ref.scope)
                        DetailPair(name: "Limit", value: ref.limit)
                        DetailPair(name: "Deductible", value: ref.deductible)
                        Text(ref.exclusions)
                        Text("Checked \(ref.checked)").font(.caption)
                        ForEach(Array(ref.sources.enumerated()), id: \.offset) { index, link in
                            Link(index == 0 ? "Provider information ↗" : "Details and exceptions ↗", destination: link)
                                .frame(minHeight: 44)
                        }
                    }.homerSurface()
                }
                ForEach(review.questions) { question in
                    VStack(alignment: .leading, spacing: 8) {
                        HomerSectionHeading(title: question.title, detail: question.reason)
                        if !question.affected.isEmpty {
                            DisclosureGroup("Check \(question.affected.count) inventory lines") {
                                ForEach(Array(question.affected.enumerated()), id: \.offset) { _, label in
                                    Text(label).frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }
                    }
                }
                Text("These questions use moving and undecided lines. A name match can be wrong. Review all valuables and anything missing from your list.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                MoveRowLink(work: work, destination: .rooms)
            }.homerContent()
        }.homerScreen().navigationTitle("Protection")
    }
}
