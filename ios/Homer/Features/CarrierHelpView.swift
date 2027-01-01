import HomerContracts
import HomerDomain
import SwiftUI

/// Names and totals are read from the selected terms only. No phone number
/// supplied in an offer or by an inbound file becomes a link.
struct TruckHelpSheet: View {
    @Environment(\.dismiss) private var dismiss
    let work: MoveWorkspace
    @State private var logging = false
    @State private var note = false
    @State private var route = false
    var body: some View {
        let board = work.board
        let help = CarrierHelp(board)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                    Text("Put your safety first. If you’re in immediate danger, call local emergency services.")
                        .font(.subheadline)
                    if let agency = help.agency, let phone = help.contact, let call = URL(string: "tel:" + phone) {
                        VStack(alignment: .leading, spacing: 8) {
                            HomerEyebrow(title: "For this route")
                            Link(destination: call) { Label("\(agency) · \(phone)", systemImage: "phone") }
                                .frame(minHeight: 44)
                            if let url = help.complaint {
                                Link("Complaint options ↗", destination: url).frame(minHeight: 44)
                            }
                            Text("Confirm the whole trip with the regulator. A complaint is separate from a loss or damage claim with the carrier.").font(.footnote)
                        }.homerSurface()
                    } else if board.usesMover {
                        HomerSectionHeading(title: board.route.title, detail: board.route.guidance)
                        if let from = board.origin?.address, let to = board.destination?.address {
                            Button("Add or change the route") { route = true }.frame(minHeight: 44)
                                .openSheet(isPresented: $route) { RouteSheet(work: work, from: from, to: to) }
                        }
                    } else { Text(help.lossSteps) }

                    ReleaseButton(work: work)
                    LossButton(work: work)
                    PaymentHelpButton(work: work)
                    VStack(alignment: .leading, spacing: 8) {
                        HomerSectionHeading(title: "Before a handoff", detail: "Call a number you found independently. Keep a copy of the estimate, signed paperwork, inventory and receipts.")
                        if let party = help.party {
                            DetailPair(name: "Offer from", value: party)
                            DetailPair(name: "Registration on offer", value: help.registration ?? "Not supplied")
                            DetailPair(name: "Expected carrier", value: help.carrier ?? "Not named")
                            if let price = help.reference { DetailPair(name: "On file", value: price) }
                            let receipts = MoveBalance(board).receipts
                            DetailPair(name: "Linked payments, net", value: receipts.net)
                            if let warning = receipts.warning { ReceiptNotice(message: warning) }
                        }
                        Text("“" + TruckGuide()[.crewRequest] + "”")
                            .textSelection(.enabled)
                        Button("Log the crew or a conversation") { note = true }.frame(minHeight: 44)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        HomerSectionHeading(title: "If the price changes")
                        Text("“" + TruckGuide()[.higherRequest] + "”")
                            .textSelection(.enabled)
                        DeliveryBillButton(work: work)
                        Button("Record the request") { logging = true }.buttonStyle(.bordered)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        HomerSectionHeading(title: "If goods aren’t released")
                        Text("“" + TruckGuide()[.heldRequest] + "”")
                            .textSelection(.enabled)
                        Text("Keep the bill of lading, proof of any payment made or offered, new amount requested and messages about refusal to deliver or disclose the location.")
                        if let link = help.refusalSource {
                            Link("FMCSA evidence checklist ↗", destination: link).frame(minHeight: 44)
                        }
                    }
                    PaperGuide()
                }.homerContent()
            }
            .homerScreen()
            .moveSaveNotice(work)
            .navigationTitle("Your move at the truck")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .openSheet(isPresented: $logging) { MoneySheet(work: work) }
            .openSheet(isPresented: $note) { JournalSheet(work: work) }
        }
    }
}

struct LossHelp: View {
    let work: MoveWorkspace
    @State private var reminder = false
    var body: some View {
        let guide = CarrierHelp(work.board)
        VStack(alignment: .leading, spacing: 10) {
            HomerSectionHeading(title: "Loss or damage?", detail: "Contact the carrier promptly. Keep the original paperwork, photos, a dated written claim and proof of submission.")
            Text(guide.lossTitle).font(.headline)
            Text(guide.lossSteps)
            if let url = guide.lossSource { Link("Official guidance for claims ↗", destination: url).frame(minHeight: 44) }
            Text("Check coverage and exact dates for your shipment. A note or reminder here doesn’t file a claim or extend a deadline.")
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            Button("Add a follow-up date") { reminder = true }.frame(minHeight: 44)
        }
        .homerSurface()
        .openSheet(isPresented: $reminder) {
            BookingSheet(work: work, kind: .reminder, reminder: "Follow up on claim")
        }
    }
}
