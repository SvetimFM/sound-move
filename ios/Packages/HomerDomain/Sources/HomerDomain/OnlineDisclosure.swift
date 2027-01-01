import Foundation

/// The live adapter is selected by packages/ai/src/router.ts, which sends
/// every task to one company. Review every use and change the standing
/// permission version if a provider, purpose, transmitted field or
/// retention practice changes materially.
public enum OnlineDisclosure: CaseIterable, Sendable {
    case document, booking, inventory, walkthrough, carton, advice, plan, moverCheck

    /// Hosts the open models that read what a person sends.
    public static let provider = "Adaption Labs"
    /// Decides the helper's steps in a mover check. Its rules, not a model.
    public static let rules = "Swytchcode"
    public static let documentNotice = "adaption-quote-fmcsa-v1"
    public static let practice = "Practice only. This example runs on the device and uses no live service."

    public func message(practice: Bool, spanish: Bool = false) -> String {
        if practice {
            return spanish ? "Solo práctica. Este ejemplo se queda en el teléfono y no usa ningún servicio." : Self.practice
        }
        if self == .moverCheck, spanish {
            return "El servicio de Homer envía este texto a modelos de IA abiertos que aloja \(Self.provider), otra empresa, y le pide que no guarde una copia. Las reglas de \(Self.rules) deciden cada paso que Homer quiera dar, y el número USDOT se busca en los registros de FMCSA. Las direcciones y los códigos que Homer detecta no salen, ni las líneas con un teléfono, correo o enlace, salvo que pidan dinero, un código o una identificación, o le hablen a un programa. El filtro puede fallar, así que revisa el texto."
        }
        return "Homer’s service sends \(payload) to open AI models hosted by \(Self.provider), a third-party AI provider, and asks it not to keep a copy. \(scope)"
    }

    private var payload: String {
        switch self {
        case .document: "text from this PDF"
        case .booking: "your selected lines and page numbers"
        case .inventory: "smaller copies of the selected room photos, the room type and any measurements you include"
        case .walkthrough:
            "camera stills, room type, answers, recent suggestions and any inventory or measurements you include"
        case .carton:
            "camera stills, box number, room type, suggestions, notes, replies and any packing plan you include"
        case .advice: "the reviewed item details and packing preferences"
        case .plan: "the reviewed inventory and packing preferences"
        case .moverCheck: "this text"
        }
    }

    private var scope: String {
        switch self {
        case .document:
            "This can include names, addresses and prices. Code filtering can miss details. An interstate review may also check a mover number with FMCSA. This device can retry until you turn off processing for this PDF or pause online tools."
        case .booking: "This is one request for booking suggestions. The PDF stays out."
        case .inventory: "This request suggests items. Homer strips photo location metadata. Check what’s visible."
        case .walkthrough: "Starting allows repeated requests for item suggestions during this walkthrough. Homer saves no video."
        case .carton: "Starting allows repeated requests for box suggestions during this camera session."
        case .advice: "Send once for packing suggestions. Check the advice before using it."
        case .plan: "Send once for a box plan. Check the plan before using it."
        case .moverCheck: "\(Self.rules)’s rules decide every step Homer asks to take, and the USDOT number is looked up in FMCSA’s records. Street addresses and codes that Homer spots stay here, and so do lines with a phone number, email or link, unless the line asks for money, a code or an ID, or talks to software. The filter can miss some, so read the text yourself."
        }
    }
}

/// Owner-configured public destinations. No household field, document
/// identity, analytics parameter, credential or redirect target is added.
public struct PublicationLinks: Equatable, Sendable {
    public let policy: URL?
    public let support: URL?

    public init(policy: String?, support: String?) {
        self.policy = Self.destination(policy)
        self.support = Self.destination(support)
    }

    private static func destination(_ raw: String?) -> URL? {
        guard let raw, (12...512).contains(raw.utf8.count),
            raw.hasPrefix("https://"), raw.utf8.allSatisfy({ (33...126).contains($0) }),
            let parts = URLComponents(string: raw), let url = parts.url, url.absoluteString == raw,
            parts.user == nil, parts.password == nil, parts.port == nil, parts.query == nil, parts.fragment == nil,
            let host = parts.host, host.utf8.count <= 253, host == parts.percentEncodedHost,
            raw == "https://" + host + parts.percentEncodedPath
        else { return nil }
        let name = host.lowercased()
        let labels = name.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, let tld = labels.last, tld.count >= 2,
            tld.utf8.allSatisfy({ (97...122).contains($0) }),
            !["local", "localhost", "invalid", "test", "internal", "example", "onion", "home"].contains(tld),
            !["example.org", "example.net", "example.com"].contains(labels.suffix(2).joined(separator: ".")),
            labels.allSatisfy({
                (1...63).contains($0.utf8.count) && !$0.hasPrefix("-") && !$0.hasSuffix("-")
                    && !$0.hasPrefix("xn--") && $0.utf8.allSatisfy({
                        (97...122).contains($0) || (48...57).contains($0) || $0 == 45
                    })
            }),
            !parts.path.contains("//"), parts.percentEncodedPath == parts.path,
            !parts.path.split(separator: "/").contains(where: { $0 == "." || $0 == ".." }),
            parts.path.allSatisfy({ $0.isLetter || $0.isNumber || "/-_.".contains($0) })
        else { return nil }
        return url
    }
}
