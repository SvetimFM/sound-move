import Foundation

/// Every amount in this worksheet is a signed integer in hundredths of a pound.
/// No number here represents money or a volume-to-weight conversion.
public enum WeightNumber {
    private static let amount = try! NSRegularExpression(pattern: #"\A"# + WeightWords.amountPattern + #"\z"#)
    private static let row = try! NSRegularExpression(pattern: #"\A"# + WeightWords.rowPattern + #"\z"#)
    private static let uncertain = try! NSRegularExpression(pattern: WeightWords.uncertainPattern)
    private static let otherUnits = try! NSRegularExpression(pattern: WeightWords.otherUnitsPattern)
    private static let ticket = try! NSRegularExpression(pattern: WeightWords.ticketPattern)
    private static let hidden = try! NSRegularExpression(pattern: WeightWords.hiddenPattern)
    static let spaces = CharacterSet(charactersIn: " ")

    public static func pounds(_ input: String) -> Int? {
        guard input.utf16.count <= 32 else { return nil }
        let text = input.trimmingCharacters(in: spaces)
        guard amount.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil else { return nil }
        let parts = text.replacingOccurrences(of: ",", with: "").split(separator: ".")
        guard let whole = parts.first.flatMap({ Int($0) }) else { return nil }
        let part = parts.count == 2 ? (Int(parts[1]) ?? 0) * (parts[1].count == 1 ? 10 : 1) : 0
        let n = whole * 100 + part
        return (1...200_000_000).contains(n) ? n : nil
    }

    static func fromRecord(_ stored: Double?) -> Int? {
        guard let stored, stored.isFinite, let n = pounds(String(stored)), Double(n) / 100 == stored else { return nil }
        return n
    }

    public static func digits(_ n: Int, signed: Bool = false) -> String {
        let sign = n < 0 ? "−" : signed && n > 0 ? "+" : ""
        let whole = String(n.magnitude / 100)
        var body = sign
        for (i, ch) in whole.enumerated() {
            if i > 0 && (whole.count - i) % 3 == 0 { body.append(",") }
            body.append(ch)
        }
        let part = n.magnitude % 100
        if part > 0 { body += (part < 10 ? ".0" : ".") + String(part) }
        return body
    }

    /// Never expose a line or a partial parse. Unrelated lines get no result,
    /// ambiguous weight rows and mixed units invalidate the entire selection.
    public static func readLines(_ text: String) -> [WeightField: Int]? {
        guard !text.isEmpty, text.utf16.count <= 4096 else { return nil }
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        guard lines.count <= 60 else { return nil }
        var result: [WeightField: Int] = [:]
        var header = false
        for raw in lines {
            let line = raw.replacingOccurrences(of: "\t", with: " ").lowercased().trimmingCharacters(in: spaces)
            let range = NSRange(line.startIndex..., in: line)
            guard hidden.firstMatch(in: line, range: range) == nil, otherUnits.firstMatch(in: line, range: range) == nil
            else { return nil }
            guard let hit = row.firstMatch(in: line, range: range) else {
                if uncertain.firstMatch(in: line, range: range) != nil { return nil }
                if ticket.firstMatch(in: line, range: range) != nil {
                    guard !header, result.isEmpty else { return nil }
                    header = true
                }
                continue
            }
            guard let label = Range(hit.range(at: 1), in: line), let value = Range(hit.range(at: 2), in: line) else {
                return nil
            }
            let key: WeightField =
                switch line[label] {
                case "gross", "bruto": .gross
                case "tare", "tara": .tare
                default: .printed
                }
            guard result[key] == nil, let n = pounds(String(line[value])) else { return nil }
            result[key] = n
        }
        return result.isEmpty ? nil : result
    }
}
