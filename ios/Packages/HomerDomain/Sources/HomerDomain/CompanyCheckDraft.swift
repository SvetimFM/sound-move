import Foundation
import HomerContracts

/// One review in progress. The carrier transcription and phone digits
/// belong to this form alone. A change never silently reconfirms a call.
public struct CompanyCheckDraft: Sendable {
    /// Independent drafts can refer to the very same record, even moments apart.
    public let sessionID = UUID()
    public let snapshot: InquirySnapshot
    public let terms: MoveTerms
    public var subject: MoverCheckRecordedSubject { snapshot.party }
    public var route: MoveRoute { snapshot.route }
    public var separate: Bool { subject == .carrier && terms.needsSeparateCarrierCheck }
    public var name = "" { didSet { if oldValue != name { identityChanged() } } }
    public var number = "" { didSet { if oldValue != number { identityChanged() } } }
    public var carrierPaper = "" { didSet { if oldValue != carrierPaper { identityChanged() } } }
    public var rawRow = "" { didSet { if oldValue != rawRow { identityChanged() } } }
    public var authority = CompanyInquiryAuthority.unclear { didSet { if oldValue != authority { phoneChanged() } } }
    public var offeredPhone = "" { didSet { if oldValue != offeredPhone { phoneChanged() } } }
    public var officialPhone = "" { didSet { if oldValue != officialPhone { phoneChanged() } } }
    public var callback = CompanyInquiryCallback.unanswered { didSet { if oldValue != callback { resolve = false } } }
    public var result = MoverCheckRecordedResult.unresolved { didSet { if oldValue != result { resolve = false } } }
    public var resolve = false

    public init(_ board: MoveBoard, offer: Offer, subject: MoverCheckRecordedSubject) {
        terms = offer.value.terms
        snapshot = InquirySnapshot(board: board, id: offer.id, subject: subject)
    }

    // A pending preview cannot be saved or replaced by another paste.
    // Both using and discarding it reopen the human confirmation steps.
    public private(set) var listing: ListedFields?
    public var includeListedPhone = false

    /// Use the carrier’s own paperwork when this is a separate check.
    public var writtenNumber: String { separate ? carrierPaper : (terms.identifier ?? "") }

    public var listedReview: ListedFields.Assessment? {
        listing?.assess(
            terms, subject: subject, name: name, registration: number,
            officialPhone: officialPhone, offeredPhone: offeredPhone,
            carrierPaper: carrierPaper, permitRow: rawRow, includePhone: includeListedPhone)
    }

    @discardableResult
    public mutating func pasteListing(_ text: String) -> Bool {
        guard ListedFields.supported(route), listing == nil else { return false }
        identityChanged()
        let selection = ListedFields(route, text: text)
        listing = selection
        includeListedPhone = selection.record?.stamp?.kind != .impossible
            && selection.record?.phone != nil && field(offeredPhone) != nil && field(officialPhone) == nil
        return true
    }

    @discardableResult
    public mutating func discardListing(id: UUID) -> Bool {
        guard listing?.id == id else { return false }
        identityChanged()
        includeListedPhone = false
        listing = nil
        return true
    }

    @discardableResult
    public mutating func fillListing(id: UUID) -> Int? {
        guard listing?.id == id, let review = listedReview, review.stop == nil,
              review.count > 0, discardListing(id: id) else { return nil }
        if let value = review.name { name = value }
        if let value = review.number { number = value }
        if let value = review.phone { officialPhone = value }
        return review.count
    }

    public func isCurrent(on board: MoveBoard) -> Bool {
        board.offers.first { $0.id == snapshot.offerID }?.value.terms == terms
            && snapshot == InquirySnapshot(board: board, id: snapshot.offerID, subject: subject)
    }

    private mutating func identityChanged() {
        if result == .matched { result = .unresolved }
        if authority == .carrierActive || authority == .brokerActive { authority = .unclear }
        phoneChanged()
    }
    private mutating func phoneChanged() {
        if callback == .confirmed { callback = .unanswered }
        resolve = false
    }

    private func field(_ text: String) -> String? {
        let value = text.trimmingCharacters(in: CharacterSet(charactersIn: " "))
        return value.isEmpty ? nil : value
    }

    public var inquiry: CompanyInquiry {
        .init(authority: authority, phone: CompanyInquiry.comparePhone(offeredPhone, officialPhone), callback: callback)
    }
    public var phonePrompt: String? { CompanyInquiry.phonePrompt(offeredPhone,officialPhone) }
    public var incompletePhone: Bool { phonePrompt != nil }
    public func filledNotice(_ count: Int) -> String {
        let noun = count == 1 ? "1 field" : "\(count) fields"
        let paper = separate && field(carrierPaper) == nil
            ? "The carrier’s written number still needs its own document." : nil
        return ["\(noun) filled.",paper,phonePrompt,"Review the details, check authority and record the office’s answer. Nothing saved yet."].compactMap { $0 }.joined(separator: " ")
    }
    public var hint: String { RegistrationComparison.hint(route: route, role: terms.role(of: subject)) }
    public var comparison: RegistrationComparison {
        .init(
            terms, subject: subject, route: route, name: field(name), number: field(number),
            carrierPaper: field(carrierPaper))
    }
    public var concerns: [String] {
        var findings = inquiry.concerns(role: terms.role(of: subject))
        if comparison.carrierNumberMatched == false { findings.append(CompanyDiscrepancy.carrierNumber.detail) }
        return findings
    }
    public var guidance: String? {
        let filled = field(name) != nil && field(number) != nil && (!separate || field(carrierPaper) != nil)
        guard filled || result == .matched || resolve else { return nil }
        return comparison.issue
    }

    public var permit: WashingtonPermitRow? { route == .washington ? WashingtonPermitRow(rawRow) : nil }
    public var permitConflict: String? {
        guard !rawRow.isEmpty else { return nil }
        guard let permit else {
            return "Check one complete 207 row, or clear the pasted text and read the record yourself."
        }
        if let number = field(number), number.uppercased() != permit.permit {
            return "The pasted permit differs from your entry. Compare the two records before continuing."
        }
        if authority != .unclear && authority != permit.authority {
            return "Your authority answer differs from this row. Review the original record before continuing."
        }
        return nil
    }
    public mutating func usePermit() {
        guard listing == nil, let permit, permitConflict == nil else { return }
        number = permit.permit
        rawRow = ""
        if permit.authority == .restricted { authority = .restricted }
    }

    public var blocker: String? {
        if listing?.multiple != nil {
            return "Set the copy aside before saving. Check these permits with UTC and enter your findings by hand."
        }
        if let review = listedReview {
            if review.stop == .inactive || review.stop == .restricted { return "Set this copy aside before saving. If you confirmed a restriction on the original page, record it under authority." }
            if review.stop != nil { return "Set this copy aside or correct the entries above before saving." }
            return "Review or set aside the copied listing before saving."
        }
        if let phonePrompt { return phonePrompt }
        if !rawRow.isEmpty { return permitConflict ?? "Use the permit number or clear the row before saving." }
        if concerns.isEmpty && result == .matched && comparison.issue != nil {
            return "Check the details above. You can also choose Still checking or Discrepancy."
        }
        if resolve
            && (snapshot.concerns.isEmpty || !concerns.isEmpty
                || !OfferChecks.complete(
                    terms, subject: subject, route: route, inquiry: inquiry, result: result,
                    name: field(name), number: field(number), carrierNumberMatched: comparison.carrierNumberMatched))
        {
            return MoveInputError.resolution.errorDescription
        }
        return nil
    }

    public func action() throws -> MoveAction {
        guard blocker == nil else { throw MoveInputError.registration }
        return .check(
            snapshot.offerID, concerns.isEmpty ? result : .discrepancy, name: field(name), number: field(number),
            subject: subject, inquiry: inquiry, snapshot: snapshot, resolve: resolve, carrierPaper: field(carrierPaper))
    }
}
