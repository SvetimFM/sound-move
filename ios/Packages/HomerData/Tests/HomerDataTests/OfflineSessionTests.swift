import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@MainActor @Suite struct OfflineSessionTests {
    @Test func onlyCurrentMoveCanShowAResultAndLateProgressCannotEscape() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let reader = RecordingRead()
        let service = h.recovery(reader)
        let (pdf, _) = try h.addPDF()
        let photo = try h.capture(Data("photo".utf8))
        try service.local(photo).purge()
        let state = try OfflineSession(h.list)
        let first = state.check(using: service)
        state.cancel()
        await first.value
        #expect(state.progress == nil && state.report == nil)
        await state.check(using: service).value
        #expect(state.onlyProblems && state.rows.map(\.file) == [photo])
        #expect(state.report?.available == 1)
        state.onlyProblems = false
        #expect(state.rows.map(\.file) == [pdf, photo])
        try service.local(pdf).purge()
        await state.verify(using: service)
        #expect(state.report == nil && state.notice != nil)
        await state.check(using: service).value
        #expect(state.report?.available == 0)
        _ = try h.addPDF("Second vendor")
        state.receive(try h.list)
        #expect(state.report == nil && !state.onlyProblems && state.rows.count == 3)
        let second = try OfflineHouse()
        defer { second.close() }
        state.receive(try second.list)
        #expect(state.report == nil && state.rows.isEmpty)
        #expect(await reader.accounts == 0)
        #expect(await reader.requests.isEmpty)
    }

    @Test func singleFileViewRequiresUserActionAndReopensIndependentBytes() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let (doc, bytes) = try h.addPDF()
        let file = try h.plain(bytes)
        try await h.sync.syncOnce()
        let reader = RecordingRead()
        let service = h.recovery(reader)
        let here = service.local(doc)
        try here.purge()
        let row = try await service.locate(.pdf(doc.id.subject), household: h.owner)
        #expect(row.file == doc)
        let selection = OriginalSession(row)
        #expect(selection.restore(from: .cloud, using: service) == nil)
        #expect(selection.restore(from: .pdf(file), using: service) == nil)
        await selection.check(using: service)?.value
        #expect(await reader.accounts == 0)
        #expect(selection.options?.status == .missing && selection.checkedAt != nil)
        #expect(selection.options?.service == .rehearsal)
        let request = selection.restore(from: .cloud, using: service)
        #expect(selection.restore(from: .cloud, using: service) == nil)
        await request?.value
        #expect(selection.problem == FileRecoveryError.noBackup.guidance)
        #expect(selection.options?.pdf == true)
        #expect(await reader.requests.count == 1)
        await selection.restore(from: .pdf(file), using: service)?.value
        #expect(selection.options?.status == .matches && selection.result == .restored)
        #expect(selection.problem == nil && selection.activity == nil)
        #expect(selection.restore(from: .cloud, using: service) == nil)
        guard case .pdf(let opened) = try await service.preview(doc) else {
            Issue.record("Wrong preview")
            return
        }
        #expect(opened == bytes)
        try here.write(Data([1, 2]))
        await #expect(throws: FileRecoveryError.mismatch) { try await service.preview(doc) }
        try h.remove(doc)
        selection.received(try h.list)
        #expect(selection.options == nil && selection.result == nil && selection.unavailable)
        #expect(selection.check(using: service) == nil)
        await #expect(throws: FileRecoveryError.changed) {
            try await service.locate(.selected(doc), household: h.owner)
        }
    }

    #if DEBUG
    @Test func commonPickerAndThumbnailScopeAndCancellation() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let bytes = try SeattleDemo.tabletop(marked: true, orientation: 6)
        let photo = try h.capture(bytes, shared: true)
        let summary = RoomPlanSummary(dimensions: nil, surfaces: [], objects: [])
        let room = try h.capture(JSONEncoder().encode(summary), measure: true, point: .survey)
        let service = h.recovery
        let row = try await service.locate(.picture(photo.id.subject, move: h.move), household: h.owner)
        #expect(row.file == photo)
        let also = try await service.locate(.selected(photo), household: h.owner)
        #expect(row == also)
        for target: OriginalTarget in [.pdf(photo.id.subject), .picture(photo.id.subject, move: UUID())] {
            await #expect(throws: FileRecoveryError.changed) { try await service.locate(target, household: h.owner) }
        }
        await #expect(throws: FileRecoveryError.changed) {
            try await service.locate(.selected(photo), household: UUID())
        }
        guard case .photo(let image) = try await service.preview(photo),
            case .measurement(let scan) = try await service.preview(room)
        else {
            Issue.record("Wrong type")
            return
        }
        #expect(image.image.width < image.image.height && scan == summary)
        let projection = try #require(try h.store.capture(id: photo.id.subject))
        let thumbnail = try await h.files.captures.thumbnailForGrid(projection)
        #expect(thumbnail.image.height <= 384)
        #expect(thumbnail.image.width < thumbnail.image.height)
        let selection = OriginalSession(row)
        let reading = selection.check(using: service)
        selection.cancel()
        await reading?.value
        #expect(selection.options == nil && selection.activity == nil && selection.checkedAt == nil)
        await selection.check(using: service)?.value
        #expect(selection.options?.status == .matches)
        h.sync.shutdown()
        await #expect(throws: FileRecoveryError.changed) { try await service.preview(room) }
    }
    #endif
}
