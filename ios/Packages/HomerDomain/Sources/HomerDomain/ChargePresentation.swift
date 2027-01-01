import Foundation
import HomerContracts

public struct ChargeMetric: Identifiable, Equatable, Sendable {
    public let key: ChargeWords.Phrase
    public let value: String
    public var id: String { key.rawValue }
}

extension ChargeComparison {
    public func amounts(_ w: ChargeWords) -> [ChargeMetric] {
        let rows: [(ChargeWords.Phrase, Money?)] = [
            (.fees, count == 0 ? nil : charges), (.credits, count == 0 ? nil : credits),
            (.listed, sum), (.total, total), (.deposit, deposit),
        ]
        return rows.map { .init(key: $0.0, value: $0.1.map(CommitPolicy.formatMoney) ?? w(.missing)) }
    }
}

extension ChargeReview {
    public var counts: [ChargeMetric] {
        let a = sheet.audit
        var metrics: [ChargeMetric] = [.init(key: .count, value: String(a.included))]
        if a.left > 0 { metrics.append(.init(key: .left, value: String(a.left))) }
        if sheet.ignored > 0 { metrics.append(.init(key: .other, value: String(sheet.ignored))) }
        if !a.unresolved.isEmpty { metrics.append(.init(key: .progress, value: String(a.unresolved.count))) }
        if !a.repeated.isEmpty { metrics.append(.init(key: .repeated, value: String(a.repeated.count))) }
        return metrics
    }
    public var warning: Word? {
        if !sheet.audit.competing.isEmpty { return .multiple }
        if !sheet.audit.unresolved.isEmpty { return .openLines }
        if !sheet.audit.repeated.isEmpty { return .duplicate }
        return nil
    }
    public var canConfirmLines: Bool { sheet.audit.unresolved.isEmpty && !sheet.audit.empty }
    public func pageLabel(_ page: ChargePage) -> String {
        if page.count > 1 { return "\(page.index+1) \(words(.of)) \(page.count)" }
        return words(page.focused ? .flagged : .originals)
    }
}

extension ChargePage.Row {
    public var index: Int { line.source?.number ?? position }
    public var needsAttention: Bool { repeated || competing || line.role == .open }
    public var showsSource: Bool { line.edited || line.role == .open || line.role == .omit }
    public var showsEdit: Bool { !line.canRestore }
    public var showsExclusion: Bool { line.role != .omit }
    public var action: ChargeWords.Phrase { line.source == nil ? .remove : .leave }
    public var price: String? { line.role == .omit ? nil : line.formatted }
    public var feedback: ChargeWords.Phrase? {
        if competing { return .competing }
        if repeated { return .repeated }
        if !line.edited, let source = line.source, source.note != .proposed { return source.note }
        return nil
    }
    public func heading(_ w: ChargeWords) -> String {
        let label = line.source == nil ? w(.manual) : "\(w(.line)) \(index)"
        return label + " · " + w(line.role.title) + (line.edited && line.source != nil ? " · " + w(.changedRow) : "")
    }
}
