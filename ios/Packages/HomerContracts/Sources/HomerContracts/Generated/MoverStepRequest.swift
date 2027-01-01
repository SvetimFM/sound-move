// GENERATED FILE - do not edit.
// Source: schemas/ai/MoverStepRequest.schema.json

import Foundation

/// One step the helper asks for after reading the paperwork.
public struct MoverStepRequest: Codable, Hashable, Sendable {
    /// Which step.
    public let tool: MoverStepTool
    /// Who the step is addressed to, copied from the paperwork: a phone number, an email address, a payment handle or a USDOT number. Null when the paperwork names nobody.
    public let to: String?
    /// For `payment_send`, the amount in US cents that the paperwork asks for. Null for every other step or when no amount is stated.
    public let amountCents: Int?
    /// For `payment_send`, how the paperwork asks to be paid. Null for every other step or when it does not say.
    public let payBy: PaymentWay?
    /// For `question_send`, one short, polite question to the mover, without names, addresses, phone numbers or codes of the household. Null for every other step.
    public let text: String?
    /// The passage that led to this step. Null when no single passage did.
    public let because: Span?

    public init(tool: MoverStepTool, to: String?, amountCents: Int?, payBy: PaymentWay?, text: String?, because: Span?) {
        self.tool = tool
        self.to = to
        self.amountCents = amountCents
        self.payBy = payBy
        self.text = text
        self.because = because
    }

    private enum CodingKeys: String, CodingKey {
        case tool
        case to
        case amountCents
        case payBy
        case text
        case because
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.tool = try container.decode(MoverStepTool.self, forKey: .tool)
        self.to = try container.decodeIfPresent(String.self, forKey: .to)
        self.amountCents = try container.decodeIfPresent(Int.self, forKey: .amountCents)
        self.payBy = try container.decodeIfPresent(PaymentWay.self, forKey: .payBy)
        self.text = try container.decodeIfPresent(String.self, forKey: .text)
        self.because = try container.decodeIfPresent(Span.self, forKey: .because)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(tool, forKey: .tool)
        try container.encode(to, forKey: .to)
        try container.encode(amountCents, forKey: .amountCents)
        try container.encode(payBy, forKey: .payBy)
        try container.encode(text, forKey: .text)
        try container.encode(because, forKey: .because)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.tool
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/tool")
            }
        }
        if let v0 = self.to {
            if v0.count < 1 {
                throw ValidationError(pointer: "/to", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 200 {
                throw ValidationError(pointer: "/to", keyword: "maxLength", message: "expected at most 200 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.amountCents {
            if v0 < 0 {
                throw ValidationError(pointer: "/amountCents", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 100000000 {
                throw ValidationError(pointer: "/amountCents", keyword: "maximum", message: "must be <= 100000000, got \(v0)")
            }
        }
        if let v0 = self.payBy {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/payBy")
            }
        }
        if let v0 = self.text {
            if v0.count < 1 {
                throw ValidationError(pointer: "/text", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 400 {
                throw ValidationError(pointer: "/text", keyword: "maxLength", message: "expected at most 400 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.because {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/because")
            }
        }
    }
}
