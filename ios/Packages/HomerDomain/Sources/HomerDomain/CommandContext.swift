import Foundation

/// The plumbing every command needs but that isn't part of its business input: an idempotency
/// key, the writing device, a source of fresh HLC timestamps, and when this happened in the
/// world. HomerData constructs one per command invocation (`commandId` fresh each time, unless
/// retrying) backed by the device's own shared `HLCGenerator`.
///
/// `nextHLC()` - not a stored `hlc` value - is deliberate (Fix round 1 item 17): a command that
/// emits several events (`Commands.deleteCapture`) must draw a fresh, monotonic timestamp per
/// event from the *generator* itself, rather than hand-rolling a counter bump on a value captured
/// once. Every call advances the same generator, so two events from one command invocation are
/// ordered exactly the way two genuinely separate commands would be.
public struct CommandContext: Sendable {
    /// Identifies this command invocation. Every id a command derives (a new entity's id, each
    /// event's id) is a deterministic function of this value, so retrying with the *same*
    /// `commandId` reproduces the same entity ids, and `append()` ignores the duplicates.
    public let commandId: UUID
    public let deviceId: UUID
    public let occurredAt: Date
    private let hlcGenerator: HLCGenerator

    public init(commandId: UUID = UUID(), deviceId: UUID, hlcGenerator: HLCGenerator, occurredAt: Date = Date()) {
        self.commandId = commandId
        self.deviceId = deviceId
        self.occurredAt = occurredAt
        self.hlcGenerator = hlcGenerator
    }

    /// Convenience for tests and simple single-event call sites: wraps a single fixed `HLC` in a
    /// private, one-shot generator whose clock never advances on its own, so the first `nextHLC()`
    /// call reproduces `hlc` exactly, and - just like the real generator - a second call (a
    /// multi-event command) still yields a strictly greater value rather than repeating it.
    public init(commandId: UUID = UUID(), deviceId: UUID, hlc: HLC, occurredAt: Date = Date()) {
        let pinnedClock = HLCPhysicalClock { hlc.millis }
        let seed = HLC(millis: hlc.millis, counter: hlc.counter &- 1)
        self.init(commandId: commandId, deviceId: deviceId, hlcGenerator: HLCGenerator(clock: pinnedClock, startingAt: seed), occurredAt: occurredAt)
    }

    /// Reuse the review's original command ID for a retried confirmation.
    func retrying(_ original: UUID) -> Self {
        .init(commandId: original, deviceId: deviceId, hlcGenerator: hlcGenerator, occurredAt: occurredAt)
    }

    /// Reuse the device clock and command time with a distinct deterministic
    /// key for each child command in an atomic operation.
    func part(_ index: Int) -> Self {
        .init(commandId: DeterministicID.derive(from: commandId, index: index), deviceId: deviceId,
              hlcGenerator: hlcGenerator, occurredAt: occurredAt)
    }

    /// Preserve the time a person reported while keeping this device's monotonic
    /// event order and the idempotency key of the import command.
    func reporting(_ date: Date) -> Self {
        .init(commandId: commandId, deviceId: deviceId, hlcGenerator: hlcGenerator, occurredAt: date)
    }

    /// The next fresh HLC for this command's generator. Call once per event.
    public func nextHLC() -> HLC {
        hlcGenerator.now()
    }
}
