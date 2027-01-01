import Foundation
import HomerContracts
import HomerData
import HomerDomain
import HomerGateway
import Observation

/// One mover check from the first choice to the receipt. It holds the paper
/// in memory only and forgets it when the screen closes. What a receipt means
/// and what each problem says is decided in HomerDomain.
@MainActor @Observable final class MoverCheckSession {
    enum Stage {
        case start, paste, reading
        case number(adding: MoverCheckRequest?)
        case ready(MoverCheckRequest)
        case running(MoverCheckRequest, since: Date)
        case receipt(MoverCheckRequest, MoverCheckResponse)
        case problem(MoverCheckProblem, MoverCheckRequest?)

        var name: String {
            switch self {
            case .start: "start"
            case .paste: "paste"
            case .reading: "reading"
            case .number: "number"
            case .ready: "ready"
            case .running: "running"
            case .receipt: "receipt"
            case .problem: "problem"
            }
        }
    }

    private(set) var stage = Stage.start
    private var work: Task<Void, Never>?

    func show(_ next: Stage) {
        work?.cancel()
        work = nil
        stage = next
    }

    /// Reads a paper on this phone, then waits for the person to look at it.
    func read(_ paper: @escaping @Sendable () async throws -> MoverCheckRequest) {
        show(.reading)
        work = Task { [weak self] in
            do {
                let request = try await paper()
                try Task.checkCancellation()
                self?.stage = .ready(request)
            } catch {
                guard !Task.isCancelled else { return }
                self?.stage = MoverCheckProblem(error).map { .problem($0, nil) } ?? .start
            }
        }
    }

    /// One tap, one request. Nothing retries by itself.
    func check(_ request: MoverCheckRequest, with app: AppEnvironment) {
        show(.running(request, since: Date()))
        work = Task { [weak self] in
            do {
                let reply = try await app.moverCheck(request)
                try Task.checkCancellation()
                self?.stage = .receipt(request, reply)
            } catch {
                guard !Task.isCancelled else { return }
                self?.stage = MoverCheckProblem(error).map { .problem($0, request) } ?? .start
            }
        }
    }
}

extension AppEnvironment {
    func moverCheck(_ request: MoverCheckRequest) async throws -> MoverCheckResponse {
        let permit = try store.authorizeMoverCheck(request)
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--homer-mover-offline") {
            try await Task.sleep(for: .milliseconds(600))
            throw GatewayError.offline
        }
        if Self.usesSampleGateway {
            let hold = ProcessInfo.processInfo.arguments.contains("--homer-mover-hold")
            return try await FakeGatewayClient(permit: permit, moverDelay: hold ? .seconds(600) : .milliseconds(2_400)).moverCheck(request)
        }
        #endif
        return try await service(permit).moverCheck(request)
    }

    /// The saved original, read again on this phone. The check is tied to
    /// that exact file, so a replaced or erased copy stops it.
    func moverPaper(_ document: DocumentProjection) throws -> @Sendable () async throws -> MoverCheckRequest {
        guard let bytes = try documentBlobStore.verifiedDecryptedData(
            householdId: document.householdId, documentId: document.id, expectedSHA256: document.sha256)
        else { throw MoverCheckProblem.unreadable }
        let source = MoverCheckRequest.Source.quote(
            document: document.id, household: document.householdId, sha256: document.sha256)
        return { try MoverCheckRequest(await MoverPaperReader.pdf(bytes), source: source) }
    }
}
