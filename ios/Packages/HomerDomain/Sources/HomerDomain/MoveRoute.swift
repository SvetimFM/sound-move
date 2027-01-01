import Foundation
import HomerContracts

/// An aid to choosing the right source. Endpoints alone don't establish jurisdiction
/// (for example, a shipment might be one leg of a longer interstate move).
public enum MoveRoute: Equatable, Sendable {
    case washington, interstate, otherState, unknown

    private static func region(_ address: Address?) -> String? {
        guard let address, address.country.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "US" else { return nil }
        return stateCode(address.region)
    }

    static func stateCode(_ raw: String) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if text == "D.C." { return "DC" }
        if text == "WASHINGTON" || text == "WASHINGTON STATE" { return "WA" }
        let states = "AL AK AZ AR CA CO CT DE DC FL GA HI ID IL IN IA KS KY LA ME MD MA MI MN MS MO MT NE NV NH NJ NM NY NC ND OH OK OR PA RI SC SD TN TX UT VT VA WA WV WI WY"
        if states.split(separator: " ").contains(Substring(text)) { return text }
        let names = "Alabama|Alaska|Arizona|Arkansas|California|Colorado|Connecticut|Delaware|District of Columbia|Florida|Georgia|Hawaii|Idaho|Illinois|Indiana|Iowa|Kansas|Kentucky|Louisiana|Maine|Maryland|Massachusetts|Michigan|Minnesota|Mississippi|Missouri|Montana|Nebraska|Nevada|New Hampshire|New Jersey|New Mexico|New York|North Carolina|North Dakota|Ohio|Oklahoma|Oregon|Pennsylvania|Rhode Island|South Carolina|South Dakota|Tennessee|Texas|Utah|Vermont|Virginia|Washington|West Virginia|Wisconsin|Wyoming"
        guard let index = names.uppercased().split(separator: "|").firstIndex(of: Substring(text)) else { return nil }
        return String(states.split(separator: " ")[index])
    }

    public init(from: Address?, to: Address?) {
        guard let first = Self.region(from), let last = Self.region(to) else { self = .unknown; return }
        if first != last { self = .interstate }
        else { self = first == "WA" ? .washington : .otherState }
    }

    public static func isSeattle(_ address: Address?) -> Bool {
        region(address) == "WA" && address?.city.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "seattle"
    }

    public var source: MoverCheckRecordedSource {
        switch self {
        case .washington: .waUtc
        case .interstate: .fmcsa
        default: .other
        }
    }

    public var title: String {
        switch self {
        case .washington: "Check the Washington permit"
        case .interstate: "Check interstate authority"
        case .otherState: "Check your state's moving rules"
        case .unknown: "Confirm which rules apply"
        }
    }

    public var guidance: String {
        switch self {
        case .washington:
            "For a move within Washington, search the Utilities and Transportation Commission (UTC) list. Open Company Detail and check the Household Goods Carriers row, permit and status. Match the legal name or DBA and phone. Ask UTC about complaint history. A USDOT number alone doesn’t confirm a state permit."
        case .interstate:
            "For a move between US states, check FMCSA's mover search. Match the legal name, USDOT number, phone, household goods authority and complaint history. If a broker arranged the move, check both companies and ask who will take custody."
        case .otherState:
            "Ask the state transportation or consumer protection office which permits apply to a move within that state. Confirm the company independently before paying."
        case .unknown:
            "These endpoints don't establish a US moving route. Check with the relevant transport regulators before relying on any registration or price rules."
        }
    }
    public var registry: URL? {
        switch self {
        case .washington: URL(string: "https://www.utc.wa.gov/companies?exposed_select_industry=568&page=0")
        case .interstate: URL(string: "https://ai.fmcsa.dot.gov/hhg/search.asp")
        default: nil
        }
    }
    public var complaint: URL? {
        switch self {
        case .washington: TruckGuide().site(.waHelp)
        case .interstate: TruckGuide().site(.federalHelp)
        default: nil
        }
    }
    public var phone: String? {
        switch self {
        case .washington: TruckGuide.washington
        case .interstate: TruckGuide.interstate
        default: nil
        }
    }
    public static let seattleUtilities = URL(string: "https://myutilities.seattle.gov/")!
    public static let kingCountyReuse = URL(string: "https://info.kingcounty.gov/services/recycling-garbage/solid-waste/what-do-i-do-with/")!
    public static let mailForwarding = URL(string: "https://www.usps.com/manage/forward.htm")!
    public static let stateGuide = URL(string: "https://www.utc.wa.gov/hiring-mover")!
    public static let federalChecklist = URL(string: "https://www.fmcsa.dot.gov/protect-your-move/moving-checklist")!
    public static let federalGuide = URL(string: "https://www.fmcsa.dot.gov/protect-your-move/select-mover")!
    public static let seattleParking = URL(string: "https://www.seattle.gov/transportation/permits-and-services/permits/parking-permits/temporary-no-parking-permits")!
    public static let seattleContainer = URL(string: "https://www.seattle.gov/transportation/permits-and-services/permits/storage-container-and-residential-dumpster-permits")!
}

extension MoveBoard {
    public var route: MoveRoute { .init(from: origin?.address, to: destination?.address) }
}
