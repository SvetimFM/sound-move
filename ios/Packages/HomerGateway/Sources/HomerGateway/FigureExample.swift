#if DEBUG
import Foundation
import HomerContracts
import HomerDomain

/// Deliberate model mistakes for the real import and review flow. No
/// authoritative flags or results are injected into the household.
extension FakeGatewayClient {
    static let figureVendor = "Orchard Example Transport"
    public static let figurePages = [
        """
        Orchard Example Transport
        Practice moving estimate

        Estimated weight: 4,850 lb
        Estimated volume: 350 cu ft

        Moving service: $5,000.00
        Credit: packing: -$300.00
        Fuel: $150.00
        Total: $4,850.00
        Deposit: $0.00
        """
    ]
    static func misreadFigures() -> ExtractQuoteResponse {
        func span(_ line: String) -> Span { Span(page: 1, quote: line) }
        func usd(_ cents: Int) -> Money { Money(amountCents: cents, currency: "USD") }
        let weight = span("Estimated weight: 4,850 lb")
        let output = QuoteExtraction(
            vendor: .init(
                name: .init(value: figureVendor, span: span(figureVendor)), usdot: nil, mcNumber: nil,
                role: .init(value: .unknown, span: nil)),
            quoteType: .init(value: .unknown, span: nil),
            total: .init(value: usd(485000), span: weight),
            lineItems: [
                .init(description: "Moving service", amount: usd(500000), span: span("Moving service: $5,000.00")),
                .init(description: "Credit: packing", amount: usd(30000), span: span("Credit: packing: -$300.00")),
                .init(description: "Fuel", amount: usd(15000), span: span("Fuel: $150.00")),
            ],
            includedServices: [], excludedServices: [], inventory: [],
            basis: .init(value: .unknown, span: nil), estimatedWeightLb: .init(value: 4850, span: weight),
            estimatedVolumeCuFt: .init(value: 4850, span: weight), valuation: .init(value: .unknown, span: nil),
            pickupWindow: nil, deliveryWindow: nil, deposit: .init(value: usd(0), span: span("Deposit: $0.00")),
            cancellationTerms: nil)
        let report = QuoteVerification.buildReport(output, sourceText: SpanNormalization.joinPages(figurePages))
        return .init(output: output, verification: report, attempts: extractQuoteResponse.attempts)
    }
}
#endif
