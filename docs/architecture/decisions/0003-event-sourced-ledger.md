# 0003. Event-sourced household ledger in Postgres

Status: Superseded by 0007 (the event log stays; it lives on device and in iCloud, not Postgres) · Date: 2026-10-08

## Context
The thesis's moat is knowing how a household changed (old state → transport → new state, then years
of purchases, repairs and warranties) with provenance for every fact. Disputes need a trustworthy
chronology. AI output needs an audit trail. Mutable rows alone lose all of this.

## Decision
- An append-only `events` table in Postgres, holding `EventEnvelope`s (`domain-model.md`).
- Streams per aggregate: household, move, item, document, claim. A unique (stream, version) gives
  optimistic concurrency; an identity column gives total order.
- `occurredAt` (world or device time) and `recordedAt` (server time) on every event.
- Projections are updated inline, in the same transaction as the append, by pure projectors in
  `packages/domain`. They can always be rebuilt by replay.
- Payload schema changes bump `schemaVersion` with an upcaster; released payloads never change in place.

## Alternatives considered
- **CRUD tables plus an audit log**: easy at first, but provenance and chronology become second-class
  and drift from the real state.
- **A dedicated event store (EventStoreDB and similar)**: more infrastructure, no RLS, and a second
  source of truth next to Postgres.
- **Async projections**: unnecessary at our scale, and they would make the app read stale data right
  after its own command.

## Consequences
- Every feature defines events and projectors, not just tables.
- Replay tooling and projector tests are required infrastructure.
- Privacy deletion needs an explicit exception to append-only (ADR-0006).
- The ledger doubles as first-party product analytics, so we don't need third-party SDKs.
