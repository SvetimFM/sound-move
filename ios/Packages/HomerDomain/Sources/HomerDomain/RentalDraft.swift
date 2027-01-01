import Foundation
import HomerContracts

/// Only one surface is editable. Changing a response is an explicit
/// decision whenever the change would clear part of the finding.
public struct RentalFinding: Equatable, Sendable {
    public let part: RentalAreaPart
    public private(set) var condition: RentalAreaCondition?
    public var concerns: [RentalConcern]
    public var detail: String
    public var hasPhoto: Bool

    fileprivate init(_ part: RentalAreaPart, from line: RentalArea?) {
        self.part = part
        condition = line?.condition
        concerns = line?.concerns ?? []
        detail = line?.detail ?? ""
        hasPhoto = line?.hasPhoto ?? false
    }

    public func wouldClear(_ next: RentalAreaCondition) -> Bool {
        condition != next && (!concerns.isEmpty || !detail.isEmpty || hasPhoto)
    }

    @discardableResult
    public mutating func choose(_ next: RentalAreaCondition, discard: Bool = false) -> Bool {
        guard RentalAreaCondition.allKnown.contains(next) else { return false }
        guard condition != next else { return true }
        guard discard || !wouldClear(next) else { return false }
        self = RentalFinding(part, from: nil)
        condition = next
        return true
    }

    public func checked() throws -> RentalArea {
        guard let condition else { throw RentalIssue.pickStatus }
        let area = RentalArea(
            part: part, condition: condition, concerns: concerns, detail: detail.isEmpty ? nil : detail,
            hasPhoto: hasPhoto)
        if let error = area.issue { throw error }
        return area
    }
}

/// Bound to a single home. Returning to the two-home list never silently
/// transfers a room, key status or deposit answer to the other property.
public struct RentalDraft: Sendable, Equatable {
    public let home: RentalWalkHome
    public var region: RentalWalkRegion
    public var deposit: RentalWalkDeposit
    public var checklist: RentalWalkChecklist
    public var keys: RentalWalkKeys
    public var room: RentalWalkRoom
    public var number: Int
    public var day: CalendarDate?
    public private(set) var areas: [RentalArea]

    public init(home: RentalWalkHome) {
        self.home = home
        region = .unsure
        deposit = .unsure
        checklist = .unsure
        keys = .unsure
        room = .entry
        number = 1
        day = nil
        areas = []
    }

    /// A new visit never asserts that findings or photographs are current.
    public init(after prior: RentalWalk, sameRoom: Bool) {
        self.init(home: prior.home)
        region = prior.region
        deposit = prior.deposit
        checklist = prior.checklist
        keys = prior.keys
        if sameRoom {
            room = prior.room
            number = prior.number
        }
    }
    public func open(_ part: RentalAreaPart) -> RentalFinding {
        RentalFinding(part, from: areas.first { $0.part == part })
    }
    public mutating func apply(_ draft: RentalFinding) throws {
        let updated = try draft.checked()
        if let index = areas.firstIndex(where: { $0.part == updated.part }) {
            areas[index] = updated
        } else {
            areas.append(updated)
        }
    }
    public mutating func clear(_ part: RentalAreaPart) {
        areas.removeAll { $0.part == part }
    }
    public var walk: RentalWalk {
        .init(
            home: home, region: region, deposit: deposit, checklist: checklist, keys: keys, room: room, number: number,
            observedOn: day, areas: areas)
    }
}
