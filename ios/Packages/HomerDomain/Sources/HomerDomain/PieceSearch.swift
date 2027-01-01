import Foundation
import HomerContracts

/// Look up one household tag exactly, or all words across a visible name
/// and its room. Never use carrier stickers, notes, photos or history as
/// search keys. No user input is interpreted as a regular expression.
public struct PieceSearch: Hashable, Sendable {
    private enum Kind: String, Sendable {
        case box, item
    }
    private enum Rule: Hashable, Sendable {
        case invalid
        case number(Int, Kind?)
        case words([String])
    }
    private let rule: Rule

    public init(_ text: String) {
        guard text.utf16.prefix(121).count <= 120 else {
            rule = .invalid
            return
        }
        let name = Self.fold(text)
        var type: Kind?
        var tail = name[...]
        for word in ["box", "caja", "item", "articulo", "pieza"] where name.hasPrefix(word) {
            type = word == "box" || word == "caja" ? .box : .item
            tail = name.dropFirst(word.count).drop(while: { $0 == " " })
            break
        }
        let explicit = tail.first == "#"
        if explicit { tail = tail.dropFirst() }
        if !tail.isEmpty, tail.utf8.allSatisfy({ $0 >= 48 && $0 <= 57 }) {
            guard let value = Int(tail), (1...9999).contains(value) else {
                rule = .invalid
                return
            }
            rule = .number(value, type)
        } else if explicit {
            rule = .invalid
        } else {
            rule = .words(name.split(separator: " ").map(String.init))
        }
    }

    public var isInvalid: Bool { rule == .invalid }
    public var isEmpty: Bool { rule == .words([]) }

    var numbered: Bool {
        if case .number = rule { return true }
        return false
    }

    var looksForLinkedPiece: Bool {
        switch rule {
        case .words(let words): !words.isEmpty
        case .number(_, .item): true
        default: false
        }
    }

    static func fold(_ text: String) -> String {
        let lower = text.lowercased()
        let normalized: String
        if lower.utf8.allSatisfy({ $0 < 128 }) {
            normalized = lower
        } else {
            // Accent-insensitive Latin names, without removing vowel marks
            // in other scripts. Keep the same folding as the portable guide.
            normalized =
                lower.decomposedStringWithCanonicalMapping
                .replacingOccurrences(of: #"(\p{Latin})\p{M}+"#, with: "$1", options: .regularExpression)
                .precomposedStringWithCanonicalMapping
        }
        return normalized.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Incoming portable files keep their tag as the first part of the
    /// item name. This is only a lookup hint. The ID remains authoritative.
    static func labelNumber(_ label: String) -> Int? {
        guard let separator = label.range(of: " · "), separator.lowerBound < label.endIndex else { return nil }
        let name = label[..<separator.lowerBound]
        guard name.hasPrefix("Item ") || name.hasPrefix("Box "),
            let tail = name.split(separator: " ").last, let n = Int(tail), (1...9999).contains(n)
        else { return nil }
        let prefix = name.hasPrefix("Box ") ? "Box " : "Item "
        guard name == prefix + String(format: "%02d", n) else { return nil }
        return n
    }

    struct Key: Sendable, Hashable {
        let box: Bool
        let number: Int?
        let label: String
        let room: String

        init(item: String, room: String, original: String? = nil) {
            let number = PieceSearch.labelNumber(item)
            let rooms = original.map { $0 == room ? room : $0 + " " + room } ?? room
            self.init(box: number != nil && item.hasPrefix("Box "), number: number, label: item, room: rooms)
        }

        init(box: Bool, number: Int?, label: String, room: String) {
            self.box = box
            self.number = number
            self.label = PieceSearch.fold(label)
            self.room = PieceSearch.fold(room)
        }
    }
    func includes(_ key: Key) -> Bool {
        switch rule {
        case .invalid: return false
        case .number(let n, let kind):
            return key.number == n && (kind == nil || (key.box ? kind == .box : kind == .item))
        case .words(let words):
            return words.allSatisfy { key.label.contains($0) || key.room.contains($0) }
        }
    }
    func includes(_ line: LoadLine) -> Bool {
        if isEmpty { return true }
        let carton = line.subject == .box
        let number = carton ? Int(line.label.dropFirst(4)) : Self.labelNumber(line.label)
        let label = carton ? line.contents ?? "" : line.label
        let printedBox = carton || (number != nil && label.hasPrefix("Box "))
        return includes(.init(box: printedBox, number: number, label: label, room: line.room))
    }
}
