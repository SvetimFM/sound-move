import Foundation

/// Only an approved plain list can leave this temporary page. Recognition
/// has no concept of a home, disposition, box label or inventory command.
public enum PrintedListIssue: Error, Sendable, Equatable, LocalizedError {
    case image, size, limit, checkedLimit, unreadable, unavailable, timeout, busy, selection, label, count, changed, offerLine

    public var errorDescription: String? {
        switch self {
        case .image: "Couldn’t open that page. Take another photo, choose a downloaded JPEG or PNG copy, or type the list."
        case .size: "Choose a smaller image or photograph one part of the page."
        case .limit: "Try a smaller section with up to 48 printed lines in one column."
        case .checkedLimit: "This page has 48 checked lines. Remove one or finish this page before adding another."
        case .unreadable: "No usable item lines found. Type from this page or try a closer, well-lit photo."
        case .unavailable: "Text recognition is unavailable. Type from this page or try again."
        case .timeout: "Reading took too long. Type from this page or try a smaller section."
        case .busy: "This device is still finishing a read. Try again shortly or type the list."
        case .selection: "Check at least one item and its count."
        case .label: "Use a short item name with letters and spaces. Leave out private details, numbers and instructions."
        case .count: "Type the number of pieces, from 1 to 500."
        case .changed: "The page or move changed. Return to the list and check again."
        case .offerLine: "Check the item name and quantity. Leave out prices, totals, options and excluded items."
        }
    }
}

public struct PrintedList: Sendable, Equatable {
    public static let limit = 48

    /// Detector output is transient. Drop unrecognized or unsuitable text
    /// instead of retaining raw strings on error or for later correction.
    public struct Reading: Sendable, Equatable {
        let text: String
        let confidence: Float
        public init(_ text: String, confidence: Float) {
            self.text = text
            self.confidence = confidence
        }
    }

    /// A number can be legible and still be the wrong column. Withhold
    /// shortcuts and the initial count field for every one of these cases.
    public enum CountConcern: Equatable, Sendable {
        case uncertain, noStrip, columns, numbering

        public var guidance: String {
            switch self {
            case .uncertain: "Hard to read. Check the name and enter the count."
            case .noStrip: "No close-up available. Check the whole page and type the quantity."
            case .columns: "Possible columns. Check the whole row and type the quantity."
            case .numbering: "This could be a row number. Type the quantity from the page."
            }
        }
    }

    public struct Row: Sendable, Equatable, Identifiable {
        public let id: Int
        public let label: String
        public let detectedCount: Int?
        public fileprivate(set) var concern: CountConcern?
        public var uncertain: Bool { concern != nil }
        public var suggestedCount: Int? { uncertain ? nil : detectedCount }
    }

    public struct Choice: Sendable, Equatable {
        public let label: String
        public let count: Int
        public var text: String { "\(count) × \(label)" }
    }

    /// Stable across value copies, distinct for every read of a page.
    /// A place to look on a temporary page. Moving it never selects an
    /// entry or infers a count. Position is progress from first to last strip.
    public struct Window: Hashable, Sendable {
        public let progress: Int

        public init(_ progress: Int = 0) { self.progress = min(100, max(0, progress)) }

        /// Center the temporary, full-width view near the detected line.
        /// Vision's origin is at the bottom. Our picture's first pixel
        /// row is at the top. Keep the first and last pixels reachable.
        public static func near(_ middleFromBottom: Double, width: Int, height: Int) -> Window? {
            guard middleFromBottom.isFinite, (0...1).contains(middleFromBottom),
                  let span = Window().pixels(width: width, height: height)?.count else { return nil }
            let target = min(height - 1, Int((1 - middleFromBottom) * Double(height)))
            let travel = height - span
            guard travel > 0 else { return Window() }
            let start = min(travel, max(0, target - span / 2))
            return Window((100 * start + travel / 2) / travel)
        }

        public func pixels(width: Int, height: Int) -> Range<Int>? {
            guard (1...2500).contains(width), (1...2500).contains(height) else { return nil }
            // A five-point step must never skip a pixel, even on a long receipt.
            let span = max((height + 19) / 20, min(height / 5, width / 6))
            let first = ((height - span) * progress + 50) / 100
            return first..<(first + span)
        }
    }

    public struct Entry: Identifiable, Equatable, Sendable {
        public let id: UUID
        public let choice: Choice
        public let window: Window
        private let revision = UUID()

        fileprivate init(id: UUID, choice: Choice, window: Window) {
            self.id = id
            self.choice = choice
            self.window = window
        }
    }

    public let page = UUID()
    public private(set) var rows: [Row]
    public let omitted: Int
    public private(set) var checked: [Row.ID: Choice] = [:]
    public private(set) var entries: [Entry] = []
    public var lineCount: Int { checked.count + entries.count }
    public var pieces: Int {
        checked.values.reduce(0) { $0 + $1.count } + entries.reduce(0) { $0 + $1.choice.count }
    }
    public var status: String {
        let lines = lineCount
        return "\(lines) \(lines == 1 ? "line" : "lines") checked · \(pieces) \(pieces == 1 ? "piece" : "pieces")"
    }

    /// No OCR result is manufactured for a manual review.
    public init() {
        rows = []
        omitted = 0
    }

    public init(_ readings: [Reading]) throws {
        guard readings.count <= Self.limit else { throw PrintedListIssue.limit }
        var rows = readings.enumerated().compactMap { Self.row($0.element, id: $0.offset) }
        guard !rows.isEmpty else { throw PrintedListIssue.unreadable }
        if readings.contains(where: { Self.isHeading($0.text) }) {
            for index in rows.indices { rows[index].concern = .columns }
        } else {
            // Three or more consecutive plain prefixes can be list numbers.
            // An explicit multiplication sign or a skipped line ends a run.
            var previous: Int?, length = 0
            for index in rows.indices {
                let row = rows[index]
                guard let number = row.detectedCount, Self.isPlainPrefix(readings[row.id].text) else {
                    previous = nil
                    length = 0
                    continue
                }
                if let previous, previous + 1 == number, index > 0, rows[index - 1].id + 1 == row.id {
                    length += 1
                } else { length = 1 }
                if length >= 3 {
                    for position in (index - 2)...index { rows[position].concern = .numbering }
                }
                previous = number
            }
        }
        self.rows = rows
        omitted = readings.count - rows.count
    }

    private static func isPlainPrefix(_ text: String) -> Bool {
        // Keep "xylophone" distinct from the count marker in "3 x lamps".
        let parts = text.split(separator: " ", maxSplits: 1)
        guard parts.count == 2, count(String(parts[0])) != nil else { return false }
        let rest = parts[1].drop(while: { $0 == " " })
        return !rest.hasPrefix("×") && !rest.hasPrefix("x ") && !rest.hasPrefix("X ")
    }

    private static func isHeading(_ text: String) -> Bool {
        guard text.utf16.count <= 160 else { return false }
        let normalized = text.folding(options: [.diacriticInsensitive, .caseInsensitive],
                                      locale: Locale(identifier: "en_US_POSIX"))
        let words = normalized.split(whereSeparator: { !$0.isLetter }).map(String.init)
        let titles: Set<String> = ["qty", "quantity", "cantidad", "cant", "row", "fila", "renglon"]
        return !titles.isDisjoint(with: words) && (words.count == 1 ||
            !Set(["item", "items", "description", "number", "no", "articulo", "articulos", "descripcion", "numero"])
                .isDisjoint(with: words))
    }

    /// Compare all original observations before offering a shortcut. A
    /// separate digit or private line can matter even though we don't show
    /// or retain its text. Only a flag survives, never the other column.
    public mutating func checkImage(bands: [Int: ClosedRange<Double>], visible: Set<Int>) throws {
        guard lineCount == 0, !rows.isEmpty else { throw PrintedListIssue.changed }
        let count = rows.count + omitted
        let valid = bands.filter { id, band in
            (0..<count).contains(id) && band.lowerBound >= 0 && band.upperBound <= 1.00001
                && band.upperBound > band.lowerBound
        }
        for index in rows.indices {
            let id = rows[index].id
            guard visible.contains(id), let current = valid[id] else {
                rows[index].concern = .noStrip
                continue
            }
            let height = current.upperBound - current.lowerBound
            for (other, band) in valid where other != id {
                let overlap = min(current.upperBound, band.upperBound) - max(current.lowerBound, band.lowerBound)
                if overlap > 0 && overlap * 2 >= min(height, band.upperBound - band.lowerBound) {
                    rows[index].concern = .columns
                    break
                }
            }
        }
    }

    public mutating func keep(_ id: Row.ID) throws {
        guard let row = rows.first(where: { $0.id == id }) else { throw PrintedListIssue.changed }
        guard let count = row.suggestedCount else { throw PrintedListIssue.count }
        try check(id, label: row.label, count: String(count), on: page)
    }

    public mutating func check(_ id: Row.ID, label: String, count: String, on token: UUID) throws {
        guard token == page, rows.contains(where: { $0.id == id }) else { throw PrintedListIssue.changed }
        guard checked[id] != nil || lineCount < Self.limit else { throw PrintedListIssue.checkedLimit }
        checked[id] = try Self.choice(label, count: count)
    }

    private static func choice(_ label: String, count: String) throws -> Choice {
        guard let n = Self.count(count) else { throw PrintedListIssue.count }
        guard let name = Self.safeName(label) else { throw PrintedListIssue.label }
        let choice = Choice(label: name, count: n)
        try Self.verify([choice])
        return choice
    }

    /// Entries added by hand are separate from detections. A later edit
    /// retains its position and identity but supersedes the old revision.
    public mutating func write(_ label: String, count: String, window: Window, replacing previous: Entry? = nil) throws {
        if let previous {
            guard let index = entries.firstIndex(of: previous) else { throw PrintedListIssue.changed }
            let value = try Self.choice(label, count: count)
            entries[index] = Entry(id: previous.id, choice: value, window: window)
        } else {
            guard lineCount < Self.limit else { throw PrintedListIssue.checkedLimit }
            let value = try Self.choice(label, count: count)
            entries.append(Entry(id: UUID(), choice: value, window: window))
        }
    }

    public mutating func erase(_ entry: Entry) {
        entries.removeAll { $0 == entry }
    }

    public mutating func remove(_ id: Row.ID) { checked[id] = nil }

    private var choices: [Choice] { rows.compactMap { checked[$0.id] } + entries.map(\.choice) }

    public func plainList() throws -> String {
        let choices = self.choices
        guard !choices.isEmpty, choices.count == lineCount else { throw PrintedListIssue.selection }
        return try Self.verify(choices)
    }

    /// The quotation grammar is intentionally stricter. Never emit an
    /// offer heading or a line the next screen will ignore or reinterpret.
    public func offerLines() throws -> String {
        let text = try plainList()
        guard let result = try? OfferRows.parse(text), result.count == lineCount,
            zip(choices, result).allSatisfy({ entry, row in
                row.issue == nil && row.page == nil && row.room.isEmpty &&
                row.label == entry.label && row.count == entry.count && row.text == entry.text
            })
        else { throw PrintedListIssue.offerLine }
        return text
    }

    /// The receiving editor has its own parser. Prove that the handoff
    /// cannot create columns, change quantity, introduce new room headings
    /// or turn a label into a box command.
    @discardableResult
    private static func verify(_ choices: [Choice]) throws -> String {
        let text = choices.map(\.text).joined(separator: "\n")
        guard let parsed = try? RoomList.parse(text, format: .note, room: "Kitchen", type: .item),
            parsed.count == choices.count,
            zip(choices, parsed).allSatisfy({ choice, row in
                row.label == choice.label && row.quantity == choice.count && row.type == .item
                    && row.room == "Kitchen" && row.disposition == .move && !row.fragile
            })
        else { throw PrintedListIssue.label }
        return text
    }

    private static func count(_ text: String) -> Int? {
        guard (1...3).contains(text.utf8.count), text.utf8.allSatisfy({ (48...57).contains($0) }),
            !text.hasPrefix("0"), let n = Int(text), (1...500).contains(n)
        else { return nil }
        return n
    }

    // Deliberately narrow. A room header, address or fragment with digits
    // belongs in manual review. These filters cannot identify every name.
    private static let counted = try! NSRegularExpression(
        pattern: #"^([1-9][0-9]{0,2})(?: *× *| *[xX] +| +)(.+)\z"#)
    private static let problemWords: Set<String> = [
        "code", "codes", "codigo", "codigos", "pin", "keypad", "key", "keys", "llave", "llaves", "gate", "clave",
        "lockbox", "password", "passcode", "contrasena", "alarm", "alarma", "entry", "access", "acceso", "security",
        "address", "direccion", "zip", "street", "calle", "st", "rd", "road", "dr", "drive", "ave", "avenue",
        "av", "avenida", "blvd", "way", "lane", "ln", "pkwy", "highway", "unit", "apartment", "apt", "suite",
        "mobile", "telefono", "email", "correo", "contact", "name", "nombre", "seattle", "wa", "phone",
        "call", "llame", "text", "www", "https", "http", "total", "price", "amount", "cost", "precio", "usd",
        "payment", "cash", "pay", "pago", "pagar", "deposit", "card", "account", "tax", "balance", "bank",
        "invoice", "estimate", "subtotal", "quote", "quantity", "qty", "cantidad", "customer", "cliente",
        "inventory", "inventario", "list", "lista", "date", "fecha", "monday", "tuesday", "wednesday",
        "thursday", "friday", "saturday", "sunday", "january", "february", "march", "april", "may", "june",
        "july", "august", "september", "october", "november", "december", "enero", "febrero", "marzo",
        "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre",
    ]

    private static func safeName(_ raw: String) -> String? {
        guard raw.utf16.count <= 140 else { return nil }
        let value = raw.trimmingCharacters(in: CharacterSet(charactersIn: " ")).precomposedStringWithCanonicalMapping
        guard (2...120).contains(value.unicodeScalars.count),
            value.range(of: #"^\p{L}[\p{L}\p{M} '’-]*[\p{L}\p{M}]\z"#, options: .regularExpression) != nil,
            value.precomposedStringWithCompatibilityMapping == value,
            MoveTextPrivacy.publicField(value), ClassERedaction.redactClassE(value) == value
        else { return nil }
        let basic = value.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        let words = basic.split(whereSeparator: { !$0.isLetter }).map(String.init)
        guard words.count <= 10, Set(words).isDisjoint(with: problemWords),
            !words.contains("x"), !["i", "l", "o"].contains(words.first ?? ""),
            !["kitchen", "bedroom", "dining room", "living room", "bathroom", "garage", "room", "cocina",
                "cuarto", "dormitorio", "sala", "comedor", "bano", "articulo", "item"].contains(basic)
        else { return nil }
        return value
    }

    private static func row(_ reading: Reading, id: Int) -> Row? {
        guard reading.text.utf16.count <= 160, (0...1).contains(reading.confidence), !isHeading(reading.text) else { return nil }
        let text = reading.text.trimmingCharacters(in: CharacterSet(charactersIn: " "))
        var label = text
        var number: Int?
        if let match = counted.firstMatch(in: text, range: NSRange(location: 0, length: text.utf16.count)) {
            guard let valid = count((text as NSString).substring(with: match.range(at: 1))) else { return nil }
            number = valid
            label = (text as NSString).substring(with: match.range(at: 2))
        }
        guard let name = safeName(label), (try? verify([Choice(label: name, count: number ?? 1)])) != nil
        else { return nil }
        // This threshold controls the extra check only. No line is
        // selected by default, regardless of confidence.
        return Row(id: id, label: name, detectedCount: number, concern: reading.confidence < 0.8 ? .uncertain : nil)
    }
}
