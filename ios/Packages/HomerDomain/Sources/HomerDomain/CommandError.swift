import Foundation
import HomerContracts

/// A command's own business-rule validation, distinct from `EventEnvelope.validate()` (which
/// every command also runs, so a schema-level violation - a bad pattern, an out-of-range number -
/// surfaces as a `ValidationError` instead). These are rules no single field's schema can express.
public enum CommandError: Error, Equatable, Sendable {
    /// `createMove`: a move's origin and destination must be different homes.
    case originEqualsDestination(homeId: UUID)
    /// `createMove`/`changeDateWindow`: a date window's `earliestOn` must not be after `latestOn`.
    case dateWindowInverted(earliestOn: CalendarDate, latestOn: CalendarDate)
    /// `BoxCommands.correctBox(field: .number, ...)` (phase 2d-2 fix round 1, finding 4):
    /// `value` must parse to an integer in `BoxAdded.schema.json`'s own 1...9999 bound - no
    /// single `BoxCorrected.value` string can express that bound in the schema itself, since the
    /// field is shared by every correctable property (`number`, `room_id`, `contents_summary`,
    /// `fragile`).
    case boxNumberOutOfRange(value: String)
    /// `BoxCommands.correctBox(field: .roomId, ...)`: `value` must parse to a UUID that names a
    /// room among the caller-supplied `knownRoomIds` (the box's own home's current rooms) - the
    /// caller gathers that set from storage, since no pure command can read it itself.
    case boxRoomNotFound(value: String)
}
