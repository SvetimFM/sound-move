import Foundation
import HomerContracts

/// Parse deliberately selected table rows, with their column boundaries.
/// Ignore the UBI, company-wide status, address and contact details. The
/// separate 207 permit check always stays open after a directory import.
public struct WashingtonDirectory: Sendable {
    public struct Suggestion: Identifiable, Equatable, Sendable {
        public let id: Int
        public let profile: MoverProfile
        public let caution: Bool
        public let repeated: Bool
        public let fromDetail: Bool
        public var hint: String {
            if repeated { return "Repeated UTC ID · compare the names with the official page before choosing." }
            if caution { return "Unclear or inactive listing · check with UTC before proceeding." }
            return "Name only · open Company Detail and check the separate household goods permit."
        }
    }

    public let suggestions: [Suggestion]
    public let skipped: Int
    public init(pasted: String) throws {
        guard pasted.utf8.count <= 90_000 else { throw ProspectError.input }
        var options: [(Int, MoverProfile, Bool, Bool)] = []
        var ignored = 0
        let lines = pasted.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        var consumed = -1
        for (i, line) in lines.enumerated() where consumed != i {
            guard i < 1500, options.count < 100 else { throw ProspectError.input }
            var raw = String(line).trimmingCharacters(in: .whitespaces)
            guard !raw.isEmpty else { continue }
            // Some browsers put a line break inside the industry cell.
            // Join ONLY a final status column after an exact household goods label.
            if i + 1 < lines.count, raw.lowercased().hasSuffix("household goods carriers (207)") {
                let next = String(lines[i + 1]).trimmingCharacters(in: CharacterSet(charactersIn: " "))
                let separator = raw.contains("\t") ? "\t" : "|"
                if next.hasPrefix(separator), next.utf8.count < 32, Self.listing(raw + next) != nil {
                    raw += next
                    consumed = i + 1
                }
            }
            guard raw.utf8.count <= 1000,
                  let result = Self.listing(raw) else { ignored += 1; continue }
            options.append((i + 1, result.0, result.1, result.2))
        }
        guard !options.isEmpty else { throw ProspectError.input }
        let ids = Dictionary(grouping: options) { $0.1.utcId }
        suggestions = options.map { i, profile, caution, detail in
            Suggestion(id: i, profile: profile, caution: caution,
                       repeated: (ids[profile.utcId]?.count ?? 0) > 1, fromDetail: detail)
        }
        skipped = ignored
    }

    private static func listing(_ raw: String) -> (MoverProfile, Bool, Bool)? {
        let containsPipe = raw.contains("|")
        guard containsPipe != raw.contains("\t") else { return nil }
        var columns = raw.split(separator: containsPipe ? "|" : "\t", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        if columns.first == "" { columns.removeFirst() }
        if columns.last == "" { columns.removeLast() }
        if columns.first?.lowercased() == "company detail" { columns.removeFirst() }
        guard columns.count == 7 || columns.count == 6 else { return nil }
        let detail = columns.count == 6
        let ubi = columns[detail ? 2 : 3]
        guard ubi.isEmpty || ubi.range(of: #"^[0-9]{9}$"#, options: .regularExpression) != nil else { return nil }
        let industry = columns[columns.count - 2].lowercased()
        guard industry == (detail ? "household goods carriers (207)" : "household goods carriers") else { return nil }
        guard let state = columns.last?.lowercased(),
              ["active","[active]","inactive","[inactive]","suspended","cancelled","canceled","[suspended]"].contains(state) else { return nil }
        var fields = BusinessFields()
        fields.origin = .stateDirectory
        fields.utcID = columns[0]
        fields.name = columns[1]
        var trade = columns[detail ? 3 : 2]
        if trade.lowercased().hasPrefix("dba:") { trade.removeFirst(4) }
        fields.tradeName = trade
        if !detail { fields.usdot = columns[4] }
        // Do not import a role or a state permit from a search result.
        guard let profile = try? fields.profile(), profile.utcId != nil else { return nil }
        return (profile, !["active","[active]"].contains(state), detail)
    }
}
