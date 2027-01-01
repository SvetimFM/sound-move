import Foundation
import HomerContracts

/// Local candidate reader for a single *selection* from an estimate.
/// It never emits an accepted quote or tries to decide what somebody owes.
/// Keep the decision order in step with kit/src/pricerows.mjs.
enum ChargeReader {
    private typealias P = QuoteNumberPatterns
    private typealias Word = ChargeWords.Phrase
    private enum Heading { case total, deposit, both }
    private static let allowed = try! NSRegularExpression(pattern: #"^[\p{L}\p{M}0-9 .,:()’'"‑–-]+$"#)
    private static let controls = try! NSRegularExpression(pattern: #"[\p{Cf}\p{Cc}\p{Zl}\p{Zp}\p{Cs}]"#)
    private static let contact = try! NSRegularExpression(
        pattern: AccessPatterns.walkContact, options: .caseInsensitive)
    private static let digit = try! NSRegularExpression(pattern: "[0-9]")

    private static func replacing(_ pattern: NSRegularExpression, _ text: String, with new: String = " ") -> String {
        pattern.stringByReplacingMatches(
            in: text, range: NSRange(location: 0, length: text.utf16.count), withTemplate: new)
    }
    private static func comparable(_ value: String) -> String {
        let plain = replacing(P.priceControls, value.precomposedStringWithCompatibilityMapping, with: "")
        return QuoteNumbers.compact(plain).lowercased()
    }
    private static func heading(_ text: String) -> Heading? {
        let lower = comparable(text)
        if P.priceStreet.numericTest(lower) { return nil }
        let deposit = P.depositHeading.numericTest(lower) || P.maybeDeposit.numericTest(lower)
        let rest = replacing(P.otherTotal, lower)
        let total = P.priceHeading.numericTest(rest) || P.maybeTotal.numericTest(rest)
        if deposit && total { return .both }
        return deposit ? .deposit : total ? .total : nil
    }

    static func validLabel(_ text: String) -> Bool {
        guard text.utf16.count <= 120, !controls.numericTest(text),
            MoveTextPrivacy.publicField(text), !contact.numericTest(text.precomposedStringWithCompatibilityMapping),
            ClassERedaction.redactClassE(text) == text
        else { return false }
        let compact = QuoteNumbers.compact(text)
        return allowed.numericTest(compact) && compact.contains(where: \.isLetter)
            && !P.rowUnsafeLabel.numericTest(compact.lowercased()) && !QuoteNumbers.serviceName(compact).isEmpty
    }
    static func separate(_ lower: String) -> Bool {
        heading(lower) != nil || P.moneyContext.numericTest(lower) || P.rowOutside.numericTest(lower)
            || P.rowRates.numericTest(lower) || P.holdLabel.numericTest(lower)
    }
    static func adjustment(_ lower: String) -> Bool {
        P.adjustment.numericTest(lower) || P.priceCredit.numericTest(lower)
    }

    static func read(_ raw: String, example: Bool) throws -> ChargeSheet {
        guard raw.utf8.prefix(200_001).count <= 200_000 else { throw ChargeIssue(.tooLong) }
        guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ChargeIssue(.empty) }
        let pieces = raw.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        guard pieces.count <= 5_000 else { throw ChargeIssue(.tooLong) }
        guard ClassERedaction.redactClassE(raw) == raw else { throw ChargeIssue(.sensitive) }
        var source = [(number: Int, text: String, lower: String)]()
        for (index, value) in pieces.enumerated() {
            let text = QuoteNumbers.compact(String(value))
            if text.isEmpty { continue }
            let normalized = comparable(text)
            if text.utf16.count > 300 && (P.priceSignal.numericTest(normalized) || heading(normalized) != nil) {
                throw ChargeIssue(.longRow)
            }
            if !P.priceWeight.numericTest(normalized), P.foreign.numericTest(replacing(P.priceArticle, normalized)) {
                throw ChargeIssue(.currency)
            }
            source.append((index + 1, text, normalized))
        }
        func lower(_ index: Int) -> String { source.indices.contains(index) ? source[index].lower : "" }
        var count = 0
        var lines = [ChargeLine]()
        for (index, item) in source.enumerated() {
            if let line = candidate(
                item.text, number: item.number, prior: lower(index - 1), next: lower(index + 1), after: lower(index + 2)
            ) {
                if line.role.service { count += 1 }
                guard count <= ChargeSheet.limit, lines.count < ChargeSheet.limit + 2 else {
                    throw ChargeIssue(.tooMany)
                }
                lines.append(line)
            }
        }
        guard !lines.isEmpty else { throw ChargeIssue(.noEntries) }
        return ChargeSheet(lines: lines, ignored: source.count - lines.count, example: example)
    }

    private static func candidate(_ text: String, number: Int, prior: String, next: String, after: String)
        -> ChargeLine?
    {
        let s = text.lowercased()
        let shadow = comparable(s)
        let target = heading(s)
        let hasDigits = digit.numericTest(shadow)
        let detached =
            target != nil && !hasDigits
            && (P.detached.numericTest(shadow) || P.priceBare.numericTest(shadow)
                || (P.detachedValue.numericTest(next) && !P.priceQuantity.numericTest(next))
                || (P.detachedValue.numericTest(prior) && !P.priceQuantity.numericTest(prior)))
        let figure = target != nil && P.priceNumber.numericTest(shadow) && !P.priceDate.numericTest(shadow)
        let disputed =
            target != nil && !P.priceMetadata.numericTest(shadow)
            && (P.pricePending.numericTest(replacing(P.pricePolicy, shadow)) || P.priceSpelled.numericTest(shadow)
                || (!hasDigits && P.priceVersion.numericTest(shadow)))
        guard P.priceSignal.numericTest(shadow) || detached || figure || disputed else { return nil }

        func line(_ note: Word, _ role: ChargeRole = .open, amount: Money? = nil, label: String = "") -> ChargeLine {
            let source = ChargeSource(number: number, excerpt: note == .hidden ? nil : text, note: note)
            return ChargeLine(source: source, role: role, label: label, amount: amount)
        }
        guard s.utf16.count <= 300, !P.unsafe.numericTest(s), s.utf8.elementsEqual(shadow.utf8),
            MoveTextPrivacy.publicField(text), !contact.numericTest(text.precomposedStringWithCompatibilityMapping),
            ClassERedaction.redactClassE(text) == text,
            !s.contains(where: { "<>#@\\{}".contains($0) }),
            !P.rowUnsafeLabel.numericTest(replacing(P.money, s))
        else { return line(.hidden) }
        if target == .both { return line(.mixed) }
        if disputed { return line(.version) }
        if detached { return line(.split) }
        guard hasDigits, !P.foreign.numericTest(s) else { return line(.unclear) }
        let question = P.question.numericTest(s)
        if target == nil && !question {
            if P.rowRates.numericTest(s) { return line(.rate, .omit) }
            if P.rowOutside.numericTest(s) { return line(.separate, .omit) }
        }

        let matches = P.money.matches(in: s, range: NSRange(location: 0, length: s.utf16.count))
        // Require explicit currency in a paste. A single typed amount is
        // different, because the edit field itself specifies dollars.
        guard !question, matches.count == 1, let match = matches.first,
            match.range(at: 3).location != NSNotFound || match.range(at: 6).location != NSNotFound,
            let range = Range(match.range, in: s),
            let value = QuoteNumbers.inputMoney(String(s[range]), signed: true)
        else { return line(.unclear) }
        if P.prior.numericTest(prior) && !P.priceParty.numericTest(prior) && !P.priceLine.numericTest(prior) {
            return line(.unclear)
        }
        if P.following.numericTest(next) && !P.priceLine.numericTest(next) {
            guard P.detachedValue.numericTest(next), P.detached.numericTest(after),
                let following = heading(after), following != target
            else { return line(.unclear) }
        }
        if P.priceVersion.numericTest(s) { return line(.version) }
        let before = String(s[..<range.lowerBound])
        let rest = String(s[range.upperBound...])
        if P.amountBefore.numericTest(before) || P.amountAfter.numericTest(rest) { return line(.unclear) }
        let template = before + "@" + rest
        if let target {
            let total = target == .total
            let exact = (total ? P.priceRecognition : P.depositRecognition).numericTest(template)
            guard value.amountCents >= 0, exact || (total ? P.total : P.deposit).numericTest(template)
            else { return line(.unclear) }
            return line(.proposed, total ? .total : .deposit, amount: value)
        }
        guard let lower = P.line.numericMatch(template)?.numericGroup(1, in: template),
            let portion = Range(NSRange(location: 0, length: lower.utf16.count), in: text),
            text[portion].lowercased() == lower, validLabel(String(text[portion])),
            !P.holdLabel.numericTest(lower), !P.rowUncertain.numericTest(lower),
            !P.moneyContext.numericTest(lower)
        else { return line(.unclear) }
        let discount = adjustment(lower)
        if (discount && value.amountCents >= 0) || (!discount && s[range].hasPrefix("- ")) { return line(.sign) }
        if !discount && !P.rowServices.numericTest(lower) { return line(.unknown) }
        return line(.proposed, value.amountCents < 0 ? .credit : .charge, amount: value, label: String(text[portion]))
    }
}
