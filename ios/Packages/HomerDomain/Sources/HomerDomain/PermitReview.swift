import Foundation

extension QuickMoverCheck {
    /// Either there is a candidate or there is a read-only comparison.
    /// Neither branch retains source text, links, personal contacts or addresses.
    enum Selection {
        case single(Listing)
        case several(PermitReview)

        var listing: Listing? {
            if case .single(let entry) = self { return entry }
            return nil
        }
        var multiple: PermitReview? {
            if case .several(let rows) = self { return rows }
            return nil
        }
    }

    /// One UTC page can include a canceled CC permit and an active HG permit
    /// with the same digits. No CompanyInquiry or Listing can be formed from this.
    public struct PermitReview: Sendable, Equatable {
        public let accountInactive: Bool
        public let rows: [Row]
        public var hasTemporary: Bool { rows.contains(where: \.temporary) }

        init?(accountInactive: Bool, household: [[String]], freight: [String]) {
            typealias Layout = MoverWords.Layout
            guard (2...6).contains(household.count), freight.count <= 1,
                freight.allSatisfy({ QuickMoverCheck.matches(Layout.freightProof, $0) != nil })
            else { return nil }
            var result = [Row]()
            for cells in household {
                let text = cells.joined(separator: "|")
                guard text.utf8.allSatisfy({ (32...126).contains($0) }),
                    let parts = QuickMoverCheck.matches(Layout.comparedPermit, text.uppercased()),
                    parts[1].utf8.contains(where: { (49...57).contains($0) }),
                    let status = Phrase(rawValue: parts[0] == "CANCELLED" ? "canceled" : parts[0].lowercased())
                else { return nil }
                let row = Row(status: status, permit: parts[1], temporary: parts[2] == "TEMPORARY")
                guard row.temporary == row.permit.hasPrefix("THG"), !result.contains(row) else { return nil }
                result.append(row)
            }
            rows = result
            self.accountInactive = accountInactive
        }

        public struct Comparison: Equatable, Sendable {
            public let note: Phrase
            public let indices: [Int]
        }

        public func compare(with written: String) -> Comparison {
            guard written.utf16.count <= 40, written.utf8.allSatisfy({ (32...126).contains($0) }),
                let parts = QuickMoverCheck.matches(
                    MoverWords.Layout.printedPermit, QuickMoverCheck.clean(written).uppercased()),
                parts[1].utf8.contains(where: { (49...57).contains($0) })
            else { return .init(note: .severalPaper, indices: []) }
            let number = parts[0] + parts[1]
            let indices = rows.indices.filter { rows[$0].permit == number }
            guard let index = indices.first else { return .init(note: .severalAbsent, indices: []) }
            if indices.count > 1 { return .init(note: .severalConflict, indices: indices) }
            return .init(note: rows[index].active ? .severalFound : .severalRestricted, indices: indices)
        }
    }
}
