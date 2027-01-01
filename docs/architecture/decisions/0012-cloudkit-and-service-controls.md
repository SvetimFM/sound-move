# 0012. CloudKit protection and control of optional service requests

Status: Proposed · Date: 2026-12-27 · Clarifies ADR-0007

## Context

One person signs into iCloud on a new phone. Another authorizes analysis of
an interstate estimate, then decides to turn it off while the service is
waiting for authorization. Neither person has agreed to use an online model
for every move or has control over a copy sent to a mover yesterday.

## Decision

Describe four separate boundaries in user-facing copy.

1. Homer keeps its working household in a local database. A linked account
   can sync through a private CloudKit zone. A device with no working sync
   may hold the only copy. Keep originals separately.
2. A synced event envelope and the key for file encryption use CloudKit's
   [encrypted fields](https://developer.apple.com/documentation/cloudkit/ckrecord/encryptedvalues).
   The device seals photos and PDFs before upload. The private zone still
   exposes record identifiers and other metadata to CloudKit. Apple's
   [iCloud security overview](https://support.apple.com/en-us/102651)
   describes the extra end-to-end protection for third-party encrypted
   fields and assets when Advanced Data Protection is enabled. The synced
   key has no additional wrapping layer. This corrects the blanket statement
   about Apple access in ADR-0007. Homer makes no inference about the setting.
3. Online analysis and the federal registration lookup use the Homer service.
   An app installation authenticates separately. Service operators, AI
   providers and registry services have separate responsibilities. The
   device can stop future handoffs. It cannot recall an earlier request or
   promise deletion from a provider. Check actual provider terms and
   deployment settings before release.
4. A person may separately ask Apple Maps for results, save an unencrypted
   file, follow an external link, set up a local reminder or use Mail.
   These actions have their own permissions and consequences.

Use a device-only pause for the Homer service and revoke standing document
permissions together with it. Resuming leaves those permissions off. Check
eligibility at the transport as well as the feature. A changed household or
permission invalidates outstanding work. A one-time selection of booking
lines never grants permission to read an entire file.

## Alternatives considered

A single “offline” switch would imply control over the iCloud account,
browsers and other apps. A per-view toggle would leave background work,
other moves and a token refresh outside the control. Syncing the preference
would allow actions on another device to turn on a local capability.

## Consequences

The resident can use manual features during a pause. A service request
that has already entered the network stack may finish. A local permission
change does not erase a saved quotation, the evidence or earlier reviews.
It does invalidate previously authorized work. The public guide works as
a separate file without these services. Users control where they save and
share its contents.
