// GENERATED FILE - do not edit.
// Source: schemas/common/MoverProfile.schema.json

import Foundation

/// A potential provider for one move. Public business details only. No personal contacts, web links or private notes.
public struct MoverProfile: Codable, Hashable, Sendable {
    /// Company name as recorded by the resident.
    public let name: String
    /// A separate trade name, if given.
    public let tradeName: String?
    /// How this company described its role. A claim, never proof of authority.
    public let role: MoverProfileRole
    /// How this lead reached the resident. An official directory can provide a name before the service-specific check.
    public let origin: MoverProfileOrigin
    /// Washington UTC company identifier, separate from any permit.
    public let utcId: String?
    /// Washington household goods permit as reported by the resident.
    public let permit: String?
    /// Claimed federal USDOT number.
    public let usdot: String?
    /// Claimed federal motor carrier number.
    public let mc: String?

    public init(name: String, tradeName: String?, role: MoverProfileRole, origin: MoverProfileOrigin, utcId: String?, permit: String?, usdot: String?, mc: String?) {
        self.name = name
        self.tradeName = tradeName
        self.role = role
        self.origin = origin
        self.utcId = utcId
        self.permit = permit
        self.usdot = usdot
        self.mc = mc
    }

    private enum CodingKeys: String, CodingKey {
        case name
        case tradeName
        case role
        case origin
        case utcId
        case permit
        case usdot
        case mc
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try container.decode(String.self, forKey: .name)
        self.tradeName = try container.decodeIfPresent(String.self, forKey: .tradeName)
        self.role = try container.decode(MoverProfileRole.self, forKey: .role)
        self.origin = try container.decode(MoverProfileOrigin.self, forKey: .origin)
        self.utcId = try container.decodeIfPresent(String.self, forKey: .utcId)
        self.permit = try container.decodeIfPresent(String.self, forKey: .permit)
        self.usdot = try container.decodeIfPresent(String.self, forKey: .usdot)
        self.mc = try container.decodeIfPresent(String.self, forKey: .mc)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encode(tradeName, forKey: .tradeName)
        try container.encode(role, forKey: .role)
        try container.encode(origin, forKey: .origin)
        try container.encode(utcId, forKey: .utcId)
        try container.encode(permit, forKey: .permit)
        try container.encode(usdot, forKey: .usdot)
        try container.encode(mc, forKey: .mc)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.name
            if v0.count < 1 {
                throw ValidationError(pointer: "/name", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 160 {
                throw ValidationError(pointer: "/name", keyword: "maxLength", message: "expected at most 160 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.tradeName {
            if v0.count < 1 {
                throw ValidationError(pointer: "/tradeName", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 160 {
                throw ValidationError(pointer: "/tradeName", keyword: "maxLength", message: "expected at most 160 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.role
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/role")
            }
        }
        do {
            let v0 = self.origin
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/origin")
            }
        }
        if let v0 = self.utcId {
            if v0.range(of: "^[1-9][0-9]{0,7}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/utcId", keyword: "pattern", message: "does not match pattern " + "^[1-9][0-9]{0,7}$")
            }
        }
        if let v0 = self.permit {
            if v0.range(of: "^T?HG[0-9]{3,12}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/permit", keyword: "pattern", message: "does not match pattern " + "^T?HG[0-9]{3,12}$")
            }
        }
        if let v0 = self.usdot {
            if v0.range(of: "^[0-9]{1,8}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/usdot", keyword: "pattern", message: "does not match pattern " + "^[0-9]{1,8}$")
            }
        }
        if let v0 = self.mc {
            if v0.range(of: "^[0-9]{1,8}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/mc", keyword: "pattern", message: "does not match pattern " + "^[0-9]{1,8}$")
            }
        }
    }
}
