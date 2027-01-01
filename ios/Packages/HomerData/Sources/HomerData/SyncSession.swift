import Foundation
import HomerContracts

/// No lock is held across a suspension. When stop returns, a previous
/// callback cannot begin a new local write. Use only for short operations.
final class SyncLifetime: @unchecked Sendable {
    private let lock = NSLock()
    private var stopped = false

    var active: Bool { lock.withLock { !stopped } }
    func stop() { lock.withLock { stopped = true } }

    func perform<T>(_ body: () throws -> T) throws -> T {
        try lock.withLock {
            guard !stopped && !Task.isCancelled else { throw CancellationError() }
            return try body()
        }
    }
}

/// Keep a second pass for edits which arrive during the first one, without
/// driving concurrent fetches against a shared engine and cursor.
actor SyncQueue {
    private var current: Task<Void, Error>?
    private var waiting: Task<Void, Error>?

    func run(_ operation: @escaping @Sendable () async throws -> Void) async throws {
        try Task.checkCancellation()
        if let waiting { return try await waiting.value }
        let previous = current
        let task = Task<Void, Error> {
            if let previous { _ = await previous.result }
            current = waiting
            waiting = nil
            defer { current = nil }
            try await operation()
        }
        waiting = task
        try await task.value
    }
}

/// A transport may know the household before its first event arrives.
/// A changed login or a retired engine invalidates outstanding work.
protocol SessionTransport: SyncTransport {
    var selectedHousehold: UUID? { get }
    var accountRevision: UInt64 { get }
    var requiresRestart: Bool { get }
    func deliveryFailed()
}

extension SessionTransport {
    var requiresRestart: Bool { false }
    func deliveryFailed() {}
}

struct SyncSession: Sendable {
    let account: String
    let store: HouseholdStore
    let transport: any SyncTransport
    let lifetime: SyncLifetime
    private let revision: UInt64?

    private var details: (any SessionTransport)? { transport as? any SessionTransport }

    init?(store: HouseholdStore, transport: any SyncTransport, lifetime: SyncLifetime) async {
        let starting = (transport as? any SessionTransport)?.accountRevision
        guard lifetime.active, !Task.isCancelled, let current = await transport.currentAccountID,
            CloudScope.valid(current)
        else { return nil }
        self.account = current
        self.store = store
        self.transport = transport
        self.lifetime = lifetime
        revision = starting
        guard live else { return nil }
    }

    var live: Bool {
        lifetime.active && !Task.isCancelled && details?.accountRevision == revision && details?.requiresRestart != true
    }

    func checkLogin() async throws {
        guard live else { throw CancellationError() }
        // CK verifies the current Apple account at network boundaries
        // and invalidates the engine on change. Never turn the local
        // missing-file loop into a network account query per photo.
        if !(transport is CloudKitSyncTransport) {
            guard await transport.currentAccountID == account, live else { throw CancellationError() }
        }
    }

    func scope(_ id: UUID) -> CloudScope? {
        if let selected = details?.selectedHousehold, selected != id { return nil }
        return CloudScope(id, account)
    }

    func apply<T>(_ work: () throws -> T) throws -> T {
        try lifetime.perform {
            guard details?.accountRevision == revision, details?.requiresRestart != true else {
                throw CancellationError()
            }
            return try work()
        }
    }

    func deliver(_ values: [EventEnvelope], expected scope: CloudScope?, then purge: () throws -> Void) async throws {
        do {
            try await checkLogin()
            guard let first = values.first else { return }
            guard let owner = scope ?? self.scope(first.householdId)
            else { throw HouseholdLaunch.Failure.changed }
            try apply {
                try store.receive(values, for: owner, selecting: scope == nil)
                try purge()
            }
        } catch {
            details?.deliveryFailed()
            throw error
        }
    }
}

struct HouseholdPass: Sendable {
    let session: SyncSession
    let scope: CloudScope
    var owner: UUID { scope.household }

    func allowed() async throws {
        try await session.checkLogin()
        guard try session.store.allowsSync(scope), session.live else { throw CancellationError() }
    }

    func call<T>(_ operation: () async throws -> T) async throws -> T {
        try await allowed()
        let value = try await operation()
        try await allowed()
        return value
    }

    func commit(_ body: () throws -> Void) throws {
        try session.apply {
            guard try session.store.allowsSync(scope) else { throw CancellationError() }
            try body()
        }
    }
}
