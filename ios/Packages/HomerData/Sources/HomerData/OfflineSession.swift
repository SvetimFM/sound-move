import Foundation
import HomerContracts
import HomerDomain
import Observation
import PDFKit

public enum OriginalTarget: Hashable, Sendable {
    case pdf(UUID)
    case picture(UUID, move: UUID)
    case selected(OriginalFile)
}

public enum OriginalPreview: Sendable {
    case pdf(Data)
    case photo(InspectionPhoto)
    case measurement(RoomPlanSummary)
}

extension FileRecovery {
    @concurrent public func locate(_ target: OriginalTarget, household: UUID) async throws -> OfflineList.Row {
        try checkActive()
        let move: UUID
        let subject: UUID
        let document: Bool
        switch target {
        case .pdf(let id):
            guard let paper = try store.document(id: id), paper.householdId == household else {
                throw FileRecoveryError.changed
            }
            move = paper.moveId
            subject = id
            document = true
        case .picture(let id, let trip):
            move = trip
            subject = id
            document = false
        case .selected(let file):
            move = file.id.move
            subject = file.id.subject
            document = file.id.document
        }
        let list = try store.offlineList(move: move, household: household)
        guard let row = list.rows.first(where: { $0.id.subject == subject && $0.id.document == document }) else {
            throw FileRecoveryError.changed
        }
        if case .selected(let file) = target, row.file != file { throw FileRecoveryError.changed }
        try checkActive()
        return row
    }

    /// A preview opens the local file again, independently of earlier
    /// status and any bytes a restoration request may have returned.
    @concurrent public func preview(_ file: OriginalFile) async throws -> OriginalPreview {
        try checkActive()
        let descriptor = BlobDescriptor(file)
        guard file.supported, descriptor.valid else { throw FileRecoveryError.unsupported }
        _ = try store.originalPermission(file)
        let key = try key(file)
        let here = local(file)
        let initial = here.position
        guard case .active(let stamp) = initial, stamp.size == descriptor.expectedSize,
            let encrypted = try here.read(),
            let bytes = try? BlobCipher.open(
                ciphertext: encrypted, key: key, kind: descriptor.kind,
                householdId: descriptor.household, recordId: descriptor.subject),
            descriptor.matches(bytes), here.position == initial
        else { throw FileRecoveryError.mismatch }
        _ = try store.originalPermission(file)
        guard try self.key(file) == key else { throw FileRecoveryError.locked }
        try checkActive()
        switch file.mediaType {
        case nil:
            guard let document = PDFDocument(data: bytes), !document.isLocked, document.pageCount > 0 else {
                throw FileRecoveryError.unsupported
            }
            return .pdf(bytes)
        case .jpeg, .heic: return .photo(try await PhotoDesk.shared.run { try InspectionPhoto(bytes) })
        case .roomplanSummary:
            let scan = try JSONDecoder().decode(RoomPlanSummary.self, from: bytes)
            try scan.validate()
            return .measurement(scan)
        default: throw FileRecoveryError.unsupported
        }
    }
}

@MainActor @Observable public final class OfflineSession {
    public private(set) var list: OfflineList
    public private(set) var progress: Int?
    public private(set) var report: OfflineReport?
    public private(set) var notice: String?
    public var onlyProblems = false
    @ObservationIgnored private var job: Task<Void, Never>?
    @ObservationIgnored private var generation = UUID()

    public init(_ list: OfflineList) { self.list = list }

    public var rows: [OfflineList.Row] {
        guard onlyProblems, let report else { return list.rows }
        return list.rows.filter { report.result(for: $0.file) != .matches }
    }

    public func receive(_ current: OfflineList) {
        if current.household != list.household || current.move != list.move || current.files != list.files {
            cancel(message: "The move changed. Check the current list again.")
        }
        list = current
    }

    public func cancel(message: String? = nil) {
        generation = UUID()
        job?.cancel()
        job = nil
        progress = nil
        report = nil
        notice = message
        onlyProblems = false
    }

    @discardableResult public func check(using recovery: FileRecovery) -> Task<Void, Never> {
        cancel()
        let token = generation
        let scope = list
        progress = 0
        let task = Task {
            do {
                let result = try await recovery.check(scope) { [weak self] completed, _ in
                    await self?.update(completed, token: token)
                }
                guard token == generation, !Task.isCancelled, result.applies(to: list) else { return }
                report = result
                onlyProblems = result.available < result.count
            } catch {
                guard token == generation, !Task.isCancelled else { return }
                notice = (error as? FileRecoveryError)?.guidance ?? FileRecoveryError.storage.guidance
            }
            progress = nil
            job = nil
        }
        job = task
        return task
    }

    private func update(_ value: Int, token: UUID) {
        guard generation == token, !Task.isCancelled else { return }
        progress = value
    }

    public func verify(using recovery: FileRecovery) async {
        guard let report else { return }
        let token = generation
        let current = await recovery.unchanged(report)
        if token == generation, !current, !Task.isCancelled { cancel(message: "Files changed. Check again.") }
    }
}

/// One document, picture or measurement per presentation. No implicit
/// retries, including on foreground, and no retained selection URLs.
@MainActor @Observable public final class OriginalSession {
    public let row: OfflineList.Row
    public private(set) var options: RecoveryChoices?
    public private(set) var problem: String?
    public private(set) var activity: String?
    public private(set) var result: RecoveryResult?
    public private(set) var checkedAt: Date?
    public private(set) var unavailable = false
    @ObservationIgnored private var job: Task<Void, Never>?
    @ObservationIgnored private var generation = UUID()

    public init(_ row: OfflineList.Row) { self.row = row }

    public func cancel() {
        generation = UUID()
        job?.cancel()
        job = nil
        activity = nil
        result = nil
        options = nil
        checkedAt = nil
        problem = nil
    }

    public func received(_ list: OfflineList?) {
        guard list?.household == row.id.household, list?.move == row.id.move,
            list?.rows.contains(row) == true
        else {
            cancel()
            unavailable = true
            problem = FileRecoveryError.changed.guidance
            return
        }
    }

    @discardableResult public func check(using recovery: FileRecovery) -> Task<Void, Never>? {
        run(nil, using: recovery)
    }

    @discardableResult public func restore(from source: OriginalSource, using recovery: FileRecovery) -> Task<
        Void, Never
    >? {
        guard activity == nil, let options else { return nil }
        switch source {
        case .pdf: guard options.pdf else { return nil }
        case .preserved: guard options.preserved else { return nil }
        case .cloud: guard options.service != nil else { return nil }
        }
        return run(source, using: recovery)
    }

    private func run(_ source: OriginalSource?, using recovery: FileRecovery) -> Task<Void, Never>? {
        guard !unavailable else { return nil }
        let service = options?.service?.name
        cancel()
        let token = generation
        switch source {
        case .cloud: activity = "Requesting this file from \(service ?? "the service")…"
        case .pdf: activity = "Checking the selected PDF…"
        case .preserved: activity = "Checking preserved copies…"
        case nil: activity = "Checking this device…"
        }
        let file = row.file
        let task = Task {
            var reply: RecoveryResult?
            if let source {
                do { reply = try await recovery.restore(file, using: source) } catch {
                    guard token == generation, !Task.isCancelled else { return }
                    problem = (error as? FileRecoveryError)?.guidance ?? FileRecoveryError.storage.guidance
                }
            }
            guard token == generation, !Task.isCancelled else { return }
            do {
                let controls = try await recovery.choices(for: file)
                guard token == generation, !Task.isCancelled else { return }
                options = controls
                checkedAt = Date()
                if controls.status == .matches { result = reply }
            } catch {
                guard token == generation, !Task.isCancelled else { return }
                if (error as? FileRecoveryError) == .changed { unavailable = true }
                problem = (error as? FileRecoveryError)?.guidance ?? FileRecoveryError.storage.guidance
            }
            activity = nil
            job = nil
        }
        job = task
        return task
    }
}
