import Foundation
import HomerContracts
import HomerDomain
import Testing

@Suite struct SharedDestinationTests {
    @Test func choosingAHouseholdDescribesPendingItemsWithoutNamingOrAssigningThem() {
        let id = UUID()
        let summary = HouseholdSummary(
            householdId: id, createdAt: nil, destinationCity: "Fictional Place", latestMoveDateOn: nil, roomCount: 1,
            documentCount: 2)
        let known = SharedDestination.switching(local: id, summary: summary)
        let unavailable = SharedDestination.switching(local: nil, summary: nil)
        #expect(known.contains("1 room, 2 documents"))
        #expect(!unavailable.contains("2 documents"))
        #expect(SharedDestination.switching(local: UUID(), summary: summary) == unavailable)
        for copy in [known, unavailable] {
            #expect(copy.contains("removes it from this iPhone"))
            #expect(copy.contains("Pending PDFs and messages"))
            #expect(copy.contains("Shared items"))
            #expect(copy.contains("review or discard"))
            #expect(!copy.contains("will import") && !copy.contains("Fictional Place"))
        }
    }

    @Test func matchingPlacesCannotRedirectAnOpenReview() throws {
        let owner = UUID()
        let id = UUID()
        let first = UUID()
        let last = UUID()
        func board(_ household: UUID, _ move: UUID, city: String = "Tacoma", events: [EventEnvelope] = []) -> MoveBoard
        {
            let projection = MoveProjection(
                id: move, householdId: household, originHomeId: first, destinationHomeId: last, dateWindow: nil,
                captureIntent: nil)
            let homes = [(first, "Seattle"), (last, city)].map { item in
                HomeProjection(
                    id: item.0, householdId: household,
                    address: Address(
                        line1: "Private Road", line2: nil, city: item.1, region: "WA", postalCode: "", country: "US",
                        latitude: nil, longitude: nil), kind: nil)
            }
            return MoveBoard(move: projection, homes: homes, events: events)
        }
        let initial = board(owner, id)
        let selection = SharedDestination(initial)
        #expect(selection.route == "Seattle, WA → Tacoma, WA")
        #expect(selection.reference == "Move \(id.uuidString.prefix(8))")
        #expect(!selection.isClosed)
        #expect(selection.matches(board(owner, id)))
        #expect(!selection.matches(board(UUID(), id)))
        #expect(!selection.matches(board(owner, UUID())))
        #expect(!selection.matches(board(owner, id, city: "Bellevue")))
        #expect(!selection.matches(nil))
        let closing = try initial.record(
            .stage(.closed), context: .init(deviceId: UUID(), hlcGenerator: HLCGenerator()))
        let closed = board(owner, id, events: [closing])
        #expect(SharedDestination(closed).isClosed)
        #expect(!selection.matches(closed))
        #expect(SharedDestination(closed).matches(closed))
    }

    @Test func onlyKnownReasonsCanOfferAnExplanation() {
        typealias Cards = DocumentQuarantineCardBuilder
        let reasons = Cards.Reason.allCases
        #expect(reasons.count == 5)
        #expect(reasons.filter(\.canRetry) == [.other])
        for reason in reasons {
            let card = Cards.card(documentId: UUID(), lastError: reason.rawValue)
            #expect(card.canRetry == reason.canRetry)
            #expect(card.explanation == reason.explanation)
        }
        let locked = Cards.card(documentId: UUID(), lastError: "lockedPDF")
        #expect(locked.explanation.contains("locked"))
        #expect(!locked.canRetry)
        for detail in ["lockedPDF /Private Road", "file:///Users/name/bill.pdf", "tooLong\nPrivate Road", ""] {
            let card = Cards.card(documentId: UUID(), lastError: detail)
            #expect(card.canRetry && card.explanation == Cards.Reason.other.explanation)
        }
    }
}
