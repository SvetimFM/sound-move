# 0006. Privacy deletion is physical; class E data is ephemeral

Status: Superseded by 0007 (same principles, CloudKit mechanics) · Date: 2026-10-08

## Context
The ledger is append-only (ADR-0003), but we promise granular deletion (an item, a photo, a document,
a move, everything) and ephemeral handling of access codes and live location. These have to coexist
without making every event payload indirect or encrypted.

## Decision
- Append-only applies to **business changes**. **Privacy deletion** is a separate, audited operation.
  It physically deletes the subject's events, projections, proposals and blobs, then appends a
  content-free `subject.deleted { subjectType, subjectId }` tombstone.
- Cascade rules are defined per subject type and tested. Derived facts whose only source is gone are
  deleted. Facts with other sources stay, with provenance marked "source deleted by user".
- Backups age out within the window the privacy policy states.
- **Class E** data (access codes, live location) lives in its own table, encrypted at the application
  layer with a move-scoped key. It never appears in events, logs, analytics or model calls, and a job
  purges it (default: 7 days after the move closes).

## Alternatives considered
- **Crypto-shredding every payload** with per-household keys: strong, but it encrypts the data we need
  to query and project, for little gain over physical deletion plus aging backups.
- **"Forgettable payload" indirection** for every sensitive field: complex for every event type, for a
  rare operation.

## Consequences
- Projectors and provenance UI must handle missing sources.
- Deletion is security-reviewed (Opus) and covered by tests that prove nothing about the subject is
  left behind.
