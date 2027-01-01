import Foundation
import HomerContracts

/// The location of one rental is always an answer, never a route inference.
/// Guidance does not add a deadline, complete a task or change move state.
public struct RentalAdvice: Sendable, Equatable {
    public typealias Word = RentalWords.Phrase
    public let steps: [Word]
    public let script: Word
    public let context: [Word]
    public let sources: [Word]

    public init(_ walk: RentalWalk) {
        let local = walk.region == .seattle || walk.region == .washington
        let paid = walk.deposit != .no
        let leaving = walk.home == .leaving
        let returned = leaving && (walk.keys == .exchanged || walk.keys == .receipt)
        let area: Word = leaving ? (returned ? .afterStep : .leaveStep) : .enterStep
        let handoff: Word = walk.keys == .exchanged ? .askReceipt : walk.keys == .receipt ? .keepReceipt : .arrangeKeys
        let paper: Word =
            switch walk.checklist {
            case .lost: local && paid ? .needFreeCopy : .needCopy
            case .missing: .askOriginal
            case .incomplete: .correct
            case .signed: .compareSheet
            default: !leaving && paid ? .beforeDeposit : .findSheet
            }
        steps = walk.checklist == .signed ? [area, paper, handoff] : [paper, area, handoff]
        switch walk.checklist {
        case .lost: script = .askLost
        case .incomplete: script = .askChange
        case .missing: script = .askMissing
        default:
            if walk.keys == .exchanged {
                script = .askKeys
            } else if !leaving {
                script = .askIn
            } else if !returned {
                script = .askOut
            } else {
                script = paid ? .askMail : .askKeep
            }
        }
        var info = [Word]()
        if walk.deposit == .unsure { info.append(.clarifyDeposit) }
        if !local { info.append(.locality) } else if paid { info.append(.waChecklist) }
        if leaving && paid {
            info.append(.mail)
            if local { info += [.waReturn, .noClock] }
            info.append(.disputeStep)
        }
        var refs: [Word] = local ? [.sourceStart] : []
        if local && leaving { refs.append(.sourceEnd) }
        if walk.region == .seattle {
            info.append(.helpCity)
            refs += [.sourceCity, .sourceHelp]
        }
        context = info + [.seek]
        sources = refs
    }
}

extension RentalWords {
    public func title(_ walk: RentalWalk) -> String {
        "\(label(walk.home)) · \(label(walk.room)) \(walk.number)"
    }

    public func answers(_ walk: RentalWalk) -> [(String, String)] {
        [
            (self[.regionName], label(walk.region)), (self[.depositName], label(walk.deposit)),
            (self[.checklistName], label(walk.checklist)), (self[.keyStatus], label(walk.keys)),
        ]
    }

    public func finding(_ area: RentalArea, include: Bool = false) -> String {
        var pieces = [label(area.condition)]
        if !area.concerns.isEmpty {
            pieces.append(area.concerns.map { label($0) }.joined(separator: ", "))
        }
        if area.hasPhoto { pieces.append(self[.photoMark]) }
        if include, let detail = area.detail { pieces.append(detail) }
        return pieces.joined(separator: " · ")
    }

    public func overview(_ walk: RentalWalk) -> String {
        let result = walk.summary
        return "\(self[.seen]) · \(result.observed)     \(self[.concernCount]) · \(result.concerns)"
    }

    /// The only room text offered to ShareLink. Consent applies to this
    /// report alone. No move, source, contact, URL or billing object enters.
    public func report(_ walk: RentalWalk, include: Bool = false, demo: Bool = false) -> String? {
        guard walk.issue == nil else { return nil }
        let result = walk.summary
        var lines = demo ? [self[.demoWarning]] : []
        lines += [self[.copyTitle], title(walk)]
        lines.append(walk.observedOn.map { "\(self[.dayLabel]) · \($0)" } ?? self[.noDay])
        lines += ["", overview(walk)]
        lines += walk.areas.map { "\(label($0.part)) — \(finding($0,include:include))" }
        let left = result.open.map { label($0) }.joined(separator: ", ")
        lines += ["", left.isEmpty ? self[.allSeen] : "\(self[.leftOpen]) — \(left)"]
        if !include && walk.areas.contains(where: { $0.detail != nil }) { lines.append(self[.omitText]) }
        lines += ["", self[.summaryLimit]]
        return lines.joined(separator: "\n")
    }
}
