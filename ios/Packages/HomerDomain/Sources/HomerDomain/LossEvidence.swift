import Foundation
import HomerContracts

/// An attachment choice is temporary and belongs to this letter. A
/// document reference alone never opts a household into sharing a page.
public struct LossSelection: Hashable, Sendable {
    public static let photoLimit = 6
    public static let pageLimit = 12
    public static let totalLimit = 15
    public var photos = Set<UUID>()
    public var pages = Set<ClaimPage>()
    public var count: Int { photos.count + pages.count }
    public init() {}
    public func canAddPhoto() -> Bool { photos.count < Self.photoLimit && count < Self.totalLimit }
    public func canAddPage() -> Bool { pages.count < Self.pageLimit && count < Self.totalLimit }
}

public struct LossOptions: Hashable, Sendable {
    public let photos: [ProofPhoto]
    public let papers: [ClaimPaper]
    public let linked: Set<UUID>

    init(
        lines: [LossLine], reports: [LossReport], captures: [CaptureProjection], papers: [ClaimPaper],
        offers: [LossFact<MoveOfferRecorded>],
        words: LossWords
    ) {
        let records = Dictionary(grouping: reports, by: \.id)
        let images = Dictionary(grouping: captures, by: \.id)
        var used = Set<UUID>()
        var choices = [ProofPhoto]()
        var sources = Set<UUID>()
        for (index, line) in lines.enumerated() {
            guard let id = line.sourceID, let matches = records[id], matches.count == 1, let report = matches.first,
                !report.blocked
            else { continue }
            if let offer = report.offerID { sources.insert(offer) }
            let moments: [(ConditionMoment, LossWords.Key)] = [
                (.before, .beforeLoading), (.pickup, .atPickup), (.delivery, .atDelivery),
            ]
            for (moment, key) in moments {
                guard let photoID = report.proof[moment], let candidates = images[photoID], candidates.count == 1,
                    let capture = candidates.first, used.insert(photoID).inserted
                else { continue }
                let caption = words[.claimProperty] + " \(index+1) · " + words[key]
                choices.append(ProofPhoto(capture: capture, caption: caption))
            }
        }
        photos = choices
        let links = Set(offers.filter { sources.contains($0.id) }.compactMap { $0.value.documentId })
        linked = links
        let grouped = Dictionary(grouping: papers, by: \.id)
        self.papers = papers.filter { $0.pageCount > 0 && grouped[$0.id]?.count == 1 }.sorted {
            let a = links.contains($0.id)
            let b = links.contains($1.id)
            if a != b { return a }
            return ($0.receivedAt, $0.id.uuidString) > ($1.receivedAt, $1.id.uuidString)
        }
    }
    public var isEmpty: Bool { photos.isEmpty && papers.isEmpty }
    public func selected(_ pick: LossSelection) throws(LossProblem) -> (photos: [ProofPhoto], pages: [ClaimPage]) {
        guard pick.pages.count <= LossSelection.pageLimit, pick.photos.count <= LossSelection.photoLimit,
            pick.count <= LossSelection.totalLimit
        else { throw .init(.proofLimits) }
        let photos = self.photos.filter { pick.photos.contains($0.id) }
        guard photos.count == pick.photos.count else { throw .init(.proofFailure) }
        let photoKeys = Set(photos.map { $0.capture.sha256.lowercased() })
        guard photoKeys.count == photos.count else { throw .init(.proofDuplicate) }
        var pages = [ClaimPage]()
        var fingerprints = Set<String>()
        let byDocument = Dictionary(grouping: pick.pages, by: \.paper)
        for paper in papers {
            guard let rows = byDocument[paper] else { continue }
            for row in rows.sorted(by: { $0.number < $1.number }) {
                guard row.number >= 1, row.number <= paper.pageCount else { throw .init(.proofFailure) }
                guard fingerprints.insert(paper.sourceSHA256.lowercased() + "/" + String(row.number)).inserted else {
                    throw .init(.proofDuplicate)
                }
                pages.append(row)
            }
        }
        guard pages.count == pick.pages.count else { throw .init(.proofFailure) }
        return (photos, pages)
    }
}
