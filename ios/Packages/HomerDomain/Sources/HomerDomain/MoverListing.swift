import Foundation

extension QuickMoverCheck {
    /// An unverified transcription. The original selection, DBA, fax, staff
    /// contacts, address, labels and secondary numbers never enter this type.
    public struct Listing: Equatable, Sendable {
        public let name: String
        public let number: String
        public let phone: String?
        public let kind: Phrase
        public let permit: Row?
        public let accountInactive: Bool
        public let stamp: ListingDataDate?
    }

    public static func readListing(route: Phrase, text: String) -> Listing? {
        selection(route: route, text: text)?.listing
    }

    static func selection(route: Phrase, text: String) -> Selection? {
        guard route == .wa || route == .us,
            !text.isEmpty, text.utf16.count <= 16_384,
            text.unicodeScalars.allSatisfy({ c in
                if c == "\r" || c == "\n" || c == "\t" { return true }
                return c != "<" && c != ">"
                    && ![.control, .format, .surrogate, .lineSeparator, .paragraphSeparator].contains(
                        c.properties.generalCategory)
            })
        else { return nil }
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{a0}", with: " ")
            .precomposedStringWithCanonicalMapping.components(separatedBy: "\n")
        guard lines.count <= 96, lines.allSatisfy({ $0.utf16.count <= 1024 }) else { return nil }
        let table = lines.map(clean).filter { !flatten($0).isEmpty }
        guard !table.isEmpty else { return nil }
        return route == .wa ? washington(table) : federal(table.map(flatten)).map(Selection.single)
    }

    private static func flatten(_ line: String) -> String {
        clean(line.replacingOccurrences(of: "\t", with: " "))
    }

    private static func washington(_ lines: [String]) -> Selection? {
        typealias Layout = MoverWords.Layout
        var index = 0
        func next() -> String {
            guard index < lines.count else { return "" }
            defer { index += 1 }
            return lines[index]
        }
        var top: String?
        if lines.first == Layout.company {
            index += 1
            top = next()
        }
        guard next() == Layout.basic, index < lines.count else { return nil }
        let delimiter = lines[index].contains("\t") ? "\t" : "|"
        guard !lines.contains(where: { $0.contains(delimiter == "|" ? "\t" : "|") }) else { return nil }
        func split(_ line: String) -> [String] {
            line.components(separatedBy: delimiter).map(clean)
        }
        func headers(_ expected: String) -> Bool {
            guard split(next()).joined(separator: "|") == expected else { return false }
            if index < lines.count {
                let row = split(lines[index])
                if row.count == expected.components(separatedBy: "|").count,
                    row.allSatisfy({ matches("^-{3,}$", $0) != nil })
                {
                    index += 1
                }
            }
            return true
        }
        guard headers(Layout.business), let end = lines[index...].firstIndex(of: Layout.contacts),
            end > index, end <= index + 4
        else { return nil }
        let business = split(lines[index..<end].joined(separator: " "))
        index = end + 1
        guard business.count == 6,
            matches("^[0-9]{1,10}$", business[0]) != nil,
            matches("^(?:[0-9]{9})?$", business[2]) != nil,
            let key = normalized(.name, business[1]), !key.isEmpty,
            top == nil || normalized(.name, top ?? "") == key,
            [Layout.transport, Layout.freight + " " + Layout.transport, Layout.transport + " " + Layout.freight]
                .contains(business[4]),
            ["Active", "Inactive", "Canceled", "Cancelled", "Revoked", "Suspended"].contains(business[5]),
            headers(Layout.contact)
        else { return nil }

        var primary = false
        var phone: String?
        while index < lines.count && ![Layout.address, Layout.permits].contains(lines[index]) {
            let cells = split(next())
            guard cells.count == 6, matches("^[A-Za-z -]+$", cells[0]) != nil,
                matches("[0-9]{3}", cells[1] + cells[2]) == nil,
                cells[5].isEmpty || matches(#"^[^\s@]+@[^\s@]+$"#, cells[5]) != nil,
                cells[4].isEmpty || normalized(.phone, cells[4]) != nil
            else { return nil }
            if cells[0].lowercased() != "primary" { continue }
            guard !primary else { return nil }
            primary = true
            if let digits = normalized(.phone, cells[3]), !digits.isEmpty { phone = cells[3] }
        }
        if index < lines.count, lines[index] == Layout.address {
            index += 1
            guard headers(Layout.location) else { return nil }
            while index < lines.count && lines[index] != Layout.permits {
                let cells = split(next())
                guard cells.count == 2, ["Mailing Address", "Physical Address", "Records Address"].contains(cells[0])
                else { return nil }
            }
        }
        guard next() == Layout.permits, headers(Layout.permit) else { return nil }
        var household = [String]()
        var freight = [String]()
        while index < lines.count {
            let line = next()
            let cells = split(line)
            guard cells.count == 6 else { return nil }
            if cells[0] == "200", cells[1] == "Motor Freight Carrier", business[4].contains(Layout.freight),
                matches("^CC[0-9]{3,12}$", cells[4]) != nil
            {
                freight.append(cells.joined(separator: "|"))
                continue
            }
            guard cells[0] == "207", household.count < 6 else { return nil }
            household.append(line)
        }
        let inactive = business[5] != "Active"
        if household.count > 1 {
            return PermitReview(accountInactive: inactive, household: household.map(split), freight: freight)
                .map(Selection.several)
        }
        guard let line = household.first, let permit = parsePermitRow(line),
            permit.temporary == permit.permit.hasPrefix("THG")
        else { return nil }
        return .single(
            .init(
                name: business[1], number: permit.permit, phone: phone, kind: .permitText,
                permit: permit, accountInactive: inactive, stamp: nil))
    }

    private static func federal(_ lines: [String]) -> Listing? {
        typealias Layout = MoverWords.Layout
        var index = 0
        func peek() -> String { index < lines.count ? lines[index] : "" }
        var title: String?
        if matches(Layout.heading, peek()) == nil {
            title = peek()
            index += 1
        }
        guard let header = matches(Layout.heading, peek()),
            let key = normalized(.name, header[0]), !key.isEmpty,
            title == nil || normalized(.name, title ?? "") == key,
            let kind = Layout.statements[header[2]],
            let number = normalized(.dot, header[1]), !number.isEmpty
        else { return nil }
        index += 1
        if matches(Layout.notice, peek()) != nil {
            guard matches(#"(?i)authoriz|USDOT|U\.S\. DOT|NOT |Telephone|Company Details"#, peek()) == nil else {
                return nil
            }
            index += 1
        }
        let dateLine = matches(Layout.asOf, peek())
        if dateLine != nil { index += 1 }
        guard peek() == Layout.overview else { return nil }
        index += 1
        let labels = ["Name", "USDOT Number", "MC #", "FF #", "Address", "Mailing Address", "Telephone", "Fax"]
        var entries: [String: [String]] = [:]
        var current = -1
        for s in lines[index...] {
            guard !s.contains("|"),
                matches(#"(?i)authoriz|U\.S\. DOT|Company Details|Household Goods|^The data is from"#, s) == nil
            else { return nil }
            if let pair = matches(Layout.usLabels, s) {
                guard let position = labels.firstIndex(of: pair[0]), position > current else { return nil }
                current = position
                entries[pair[0]] = [pair[1]]
            } else {
                guard current >= 0, !s.contains(":") else { return nil }
                let name = labels[current]
                guard let parts = entries[name] else { return nil }
                if ["Address", "Mailing Address"].contains(name) {
                    guard parts.count < 5 else { return nil }
                } else {
                    guard parts == [""] else { return nil }
                }
                entries[name, default: []].append(s)
            }
        }
        func value(_ label: String) -> String { clean(entries[label]?.joined(separator: " ") ?? "") }
        let name = value("Name")
        let phone = value("Telephone")
        guard entries["Telephone"] != nil, normalized(.name, name) == key, value("USDOT Number") == number,
            ["MC #", "FF #"].allSatisfy({ matches("^[0-9]{0,12}$", value($0)) != nil }),
            value("Fax").isEmpty || normalized(.phone, value("Fax")) != nil
        else { return nil }
        return .init(
            name: name, number: number, phone: !phone.isEmpty && normalized(.phone, phone) != nil ? phone : nil,
            kind: kind, permit: nil, accountInactive: false, stamp: ListingDataDate(dateLine))
    }
}
