import Foundation

public enum MessageInputError: Error, LocalizedError, Equatable {
    case size, format, mail, ambiguous, empty, stale
    public var errorDescription: String? {
        switch self {
        case .size: "Share a shorter selection from the message. An email can be up to 1 MB and its plain text up to 40 KB."
        case .format: "Share plain text in UTF-8 or paste the relevant lines in Sound Move."
        case .mail: "Couldn’t find a supported plain text email. Share the relevant text or a PDF separately."
        case .ambiguous: "There’s more than one plain message. Select just the current terms and share them as text."
        case .empty: "No current text found. Select the relevant lines in the original message."
        case .stale: "This copy changed or expired. Return to the inbox before saving."
        }
    }
}

/// A small reader for user-supplied selections. No MIME sniffing, HTML
/// conversion, fetching, decoding file attachments or sender identification.
public enum MessageBody {
    public static let emailLimit = 1_048_576
    public static let textLimit = 40_000
    public static let sourceTextLimit = 2 * textLimit + 2

    static func selection(_ bytes: Data) throws -> String {
        guard bytes.count <= sourceTextLimit else { throw MessageInputError.size }
        let isWide = bytes.starts(with: [255, 254]) || bytes.starts(with: [254, 255])
        guard !isWide || bytes.count % 2 == 0,
              let message = String(data: bytes, encoding: isWide ? .utf16 : .utf8),
              !message.utf8.contains(0) else { throw MessageInputError.format }
        return try bound(message)
    }

    static func bound(_ input: String) throws -> String {
        guard input.utf8.prefix(textLimit + 1).count <= textLimit, !input.utf8.contains(0) else {
            throw MessageInputError.size
        }
        return input.hasPrefix("\u{feff}") ? String(input.dropFirst()) : input
    }

    // Only one inline text/plain part in a tree of mixed, related or alternative.
    // Limits apply to all siblings combined, including parts that are skipped.
    static func email(_ bytes: Data) throws -> String {
        guard bytes.count <= emailLimit else { throw MessageInputError.size }
        guard !bytes.contains(0), let text = String(data: bytes, encoding: .utf8) else { throw MessageInputError.mail }
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        guard !normalized.utf8.contains(13) else { throw MessageInputError.mail }
        var reader = PlainBody()
        try reader.visit(normalized, depth: 0)
        guard let content = reader.selection else { throw MessageInputError.mail }
        return try bound(content)
    }
}

/// Narrow MIME subset. Ignore filenames and envelope values. Never treat
/// broken MIME or a second inline plain part as a new text selection.
private struct PlainBody {
    private(set) var selection: String?
    private var parts = 0
    private let whitespace = CharacterSet(charactersIn: " \t")

    mutating func visit(_ source: String, depth: Int) throws {
        parts += 1
        guard parts <= 32, depth <= 4 else { throw MessageInputError.size }
        let header: [String: String]
        let body: String
        if depth > 0 && source.hasPrefix("\n") {
            header = [:]
            body = String(source.dropFirst())
        } else {
            guard let gap = source.range(of: "\n\n"), source[..<gap.lowerBound].utf8.count <= 65_536
            else { throw MessageInputError.mail }
            header = try headers(String(source[..<gap.lowerBound]))
            body = String(source[gap.upperBound...])
        }

        let disposition = (header["content-disposition"] ?? "inline").lowercased()
        guard disposition == "inline" else { return }
        let content = try contentType(header["content-type"] ?? "text/plain")
        guard !content.params.keys.contains(where: { $0.hasPrefix("name") || $0.hasPrefix("filename") })
        else { return }
        let transfer = header["content-transfer-encoding"]?.lowercased() ?? "7bit"
        switch content.name {
        case "multipart/mixed", "multipart/alternative", "multipart/related":
            guard ["7bit", "8bit", "binary"].contains(transfer),
                  let boundary = content.params["boundary"], (1...70).contains(boundary.utf8.count),
                  boundary.utf8.allSatisfy({ (32...126).contains($0) }), boundary.last != " "
            else { throw MessageInputError.mail }
            try multipart(body, boundary: boundary, depth: depth)
        case "text/plain":
            guard selection == nil else { throw MessageInputError.ambiguous }
            guard content.params["format"]?.lowercased() != "flowed" else { throw MessageInputError.mail }
            let raw = try decode(body, using: transfer)
            let charset = content.params["charset"]?.lowercased() ?? "us-ascii"
            guard ["utf-8", "utf8", "us-ascii", "ascii"].contains(charset),
                  !charset.contains("ascii") || raw.allSatisfy({ $0 <= 127 }),
                  let text = String(data: raw, encoding: .utf8) else { throw MessageInputError.mail }
            selection = try MessageBody.bound(text)
        default: return
        }
    }

    private func headers(_ raw: String) throws -> [String: String] {
        var rows: [String] = []
        for line in raw.split(separator: "\n", omittingEmptySubsequences: false) {
            guard !line.isEmpty, line.utf8.count <= 2048, rows.count <= 512 else { throw MessageInputError.mail }
            if line.first == " " || line.first == "\t" {
                guard !rows.isEmpty else { throw MessageInputError.mail }
                rows[rows.count - 1] += line
            } else {
                rows.append(String(line))
            }
        }
        var fields: [String: String] = [:]
        for row in rows {
            guard let colon = row.firstIndex(of: ":"), row.startIndex != colon,
                  row[..<colon].utf8.allSatisfy({ (33...126).contains($0) }) else { throw MessageInputError.mail }
            let key = row[..<colon].lowercased()
            if ["content-type", "content-transfer-encoding", "content-disposition"].contains(key) {
                guard fields[key] == nil else { throw MessageInputError.mail }
                fields[key] = row[row.index(after: colon)...].trimmingCharacters(in: whitespace)
            }
        }
        return fields
    }

    private func contentType(_ text: String) throws -> (name: String, params: [String: String]) {
        guard text.utf8.count <= 4096 else { throw MessageInputError.mail }
        var chunks: [String] = [], token = "", quoted = false
        for c in text {
            if c == "\"" { quoted.toggle() }
            if !quoted && c == ";" {
                chunks.append(token)
                token = ""
            } else { token.append(c) }
        }
        guard !quoted else { throw MessageInputError.mail }
        chunks.append(token)
        let type = chunks[0].trimmingCharacters(in: whitespace).lowercased()
        var params: [String: String] = [:]
        for param in chunks.dropFirst() {
            guard let equals = param.firstIndex(of: "=") else { throw MessageInputError.mail }
            let key = param[..<equals].trimmingCharacters(in: whitespace).lowercased()
            var value = param[param.index(after: equals)...].trimmingCharacters(in: whitespace)
            if value.first == "\"", value.last == "\"", value.count >= 2 {
                value = String(value.dropFirst().dropLast())
            }
            guard !key.isEmpty, params[key] == nil, !value.contains("\""), !value.contains("\\")
            else { throw MessageInputError.mail }
            params[key] = value
        }
        return (type, params)
    }

    private mutating func multipart(_ body: String, boundary: String, depth: Int) throws {
        let marker = "--" + boundary
        var start: String.Index?, cursor = body.startIndex
        while cursor < body.endIndex {
            let end = body[cursor...].firstIndex(of: "\n") ?? body.endIndex
            let next = end == body.endIndex ? end : body.index(after: end)
            let row = body[cursor..<end]
            if row.hasPrefix(marker) {
                let suffix = row.dropFirst(marker.count)
                let closing = suffix.hasPrefix("--")
                if suffix.dropFirst(closing ? 2 : 0).allSatisfy({ $0 == " " || $0 == "\t" }) {
                    if let start {
                        guard cursor > start else { throw MessageInputError.mail }
                        let before = body.index(before: cursor)
                        try visit(String(body[start..<before]), depth: depth + 1)
                    }
                    if closing {
                        guard start != nil else { throw MessageInputError.mail }
                        return
                    }
                    start = next
                }
            }
            cursor = next
        }
        throw MessageInputError.mail
    }

    private func decode(_ text: String, using transfer: String) throws -> Data {
        guard text.utf8.count <= 5 * MessageBody.textLimit else { throw MessageInputError.size }
        switch transfer {
        case "7bit", "8bit": return Data(text.utf8)
        case "base64":
            let encoded = Data(text.utf8.filter { ![9, 10, 32].contains($0) })
            guard let data = Data(base64Encoded: encoded), data.base64EncodedData() == encoded
            else { throw MessageInputError.mail }
            return data
        case "quoted-printable":
            var output = Data()
            func digit(_ byte: UInt8) throws -> UInt8 {
                switch byte {
                case 48...57: return byte - 48
                case 65...70: return byte - 55
                case 97...102: return byte - 87
                default: throw MessageInputError.mail
                }
            }
            var input = text.utf8.makeIterator()
            while let c = input.next() {
                if c != 61 { output.append(c); continue }
                guard let first = input.next() else { throw MessageInputError.mail }
                if first == 10 { continue }
                guard let second = input.next() else { throw MessageInputError.mail }
                output.append(try digit(first) * 16 + digit(second))
            }
            return output
        default: throw MessageInputError.mail
        }
    }
}
