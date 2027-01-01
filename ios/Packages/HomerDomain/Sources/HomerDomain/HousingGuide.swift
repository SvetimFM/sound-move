import Foundation

/// Public advice can be read while the household is locked. A guide owns
/// no search text, contact details, location, move identifier or saved answer.
public struct HousingGuide: Sendable {
    public enum Action: Sendable {
        case language
        case all
        case show(HousingTopic)
    }

    public private(set) var spanish: Bool
    public private(set) var topic: HousingTopic?
    public private(set) var closed = false
    public private(set) var epoch = UUID()

    public init(spanish: Bool, topic: HousingTopic? = nil) {
        self.spanish = spanish
        self.topic = topic
    }

    public var words: HousingWords { HousingWords(spanish: spanish) }
    public var title: String { words(topic?.page.title ?? .title) }
    public var danger: String { TruckGuide(spanish: spanish)[.danger] }
    public var offersCourt: Bool { topic == .notice || topic == .arrears }

    /// The detail view only offers its own actions. Ignore an old menu
    /// tap after a language change or a second tap as the detail opens.
    @discardableResult public mutating func follow(_ action: Action, from displayed: UUID) -> Bool {
        guard !closed, displayed == epoch else { return false }
        switch action {
        case .show(let target):
            guard topic == nil || (target == .court && offersCourt) else { return false }
            topic = target
        case .all:
            guard topic != nil else { return false }
            topic = nil
        case .language:
            spanish.toggle()
        }
        epoch = UUID()
        return true
    }

    public mutating func close() {
        topic = nil
        closed = true
        epoch = UUID()
    }
}
