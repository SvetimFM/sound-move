# Architecture decision records

One file per decision: `NNNN-short-title.md`. Never rewrite an accepted ADR. To change a decision,
write a new ADR that supersedes it and mark the old one `Superseded by NNNN`.

| ADR | Decision | Status |
|---|---|---|
| [0001](0001-native-ios-typescript-backend.md) | Native SwiftUI iOS client, TypeScript backend | Accepted, amended by 0007 |
| [0002](0002-json-schema-contracts.md) | JSON Schema is the source of truth for cross-language contracts | Accepted |
| [0003](0003-event-sourced-ledger.md) | Event-sourced household ledger in Postgres | Superseded by 0007 |
| [0004](0004-ai-proposes-system-commits.md) | AI proposes, the system commits | Accepted, amended by 0007 and 0009 |
| [0005](0005-supabase-api-worker.md) | Supabase for data; Node services for commands and jobs | Superseded by 0007 |
| [0006](0006-privacy-deletion-and-ephemeral-data.md) | Privacy deletion is physical; class E data is ephemeral | Superseded by 0007 |
| [0007](0007-icloud-record-stateless-gateway.md) | The household record lives in iCloud; the server is a stateless AI gateway | Accepted, see clarification in 0012 |
| [0008](0008-app-attest-gateway-tokens.md) | App Attest, then short-lived gateway tokens | Accepted |
| [0009](0009-guided-capture-model-leads.md) | Guided capture: the model leads, the harness equips | Accepted |
| [0010](0010-reviewed-incoming-items.md) | Local review queue for PDFs, message selections and plain email | Proposed |
| [0011](0011-handoff-record.md) | Offline handoff checks, a private reference and a separate local file check | Proposed |
| [0012](0012-cloudkit-and-service-controls.md) | CloudKit protection, gateway requests and device-local controls | Proposed, clarifies 0007 |
| [0013](0013-protected-seattle-copies.md) | Protected portable household files and a verified reopen | Proposed |
| [0014](0014-reconciling-quote-reviews.md) | Concurrent human corrections of quote figures and itemizations | Proposed |
| [0015](0015-correcting-quote-dates.md) | Household review of competing pickup and delivery dates | Proposed |
| [0016](0016-belongings-brought-home.md) | Separate arrivals and the shipment list | Proposed |
| [0017](0017-shared-mail-reviews.md) | Address reminders in a shared household | Proposed |
| [0018](0018-taking-a-list.md) | Reviewed inventory transfer to a computer | Proposed |
| [0019](0019-example-settings.md) | Keep example settings out of Homer service requests | Proposed |
| [0020](0020-room-scan.md) | Preview and save a selected Apple room scan | Proposed |
| [0021](0021-printed-inventory.md) | Check a paper inventory on device before filling the room list | Proposed |
| [0022](0022-photo-tally.md) | Use a temporary photo to check manual counts | Proposed |
| [0023](0023-provider-consent.md) | Name the provider and version continuing PDF permissions | Proposed |
| [0024](0024-room-photo.md) | Confirm the photo that will stay with this move | Proposed |
| [0025](0025-document-camera.md) | Review a scan as a list or keep a copy of the paperwork | Proposed |
| [0026](0026-camera-foreground.md) | Admit a picture only from a live preview in the presenting window | Proposed |
| [0027](0027-scene-privacy.md) | Cover each scene before it leaves the foreground | Proposed |
| [0028](0028-open-models-on-adaption.md) | Run every AI task on open models hosted by Adaption | Proposed, changes the provider in 0023 |
| [0029](0029-steps-through-swytchcode.md) | Every outside step goes through Swytchcode | Proposed |

## Template

```markdown
# NNNN. Title

Status: Proposed | Accepted | Superseded by NNNN · Date: YYYY-MM-DD

## Context
What forces are at play, in a few sentences.

## Decision
What we will do, stated plainly.

## Alternatives considered
What else we looked at and why not.

## Consequences
What gets easier, what gets harder, what we must now do.
```
