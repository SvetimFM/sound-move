import Foundation

/// Word spotting is deliberately separate from the user's selections. No
/// string supplied here is saved, echoed, forwarded or interpreted as a URL.
public struct PaymentReview: Equatable, Sendable {
    public private(set) var matches: [PaymentTopic]?
    public private(set) var tooLong = false
    public var chosen = Set<PaymentTopic>()

    public init() {}

    public init(_ message: IncomingMessage) { matches = message.topics }

    public mutating func review(_ excerpt: String) {
        guard excerpt.utf8.prefix(4097).count <= 4096 else {
            matches = nil
            tooLong = true
            return
        }
        tooLong = false
        matches = Self.topics(in: excerpt)
    }

    // Callers outside the 4 KB check must bound the message before use.
    static func topics(in excerpt: String) -> [PaymentTopic] {
        var line = " "
        for scalar in excerpt.decomposedStringWithCompatibilityMapping.lowercased().unicodeScalars {
            switch scalar.properties.generalCategory {
            case .nonspacingMark, .enclosingMark, .spacingMark, .format: continue
            default: break
            }
            switch scalar.value {
            case 48...57, 97...122: line.unicodeScalars.append(scalar)
            default: if line.last != " " { line.append(" ") }
            }
        }
        line.append(" ")
        return PaymentTopic.allCases.filter { topic in
            topic.words.contains { line.contains(" " + $0 + " ") }
        }
    }

    public var feedback: String? {
        if tooLong { return PaymentGuide.tooLong }
        guard let matches else { return nil }
        return matches.isEmpty ? PaymentGuide.none : PaymentGuide.limits
    }

    /// Keep the order stable while a person selects multiple items.
    public var topics: [PaymentTopic] {
        let first = matches ?? []
        return first + PaymentTopic.allCases.filter { !first.contains($0) }
    }
}

public struct PaymentContext: Sendable, Equatable {
    public let company: String?
    public let alert: CompanyAlert?
    public let reminder: String?
    public let registry: URL?
    public var missingOffer: Bool { company == nil && reminder != nil }

    public init(_ board: MoveBoard?, offerID: UUID? = nil, now: Date) {
        registry = board?.route.registry
        guard let board,
              let offer = board.offers.first(where: { $0.id == (offerID ?? board.selected?.id) }) else {
            company = nil
            alert = nil
            reminder = offerID == nil ? nil : PaymentWords()(.gone)
            return
        }
        company = offer.value.terms.vendor
        let handoff = HandoffCheck(board: board, offer: offer, now: now)
        alert = handoff.alerts.first
        if let concern = handoff.concerns.first { reminder = concern }
        else if offer.value.terms.blankFields { reminder = PaymentTopic.blanks.action }
        else if offer.value.terms.cashOnly { reminder = PaymentTopic.cash.action }
        else { reminder = handoff.gaps.first }
    }
}
