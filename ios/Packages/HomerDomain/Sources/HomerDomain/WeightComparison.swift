import Foundation

public struct WeightProblem: Error, Equatable, Sendable {
    public let reason: WeightWords.Key
    public let field: WeightField?
    public init(_ reason: WeightWords.Key, _ field: WeightField? = nil) {
        self.reason = reason
        self.field = field
    }
}

public struct Weighing: Equatable, Sendable {
    public let gross, tare, printed: Int?
    public let net: Int
    public let netGap: Int?
    fileprivate init(_ data: [WeightField: Int], ticket: WeightTicket) throws(WeightProblem) {
        let fields = ticket.fields
        gross = data[fields[0]]
        tare = data[fields[1]]
        printed = data[fields[2]]
        if let gross, let tare {
            guard gross > tare else { throw WeightProblem(.reversed, fields[0]) }
            let calculated = gross - tare
            net = calculated
            netGap = printed.map { $0 - calculated }
        } else {
            guard gross == nil, tare == nil else { throw WeightProblem(.both, gross == nil ? fields[0] : fields[1]) }
            guard let printed else { throw WeightProblem(.required, fields[0]) }
            net = printed
            netGap = nil
        }
    }
}

public struct WeightGap: Equatable, Sendable {
    public let label: WeightWords.Key
    let compact: WeightWords.Key
    public let difference: Int
}

public struct WeightComparison: Equatable, Sendable {
    public let first: Weighing
    public let next: Weighing?
    public let offer, bill: Int?
    public let gaps: [WeightGap]
    public let outcome: WeightOutcome

    public init(_ values: [WeightField: String], second: Bool, confirmed: Bool) throws(WeightProblem) {
        var data: [WeightField: Int] = [:]
        for field in WeightField.allCases {
            if !second && WeightTicket.second.fields.contains(field) { continue }
            guard let raw = values[field] else { continue }
            if raw.utf16.count <= 32 && raw.trimmingCharacters(in: WeightNumber.spaces).isEmpty { continue }
            guard let amount = WeightNumber.pounds(raw) else { throw WeightProblem(.invalid, field) }
            data[field] = amount
        }
        let first = try Weighing(data, ticket: .first)
        let next = second ? try Weighing(data, ticket: .second) : nil
        guard confirmed else { throw WeightProblem(.confirmPairs) }
        self.first = first
        self.next = next
        offer = data[.offer]
        let bill = data[.bill]
        self.bill = bill
        var results: [WeightGap] = []
        func gap(_ label: WeightWords.Key, _ compact: WeightWords.Key, _ n: Int?) {
            if let n { results.append(.init(label: label, compact: compact, difference: n)) }
        }
        let fromOffer = offer.map { first.net - $0 }
        let fromBill = bill.map { $0 - first.net }
        let fromFirst = next.map { $0.net - first.net }
        let fromNext = next.flatMap { s in bill.map { $0 - s.net } }
        gap(.offerGap, .offerGapTag, fromOffer)
        gap(.billGap, .billGapTag, fromBill)
        gap(.changeGap, .changeGapTag, fromFirst)
        gap(.afterGap, .afterGapTag, fromNext)
        gaps = results
        if (first.netGap ?? 0) != 0 || (next?.netGap ?? 0) != 0 {
            outcome = .checkNet
        } else if (fromBill ?? 0) != 0 || (fromNext ?? 0) != 0 {
            outcome = .checkBill
        } else if (fromFirst ?? 0) != 0 {
            outcome = .checkSecond
        } else if (fromOffer ?? 0) != 0 {
            outcome = .checkOffer
        } else if first.netGap != nil || !results.isEmpty {
            outcome = .matches
        } else {
            outcome = first.gross == nil ? .single : .arithmetic
        }
    }

    /// A fixed note from a confirmed calculation. No names, pasted lines,
    /// ticket numbers or identifiers. Compare the text again at handoff.
    public func note(_ w: WeightWords) -> String {
        var lines = [w[.noteTitle]]
        if first.gross != nil || next?.gross != nil { lines.append(w[.formula]) }
        func at(_ key: WeightWords.Key, _ n: Int, _ signed: Bool = false) -> String {
            w[key] + " " + WeightNumber.digits(n, signed: signed)
        }
        func show(_ key: WeightWords.Key, _ t: Weighing) {
            if let gross = t.gross, let tare = t.tare {
                lines.append(
                    "\(w[key]) · \(WeightNumber.digits(gross)) − \(WeightNumber.digits(tare)) = \(WeightNumber.digits(t.net))"
                )
                if let printed = t.printed, let netGap = t.netGap {
                    lines.append("\(at(.netTag,printed)) · \(at(.shownTag,netGap,true))")
                }
            } else {
                lines.append("\(w[key]) · \(at(.netTag,t.net))")
            }
        }
        show(.firstTag, first)
        if let next { show(.nextTag, next) }
        if let offer { lines.append(at(.offerTag, offer)) }
        if let bill { lines.append(at(.billTag, bill)) }
        for gap in gaps { lines.append(at(gap.compact, gap.difference, true)) }
        return lines.joined(separator: "\n")
    }
}

public struct WeightGuidance: Equatable, Sendable {
    public private(set) var trip: WeightTrip = .unsure
    public private(set) var method: WeightMethod = .unknown
    public private(set) var moment: WeightMoment = .unknown
    public init() {}
    public mutating func choose(_ new: WeightTrip) {
        if trip != new {
            trip = new
            method = .unknown
            moment = .unknown
        }
    }
    public mutating func choose(_ new: WeightMethod) {
        method = trip.methods.contains(new) ? new : .unknown
    }
    public mutating func choose(_ new: WeightMoment) {
        moment = trip.moments.contains(new) ? new : .unknown
    }

    public func prompt(reweighed: Bool = false) -> WeightPrompt {
        if reweighed { return .papers }
        switch (trip, method, moment) {
        case (.us, _, .started), (.wa, _, .started): return .papers
        case (.us, _, .pending): return .waiting
        case (.us, .origin, .disclosed): return .demand
        case (.wa, _, .before): return .prices
        default: return .ask
        }
    }
    public func procedure(reweighed: Bool = false) -> WeightWords.Key? {
        if reweighed { return .savedReweigh }
        if moment == .started && trip != .unsure { return .after }
        if trip == .us && method == .destination { return .backWeigh }
        if trip == .us && method == .alternative { return .platform }
        return nil
    }
    public func question(
        _ w: WeightWords, result: WeightComparison? = nil, include: Bool = false, noPounds: Bool = false,
        reweighed: Bool = false
    ) -> String {
        var lines = [w[prompt(reweighed: reweighed || result?.next != nil).key]]
        if let result { lines.append(w[result.outcome.question]) }
        if noPounds { lines.append(w[.conversions]) }
        if include, let result {
            lines.append(w[.header])
            lines.append(result.note(w))
        }
        return lines.joined(separator: "\n\n")
    }
}
