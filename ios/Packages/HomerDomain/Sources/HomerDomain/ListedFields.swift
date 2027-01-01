import Foundation
import HomerContracts

/// A single paste in a particular check. Keep the business details and
/// throw away the rest immediately. Never construct this from the private
/// worksheet. All authorized operations are edits to the three blanks.
public struct ListedFields: Identifiable, Sendable {
    public enum Stop: String, Equatable, Sendable {
        case unsupported, unreadable, inactive, restricted, role, row, name, number, phone
        case business, seller, paper, compare, filled, date

        public var explanation: String {
            let words = MoverWords(spanish: false)
            switch self {
            case .unsupported: return "Confirm which regulator covers the route first."
            case .unreadable:
                return
                    "Couldn’t separate one complete listing. Some layouts and letters need manual entry. Set the copy aside and check the exact name, number, phone and authority against the original page."
            case .inactive: return words[.inactiveAccount]
            case .date: return words[.dataInvalid]
            case .restricted: return words[.listingBlock]
            case .role: return words[.listingRole]
            case .row: return "Finish or clear the single permit line before using a whole record."
            case .name: return "The official name you entered differs from the copy."
            case .number: return "The registration you entered differs from the copy. Check every zero and the prefix."
            case .phone: return "The listed phone you entered differs from the copy. Check the original page."
            case .business:
                return
                    "The name on the offer differs from the copied legal name. Check the spelling and any trade name with the office."
            case .seller:
                return "That number also appears for the seller. Check the carrier’s own paperwork and listing."
            case .paper:
                return
                    "The number on the paperwork differs from the copy. Check the type and every digit. A USDOT number cannot stand in for an MC number."
            case .compare:
                return
                    "The phone on the offer differs. Include the listed phone to record the difference or set this copy aside and check by hand."
            case .filled: return "These fields are already filled. Compare your entries with the original record."
            }
        }
    }

    public enum Note: String, Equatable, Sendable {
        case paper, temporary, mixed, uncertain, noPhone, different, partial

        public var explanation: String {
            switch self {
            case .paper: "Get the written number from this party’s paperwork. This copy cannot supply it."
            case .temporary: "Temporary permit. Ask UTC about effective dates for your move."
            case .mixed: MoverWords(spanish: false)[.checkScope]
            case .uncertain: "Get the company’s role in writing. Check who will take custody."
            case .noPhone: MoverWords(spanish: false)[.noOffice]
            case .different: "The phone on the offer differs. Check the independent number before paying."
            case .partial: "Check the phone on the offer. You’ll need both full numbers to compare."
            }
        }
    }

    public struct Assessment: Equatable, Sendable {
        public let stop: Stop?
        public let notes: [Note]
        let name: String?
        let number: String?
        let phone: String?
        public var count: Int { [name, number, phone].compactMap { $0 }.count }
        public var fields: String {
            let names = [
                name.map { _ in "name" }, number.map { _ in "registration" }, phone.map { _ in "office phone" },
            ].compactMap { $0 }
            guard names.count > 1, let last = names.last else { return names.first ?? "" }
            return names.dropLast().joined(separator: ", ") + " and " + last
        }

        fileprivate init(
            _ stop: Stop? = nil, notes: [Note] = [], name: String? = nil, number: String? = nil, phone: String? = nil
        ) {
            self.stop = stop
            self.notes = notes
            self.name = name
            self.number = number
            self.phone = phone
        }
    }

    public let id = UUID()
    public let record: QuickMoverCheck.Listing?
    public let multiple: QuickMoverCheck.PermitReview?
    public let number: String?
    private let route: MoveRoute
    public static func supported(_ route: MoveRoute) -> Bool { route == .washington || route == .interstate }

    init(_ route: MoveRoute, text: String) {
        self.route = route
        let wa = route == .washington
        let selection = Self.supported(route) ? QuickMoverCheck.selection(route: wa ? .wa : .us, text: text) : nil
        multiple = selection?.multiple
        let listed = selection?.listing.flatMap { Self.publicNumber(of: $0, washington: wa) }
        record = listed == nil ? nil : selection?.listing
        number = listed
    }

    /// The registration as people write it, or nothing if any part of the listing isn't public text.
    private static func publicNumber(of entry: QuickMoverCheck.Listing, washington: Bool) -> String? {
        let number = washington ? entry.number : "USDOT " + entry.number
        guard entry.name.utf16.count <= 160, isPublic(entry.name), isPublic(number, registration: true) else { return nil }
        if washington, entry.permit?.temporary != number.hasPrefix("THG") { return nil }
        return number
    }

    private static func isPublic(_ text: String, registration: Bool = false) -> Bool {
        let normalized = text.precomposedStringWithCompatibilityMapping
        return ClassERedaction.redactClassE(normalized) == normalized
            && MoveTextPrivacy.publicField(text, registration: registration)
    }

    func assess(
        _ terms: MoveTerms, subject: MoverCheckRecordedSubject,
        name: String, registration: String, officialPhone: String, offeredPhone: String,
        carrierPaper: String, permitRow: String, includePhone: Bool
    ) -> Assessment {
        guard Self.supported(route) else { return .init(.unsupported) }
        guard let record, let number else { return .init(.unreadable) }
        let role = terms.role(of: subject)
        if record.accountInactive { return .init(.inactive) }
        if record.kind == .negativeText || record.permit?.active == false { return .init(.restricted) }
        if (role == .broker && [.carrierText, .permitText].contains(record.kind))
            || (role == .carrier && record.kind == .brokerText)
        {
            return .init(.role)
        }

        if record.stamp?.kind == .impossible { return .init(.date) }

        func blank(_ value: String) -> Bool { value.utf8.allSatisfy { $0 == 32 } }
        guard blank(permitRow) else { return .init(.row) }
        guard blank(name) || RegistrationComparison.sameName(name, record.name) else { return .init(.name) }
        guard blank(registration) || RegistrationComparison.sameReference(registration, number) else {
            return .init(.number)
        }
        if let phone = record.phone, !blank(officialPhone), CompanyInquiry.comparePhone(officialPhone, phone) != .same {
            return .init(.phone)
        }

        let business = subject == .carrier ? terms.carrier : terms.vendor
        guard let business, RegistrationComparison.sameName(business, record.name) else { return .init(.business) }
        let separate = subject == .carrier && terms.needsSeparateCarrierCheck
        if separate && RegistrationComparison.sellerOverlap(terms.identifier, number) { return .init(.seller) }
        let written = separate ? carrierPaper : (terms.identifier ?? "")
        var notes = [Note]()
        if blank(written) {
            notes.append(.paper)
        } else if !RegistrationComparison.sameReference(written, number) {
            return .init(.paper)
        }

        if record.permit?.temporary == true { notes.append(.temporary) }
        if record.kind == .mixedText { notes.append(.mixed) }
        if role == .unknown { notes.append(.uncertain) }
        if let phone = record.phone {
            if !blank(offeredPhone) {
                let comparison = CompanyInquiry.comparePhone(offeredPhone, phone)
                if comparison == .different {
                    if blank(officialPhone) && !includePhone { return .init(.compare) }
                    notes.append(.different)
                } else if comparison == .unknown {
                    notes.append(.partial)
                }
            }
        } else {
            notes.append(.noPhone)
        }

        let assessment = Assessment(
            notes: notes,
            name: blank(name) ? record.name : nil,
            number: blank(registration) ? number : nil,
            phone: includePhone && blank(officialPhone) ? record.phone : nil)
        return assessment.count == 0 ? .init(.filled) : assessment
    }
}
