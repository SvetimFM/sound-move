import Foundation
import HomerContracts

/// All three disclosures start off. Only aggregate readings from one
/// reviewed log may enter a request. No free text, IDs or activity times.
public struct CrewDisclosure: Equatable, Sendable {
    public var observed = false
    public var billed = false
    public var comparison = false
    public init() {}
}

public struct CrewField: Equatable, Sendable {
    public let title: String
    public let value: String
    init(_ title: String, _ value: String) {
        self.title = title
        self.value = value
    }
}

extension CrewStamp {
    public var entry: String {
        let at = enteredAt.ISO8601Format()
        return "\(reading) · \(source.label) · Saved \(at)"
    }
}

extension CrewReview {
    public static let caution =
        "One base rate only. Check separate travel charges, breaks, overtime, fees and any changes to the crew. This comparison can’t establish what you owe."
    public static let historyNote =
        "These readings are household reports. A time mark cannot verify attendance or who caused a delay. Times shown to the minute."

    public var observedText: String {
        let x = observed
        return
            "\(x.work) min working, \(x.drive) min driving, \(x.pause) min on crew breaks, \(x.wait) min waiting and \(x.unseen) min out of sight."
    }

    public var assumptions: String {
        let b = log.bill
        let drive = b.drive == .unknown ? "unclear" : b.drive == .include ? "included" : "excluded"
        let wait = b.wait == .unknown ? "unclear" : b.wait == .include ? "included" : "excluded"
        var lines = ["Crew breaks excluded."]
        if observed.drive > 0 { lines.append("Drive \(drive).") }
        if observed.wait > 0 { lines.append("Wait \(wait).") }
        if let extra = b.outside { lines.append("Additional travel \(extra) min.") }
        return lines.joined(separator: " ")
    }

    public var writtenRate: String {
        let b = log.bill
        var label = b.basis.label
        if b.basis == .worker {
            if b.varies {
                label += " · crew changed"
            } else {
                label += b.workers.map { " · \($0) at this rate" } ?? " · count unknown"
            }
        }
        if let rate = b.rate { label += " · " + MoveMoney.display(rate) }
        return label
    }

    public var breakdown: [CrewField] {
        var fields = [CrewField]()
        if let time {
            fields.append(.init("Scenario", assumptions))
            fields.append(
                .init(
                    "Minutes counted",
                    "\(Self.band(counted)) min in log + \(time.total.lowerBound - counted.lowerBound) min outside = \(Self.band(time.total)) min"
                ))
            let rule = time.recording == .up ? "Round up in \(time.increment)-minute steps" : time.recording.label
            let minimum: String
            if time.recorded == time.billed {
                minimum = "Minimum \(time.minimum) min."
            } else if time.recorded.upperBound <= time.minimum {
                minimum = "The \(time.minimum) min minimum applies."
            } else {
                minimum = "The minimum raises the range to \(Self.band(time.billed)) min."
            }
            fields.append(.init("Time used", "\(rule) · \(Self.band(time.recorded)) min. \(minimum)"))
            if let diff = timeDifference { fields.append(.init("Billed duration", diff.label(money: false))) }
        }
        if let price {
            fields.append(.init("Base time", price.display))
            if let diff = priceDifference { fields.append(.init("Charge on bill", diff.label(money: true))) }
        }
        return fields
    }

    public var termsFields: [CrewField] {
        let b = log.bill
        var fields = [CrewField]()
        func duration(_ value: Int?) -> String { value.map { "\($0) min" } ?? "Unknown" }
        let rule = b.recording.label + (b.recording == .up ? " · " + duration(b.increment) : "")
        fields.append(.init("Time rule", rule))
        fields.append(.init("Minimum", duration(b.minimum)))
        fields.append(.init("Outside travel", duration(b.outside)))
        fields.append(.init("Driving", b.drive.label))
        fields.append(.init("Waiting", b.wait.label))
        fields.append(.init("Rate", writtenRate))
        fields.append(.init("Time on bill", duration(b.chargedMinutes)))
        fields.append(.init("Base charge on bill", MoveMoney.display(b.chargedAmount)))
        return fields
    }

    /// This list is also used for the file preview. Older marks are
    /// explicitly labeled, never added to the interval totals.
    public var privateFields: [CrewField] {
        var fields = [
            CrewField(log.part.label, log.finished ? "Finished" : "Unfinished · excludes the current interval"),
            CrewField("Closed intervals", "\(observed.elapsed) min. " + observedText),
        ]
        fields += termsFields
        fields += breakdown
        fields += questions.map { CrewField("Check", $0) }
        fields.append(.init("Scope", Self.caution))
        for (i, mark) in log.marks.enumerated() {
            let duration = i + 1 < log.marks.count ? " · \(log.marks[i+1].minute - mark.minute) min" : ""
            fields.append(.init("\(i+1) · \(mark.activity.label)" + duration, mark.entry))
        }
        fields += log.retired.enumerated().map { i, mark in
            CrewField("Earlier \(i+1) · \(mark.activity.label)", mark.entry + " · Excluded")
        }
        return fields
    }

    public var hasBill: Bool { log.bill.chargedMinutes != nil || log.bill.chargedAmount != nil }

    public func request(_ share: CrewDisclosure = .init()) -> String {
        var parts = [
            "Could you send an itemized copy of the time charge and the terms used to calculate it?",
            "Please show start and finish times, crew size and any changes, breaks, waiting, driving and travel outside the job. Please include the rate, how time was recorded, the minimum and any separate fees. If overtime was charged, please include the estimate and written approval.",
        ]
        if share.observed {
            let qualifier = log.finished ? "" : " My current interval is still open."
            parts.append("My completed intervals show " + observedText + qualifier)
        }
        if share.billed && hasBill {
            var figures = [String]()
            if let minutes = log.bill.chargedMinutes { figures.append("\(minutes) min") }
            if let amount = log.bill.chargedAmount { figures.append(MoveMoney.display(amount)) }
            parts.append("The bill lists the base time charge as " + figures.joined(separator: " and ") + ".")
        }
        if share.comparison, let time {
            let rule =
                switch time.recording {
                case .nearest: "I rounded the total to the nearest 15 minutes."
                case .up: "I rounded the total up in \(time.increment)-minute steps."
                case .minute: "I used exact minutes."
                case .unspecified: "I used the written time rule."
                }
            var line =
                "For comparison, I counted \(Self.band(time.total)) min. \(assumptions) \(rule) With a minimum of \(time.minimum) min, I get \(Self.band(time.billed)) min."
            if let price, let rate = log.bill.rate {
                let unit: String
                if let count = log.bill.workers {
                    unit = "per person per hour for \(count) \(count == 1 ? "worker" : "workers")"
                } else {
                    unit = "per hour for the whole crew"
                }
                line += " At \(MoveMoney.display(rate)) \(unit), my base time estimate is \(price.display)."
            }
            parts.append(line)
        }
        parts.append("Please explain how the entries add up to the billed time and amount. Thank you.")
        return parts.joined(separator: "\n\n")
    }
}
