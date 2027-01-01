import Foundation
import HomerContracts

/// Require the complete physical row in both the text and its visible rendering.
/// Generic span normalization can discard a hyphen before a line break. It is
/// unsuitable for deciding the sign, unit or context of a number on its own.
enum NumericCitation {
    private typealias P = QuoteNumberPatterns
    private typealias N = QuoteNumbers
    private typealias Page = SpanNormalization.PageSlice
    private struct Row {
        let id: String
        let text: String
        let price: PriceContext
        var lower: String { price.lower }
    }
    private struct Charge {
        let label: String
        let cents: Int
    }
    private enum Role: String {
        case total, deposit
        case weight = "estimatedWeightLb", volume = "estimatedVolumeCuFt"

        var priceField: PriceContext.Field? {
            switch self {
            case .total: .total
            case .deposit: .deposit
            default: nil
            }
        }
        func possibleMeasure(_ text: String) -> Bool {
            switch self {
            case .total, .deposit: false
            case .weight: P.maybeWeight.numericTest(text)
            case .volume: P.maybeVolume.numericTest(text)
            }
        }
    }
    private struct Target {
        let role: Role
        let id: String
        let number: Double
        init(_ role: Role, _ span: Span, _ number: Double) {
            self.role = role
            self.id = key(span)
            self.number = number
        }
    }

    private static func key(_ span: Span) -> String { "\(span.page)/\(N.compact(span.quote))" }

    private static func charge(_ text: String, _ token: N.Token<Int>) -> Charge? {
        guard let label = P.line.numericMatch(token.template)?.numericGroup(1, in: token.template),
            label.utf16.count <= 200, label.utf8.contains(where: { (97...122).contains($0) }),
            !P.holdLabel.numericTest(label), !P.question.numericTest(text),
            PriceContext.validService(text, label: label, cents: token.value),
            !token.text.hasPrefix("- ") || P.adjustment.numericTest(label) || P.priceCredit.numericTest(label)
        else { return nil }
        return Charge(label: label, cents: token.value)
    }

    private static func singleCharge(_ text: String) -> Charge? {
        let items = N.amounts(text)
        guard items.count == 1, let item = items.first else { return nil }
        return charge(text, item)
    }

    /// A whole equation may support its explicitly labelled result once the
    /// named charges add up exactly. Never use the per-unit rate as the total.
    private static func amount(_ text: String, role: Role) -> Int? {
        let parts = text.components(separatedBy: " = ")
        var sum = 0
        if parts.count > 1 {
            guard role == .total, parts.count == 2, let lhs = parts.first else { return nil }
            let terms = lhs.components(separatedBy: " + ")
            guard (2...12).contains(terms.count) else { return nil }
            for term in terms {
                guard let item = singleCharge(term) else { return nil }
                sum += item.cents
            }
        }
        let items = N.amounts(parts.last ?? "")
        guard items.count == 1, let item = items.first, item.value >= 0,
            (role == .total ? P.total : P.deposit).numericTest(item.template),
            parts.count == 1 || sum == item.value
        else { return nil }
        return item.value
    }

    private static func read(_ text: String, role: Role) -> Double? {
        if role == .total || role == .deposit { return amount(text, role: role).map(Double.init) }
        let items = N.measures(text)
        guard items.count == 1, let item = items.first,
            (role == .weight ? P.weight : P.volume).numericTest(item.template)
        else { return nil }
        return item.value
    }

    static func checked(_ output: QuoteExtraction, pages: [SpanNormalization.PageSlice], ocr: [Int: String]? = nil)
        -> Set<String>
    {
        guard QuotePageReview.ordered(pages) else { return [] }
        let source = accepted(output, pages: pages)
        guard let ocr, !source.isEmpty else { return source }
        guard QuotePageReview.covers(pages, ocr: ocr) else { return [] }
        let visible = ocr.keys.sorted().map { Page(page: $0, text: ocr[$0] ?? "") }
        return source.intersection(accepted(output, pages: visible))
    }

    /// A rule marker records the original context checks. Still require the
    /// stored value and its own citation to agree on every device.
    static func supportsSaved(_ path: String, quote: QuoteExtraction, pageCount: Int) -> Bool {
        guard let role = Role(rawValue: path) else { return false }
        let span: Span?
        let value: Double?
        switch role {
        case .total:
            span = quote.total?.span
            value = quote.total.flatMap { N.supported($0.value) ? Double($0.value.amountCents) : nil }
        case .deposit:
            span = quote.deposit?.span
            value = quote.deposit.flatMap { N.supported($0.value) ? Double($0.value.amountCents) : nil }
        case .volume:
            span = quote.estimatedVolumeCuFt?.span
            value = quote.estimatedVolumeCuFt?.value
        case .weight:
            span = quote.estimatedWeightLb?.span
            value = quote.estimatedWeightLb?.value
        }
        guard let value, let text = rowText(span, pageCount: pageCount) else { return false }
        return read(text, role: role) == value
    }

    static func supportsSaved(_ item: QuoteLineItem, pageCount: Int) -> Bool {
        guard N.supported(item.amount, signed: true), let text = rowText(item.span, pageCount: pageCount),
            let line = singleCharge(text)
        else { return false }
        return line.label == N.compact(item.description).lowercased() && line.cents == item.amount.amountCents
    }

    private static func rowText(_ span: Span?, pageCount: Int) -> String? {
        guard let span, (1...1000).contains(pageCount), (1...pageCount).contains(span.page) else { return nil }
        let text = N.compact(span.quote)
        let lower = text.lowercased()
        guard (4...300).contains(lower.utf16.count), !P.unsafe.numericTest(lower), !P.question.numericTest(lower),
            ClassERedaction.redactClassE(text) == text
        else { return nil }
        return lower
    }

    private static func accepted(_ output: QuoteExtraction, pages: [Page]) -> Set<String> {
        var rows: [Row] = []
        var foreign = false
        var printed: [String: Int] = [:]
        var count = 0
        var size = 0
        for page in pages {
            size += page.text.utf16.count
            guard size <= QuotePageReview.textLimit else { return [] }
            for raw in page.text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
                count += 1
                guard count <= 5000 else { return [] }
                let text = N.compact(String(raw))
                guard !text.isEmpty else { continue }
                let lower = text.lowercased()
                let price = PriceContext(lower)
                if price.isForeign || price.isExcessive { foreign = true }
                printed[lower, default: 0] += 1
                rows.append(Row(id: "\(page.page)/\(text)", text: text, price: price))
            }
        }
        var targets: [Target] = []
        if !foreign {
            for (role, field) in [(Role.total, output.total), (.deposit, output.deposit)] {
                if let field, let span = field.span, N.supported(field.value) {
                    targets.append(Target(role, span, Double(field.value.amountCents)))
                }
            }
        }
        for (role, field) in [(Role.weight, output.estimatedWeightLb), (.volume, output.estimatedVolumeCuFt)] {
            if let field, let span = field.span { targets.append(Target(role, span, field.value)) }
        }
        var cited: [String: Int] = [:]
        if !foreign, output.lineItems.count <= QuoteVerification.maximumLines {
            for item in output.lineItems {
                if let span = item.span { cited[key(span), default: 0] += 1 }
            }
        }
        var accepted: Set<String> = []
        var unresolved: Set<String> = []
        var charges: [String: Charge] = [:]
        var services: [String: Int] = [:]
        func shadow(_ i: Int) -> String { rows.indices.contains(i) ? rows[i].price.shadow : "" }
        for (i, row) in rows.enumerated() {
            let lower = row.lower
            let digits = lower.utf8.contains { (48...57).contains($0) }
            let nearby =
                (i > 0 && P.detachedValue.numericTest(rows[i - 1].lower))
                || (i + 1 < rows.count && P.detachedValue.numericTest(rows[i + 1].lower))
            let blocked =
                lower.utf16.count > 300 || P.unsafe.numericTest(lower) || P.question.numericTest(lower)
                || (P.prior.numericTest(shadow(i - 1))
                    && !P.priceLine.numericTest(shadow(i - 1)) && !P.priceParty.numericTest(shadow(i - 1)))
                || (P.following.numericTest(shadow(i + 1)) && !P.priceLine.numericTest(shadow(i + 1)))
            let evidence = row.price.evidence(prior: shadow(i - 1), next: shadow(i + 1), after: shadow(i + 2))
            for target in targets {
                let match = row.id == target.id
                let path = target.role.rawValue
                if let field = target.role.priceField {
                    guard match || (evidence != .inactive && row.price.fields.contains(field)) else { continue }
                    guard evidence == .possible, row.price.fields.contains(field),
                        ClassERedaction.redactClassE(row.text) == row.text,
                        read(lower, role: target.role) == target.number
                            || (!match && row.price.simpleAmount(field).map(Double.init) == target.number)
                    else {
                        unresolved.insert(path)
                        continue
                    }
                    if match { accepted.insert(path) }
                } else if !digits {
                    if (nearby || P.detached.numericTest(lower)) && target.role.possibleMeasure(lower) {
                        unresolved.insert(path)
                    }
                } else if match || target.role.possibleMeasure(lower) {
                    if blocked || (i > 0 && P.prior.numericTest(rows[i - 1].lower))
                        || (i + 1 < rows.count && P.following.numericTest(rows[i + 1].lower))
                        || read(lower, role: target.role) != target.number
                        || ClassERedaction.redactClassE(row.text) != row.text
                    {
                        unresolved.insert(path)
                    } else if match {
                        accepted.insert(path)
                    }
                }
            }
            if !digits {
                if nearby && !cited.isEmpty && lower.utf16.count <= 200 {
                    services[N.serviceName(lower), default: 0] += 1
                }
                continue
            }
            guard !cited.isEmpty, lower.utf16.count <= 300, let line = singleCharge(lower) else { continue }
            services[N.serviceName(line.label), default: 0] += 1
            guard !blocked, printed[lower] == 1, cited[row.id] == 1,
                ClassERedaction.redactClassE(row.text) == row.text
            else { continue }
            charges[row.id] = line
        }
        accepted.subtract(unresolved)
        for (index, item) in output.lineItems.enumerated() {
            guard let span = item.span, N.supported(item.amount, signed: true), let line = charges[key(span)],
                services[N.serviceName(line.label)] == 1,
                line.cents == item.amount.amountCents, line.label == N.compact(item.description).lowercased()
            else { continue }
            accepted.insert("lineItems[\(index)]")
        }
        return accepted
    }
}
