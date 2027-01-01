import Foundation

/// Thrown by a generated type's `validate()` when a value violates a constraint its schema
/// declares. Decoding stays lenient (schemas/README.md "Validation in each language"): structure,
/// types and formats are checked by `Codable`, but `minimum`, `pattern`, `minItems` and the rest
/// are only checked by `validate()`, which the app calls before committing an event it wrote.
///
/// `pointer` is an RFC 6901 JSON pointer to the offending value, relative to the receiver
/// `validate()` was called on (`""` means the receiver itself, for example an unrecognized enum
/// case or union member). `keyword` is the JSON Schema keyword that was violated: one of
/// `minimum`, `maximum`, `exclusiveMinimum`, `exclusiveMaximum`, `minLength`, `maxLength`,
/// `pattern`, `minItems`, `maxItems`, `uniqueItems`, `enum` (an unrecognized enum value) or
/// `discriminator` (an unrecognized union member).
public struct ValidationError: Error, Hashable, Sendable, CustomStringConvertible {
    public let pointer: String
    public let keyword: String
    public let message: String

    public init(pointer: String, keyword: String, message: String) {
        self.pointer = pointer
        self.keyword = keyword
        self.message = message
    }

    /// Returns a copy with `prefix` prepended to `pointer`. Generated `validate()` methods call
    /// this when they recurse into a nested value (a `$ref` field, an array item, a map value):
    /// the nested value's own `validate()` reports a pointer relative to itself, so the caller
    /// prepends its own path segment before rethrowing. A discriminated union's `validate()`
    /// recurses into its active member *without* prefixing, since the member's fields sit at the
    /// same JSON level as the union itself (there is no wrapper key for the case name).
    public func prefixed(with prefix: String) -> ValidationError {
        ValidationError(pointer: prefix + pointer, keyword: keyword, message: message)
    }

    public var description: String {
        "\(pointer.isEmpty ? "/" : pointer): \(message) [\(keyword)]"
    }
}
