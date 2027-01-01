// Generated from kit/src/agenda.mjs by node kit/make-agenda.mjs.
// Topic names and order are presentation rules. Never store a rank in a move.
struct AgendaRule: Sendable {
    let name: String
    let topic: String
    let rank: Int
    let tip: String

    static let rules: [String: Self] = [
        "plan-days": .init(name: "plan-days", topic: "days", rank: 0,
            tip: "Check both days with the people involved before changing arrangements."),
        "check": .init(name: "check", topic: "identity", rank: 2,
            tip: "Check the actual carrier through an independent source before you pay or hand over belongings."),
        "plan-place": .init(name: "plan-place", topic: "space", rank: 4,
            tip: "Get permission for the container and check space at both ends before paying."),
        "transport": .init(name: "transport", topic: "transport", rank: 6,
            tip: "Confirm the vehicle, who can drive it and who can lift. Check the pickup and return times."),
        "essentials": .init(name: "essentials", topic: "essentials", rank: 8,
            tip: "Keep what you’ll need the first night with you, out of the truck."),
        "plan-driver": .init(name: "plan-driver", topic: "driver", rank: 10,
            tip: "Check who can drive, the rental terms and a backup plan."),
        "plan-vehicle": .init(name: "plan-vehicle", topic: "vehicle", rank: 12,
            tip: "Measure the largest piece, doorways and clearance before choosing the vehicle."),
        "agreement": .init(name: "agreement", topic: "terms", rank: 14,
            tip: "Compare the signed or proposed terms with the written estimate before paying."),
        "compare": .init(name: "compare", topic: "terms", rank: 16,
            tip: "Ask each bidder to price the same items, access and services in writing."),
        "lift": .init(name: "lift", topic: "access", rank: 18,
            tip: "Ask the building which slots are available and record what it confirms."),
        "truck": .init(name: "truck", topic: "access", rank: 20,
            tip: "Check the vehicle height, loading area and any transfer costs at this building."),
        "access": .init(name: "access", topic: "access", rank: 22,
            tip: "Check both buildings for loading hours, elevators and any insurance paperwork."),
        "container": .init(name: "container", topic: "street", rank: 24,
            tip: "Ask about permitted placement and a backup site before scheduling the container."),
        "curb": .init(name: "curb", topic: "street", rank: 26,
            tip: "Check the loading space and notice options at each Seattle stop."),
        "post": .init(name: "post", topic: "street", rank: 28,
            tip: "Check notice requirements and ask about alternatives if time is short."),
        "plan-load": .init(name: "plan-load", topic: "crew", rank: 30,
            tip: "Confirm times, headcount and who will do the heavy lifting."),
        "plan-pack": .init(name: "plan-pack", topic: "crew", rank: 32,
            tip: "Confirm which pieces the crew will pack and where to leave yours."),
        "reservation-review": .init(name: "reservation-review", topic: "equipment", rank: 34,
            tip: "Check the service terms, extra charges and damage protection."),
        "before": .init(name: "before", topic: "condition", rank: 36,
            tip: "Record existing marks while the pieces are still in place."),
        "supplies": .init(name: "supplies", topic: "packing", rank: 38,
            tip: "Start with boxes, tape and labels for the first room."),
        "pack": .init(name: "pack", topic: "packing", rank: 40,
            tip: "Pack one room at a time and keep the first night’s things separate."),
        "services": .init(name: "services", topic: "services", rank: 42,
            tip: "Check who manages the account and when service should change at this home."),
        "address": .init(name: "address", topic: "mail", rank: 44,
            tip: "Update mail and billing addresses directly with the services you use."),
        "reuse": .init(name: "reuse", topic: "reuse", rank: 46,
            tip: "Ask which items the drop-off accepts before setting out."),
        "unpack": .init(name: "unpack", topic: "home", rank: 48,
            tip: "Check each fragile piece as you unpack."),
        "warranties": .init(name: "warranties", topic: "home", rank: 50,
            tip: "Keep warranty dates with the items you own."),
        "utilities": .init(name: "utilities", topic: "services", rank: 52,
            tip: "Review each home separately."),
    ]
}

public enum AgendaSection: String, CaseIterable, Sendable, Hashable {
    case near = "Today & tomorrow"
    case first = "Start with these"
    case week = "Other dates in the next 7 days"
    case earlier = "Earlier dates to review"
    case more = "More to start"
    case later = "Coming up"
    case open = "Date open"
    case dated = "In date order"
    case completed = "Completed"
}
