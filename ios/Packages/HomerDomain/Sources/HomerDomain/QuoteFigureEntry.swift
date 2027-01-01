import Foundation
import HomerContracts

/// State and input rules for the amount editor. No price is inferred from
/// an open suggestion. Signed text and the explicit choice have to agree.
public struct QuoteFigureEntry: Sendable, Equatable {
    public enum Kind: String, CaseIterable, Sendable {
        case charge = "Charge"
        case credit = "Credit"
    }
    public let row: QuoteFigure
    public var description: String
    public var amount: String
    public var kind: Kind

    public init(_ row: QuoteFigure) {
        self.row = row
        description = ""
        amount = ""
        kind = .charge
        if row.isCharge {
            let parts = EffectiveQuoteExtraction.splitLineItemText(row.displayValue)
            if row.state != .removed && row.state != .invalid {
                description = parts.description
            }
            if let money = QuoteNumbers.inputMoney(parts.amountText, signed: true) {
                if row.usable && money.amountCents < 0 { kind = .credit }
                if row.usable {
                    amount = MoveMoney.input(Money(amountCents: abs(money.amountCents), currency: "USD"))
                }
            }
        } else if row.usable {
            if let money = QuoteNumbers.inputMoney(row.displayValue), row.isMoney {
                amount = MoveMoney.input(money)
            } else {
                amount = row.displayValue
            }
        }
    }

    public enum Result: Equatable, Sendable {
        case ready(String)
        case issue(String)
        case unchanged
    }
    public var result: Result {
        guard amount.utf16.count <= 64, description.utf16.count <= 200 else {
            return .issue(row.entryHint)
        }
        if ClassERedaction.redactClassE(amount) != amount || ClassERedaction.redactClassE(description) != description {
            return .issue(MoveInputError.access.localizedDescription)
        }
        let next: String
        if row.isCharge {
            let name = QuoteNumbers.compact(description)
            guard name.contains(where: \.isLetter) else {
                return .issue("Give this line a short description from the quote.")
            }
            guard let price = QuoteNumbers.inputMoney(amount, signed: true) else {
                return .issue("Enter one USD amount with up to two decimal places. Choose Credit to subtract it.")
            }
            let n = price.amountCents
            if kind == .charge && (n < 0 || (n > 0 && QuoteNumberPatterns.adjustment.numericTest(name.lowercased()))) {
                return .issue(
                    "This looks like a credit. Choose Credit to subtract it, or check the description and sign.")
            }
            if kind == .credit && (n == 0 || amount.contains("+")) {
                return .issue("For a credit, enter a nonzero amount without a plus sign.")
            }
            let signed = Money(amountCents: kind == .credit ? -abs(n) : n, currency: "USD")
            next = "\(name): \(CommitPolicy.formatMoney(signed))"
        } else {
            next = amount
        }
        guard let value = row.representation(next) else { return .issue(row.entryHint) }
        if row.state == .recorded && value == row.presentedValue { return .unchanged }
        return .ready(value)
    }

    public var inputLabel: String {
        if row.isCharge { return kind == .charge ? "Charge in US dollars" : "Credit in US dollars" }
        switch row.id {
        case "estimatedVolumeCuFt": return "Volume in cubic feet"
        case "estimatedWeightLb": return "Weight in pounds"
        case "deposit": return "Deposit in US dollars"
        default: return "Total in US dollars"
        }
    }
}

extension QuoteFigure {
    public var isMoney: Bool { id == "total" || id == "deposit" || isCharge }
    public var mayRemove: Bool { state != .absent && state != .removed }
    public var caption: String {
        switch state {
        case .checked: "Matches a cited line"
        case .recorded: "Household entry"
        case .invalid: competing.count > 1 ? "Household entries differ" : "Check earlier entry"
        case .open: "Check the original"
        case .absent: "No entry yet"
        case .removed: "Left out of this reading"
        }
    }
    public var presentedValue: String? {
        usable ? representation(displayValue) : nil
    }
    fileprivate func representation(_ text: String) -> String? {
        guard text != CommitPolicy.lineItemExcludedValue else { return nil }
        return Self.representation(text, path: id)
    }
    static func representation(_ text: String, path: String) -> String? {
        if text == CommitPolicy.lineItemExcludedValue { return text }
        if path.hasPrefix("lineItems[") {
            guard let line = EffectiveQuoteExtraction.parseLineItem(text) else { return nil }
            return "\(line.description): \(CommitPolicy.formatMoney(line.amount))"
        }
        if path == "total" || path == "deposit" { return QuoteNumbers.inputMoney(text).map(CommitPolicy.formatMoney) }
        let pounds = path == "estimatedWeightLb"
        guard let n = QuoteNumbers.inputMeasurement(text, pounds: pounds) else { return nil }
        let number = Int(exactly: n).map(String.init) ?? String(n)
        return "\(number) \(pounds ? "lb" : "cu ft")"
    }
    public var guide: String {
        switch id {
        case "total": "Use the full move price. Check for a later total, a rate, a balance or another currency."
        case "deposit": "Use the deposit the mover requests. Enter zero only if the quote says so."
        case "estimatedWeightLb": "Look for a shipment weight in pounds. A price per pound is a rate."
        case "estimatedVolumeCuFt":
            "Look for the shipment volume in cubic feet. Check the unit before entering the number."
        default:
            "Match this line to the original once. A charge adds to the sum and a credit subtracts. Leave duplicate or extra lines out."
        }
    }
}

extension QuoteFigures {
    /// A missing line is distinct from a checked zero. Even an arithmetic
    /// match describes only the listed rows. It cannot confirm completeness.
    public func sumNote(for quote: QuoteExtraction) -> String? {
        guard breakdownNote == nil, !resolved.isEmpty, resolved == quote.lineItems,
            QuoteVerification.supportedBreakdown(quote)
        else { return nil }
        let sum = resolved.reduce(0) { $0 + $1.amount.amountCents }
        let text = "Listed lines add up to \(CommitPolicy.formatMoney(.init(amountCents: sum,currency:"USD")))."
        guard let total = quote.total else { return text + " Check the full price separately." }
        let difference = total.value.amountCents - sum
        guard difference != 0 else { return text + " Check for missing services or extra fees." }
        let magnitude = CommitPolicy.formatMoney(.init(amountCents: abs(difference), currency: "USD"))
        return text + " The stated total is \(magnitude) \(difference > 0 ? "higher" : "lower")."
    }
}
