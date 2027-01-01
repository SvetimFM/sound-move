import Foundation

/// Calendar components printed in the FMCSA selection. Never a verification,
/// expiration or transaction time. The Washington worksheet has no such field.
public struct ListingDataDate: Equatable, Sendable {
    public enum Kind: String, Sendable {
        case dated, missing, impossible
    }
    private struct Day: Equatable, Sendable {
        let year: Int
        let month: Int
        let day: Int

        init?(_ fields: [String]) {
            guard fields.count == 3, let month = Int(fields[0]), let day = Int(fields[1]), let year = Int(fields[2]),
                year > 0, (1...12).contains(month)
            else { return nil }
            let leap = year.isMultiple(of: 4) && (!year.isMultiple(of: 100) || year.isMultiple(of: 400))
            let last = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1]
            guard (1...last).contains(day) else { return nil }
            self.year = year
            self.month = month
            self.day = day
        }
    }

    public let kind: Kind
    private let day: Day?

    init(_ fields: [String]?) {
        day = fields.flatMap(Day.init)
        kind = fields == nil ? .missing : (day == nil ? .impossible : .dated)
    }

    public func label(spanish: Bool) -> String? {
        guard let day else { return nil }
        let month = day.month - 1
        if spanish {
            return "\(day.day) de \(DateVocabulary.meses[month]) de \(day.year)"
        }
        return "\(DateVocabulary.months[month].capitalized) \(day.day), \(day.year)"
    }

    public func reminder(on date: Date = Date(), timeZone: TimeZone = .current) -> MoverWords.Phrase {
        guard let day else { return kind == .missing ? .dataMissing : .dataInvalid }
        var local = Calendar(identifier: .gregorian)
        local.timeZone = timeZone
        let today = local.dateComponents([.year, .month, .day], from: date)
        guard let year = today.year, let month = today.month, let number = today.day else { return .dataCurrent }
        return (day.year, day.month, day.day) > (year, month, number) ? .dataFuture : .dataCurrent
    }
}
