import Foundation
import HomerContracts

/// A pointer, never an additional copy of the cited text. The referenced
/// document and offer must belong to this move and still exist. A dispatcher
/// must also compare the content digest and re-read the cited value.
public struct AgreementSource: Sendable, Equatable, Identifiable {
    public let offerID: UUID
    public let documentID: UUID
    public let digest: String
    public let pageCount: Int
    public let page: Int
    public let field: OfferField
    public let line: Int
    fileprivate let householdID: UUID
    fileprivate let moveID: UUID
    fileprivate let terms: MoveTerms
    fileprivate let trimmedPages: Bool

    public var id: String { offerID.uuidString + "/" + field.rawValue }
    public var location: String { "Page \(page) · line \(line)" }
    public func current(on board: MoveBoard) -> Bool {
        board.move.householdId == householdID && board.move.id == moveID
            && board.agreementSources(for: offerID)[field] == self
    }
    /// Version 1 counted lines after removing blank page edges. Recreate
    /// only the recorded convention. Never search nearby lines for a hit.
    public func confirm(in original: DocumentText) throws -> String? {
        guard original.pageCount == pageCount else { throw MoveInputError.reference }
        if !trimmedPages { return confirm(in: try OfferReading(pdf: original)) }
        guard original.text.utf8.count <= 800_000,
            SpanNormalization.validatePageSequence(original.text, pageCount: pageCount) == nil
        else { throw MoveInputError.reference }
        let old = SpanNormalization.splitPages(original.text).map(\.text)
        let document = DocumentText(text: SpanNormalization.joinPages(old), pageCount: pageCount)
        return match(try OfferReading(pdf: document))
    }

    public func confirm(in reading: OfferReading) -> String? {
        guard !trimmedPages else { return nil }
        return match(reading)
    }
    private func match(_ reading: OfferReading) -> String? {
        guard field.matches(terms, reading.terms) else { return nil }
        let matching = reading.hints.filter { hint in
            hint.used && hint.anchor.page == page && hint.anchor.field == field && hint.anchor.line == line
        }
        guard matching.count == 1 else { return nil }
        return matching.first?.excerpt
    }
}

extension MoveBoard {
    /// Interpret only the exact locator written by the local label reader.
    /// A general document association can still open the original but must
    /// not place a highlight next to a corrected or imported fact.
    public func agreementSources(for id: UUID) -> [OfferField: AgreementSource] {
        guard let offer = offers.first(where: { $0.id == id }), !offer.fromGuide,
            let docID = offer.value.documentId, let doc = documents.first(where: { $0.id == docID }),
            (1...1_000).contains(doc.pageCount),
            doc.sha256.utf8.count == 64
                && doc.sha256.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
            let record = entries.first(where: { $0.streamId == id }), record.actor.kind == .user,
            case .moveOfferRecorded(let recorded) = record.event, recorded == offer.value
        else { return [:] }
        var result: [OfferField: AgreementSource] = [:]
        var seen = Set<OfferField>()
        for item in record.provenance where item.extractor.task == "labeled_offer" {
            guard item.extractor.kind == .rule, let version = item.extractor.taskVersion,
                version == "1" || version == "2",
                item.extractor.model == nil,
                item.source.kind == .document, UUID(uuidString: item.source.id) == docID,
                let locator = item.source.locator, let page = locator.page, (1...doc.pageCount).contains(page),
                locator.quote == nil, locator.charStart == nil, locator.charEnd == nil,
                locator.frameMs == nil, locator.boundingBox == nil,
                let section = locator.section, section.utf8.count <= 64
            else { return [:] }
            let parts = section.components(separatedBy: " · line ")
            guard parts.count == 2, let key = OfferField(rawValue: parts[0]),
                let line = Int(parts[1]), (1...800_001).contains(line), parts[1] == String(line)
            else { return [:] }
            guard seen.insert(key).inserted else {
                result[key] = nil
                continue
            }
            result[key] = .init(
                offerID: id, documentID: doc.id, digest: doc.sha256, pageCount: doc.pageCount, page: page,
                field: key, line: line, householdID: move.householdId, moveID: move.id, terms: offer.value.terms,
                trimmedPages: version == "1")
        }
        return result
    }
}
