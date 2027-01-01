import Foundation
import HomerContracts

/// Options are built for one issue from the current household record. Adding a record
/// never opts in to any other records or to the bytes of a referenced file.
public struct ClaimSupport: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let title: String
    public let detail: String
    public let date: Date
    public let stamp: String
    public var text: String { [title, detail, stamp].filter { !$0.isEmpty }.joined(separator: "\n") }

    init<T>(_ record: MoveRecord<T>, title: String, detail: String) {
        id = record.id
        self.title = title
        self.detail = ClassERedaction.redactClassE(detail.precomposedStringWithCompatibilityMapping)
        date = record.occurredAt
        stamp = ClaimTime.stamp(record)
    }
}

enum ClaimTime {
    static func instant(_ date: Date) -> String { Date.ISO8601FormatStyle(includingFractionalSeconds: true).format(date) }
    static func stamp<T>(_ row: MoveRecord<T>) -> String {
        let source = row.fromGuide ? "Reported in saved guide" : "Device"
        let receipt = row.recordedAt.map(instant) ?? "unavailable"
        return "\(source) \(instant(row.occurredAt)) · Cloud receipt \(receipt)"
    }
}

public struct ClaimPaper: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let pageCount: Int
    public let sourceSHA256: String
    public let receivedAt: Date
    public let linked: Bool
    public let photoCopy: Bool
    private let kind: DocumentKind?

    init(_ source: DocumentProjection, linked: Bool) {
        id = source.id
        pageCount = source.pageCount
        sourceSHA256 = source.sha256
        receivedAt = source.receivedAt
        self.linked = linked
        photoCopy = source.channel == .paperCopy
        kind = source.kind
    }

    public var title: String { heading(spanish: false) }

    // Fixed vocabulary. Never promote an unrecognized enum string,
    // original filename or vendor name into a document caption.
    public func heading(spanish: Bool) -> String {
        if linked { return spanish ? "Origen de esta oferta" : "Source for this offer" }
        switch kind {
        case .quote, .estimate: return spanish ? "Presupuesto" : "Estimate"
        case .rentalReservation: return spanish ? "Reserva" : "Reservation"
        case .laborBooking: return spanish ? "Reserva de ayudantes" : "Labor booking"
        case .receipt: return spanish ? "Recibo" : "Receipt"
        case .invoice: return spanish ? "Factura" : "Invoice"
        case .billOfLading: return spanish ? "Carta de porte" : "Bill of lading"
        case .orderForService: return spanish ? "Orden de servicio" : "Order for service"
        case .inventory: return spanish ? "Inventario" : "Inventory"
        case .email, .message: return spanish ? "Correspondencia" : "Correspondence"
        default: return spanish ? "Documento" : "Document"
        }
    }

    public var label: String { (photoCopy ? "Photo copy · " : "") + "\(title) · \(sourceSHA256.prefix(8))" }
}

public struct ClaimPage: Hashable, Sendable {
    public let paper: ClaimPaper
    public let number: Int

    public init(paper: ClaimPaper, number: Int) {
        self.paper = paper
        self.number = number
    }
    public var label: String { (paper.photoCopy ? "Photo copy · " : "") + "\(paper.title) · page \(number) of \(paper.pageCount)" }
    public var caption: String {
        "\(label) · imported \(ClaimTime.instant(paper.receivedAt))\nStored PDF SHA-256 · \(paper.sourceSHA256)"
    }
}

public struct ClaimSelection: Hashable, Sendable {
    public var includeReleaseAmounts = false
    public var records: Set<UUID> = []
    public var photos: Set<UUID> = []
    public var pages: Set<ClaimPage> = []

    public init() {}
    // One current photo before loading, at pickup and at delivery.
    public static let maxPhotos = 3
    public static let maxPages = 12
    public static let maxRecords = 50
    public var attachmentCount: Int { photos.count + pages.count }
}

public enum ClaimReviewError: Error, Equatable, LocalizedError {
    case stale, tooLong, unreadable, changed, invalidPage, privateContent
    public var errorDescription: String? {
        switch self {
        case .stale: "The issue or its evidence changed. Review the current records and choose again."
        case .tooLong: "This copy is too large. Choose up to 12 document pages and 50 supporting entries. You can prepare a second copy."
        case .unreadable: "A selected file can’t be opened on this device. Check the original, wait for a download or leave it out of this copy."
        case .changed: "A selected file does not match its saved fingerprint. Leave it out and check the original."
        case .invalidPage: "This page couldn’t be reproduced. Review the original PDF separately."
        case .privateContent: "A selected page appears to contain access details. Leave it out or use a copy with those details removed."
        }
    }
}

/// Available choices are local only. To produce a file, re-create this catalog
/// from a fresh board and resolve the selection against it once more.
public struct ClaimReview: Sendable {
    public let incidentID: UUID
    public let draft: ClaimDraft
    public let receiptWarning: String?
    public let records: [ClaimSupport]
    public let papers: [ClaimPaper]
    public let release: ReleaseReview?
    public var releaseAmounts: [String] {
        guard let release, !release.hasCorrection else { return [] }
        return release.entry.value.report.moneyNotes
    }

    public init(board: MoveBoard, incidentID: UUID) throws {
        guard let issue = board.openIncidents.first(where: { $0.id == incidentID }) else { throw ClaimReviewError.stale }
        self.incidentID = incidentID
        draft = try ClaimDraft(board: board, incidentID: incidentID)
        var choices = [ClaimSupport]()
        let linkedOffer: UUID?
        var current: ReleaseReview?
        switch issue {
        case .release(let row):
            let review = ReleaseReview(row, in: board)
            current = review
            linkedOffer = review.offer?.id
            if let note = row.value.report.note {
                choices.append(.init(row, title: "Original delivery note", detail: note))
            }
            for update in review.contacts {
                choices.append(.init(update, title: update.value.contact.kind.label, detail: update.value.contact.detail))
            }
        case .charge(let charge):
            linkedOffer = charge.value.offerId
            choices.append(.init(charge, title: "Reason recorded for the request", detail: charge.value.reason))
        case .condition(let item, let report):
            linkedOffer = report.value.offerId
            // Earlier private prose does not reappear when an observation was corrected.
            if let seen = item.beforeNote, let detail = seen.value.detail {
                choices.append(.init(seen, title: "Before loading", detail: detail))
            }
            if !item.restored, let seen = item.pickupNote, let detail = seen.value.detail {
                choices.append(.init(seen, title: "Pickup note", detail: detail))
            }
            if let seen = item.deliveryNote, let detail = seen.value.detail {
                choices.append(.init(seen, title: "Delivery note", detail: detail))
            }
            if let values = board.lossValues[issue.id] {
                choices.append(.init(values, title: "Amounts reported by the household",
                                     detail: values.value.reportedValues.joined(separator: "\n")))
            }
        }
        release = current
        let offer = board.offers.first(where: { $0.id == linkedOffer })
        receiptWarning = offer.flatMap { ReceiptSummary(board, for: $0.id).warning }
        if let offer {
            for charge in board.payments(for: offer.id) {
                choices.append(.init(charge, title: charge.value.kind.label, detail: MoveMoney.display(charge.value.amount)))
            }
            if let written = offer.value.terms.terms {
                choices.append(.init(offer, title: "Terms recorded for the offer", detail: written))
            }
        }
        for record in board.journal {
            choices.append(.init(record, title: record.value.kind.label, detail: record.value.detail))
        }
        records = choices.sorted { ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString) }
        let linked = offer?.value.documentId
        papers = board.documents.map { ClaimPaper($0, linked: $0.id == linked) }.sorted {
            if $0.linked != $1.linked { return $0.linked }
            return ($0.receivedAt, $0.id.uuidString) > ($1.receivedAt, $1.id.uuidString)
        }
    }

    public func selected(_ choice: ClaimSelection) throws -> ClaimCopy {
        guard choice.records.count <= ClaimSelection.maxRecords, choice.pages.count <= ClaimSelection.maxPages,
              choice.photos.count <= ClaimSelection.maxPhotos else {
            throw ClaimReviewError.tooLong
        }
        let chosen = records.filter { choice.records.contains($0.id) }
        let photos = draft.evidence.filter { choice.photos.contains($0.id) }
        guard chosen.count == choice.records.count, photos.count == choice.photos.count else { throw ClaimReviewError.stale }
        var pages: [ClaimPage] = []
        for paper in papers {
            let group = choice.pages.filter { $0.paper == paper }.sorted { $0.number < $1.number }
            for page in group {
                guard page.number >= 1 && page.number <= paper.pageCount else { throw ClaimReviewError.invalidPage }
                pages.append(page)
            }
        }
        guard pages.count == choice.pages.count else { throw ClaimReviewError.stale }
        if choice.includeReleaseAmounts && releaseAmounts.isEmpty {
            if release?.hasCorrection == true { throw ReleaseProblem.correction }
            throw ClaimReviewError.stale
        }
        return try ClaimCopy(incidentID: incidentID, draft: draft, records: chosen, photos: photos, pages: pages,
                             revision: release?.revision, recollections: choice.includeReleaseAmounts ? releaseAmounts : [])
    }
}

/// A short-lived, explicit export plan. No receipt is manufactured when offline.
public struct ClaimCopy: Hashable, Sendable {
    public let incidentID: UUID
    public let text: String
    public let pdfText: String
    public let photos: [ProofPhoto]
    public let pages: [ClaimPage]
    public let records: [ClaimSupport]

    /// Equality also covers the report version. Unselected follow-ups can
    /// change whether the earlier request is still appropriate to send.
    private let revision: ReleaseRevision?
    fileprivate init(incidentID: UUID, draft: ClaimDraft, records: [ClaimSupport],
                     photos: [ProofPhoto], pages: [ClaimPage], revision: ReleaseRevision?, recollections: [String]) throws {
        self.revision = revision
        self.incidentID = incidentID
        self.photos = photos
        self.pages = pages
        self.records = records
        var blocks = [draft.text]
        if !recollections.isEmpty {
            blocks.append("Amounts recalled at the time of the report. These may overlap each other and any receipts.\n" +
                          recollections.joined(separator: "\n"))
        }
        if !records.isEmpty {
            blocks.append("Supporting records · in order of reported time")
            blocks += records.map(\.text)
        }
        text = blocks.joined(separator: "\n\n")
        if !photos.isEmpty || !pages.isEmpty {
            blocks.append("Included copies · \(photos.count) photos · \(pages.count) document pages")
            blocks.append("SHA-256 fingerprints identify the stored source files. These pages are visual copies. They may omit annotations and contain less detail than the originals. Keep the originals.")
            blocks += photos.map(\.caption) + pages.map(\.caption)
        } else {
            blocks.append("No photos or document pages attached.")
        }
        pdfText = blocks.joined(separator: "\n\n")
        guard pdfText.utf8.count <= 60_000 else { throw ClaimReviewError.tooLong }
    }
}
