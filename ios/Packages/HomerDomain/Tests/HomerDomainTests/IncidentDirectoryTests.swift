import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct IncidentDirectoryTests {
    private struct Query: Decodable {
        let query, type, state: String
        let labels: [String]
    }

    private func rows(_ count: Int, mixed: Bool = false) -> [IncidentDirectory.Row] {
        (1...count).map { index in
            let status: MoveIssueUpdatedState
            if mixed && index.isMultiple(of: 6) {
                status = .resolved
            } else if mixed && index.isMultiple(of: 5) {
                status = .submitted
            } else {
                status = .open
            }
            return .init(
                id: UUID(), kind: .release, state: status, recorded: Date(timeIntervalSince1970: 10),
                label: "Report \(index)", title: "Review the delivery correction", room: "", number: index, box: false)
        }
    }

    @Test func exactLocalNumbersAndVisibleWordsOnly() throws {
        var examples = rows(8, mixed: true)
        examples.append(
            .init(
                id: UUID(), kind: .extra, state: .open, recorded: Date(),
                label: "Charge 1", title: "Extra charge requested", room: "", number: 1, box: false))
        examples.append(
            .init(
                id: UUID(), kind: .item, state: .open, recorded: Date(),
                label: "Box 12", title: "Böwls · Reported missing", room: "Café", number: 12, box: true))
        let list = IncidentDirectory(rows: examples)
        let variants = try VectorFixtures.decode([Query].self, fromVector: "issue-finder.json")
        #expect(variants.count == 40)
        for row in variants {
            let state: MoveIssueUpdatedState? = row.state == "all" ? nil : .init(rawValue: row.state)
            let search = IncidentDirectory.Filter(query: row.query, kind: .init(rawValue: row.type), state: state)
            let results = list.results(search)
            #expect(results.rows.map(\.label).sorted() == row.labels.sorted(), "\(row)")
            #expect(results.count == row.labels.count)
        }
        let large = IncidentDirectory(rows: rows(100))
        for term in ["Report 7", "7", " REPORT #07  "] {
            #expect(large.results(.init(query: term)).rows.map(\.label) == ["Report 7"])
        }
        #expect(large.results(.init(query: String(repeating: "r", count: 121))).count == 0)
    }

    @Test func findEveryIncidentOnceAndReturnToTheRightPage() throws {
        #expect(IncidentDirectory.inlineLimit == 4)
        let empty = IncidentDirectory(rows: []).results(.init(page: Int.max))
        #expect(empty.rows.isEmpty && empty.first == 0 && empty.pages == 0 && empty.filter.page == 0)
        for count in [1, 4, 5, 11, 12, 13, 100, 721, 1600] {
            let all = rows(count)
            let list = IncidentDirectory(rows: all)
            let pages = (count + 11) / 12
            var ids = [UUID]()
            for p in 0..<pages {
                let result = list.results(.init(page: p))
                #expect(result.pages == pages && result.first == 12 * p + 1)
                #expect(result.rows.count <= 12 && result.last <= count)
                ids += result.rows.map(\.id)
            }
            #expect(ids == all.map(\.id))
            #expect(list.results(.init(page: Int.min)).filter.page == 0)
            let final = list.results(.init(page: Int.max))
            #expect(final.filter.page == pages - 1 && final.last == count)
            let target = try #require(ids.last)
            let keep = list.results(.init(page: 0), keeping: target)
            #expect(keep.rows.last?.id == target && !keep.reset)
        }
    }

    @Test func whenARecordLeavesAFilterKeepItVisibleUntilDismissed() throws {
        let source = rows(13, mixed: true)
        let id = try #require(source.last?.id)
        let first = IncidentDirectory(rows: source)
        let selection = IncidentDirectory.Filter(query: "Report 13", kind: .release, state: .open)
        #expect(first.results(selection).rows.map(\.id) == [id])
        let change = IncidentDirectory.Row(
            id: id, kind: .release, state: .resolved, recorded: Date(),
            label: "Report 13", title: "Review the delivery correction", room: "", number: 13, box: false)
        let updated = IncidentDirectory(rows: Array(source.dropLast()) + [change])
        let retained = updated.results(selection, keeping: id)
        #expect(retained.reset && !retained.filter.applied && retained.filter.page == 1)
        #expect(retained.rows == [change])
        let remaining = IncidentDirectory(rows: Array(source.dropLast())).results(retained.filter, keeping: id)
        #expect(!remaining.reset && remaining.filter.page == 0 && remaining.count == 12)
        let sorted = IncidentDirectory(rows: [change] + Array(source.dropLast()))
        #expect(sorted.results(retained.filter, keeping: id).filter.page == 0)
    }

    @Test func pageContactsAndOutcomesIndependentlyFromTheNewestEntry() {
        for n in [0, 1, 7, 8, 9, 16, 17, 499, 500] {
            let head = ReportWindow(count: n, page: Int.min)
            let tail = ReportWindow(count: n, page: Int.max)
            #expect(head.page == 0 && head.range.upperBound == n)
            #expect(tail.range.lowerBound == 0 && tail.page == max(0, head.pages - 1))
            var visited = [Int]()
            for p in 0..<head.pages {
                let part = ReportWindow(count: n, page: p)
                #expect(part.range.count <= 8 && !part.range.isEmpty)
                for i in part.range.reversed() {
                    #expect(ReportWindow.page(for: i, count: n) == p)
                    visited.append(i)
                }
            }
            #expect(visited == Array((0..<n).reversed()))
            #expect(ReportWindow.page(for: -1, count: n) == nil)
            #expect(ReportWindow.page(for: n, count: n) == nil)
        }
        #expect(ReportWindow(count: 500, page: 62).range == (0..<4))
        #expect(ReportWindow(count: 16, page: 2).range == (0..<8))
        #expect(ReportWindow(count: 500, page: 0).range == (492..<500))
    }
}
