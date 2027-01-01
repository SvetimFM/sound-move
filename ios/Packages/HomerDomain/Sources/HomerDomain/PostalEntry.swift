import Foundation
import HomerContracts

/// Editable parts for a *full* address. Search provides hints on a device,
/// in the user's language. Only reviewed components determine a route.
public struct PostalEntry: Equatable, Sendable {
    public var street = ""
    public var unit = ""
    public var city = ""
    public var state = ""
    public var postal = ""
    public var country = ""
    private var resolved: Address?

    public init(_ address: Address? = nil) {
        guard let address else { return }
        street = address.line1
        unit = address.line2 ?? ""
        city = address.city
        state = address.region
        postal = address.postalCode
        country = address.country == "ZZ" ? "" : address.country
        resolved = address
    }

    /// MapKit's city context can omit the state, depending on the device locale.
    /// Read only an explicit US state following the selected city. If state
    /// hints conflict or are missing, leave the field open for the household.
    public init(
        street: String?, city: String?, country: String?, context: String?, fullAddress: String?,
        latitude: Double?, longitude: Double?
    ) {
        self.street = Self.clean(street ?? "")
        self.country = Self.clean(country ?? "").uppercased()
        self.city = Self.clean(city ?? "")
        if self.country == "US", !self.city.isEmpty {
            let candidates = [context, fullAddress].compactMap { $0 }.flatMap { $0.components(separatedBy: .newlines) }
            var states = Set<String>()
            var postalCodes = Set<String>()
            for line in candidates {
                let parts = line.components(separatedBy: ",").map(Self.clean)
                guard let index = parts.firstIndex(where: { $0.caseInsensitiveCompare(self.city) == .orderedSame }),
                    index + 1 < parts.count
                else { continue }
                var hint = parts[index + 1]
                var code: String?
                if let suffix = hint.range(of: #"\b[0-9]{5}(?:-[0-9]{4})?$"#, options: .regularExpression) {
                    code = String(hint[suffix])
                    hint = Self.clean(String(hint[..<suffix.lowerBound]))
                }
                if let state = MoveRoute.stateCode(hint) {
                    states.insert(state)
                    if let code { postalCodes.insert(code) }
                }
            }
            if states.count == 1, let only = states.first {
                state = only
                if postalCodes.count == 1 { postal = postalCodes.first ?? "" }
            }
        }
        if let latitude, let longitude, (-90...90).contains(latitude), (-180...180).contains(longitude) {
            resolved = Address(
                line1: self.street, line2: nil, city: self.city, region: state, postalCode: postal,
                country: self.country, latitude: latitude, longitude: longitude)
        }
    }

    public func reviewed() throws -> Address {
        let street = Self.clean(street)
        let unit = Self.clean(unit)
        let city = Self.clean(city)
        let code = Self.clean(postal)
        let country = Self.clean(country).uppercased()
        var region = Self.clean(state)
        guard !street.isEmpty, !city.isEmpty, country.count == 2, country != "ZZ",
            Locale.Region.isoRegions.contains(where: { $0.identifier == country })
        else { throw MoveAddressError.address }
        if country == "US" {
            guard let state = MoveRoute.stateCode(region) else { throw MoveAddressError.state }
            region = state
            if !code.isEmpty && code.range(of: #"^[0-9]{5}(?:-[0-9]{4})?$"#, options: .regularExpression) == nil {
                throw MoveAddressError.address
            }
        }
        let retain =
            resolved.map {
                $0.line1 == street && $0.city == city && $0.country == country && $0.postalCode == code
                    && $0.region == region
            } ?? false
        let value = Address(
            line1: street, line2: unit.isEmpty ? nil : unit, city: city, region: region, postalCode: code,
            country: country, latitude: retain ? resolved?.latitude : nil, longitude: retain ? resolved?.longitude : nil
        )
        try MoveAddress.validate(value)
        return value
    }

    private static func clean(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Check the final submitted query before any network lookup. This is
    /// a second check after assembling an allowlist of address components.
    public static func permittedSearch(_ raw: String) -> String? {
        let query = clean(raw).precomposedStringWithCompatibilityMapping
        let privateLabel =
            #"(?:access|gate|door|alarm|garage|entry|lock\s?box|passcode|keypad|codes?|pins?|unit|apt|apartment|suite|ste|password|combo|tel|phone|mobile|contact|email|call|text|buzzer|intercom|floor|building|bldg|flat|room|piso|puerta|depto|apartamento|c[oó]digo|clave|correo|casillero|porter[oí]a|tel[eé]fono)"#
        let phoneOrURL = #"(?:\p{Nd}[\s.-]*){6,}\p{Nd}(?![\p{L}\p{Nd}])|\b\p{Nd}{1,3}\.\p{Nd}{3,}\b|\p{L}\.\p{L}{2,}"#
        guard !query.isEmpty, query.utf16.count <= 200,
            query.range(of: #"[^\p{L}\p{M}\p{Nd} .,’'-]"#, options: .regularExpression) == nil,
            query.range(of: #"\p{L}"#, options: .regularExpression) != nil,
            query.range(of: phoneOrURL, options: [.regularExpression, .caseInsensitive]) == nil,
            query.range(
                of: #"(?<!\p{L})"# + privateLabel + #"(?!\p{L})"#,
                options: [.regularExpression, .caseInsensitive]) == nil,
            ClassERedaction.redactClassE(query) == query
        else { return nil }
        return query
    }

    /// The form is the source. Never add a unit, ZIP or saved coordinates to
    /// a query. Keep a local manual path for unconventional street formats.
    static func searchStreet(_ raw: String) -> String? {
        guard let street = permittedSearch(raw), street.utf16.count <= 100, !street.contains(","),
            street.range(
                of: #"^[0-9]{1,6}[a-z]? +(?:[0-9]{1,4}(?:st|nd|rd|th) +|[\p{L}\p{M}.’'-]+ +)*[\p{L}\p{M}.’'-]+$"#,
                options: [.regularExpression, .caseInsensitive]) != nil
        else { return nil }
        return street
    }

    public var mapQuery: String? {
        let nation = Self.clean(country).uppercased()
        let town = Self.clean(city)
        var area = Self.clean(state)
        guard nation.count == 2, nation != "ZZ",
            Locale.Region.isoRegions.contains(where: { $0.identifier == nation }),
            MoveTextPrivacy.city(town),
            let street = Self.searchStreet(street)
        else { return nil }
        if nation == "US" {
            guard let state = MoveRoute.stateCode(area) else { return nil }
            area = state
        } else if !area.isEmpty && !MoveTextPrivacy.city(area) {
            return nil
        }
        return Self.permittedSearch(
            [street, town, area, nation == "US" ? "USA" : nation]
                .filter { !$0.isEmpty }.joined(separator: ", "))
    }
}
