# 0023. Name the online recipient and recheck earlier PDF permissions

Proposed on December 30, 2026. Extends [device controls](0012-cloudkit-and-service-controls.md).
The provider is now Adaption: see [0028](0028-open-models-on-adaption.md). Everything else here holds.
See [App Review Guidelines 5.1.1 and 5.1.2](https://developer.apple.com/app-store/review/guidelines/#privacy).

## Context

A helpful result is still a disclosure to another organization. A
person can read a contract on a phone, use Apple services, permit one
booking request and decline any continued access to the whole text.
A previous install may have an active device permission made under
a notice which described an AI service without identifying it.

## Decision

The [live router](../../../packages/ai/src/router.ts) configures
Anthropic. A [shared disclosure](../../../ios/Packages/HomerDomain/Sources/HomerDomain/OnlineDisclosure.swift)
names the provider and data at the point of choice. Present it
before a person asks for a document review, sends booking lines,
chooses a photo set, starts a walkthrough or carton session, or
sends a packing question or plan. A federal number check uses a
separate federal registry route. Rehearsals use scripted replies.
A deployed provider, contract, routing or logging change needs
another comparison with the text and a new permission version if
the decision materially changes.

The [v34 migration](../../../ios/Packages/HomerData/Sources/HomerData/Database/Migrations.swift)
adds a notice identifier and a retired ID to the device-only table.
An upgrade moves the previous ID out of the live column. This also
blocks the older v24–v33 lookup. Keep the file record and results
intact. Renewal clears the retired ID. A missing
or retired notice has no current authority. The same condition
applies to settings, retry discovery, permission checks and the
last authorization before submission. Renewing such a choice
creates a new grant for that household and PDF. Duplicate taps
on an identical active permission are idempotent. Pausing or
revoking clears the corresponding rows, including retired ones.
Reopening an older binary with a newer database is outside the
supported downgrade path. Do not roll back by installing an older
client over a household with permission records.

The public policy and support link come from two build settings in
[Release.xcconfig](../../../ios/Config/Release.xcconfig). Use direct,
stable public HTTPS URLs. No credentials, instructions or household
identifiers in a URL. In early development both can be empty. A
preview shows the local privacy choices in that case. Do not
distribute a preview. Verify the deployed pages and both links
through a signed, exported build before distribution.

## Alternatives considered

Resuming previous automatic processing could expose a household’s
document to an unnamed recipient. Deleting the file or disabling
local imports would lose useful work. A blanket switch also blurs
the distinction between one-time and continuing analysis.

## Consequences and checks

Use the criteria
and [migration tests](../../../ios/Packages/HomerData/Tests/HomerDataTests/OnlineToolsTests.swift).

1. Prepare a synthetic permitted PDF under the prior build. Update
   offline, keeping the same private test account. Verify that the
   original, saved figures, other moves and the device pause remain.
   A previous permission must not allow a request. Reject an analysis
   prompt. Reopen, pause, resume, cancel again. Check for no traffic.
2. Use a controlled test service and invented data. Read every notice
   in large text and with VoiceOver. Compare the recipient, visible
   selections, actual payload and service logs. Start a single job
   only after approval. Revoke while it waits for authorization.
   Do not record payloads, keys, access tokens or personal documents
   in a test result. A request already sent cannot be recalled.
3. Set publication URLs only after the pages are owner-approved and
   public. Confirm the HTTPS destinations from setup, a move and
   the unconfigured-service case. Check the final page contents,
   support channel, Apple metadata and signed values together.
   Confirm optional local tools work in airplane mode.
4. Reconcile provider terms, storage time and deletion with the
   deployed configuration. An offline build cannot certify those
   terms, app privacy answers or a successful production handoff.
