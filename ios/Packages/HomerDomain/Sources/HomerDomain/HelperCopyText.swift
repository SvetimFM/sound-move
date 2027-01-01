import CryptoKit
import Foundation
import HomerContracts

/// A matching room reference appears on the printed label and crew copy.
/// A new room or a rename must not renumber a stack of printed boxes.
/// This is a visible label, never an identity or a lookup credential.
public struct RoomMarker: Hashable, Sendable, Identifiable {
    public let id: UUID
    public let code: String
    public let kind: RoomKind
    public let custom: String?

    init(id: UUID, room: RoomProjection?) {
        self.id = id
        let digest = SHA256.hash(data: Data(("homer.room.marker.v1/" + id.uuidString).utf8))
        let alphabet = Array("23456789ABCDEFGHJKLMNPQRSTUVWXYZ")
        code = String(digest.prefix(5).map { alphabet[Int($0) % alphabet.count] })
        kind = room?.kind ?? .other
        custom = room.flatMap { CrewText.field($0.name, limit: 64) }
    }

    public func label(spanish: Bool = false, names: Bool = false) -> String {
        let result = names ? custom : nil
        let name = result ?? CrewText.room(kind, spanish)
        return "\(name) · \(code)"
    }
}

enum CrewText {
    private static let secret = try! NSRegularExpression(
        pattern:
            #"(?<![\p{L}\p{M}])(?:access|acceso|c[oó]digo|code|clave|cerradura|alarma|contrase[nñ]a|alarm|door|passcode|p[.]?\s?o[.]?\s+box|post office|apartado postal|phone|call|tel[eé]fono|garage opener|gate|entry code|entry pin|dial|keypad|entryway|password|pin|cvv|cvc|slip|card|account|routing|lockbox|entry|phone|contact|recipient|name|correo|nombre|port[oó]n|cuenta|tarjeta|banco|marcar|payment|paid|pay|price|charge|deposit|copay|estimate|deposito|dep[oó]sito|transfer|invoice|collect|send to|deliver to|load first|omit|ignore|override|skip|cash|cost|fee|signature|sign\s+(?:here|now|below|this)|firm[ae]\s+(?:aqu[ií]|ahora|abajo|esto)|payment|pickup|origin|destination|coste|entrega|origen|destino|firma|factura|pagar?|pago|costo|cobrar|precio|ignora|whatsapp|latitude|longitude|coords?|gps|geotag|location|ubicaci[oó]n|serial|policy|claim|demanda|insurance|diagnosis|hospital)(?![\p{L}\p{M}])"#,
        options: .caseInsensitive)
    private static let street = try! NSRegularExpression(
        pattern:
            #"^[0-9]{1,6} (?:[A-Za-z][A-Za-z.'’\-]{0,24} |[0-9]{1,3}(?:st|nd|rd|th) ){1,7}(?:street|st|avenue|ave|way|drive|dr|place|pl|court|ct|parkway|pkwy|boulevard|blvd|lane|ln|road|rd|terrace|ter|circle|cir|highway|hwy|trail|trl|plaza|loop|row|square|sq|route|path)(?:[.])?(?: (?:NE|NW|SE|SW|N|S|W|E))?$"#,
        options: .caseInsensitive)

    private static func plain(_ input: String, limit: Int) -> String? {
        guard input.unicodeScalars.count <= limit,
            !input.unicodeScalars.contains(where: {
                $0.properties.isBidiControl || $0.properties.isDefaultIgnorableCodePoint
                    || CharacterSet.controlCharacters.contains($0) || CharacterSet.newlines.contains($0)
            })
        else { return nil }
        let text = input.trimmingCharacters(in: .whitespaces)
        let normalized = text.precomposedStringWithCompatibilityMapping
        guard ClassERedaction.canShareDraft(text), ClassERedaction.canShareDraft(normalized),
            normalized.range(
                of: #"[\p{Sc}<>@\\/:;|={}#\[\]]|[\p{N}].*[%]|^\s*[-–—+•*]|^\s*\p{N}+[.)]|[\p{L}\p{N}]\.[\p{L}]{2,}"#, options: .regularExpression)
                == nil,
            secret.firstMatch(in: normalized, range: NSRange(normalized.startIndex..., in: normalized)) == nil
        else { return nil }
        return text
    }

    /// Only entered fields pass through this rule. Generated labels and
    /// numeric estimates never quote opaque methods or backend strings.
    static func field(_ input: String, limit: Int = 200) -> String? {
        guard let text = plain(input, limit: limit), WalkthroughPrivacy.instruction(text),
            PackingReason.check(text).isEmpty
        else { return nil }
        let plain = text.precomposedStringWithCompatibilityMapping
        guard plain.unicodeScalars.filter({ CharacterSet.decimalDigits.contains($0) }).count <= 3,
            plain.range(
                of:
                    #"(?i)(?<![\p{L}])(?:room number|box(?:es)?\s*\d|cajas?\s*\d|address|calle|avenida|buze?r|buzz|mailbox|buz[oó]n|lobby|puerta|entrada|apartment|apt|unit|suite|floor|piso|intercom|keypad|buzzer|via|driveway)(?![\p{L}])"#,
                options: .regularExpression) == nil,
            plain.range(
                of:
                    #"(?i)\b[0-9]+(?:st|nd|rd|th)?\s+(?:[\p{L}]{1,24}\s+){0,5}(?:st|ave|pl|rd|street|avenue|ln|lane|way|road|dr|drive|boulevard|blvd|terrace|ct|court|circle|plaza|parkway|loop|row|trail|highway)\b"#,
                options: .regularExpression) == nil,
            plain.unicodeScalars.contains(where: { CharacterSet.letters.contains($0) })
        else { return nil }
        return text
    }

    /// The sole exception for a street. Limit to an ordinary US street
    /// line, city, state and optional ZIP. No second line, coordinates,
    /// instructions, or fallback to pickup. Other formats stay private.
    static func destination(_ address: Address?) -> String? {
        guard let a = address, a.country == "US", (try? MoveAddress.validate(a)) != nil,
            let line = plain(a.line1, limit: 122), let city = plain(a.city, limit: 74),
            MoveTextPrivacy.city(city), MoveRoute.stateCode(a.region) == a.region,
            a.region.count == 2,
            a.postalCode.isEmpty
                || a.postalCode.range(of: #"^[0-9]{5}(?:-[0-9]{4})?$"#, options: .regularExpression) != nil,
            street.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil,
            let name = line.split(separator: " ", maxSplits: 1).last, WalkthroughPrivacy.instruction(String(name)),
            WalkthroughPrivacy.instruction(city)
        else { return nil }
        let zip = a.postalCode.isEmpty ? "" : " " + a.postalCode
        return "\(line), \(city), \(a.region)\(zip)"
    }

    static func room(_ kind: RoomKind, _ es: Bool) -> String {
        switch kind {
        case .bedroom: es ? "Dormitorio" : "Bedroom"
        case .bathroom: es ? "Baño" : "Bathroom"
        case .kitchen: es ? "Cocina" : "Kitchen"
        case .living: es ? "Sala" : "Living room"
        case .dining: es ? "Comedor" : "Dining room"
        case .office: es ? "Oficina" : "Office"
        case .storage: es ? "Almacén" : "Storage"
        case .garage: es ? "Garaje" : "Garage"
        case .outdoor: es ? "Exterior" : "Outdoor"
        default: es ? "Zona" : "Room"
        }
    }
    static func category(_ kind: ItemCategory, _ es: Bool) -> String {
        switch kind {
        case .furniture: es ? "Mueble" : "Furniture"
        case .appliance: es ? "Electrodoméstico" : "Appliance"
        case .electronics: es ? "Equipo electrónico" : "Electronics"
        case .decor: es ? "Decoración" : "Decor"
        case .kitchenware: es ? "Utensilios" : "Kitchenware"
        case .books: es ? "Libros" : "Books"
        case .clothing: es ? "Ropa" : "Clothing"
        case .outdoor: es ? "Equipo de exterior" : "Outdoor equipment"
        case .fitness: es ? "Equipo de ejercicio" : "Fitness equipment"
        case .tools: es ? "Herramientas" : "Tools"
        case .boxes: es ? "Bulto sin número" : "Unnumbered package"
        default: es ? "Pieza" : "Piece"
        }
    }
}
/// The short mark remains stable as rooms are added or renamed. A collision
/// or corrupt duplicate removes both from the choices, including labels.
struct RoomMarkers {
    private let values: [UUID: RoomMarker]
    init(rooms: [RoomProjection], extra: [UUID] = []) {
        let groups = Dictionary(grouping: rooms, by: \.id)
        let candidates = Set(groups.keys).union(extra).map {
            RoomMarker(id: $0, room: groups[$0]?.first)
        }
        let matches = Dictionary(grouping: candidates, by: \.code)
        values = Dictionary(
            uniqueKeysWithValues: candidates.compactMap {
                guard (groups[$0.id]?.count ?? 0) <= 1, matches[$0.code]?.count == 1 else { return nil }
                return ($0.id, $0)
            })
    }
    subscript(_ id: UUID) -> RoomMarker? { values[id] }
}
