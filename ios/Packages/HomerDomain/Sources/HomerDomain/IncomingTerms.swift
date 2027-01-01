import Foundation
import HomerContracts

public enum MessageSource: String, Sendable, Codable {
    case selected, email, pasted
    public var title: String {
        switch self {
        case .selected: "Shared text"
        case .email: "Email · plain body"
        case .pasted: "Pasted message"
        }
    }
}

/// The whole durable vocabulary for one pending line. An empty value
/// intentionally keeps a conflict visible to the existing term readers.
public struct IncomingTerm: Sendable, Codable, Equatable, Identifiable {
    public let line: Int
    public let label: String
    public let value: String?
    public var id: Int { line }
    public var display: String { label.capitalized + " · " + (value ?? "Check the original") }
    var text: String { label + ": " + (value ?? "") }
    var offerField: OfferField? { OfferField.labels[label] }
    var rentalField: ReservationField? { ReservationField.labels[label] }
    var price: AgreementPriceIssue.Field? {
        if offerField == .deposit { return .deposit }
        return offerField == .total || rentalField == .total ? .total : nil
    }
    var dateFields: [ScheduleConcern.Field] {
        [offerField?.scheduleField, rentalField?.scheduleField].compactMap { $0 }
    }
    var withoutDate: Self {
        dateFields.isEmpty ? self : .init(line: line, label: label, value: nil)
    }
    var withoutPrice: Self {
        price == nil ? self : .init(line: line, label: label, value: nil)
    }
    var withoutRequestedAmount: Self {
        extraField == .extra ? .init(line: line, label: label, value: nil) : withoutPrice
    }
    var extraField: ExtraField? { ExtraField.labels[label] }
    var dateLine: String? {
        switch offerField {
        case .pickup: (value?.lowercased().hasPrefix("from ") == true ? "move pickup " : "pickup: ") + (value ?? "")
        case .delivery:
            (value?.lowercased().hasPrefix("from ") == true ? "move delivery " : "delivery: ") + (value ?? "")
        default: nil
        }
    }

    static func read(_ raw: String, line: Int, rechecking: Bool = false) -> Self? {
        // Normalize only for finding labels. Never turn a hidden or reordered
        // amount into a clean number. Retain the label as an abstention.
        let original = String(raw.prefix(512))
        let withoutUnits = original.replacingOccurrences(of: "ft³", with: "ft3")
        let normalized = withoutUnits.precomposedStringWithCompatibilityMapping
        let ignored: (Unicode.Scalar) -> Bool = {
            $0.properties.generalCategory == .format || $0.properties.isBidiControl
                || ($0.value != 9 && CharacterSet.controlCharacters.contains($0))
        }
        let clean = String(normalized.unicodeScalars.filter { !ignored($0) })
        let label: String
        let value: String
        let words = clean.trimmingCharacters(in: .whitespaces)
        let lower = words.lowercased()
        if !rechecking, let kind = DateLine.services(words).first, let proposal = DateLine.value(words, kind: kind) {
            // Preserve dual-use labels. “Pickup date” can refer to a truck
            // rental and “Drop-off date” is the return, not home delivery.
            let key =
                lower.prefix(64).firstIndex(of: ":").map {
                    lower[..<$0].split(whereSeparator: \.isWhitespace).joined(separator: " ")
                } ?? bareLabels.first(where: { lower.hasPrefix($0 + " ") })
            if let key, ReservationField.labels[key] != nil || OfferField.labels[key] != nil {
                label = key
            } else {
                label = kind.rawValue
            }
            value = proposal
        } else if let colon = clean.prefix(64).firstIndex(of: ":") {
            let inputKey = clean[..<colon].lowercased().replacingOccurrences(of: "#", with: "")
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            label = Self.aliases[inputKey] ?? inputKey
            value = clean[clean.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        } else {
            // A few common SMS forms. A leading dollar sign is still
            // required to parse a price without USD.
            guard let key = bareLabels.first(where: { lower.hasPrefix($0 + " ") })
            else { return nil }
            label = Self.aliases[key] ?? key
            value = String(words.dropFirst(key.count + 1)).trimmingCharacters(in: .whitespaces)
        }
        guard
            OfferField.labels[label] != nil || ReservationField.labels[label] != nil || ExtraField.labels[label] != nil
        else { return nil }
        if !rechecking, let kind = DateLine.services(label).first, value.lowercased().hasPrefix("from "),
            DateLine.value(clean, kind: kind) == nil
        {
            return .init(line: line, label: label, value: nil)
        }
        let allowed =
            !value.isEmpty && value.utf8.count <= 160 && raw.utf8.count <= 320 && normalized == withoutUnits
            && !normalized.unicodeScalars.contains(where: ignored) && !value.contains("\t")
            && permitted(value, key: label)
        if !allowed && !rechecking && !words.contains(":"),
            OfferField.labels[label]?.scheduleField != nil,
            ScheduleContext.unrelated(words)
        {
            // “Pickup confirmed” and “Pickup fee waived” are not new dates.
            return nil
        }
        return .init(line: line, label: label, value: allowed ? value : nil)
    }

    private static let aliases = [
        "new pickup": "pickup", "new delivery": "delivery",
        "revised pickup": "pickup", "revised delivery": "delivery", "pick-up": "pickup",
        "updated total": "total", "new total": "total", "revised total": "total",
    ]
    private static let bareLabels = [
        "new pickup", "new delivery", "revised pickup", "revised delivery", "pick-up",
        "updated total", "new total", "revised total",
        "additional amount requested", "extra requested", "additional charge", "extra charge",
        "pickup date", "pick up", "pickup", "delivery date", "delivery", "estimated total", "total", "deposit",
    ]

    private static func permitted(_ value: String, key: String) -> Bool {
        let offer = OfferField.labels[key]
        let rental = ReservationField.labels[key]
        guard ClassERedaction.redactClassE(value) == value else { return false }
        if let extra = ExtraField.labels[key] { return extra.number(value) != nil }
        if offer == .total || offer == .deposit || rental == .total {
            return OfferReading.labeledAmount(value) != nil
        }
        if offer == .pickup || offer == .delivery || offer == .cancel || rental == .startWindow || rental == .endWindow
        {
            return dateValue(value)
        }
        if offer == .identifier {
            return value.range(of: #"^(?:[0-9]{1,8}|[A-Za-z]{1,5}-?[0-9]{1,8})$"#, options: .regularExpression) != nil
        }
        if offer == .terms { return false }  // free-form fine print stays in the original
        if offer == .vendor || offer == .carrier || rental == .vendor { return businessName(value) }
        if rental == .fromCity || rental == .toCity {
            return businessName(value) && (try? ReservationInput.city(value)) != nil
        }
        if rental == .equipment {
            return value.lowercased().range(
                of:
                    #"^(?:[0-9]{1,2}(?:[ x×-]{1,3}[0-9]{1,2})?(?:[ -]?(?:ft\.?|feet|foot|'|′))? ?)?(?:cargo |rental |moving |box |cargo box |utility |portable )?(?:truck|trailer|container|van|pod|pods|u-box|u-haul|pickup)$"#,
                options: .regularExpression) != nil
        }
        if rental == .coverage {
            return [
                "safemove", "safemove plus", "safehaul", "safeload", "cpo", "coo", "cai",
                "full value", "full value protection", "released value", "released value protection",
                "declined", "none selected",
            ].contains(value.lowercased())
        }
        // The remaining fields have closed parsers (role, type, cash,
        // valuation, service, hours, crew). No free text can pass here.
        let text = key + ": " + value
        if let offer, (try? OfferReading(pasted: text).hints.first?.used) == true,
            [.role, .type, .valuation, .cash].contains(offer)
        {
            return true
        }
        if let rental, (try? ReservationReading(pasted: text).hints.first?.used) == true,
            [.kind, .hours, .workers].contains(rental)
        {
            return true
        }
        return false
    }

    private static func businessName(_ value: String) -> Bool {
        guard value.utf8.count <= 100, value.contains(where: \.isLetter),
            value.allSatisfy({ $0.isLetter || " &-',.‘’".contains($0) }),
            value.range(of: #"\.[^\s,]"#, options: .regularExpression) == nil
        else { return false }
        let words = value.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
        let sensitive: Set<String> = [
            "https", "http", "www", "com", "org", "net", "email", "dot", "address", "phone", "street", "st",
            "road", "rd", "suite", "ave", "avenue", "drive", "lane", "apartment", "apt", "unit", "location",
            "access", "password", "key", "login", "secret", "verification", "code", "pin", "lockbox", "passcode",
            "card", "bank", "account", "pay", "zelle", "venmo", "cash", "transfer", "wire", "send", "text", "call",
        ]
        return !words.isEmpty && words.count <= 10 && sensitive.isDisjoint(with: words)
    }

    private static func dateValue(_ raw: String) -> Bool {
        // Slash dates are accepted only when both order and four-digit
        // year are clear. Month words may still require a plan reference.
        let day =
            #"(?:(?:sunday|monday|tuesday|wednesday|thursday|friday|saturday) )?(?:[12][0-9]{3}-[01][0-9]-[0-3][0-9]|(?:0?[1-9]|1[0-2])/(?:1[3-9]|2[0-9]|3[01])/[12][0-9]{3}|(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?) [0-9]{1,2}(?:,? [12][0-9]{3})?)"#
        if WeekdayChange.supported(raw) { return true }
        let text = raw.lowercased()
        if text.hasPrefix("from ") {
            return text.range(of: "^from " + day + " to " + day + "$", options: .regularExpression) != nil
        }
        return text.range(
            of: "^" + day + "(?: (?:to|through|instead of|–|-) " + day + ")?$", options: .regularExpression) != nil
    }
}

enum ExtraField: Hashable {
    case extra, volume, weight
    static let labels: [String: Self] = [
        "additional amount requested": .extra, "extra requested": .extra, "extra charge": .extra,
        "additional charge": .extra, "additional payment requested": .extra,
        "new volume": .volume, "revised volume": .volume, "claimed volume": .volume,
        "new weight": .weight, "revised weight": .weight, "claimed weight": .weight,
    ]

    func number(_ input: String) -> String? {
        switch self {
        case .extra:
            guard let amount = OfferReading.labeledAmount(input), amount.amountCents > 0 else { return nil }
            return MoveMoney.input(amount)
        case .volume, .weight:
            let value = input.lowercased()
            let units = self == .volume ? [" ft3", " cu ft", " cubic feet"] : [" lb", " lbs", " pounds"]
            guard let suffix = units.first(where: { value.hasSuffix($0) }) else { return nil }
            let s = String(value.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
            guard
                let reading = try? ShipmentReading.parse(
                    volume: self == .volume ? s : "", weight: self == .weight ? s : ""),
                let amount = reading.volume ?? reading.weight
            else { return nil }
            return ShipmentReading.number(amount)
        }
    }
}
