import Foundation
import HomerContracts

/// A short-lived reference for filling in terms already checked on paper.
/// The entry that is ultimately saved is the household's own independent
/// price for this shift. The price worksheet is never changed or approved.
public struct CrewRate: Identifiable, Hashable, Sendable {
    public var id: String { "\(version.uuidString)-\(lineNumber)" }
    public let option: String
    public let optionNumber: Int
    public let lineNumber: Int
    public let part: CrewShiftPart
    public let offerID: UUID?
    public let rate: Money
    public let basis: CrewBillBasis
    public let minimum: Int
    public let recording: CrewBillRecording
    public let increment: Int?
    private let version: UUID
    private let householdID: UUID
    private let moveID: UUID

    public var title: String { "\(optionNumber) · \(option) · line \(lineNumber)" }
    public var detail: String {
        let rule = increment.map { "Round up in \($0)-minute steps" } ?? recording.label
        return "\(part.label) · \(basis.label) · \(MoveMoney.display(rate)) · \(rule) · Minimum \(minimum) min"
    }

    fileprivate init?(board: MoveBoard, row: CostVersion, option: Int, index: Int, part: CrewShiftPart) {
        let sheet = row.value.sheet
        let line = sheet.lines[index]
        guard line.basis.isTime, line.part.rawValue == part.rawValue, line.rateHigh == line.rateLow,
            line.category == .labor || line.category == .transport, let minimum = line.minimum
        else { return nil }
        self.part = part
        self.option = sheet.title
        self.minimum = minimum
        optionNumber = option + 1
        lineNumber = index + 1
        offerID = sheet.offerId
        rate = line.rateLow
        basis = line.basis.timeUnit == .crewTime ? .crew : .worker
        let rule = HourlyRecording.rule(line)
        recording = CrewBillRecording(rawValue: rule.rawValue)
        increment = rule == .up ? line.increment : nil
        householdID = board.move.householdId
        moveID = board.move.id
        version = row.id
    }

    public func draft(for log: CrewShift) -> CrewBillInput {
        var value = CrewBillInput(log.bill)
        value.recording = recording
        value.increment = increment.map(String.init) ?? ""
        value.minimum = String(minimum)
        value.basis = basis
        value.rate = MoveMoney.input(rate)
        value.workers = ""
        value.varies = false
        return value
    }

    public func matches(_ bill: CrewBill) -> Bool {
        bill.rate == rate && bill.basis == basis && bill.minimum == minimum && bill.recording == recording
            && bill.increment == increment
    }
}

extension CrewBill {
    /// Even a zero minimum or a bare rate is a decision already made.
    public var acceptsPlannedRate: Bool {
        recording == .unknown && increment == nil && minimum == nil && rate == nil && basis == .unknown
            && workers == nil && !varies
    }
}

extension MoveBoard {
    public func crewRates(for log: CrewShift) -> [CrewRate] {
        guard log.bill.acceptsPlannedRate, (try? log.checkLog()) != nil else { return [] }
        let options = costOptions
        guard !options.isEmpty else { return [] }
        if let offer = log.offerId, !offers.contains(where: { $0.id == offer && $0.value.kind != .proposed }) {
            return []
        }
        let context = CostContext(self)
        var result = [CrewRate]()
        for (number, option) in options.enumerated() {
            guard let current = option.current, !current.fromGuide,
                option.hasCompleteHistory
            else { continue }
            let sheet = current.value.sheet
            guard sheet.offerId == log.offerId, current.value.reviewed == context.review(sheet),
                (try? sheet.validatePlan()) != nil, (try? checkCostSources(sheet)) != nil
            else { continue }
            result += sheet.lines.indices.compactMap {
                CrewRate(board: self, row: current, option: number, index: $0, part: log.part)
            }
        }
        return result
    }
}

extension CostOption {
    /// The first and last record can arrive while an intermediate version
    /// is still in transit. A single latest date alone is insufficient.
    fileprivate var hasCompleteHistory: Bool {
        let complete = RevisionOrder.heads(
            versions, root: id, valid: { $0.value.type == "move.cost_plan_recorded" },
            owner: { $0.value.seriesId }, parents: { $0.value.previousIds })
        return complete.count == 1 && complete.first?.id == current?.id
    }
}
