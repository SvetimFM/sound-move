import Foundation
import HomerContracts

public struct ProofPhoto: Identifiable, Hashable, Sendable {
    public let capture: CaptureProjection
    public let caption: String
    public var id: UUID { capture.id }
}

/// Reviewable text for a single open incident. No unrelated inventory, route, payment history,
/// journal prose or photos by default. Only references to the user's currently available evidence.
public struct ClaimDraft: Hashable, Sendable {
    public let text: String
    public let evidence: [ProofPhoto]
    public let missingEvidence: [String]

    public init(board: MoveBoard, incidentID: UUID, includeNotes: Bool = false, includePayments: Bool = false) throws {
        guard let incident = board.openIncidents.first(where: { $0.id == incidentID }) else { throw MoveInputError.reference }
        var lines = ["DRAFT · Request for review", "Please confirm receipt and explain the next steps for resolving this issue."]
        var photos: [ProofPhoto] = []
        var gaps: [String] = []
        let format = ISO8601DateFormatter()
        format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        func stamp<T>(_ row: MoveRecord<T>) -> String {
            ClaimTime.stamp(row)
        }
        func proof(_ observation: Condition?, photoID: UUID?, _ label: String) {
            if let event = observation {
                lines.append("\(label) · \(event.value.summary)\n\(stamp(event))")
                if includeNotes, let detail = event.value.detail { lines.append(detail) }
            }
            guard let id = photoID,
                  let capture = board.captures.first(where: { $0.id == id && [.jpeg,.heic].contains($0.mediaType) })
            else {
                gaps.append("\(label) photo unavailable")
                return
            }
            let caption = "\(label) · \(capture.proofSource) · recorded \(format.string(from: capture.takenAt)) · SHA-256 \(capture.sha256)"
            photos.append(ProofPhoto(capture: capture, caption: caption))
            lines.append("Evidence reference · " + caption)
        }
        let offer: Offer?
        switch incident {
        case .release(let row):
            let review = ReleaseReview(row, in: board)
            let record = row.value.report
            offer = review.offer
            lines = ["DRAFT · Delivery status request", "My record of a delivery problem\n" + stamp(row)]
            if review.hasCorrection {
                gaps.append("A correction was recorded. Review the earlier facts separately.")
            } else {
                lines.append("My observation at the time · " + record.kind.label)
                if let company = record.company { lines.append("Reported company · " + company) }
                if let demand = record.demandLine { lines.append(demand) }
                if includePayments { lines += record.moneyNotes }
            }
            if includeNotes, let note = record.note { lines.append("Original note · " + note) }
            lines.append(review.questions)
            lines.append("This is a request for information. I’m not agreeing to a change in terms.")
        case .charge(let charge):
            offer = board.offers.first { $0.id == charge.value.offerId }
            lines.append("\(incident.title)\n\(stamp(charge))")
            if let stated = board.reading(for: charge.id) { lines.append("Basis stated for this request · \(stated.label)") }
            lines += board.shipmentQuestions(for: charge)
            if includeNotes { lines.append(charge.value.reason) }
            lines.append("Please itemize the revised charges, the services and quantities that changed, how they were authorized and any payments already credited.")
        case .condition(let line, let report):
            guard !line.reviewSeparate else { throw SeparateError.review }
            guard !line.deliveryRecount else { throw CountError.recount }
            offer = board.offers.first { $0.id == report.value.offerId }
            lines.append(incident.title)
            if line.subject == .item, let item = board.items.first(where: { $0.id == line.id }) {
                let count = item.quantityIsEstimate ? "about \(item.quantity)" : "\(item.quantity)"
                if let tally = line.deliveryNote?.value.tally {
                    lines.append("Inventory line · \(count) in this group. I recorded \(tally.missing + tally.damaged) affected in total. Damaged pieces are included in the received count. Unchecked pieces are still under review.")
                } else {
                    lines.append("Inventory line · \(count) in this group. Confirm the affected quantity separately.")
                }
            }
            if line.beforeNote != nil { proof(line.beforeNote, photoID: line.beforePhotoID, "Before loading") }
            if line.pickupRecount { lines.append("The inventory size has changed since pickup. Please confirm the original quantities.") }
            if line.restored {
                lines.append("I put this line back on my shipment list. Please confirm pickup against the original inventory.")
                gaps.append("Check pickup evidence for this piece")
            } else {
                proof(line.pickupNote, photoID: line.loadingPhotoID, "Pickup")
            }
            if let last = line.deliveryNote, last.id != report.id { lines.append("First reported · \(stamp(report))") }
            proof(line.deliveryNote, photoID: line.deliveryPhotoID, "Delivery")
            if line.subject == .box, let scan = line.scanAt {
                lines.append("Box receipt scan recorded \(format.string(from: scan))")
            }
        }
        if let offer {
            let t = offer.value.terms
            lines.append("\(offer.value.kind.label) · \(t.vendor) · \(t.role.labelText)\n\(t.quoteType.labelText) · \(MoveMoney.display(t.total)) · \(t.valuation.labelText)")
            lines.append("Offer recorded · " + stamp(offer))
            if let stated = board.reading(for: offer.id) { lines.append("Basis reported on offer · \(stated.label)") }
            if let identifier = t.identifier { lines.append("Registration on offer · \(identifier)") }
            if let carrier = t.carrier { lines.append("Named carrier · \(carrier)") }
            if let window = t.pickup { lines.append("Pickup window · \(window.human)") }
            if let window = t.delivery { lines.append("Delivery window · \(window.human)") }
            if let id = offer.value.documentId, let doc = board.documents.first(where: { $0.id == id }) {
                lines.append("Source document SHA-256 · \(doc.sha256)")
            } else { gaps.append("No linked source document") }
        } else { gaps.append("No linked estimate or agreement") }
        if includePayments, let offer {
            for row in board.payments(for: offer.id) {
                lines.append("\(row.value.kind.label) · \(MoveMoney.display(row.value.amount))\n\(stamp(row))")
            }
        }
        let resolution = board.issues[incident.id]?.value
        lines.append("Requested remedy · \(resolution?.remedy ?? "Please provide a written response with options for resolution.")")
        if let amount = resolution?.amount { lines.append("Requested amount · \(MoveMoney.display(amount))") }
        if !gaps.isEmpty { lines.append("Record gaps · " + gaps.joined(separator: " · ")) }
        lines.append("Times use UTC. Device dates and reported times can be inaccurate. Cloud receipts indicate synchronization only. A missing receipt means none is recorded here. Document and photo references do not imply attachment.")
        text = ClassERedaction.redactClassE(lines.joined(separator: "\n\n"))
        evidence = photos
        missingEvidence = gaps
    }
}
