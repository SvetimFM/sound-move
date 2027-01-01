import Foundation
import HomerContracts

/// Only reference information. Civil dates in plans are not facts about actual
/// delivery or legal coverage, so this intentionally returns no computed deadline.
public struct CarrierHelp: Hashable, Sendable {
    public let party: String?
    public let registration: String?
    public let reference: String?
    public let carrier: String?
    public let lossTitle: String
    public let lossSteps: String
    public let lossSource: URL?
    public let refusalSource: URL?
    public let contact: String?
    public let complaint: URL?
    public let agency: String?

    public static let waGuide = URL(string: "https://www.utc.wa.gov/MovingGuide")!
    public static let federalLoss = URL(string: "https://www.fmcsa.dot.gov/protect-your-move/what-if-problems")!
    public static let federalRefusal = TruckGuide().site(.federalRefusal)!

    public init(_ board: MoveBoard) {
        let terms = board.selected?.value.terms
        party = terms.map { "\($0.vendor) · \($0.role.labelText)" }
        registration = terms?.identifier
        carrier = terms?.carrier ?? (terms?.role == .carrier ? terms?.vendor : nil)
        reference = board.selected.map { "\($0.value.kind.label) · \(MoveMoney.display($0.value.terms.total))" }
        let route = board.route
        contact = board.usesMover ? route.phone : nil
        complaint = board.usesMover ? route.complaint : nil
        refusalSource = board.usesMover && route == .interstate ? Self.federalRefusal : nil
        switch (board.usesMover, route) {
        case (true, .washington):
            agency = "Washington UTC"
            lossTitle = "Moving within Washington"
            lossSteps = "For a covered Washington move, file a written loss or damage claim with the mover within nine months of actual delivery. If the mover never delivers, the rule uses the originally scheduled delivery date. Check any disputed or expected delivery date with UTC right away. Identify the property, include a copy of the bill of lading and keep damaged goods for inspection. Pay proper moving charges before filing. Ask UTC about disputed demands."
            lossSource = Self.waGuide
        case (true, .interstate):
            agency = "FMCSA"
            lossTitle = "Moving between US states"
            lossSteps = "FMCSA says to file a written claim for loss or damage with the mover within nine months of delivery. Ask for the claim form and dispute settlement information. If nothing arrived, confirm the applicable deadline immediately."
            lossSource = Self.federalLoss
        case (true, _):
            agency = nil
            lossTitle = "Check the filing deadline"
            lossSteps = "Ask the carrier and the transport regulator for written instructions and deadlines for the whole trip. Explain if your shipment is part of a longer move or storage service."
            lossSource = nil
        case (false, _):
            agency = nil
            lossTitle = "Check your agreement"
            lossSteps = "Check your rental, container or insurance agreement for the steps and deadlines that apply to your move. Identify who carried or handled your belongings."
            lossSource = nil
        }
    }
}
