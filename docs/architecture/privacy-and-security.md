# Privacy and security

## What a resident should know

A move can reveal where people live, what they own and when both homes may be empty.
Homer saves records on the device. A linked household can sync with the private CloudKit
database in the resident's iCloud account. The app can be used without a working gateway.
See [ADR-0012](decisions/0012-cloudkit-and-service-controls.md) for the boundary between
these systems, what the account settings protect and what can leave the phone.
[Account selection and recovery](account-bound-sync.md) covers setup,
account changes, queued files and what happens when sync is interrupted.

- No mover lead fees, referral payments, advertising or third-party analytics SDKs.
  This build has no app usage telemetry endpoint. The gateway has operational logs.
- Optional online analysis sends data to a gateway and processing providers. Registration
  checks can use FMCSA through the gateway. Neither is a remote household database.
  Verify service configuration and retention terms before deployment. The product
  requires no model training on household content.
- A user can delete an item, photo, document or move. Whole-household cloud deletion,
  shared CloudKit zones and expiring links are future work. File exports, copies in
  other apps and previously submitted requests are outside the deletion flow.
- Keep access codes out of saved records and photos. Recognized patterns are blocked or
  filtered at specific boundaries. Filters cannot see every code. There is no live
  move-day location tracker or dedicated access-code store in this build.

## Data classes

| Class | Examples | Rules |
|---|---|---|
| **E**: ephemeral secrets | gate, door, lockbox and alarm codes; live location | Do not collect in general move fields, sync, log, send or export. A future dedicated field would require device-only storage, an expiry and a separate security review. |
| **S**: sensitive personal | addresses, move dates (vacancy windows), names, contacts, documents, interior photos, amounts, drafted "Questions to send this mover" messages | In the household log, synced only in encrypted fields or as encrypted blobs. Sent to the gateway only as a task needs, minimized (e.g. city and ZIP instead of a street address for vendor search). Never logged. |
| **H**: household | items, values, rooms, conditions | In the household log, in encrypted fields. Sent to the gateway as tasks need. |
| **A**: aggregate | anonymous usage counts | Reserved for a future reviewed design. No telemetry endpoint in this build. |

## Controls

- **Storage and sync**. CloudKit encrypts event data in `encryptedValues` and protects
  the synced household key in another encrypted field. Apple's
  [account settings](https://support.apple.com/en-us/102651) affect whether those
  fields and assets have end-to-end protection. Record IDs and sync metadata are
  separate. A capture's photo and a document's PDF
  are encrypted on device with a per-household key (AES-GCM, per-kind AAD domain so one can never be
  mistaken for the other even on an id collision) before upload as CKAssets, each kind in its own
  record type with its own record name scheme so the two can never collide on CloudKit's own
  `(recordName, zoneID)` uniqueness either. The key lives in an encrypted field of the household zone
  so the resident's other devices can retrieve it. Content-derived ids (a document's id, keyed by its plaintext SHA-256 -
  `DeterministicID.deriveFromSHA256`, so re-importing the same file dedupes) never use this blob key
  directly as their HMAC key: a separate id key, HKDF-SHA256-derived from it under its own label
  (`homer.id.v1`), keeps the one household key from serving two purposes, the same "one label per
  purpose" separation the gateway's own token keys use (below). A document's decrypted plaintext is
  also verified against its committed SHA-256 before use (`DocumentBlobStore.verifiedDecryptedData`),
  so an unexpected substitute is rejected even if correctly encrypted.
  A failed PDF display can preserve unreadable ciphertext for a later check.
  Keychain errors leave the file in place. A separate, explicit
  [offline check and recovery](offline-files.md) can verify these copies,
  accept an exact PDF through Files or ask a previously linked private
  CloudKit account for one original. A missing file alone never triggers
  that request. Existing upload and online analysis choices are unchanged.
  Homer uses iOS data protection and asks the system to exclude the
  household database, capture, document and incoming share directories
  from backup. [Apple describes this as a request](https://developer.apple.com/documentation/foundation/optimizing-your-app-s-data-for-icloud-backup).
  A successful write cannot prove what a backup or restore contains.
  A local-only household may have the only copy. Keep originals.

- **Gateway authorization** (ADR-0008): on first run, the app generates an App Attest key
  (`DCAppAttestService`), fetches a challenge (`POST /v1/auth/challenge`), attests the key over
  `SHA256(challenge)`, and registers it (`POST /v1/auth/attest`). The gateway checks the attestation
  the way Apple documents - the x5c certificate chain to the pinned Apple App Attestation Root CA
  (every certificate within its validity dates), the nonce extension, `SHA256(0x04 || X || Y of the
  credential cert public key) == keyId` (the X9.62 uncompressed point, not the SPKI DER encoding -
  `DCAppAttestService`'s own derivation), `rpIdHash == SHA256(appId)`, a zero counter, the environment
  (`aaguid`), and `credentialId == keyId` - and returns two credentials, neither stored: a 30-minute
  access token (`Authorization: Bearer` on every task/lookup route, naming the install by a hash of
  the key id, which also keys the rate limiter) and a refresh credential (the attested public key,
  key id, last-seen counter, and which environment - production or development - it was attested in),
  kept in the Keychain. `POST /v1/auth/refresh` trades the refresh credential plus a fresh App Attest
  *assertion* for a new pair; the gateway requires the assertion's counter to be strictly higher than
  the one it carried, and rejects a development-environment credential outright once
  `GATEWAY_APP_ATTEST_ALLOW_DEVELOPMENT` is off, so a credential attested during a one-off device test
  can't keep refreshing forever after that flag is removed. A rejected challenge, attestation,
  assertion or refresh credential comes back with a machine-readable `code` (`challenge_invalid`,
  `challenge_replayed`, `credential_invalid`, `assertion_invalid`, `attestation_invalid`) so the app
  can tell "fetch a new challenge and retry" apart from "this key is no longer good, attest again."
  Challenges, access tokens and refresh credentials are
  compact, versioned, MACed strings - keys HKDF-derived from `GATEWAY_TOKEN_SECRET` (a comma-separated
  list for rotation; the first entry signs, every entry verifies), one label per purpose, so a
  challenge key can never also verify an access token. A challenge is good for 5 minutes and works
  once (a bounded, per-instance, expiry-bounded set of used nonces); `GATEWAY_TOKEN_SECRET` is
  required when `NODE_ENV=production` and the auth routes 503 without it otherwise.
  `GATEWAY_APP_ATTEST_ALLOW_DEVELOPMENT` lets a Debug build's development-environment key attest
  against a non-production gateway; Release and TestFlight builds always use the production
  environment (`com.apple.developer.devicecheck.appattest-environment`, set per build configuration).
  Paid tasks later also carry a StoreKit 2 signed transaction, verified against Apple's certificate
  chain (Phase 3). The Debug simulator can use a development
  token (`GATEWAY_DEV_TOKEN`) with a local gateway. The token is optional.
  Without usable credentials the client fails before starting a task.
  The [configuration check](decisions/0019-example-settings.md) reserves the
  `replace-with-` prefix on the app and server. A copied example leaves
  the ordinary Debug app without a service client. It cannot grant a
  new PDF permission or consume a retry. Old permissions stay visible
  for revocation. Release uses its own service address.
  The server stops at startup if it
  sees a setup example in the required model key, a development token
  or a gateway secret. The server accepts a comma-separated list of
  development tokens for rotation. Each entry needs at least 32
  characters. The app supplies one. Release builds have an empty
  development token setting, checked by CI. The dev server binds
  `127.0.0.1` unless `HOST` is set.
  With `NODE_ENV=production`, the gateway refuses to start at all if `GATEWAY_DEV_TOKEN` is set,
  unless `GATEWAY_ALLOW_DEV_TOKEN_IN_PRODUCTION=1` is also set - a deliberate, temporary override
  for a one-off reason (for example a device test against the deployed gateway), never left on a
  long-running deploy. It also refuses to start if any `GATEWAY_TOKEN_SECRET` entry equals any
  `GATEWAY_DEV_TOKEN` entry, since the dev token can ship in a configured Debug build.
- **Abuse limits**: an in-memory token bucket plus a concurrency cap per bearer token (counters only,
  never content), a global and a per-task cap on document text length, and Ajv validation error
  details capped at 10 entries per response. `POST /v1/auth/*` has its own, smaller per-client-IP
  token bucket, keyed by `Fly-Client-IP` only when running behind Fly's edge and the value is a
  syntactically valid IP (an IPv6 address collapsed to its /64) - otherwise the socket address - and
  bounded to at most 50,000 distinct keys (oldest evicted first), so a flood of invalid or rotated
  addresses can't grow its memory without limit. Failed-auth attempts have no caller identity to key a
  per-token bucket by, so they go through a separate global sampler instead: at most one logged per
  second, plus a count of how many were suppressed since the last one (the per-IP limiter's own
  rejections are sampled the same way). A daily spend cap
  (`GATEWAY_DAILY_SPEND_CAP_USD`, default 25) is a per-gateway-*instance* running total of recorded
  attempt cost - partial attempts included (a repair call that times out or hits a retryable
  provider error after a billed first call still counts) - reset at the next UTC midnight; once an
  instance's own total reaches the cap, its task routes return 503 instead of starting another
  model call. This bounds one runaway instance, not company-wide spend, which still comes from the
  metadata logs below.
- **Gateway statelessness**: no database, no disk writes of request content, request bodies never
  logged. Logs hold task, model, tokens, cost, latency, outcome (including auth failures, oversized
  bodies, rate limits and the daily spend cap) and a request id - never request content. The
  Adaption client has one fixed address in the code, refuses redirects, reads nothing from the
  environment and never puts a key, a prompt or the provider's own message in an error. The optional
  Anthropic client pins every option an environment variable could otherwise widen (logging off, a
  pinned base URL, `authToken` forced to `null`); `ANTHROPIC_CUSTOM_HEADERS` has no such option (the
  SDK reads it unconditionally into every request's headers), so the gateway refuses to start when
  it's set instead. An app-level error handler logs metadata only on anything unexpected.
- **Secrets**: provider keys and the FMCSA web key (`FMCSA_WEB_KEY`) only in Fly secrets and local
  `.env` (gitignored), never in the app binary.
- **Who processes documents**: Adaption (adaptionlabs.ai, servers in the United States), which hosts
  the open models Homer uses: DeepSeek V4.1 Flash, Gemma 4 31B, GLM 5.2, Qwen 4 35B and
  Qwen 3.5 397B. [This table](ai-layer.md#which-model-does-what) says which task goes to which. Homer sends the text or pictures one task needs, for that one answer, with
  `store: false`. Adaption's docs say responses aren't stored unless a caller asks. The adapter may
  receive classes A, H and S and never E, the same as before the change of provider
  ([decision 0028](decisions/0028-open-models-on-adaption.md)). **Not settled yet**: a written
  promise not to train on what we send, whether any other company sees it, and commercial use on
  the current plan. Use synthetic paperwork until those are answered.
- **A mover's paperwork is treated as an attacker.** `mover_check` reads it as untrusted data, and
  an instruction found in it is reported as a finding. Every flag whose quote isn't on the page is
  dropped by code. The model can only ask for a step. Rules in the gateway decide each one, so a
  model that is fooled still can't pay, send or share. Lines with a phone number, link or street are
  removed before the model reads them, unless they are about paying, codes, identity, registration
  or software: a flag has to be able to quote those
  (`schemas/vectors/mover-paperwork.json`).
- **Model provider rules**: see `ai-layer.md`: privacy-class gating, minimization, providers with
  no-training and zero or limited retention terms, documents treated as untrusted input. Class E access
  codes get a deterministic, best-effort redaction pass in `packages/ai` before any model call, as
  defense in depth behind the on-device redaction the app is responsible for.
- **Manual photo counts** ([decision 0022](decisions/0022-photo-tally.md)).
  One library picture is a temporary reference. The resident chooses
  each piece. No recognition, photo attachment or saved coordinates.
  Photos can download the original. Approval in Quick picks writes
  ordinary inventory and carton records.
- **Printed inventories** ([decision 0021](decisions/0021-printed-inventory.md)).
  Apple Vision reads one previewed page on the device. Photos can
  download an asset from iCloud. Discard the temporary image and
  readings when leaving the flow. Only the explicitly checked
  lines go to the editor, then ordinary inventory approval and sync
  apply. Names and instructions can slip past the text filter. Keep
  personal details out of the picture.
- **RoomPlan** ([decision 0020](decisions/0020-room-scan.md), class H).
  After a person chooses pieces, Homer can save a structured
  `RoomPlanSummary` capture and local suggestions. Object types,
  dimensions and confidence accompany any explicitly chosen room
  layout. Older captures may contain the full layout. Only a later
  opt-in sends the chosen capture to the gateway as part of
  `inventory_from_capture` or `walkthrough_step`. The summary omits
  mesh, imagery, device identifiers and the transforms RoomPlan
  produces. `RoomPlanSummary`'s schema has no free-text field at all, so - unlike a document or a
  photo - there is no class-E leakage vector through it for the usual redaction pass to need to
  catch. Security review fix round 1, L5: the gateway receives each surface's size; the model
  provider receives the floor size, a count of each surface kind, and each measured object's
  category, size and confidence - the prompt never forwards a per-surface size, only the per-kind
  counts (`packages/ai/src/format-room-plan.ts`'s `formatRoomPlanSummary`, shared by both tasks
  since Core 1 W1).
- **walkthrough_step** (docs/briefs/core-1-guided-walkthrough.md, ADR-0009, class S): each step
  sends the newest 1-4 keyframes (same per-frame byte cap, metadata-stripping and 1568px cap as
  `inventory_from_capture`'s photos - `packages/ai/src/walkthrough-frame-attachment.ts`;
  downsampling and baking EXIF orientation into the pixels happen on device, in W2's capture
  pipeline, not at the gateway, which only enforces the cap and strips metadata) plus the session
  context. On iPhone the room label is `Room`. Earlier names, categories
  and counts require an explicit choice. Reading a measurement is a
  separate choice. Each step can include the room kind and recent
  guidance, newly proposed items, answers and notes. Every free-text
  field of that inbound session context (room label, known-item labels, guidance targets,
  answers, notes) now runs through the same class-E redaction pass as the model's output, before
  it ever reaches the prompt - without this, a user who typed an access code into an item's label
  or a free-text answer could have exposed it on every later step.
  Keeping a sample for household use is a separate decision from
  sending a still for recognition. The model’s free-text output (labels, guidance
  targets and reasons, questions, notes, the room summary) goes through the same class-E redaction
  pass as `inventory_from_capture`'s output (`redactWalkthroughActions`), run after the hard-check
  filter removes any structurally invalid action and before the response leaves the gateway. Fix
  round 1 (security review M2): the model is instructed never to ask for, or steer the camera
  toward, an access code, PIN, password, Wi-Fi key, safe, key, mail, a document, an ID or a
  screen, and a hard safety check drops any `ask_user` or `guide` action whose text does - a
  frame's own text, or a note carried forward from an earlier step, could otherwise talk the model
  into it. The [live walkthrough](live-walkthrough.md) also binds the
  opening choices to each request, checks identifier and answer text,
  limits recent context and pauses on a first complete status without
  open prompts. Pausing stops new requests. An already submitted request
  can finish. Camera metadata is stripped. Visible private details in
  image pixels remain a risk even when the text checks pass. Keep those
  details outside the frame.
- **[Guided room review](guided-room.md)** (ADR-0009, class H). Video
  stays in the live feed. The camera holds a bounded sequence of stills
  in memory. `Finish room` transfers only stills referenced by pending
  suggestions to an in-memory review. Editing, skipping and combining
  never create a capture. A confirmation can retain the whole frame,
  including its background, even if another object in it was skipped.
  A resident can choose to add an individual line without its photo.
  The first item confirmed from a response can save a `task.run_recorded`
  event for that move. It holds service identifiers, timing, outcome,
  token counts and processing cost. It never contains the answers or the
  image bytes. No item saved means no household usage event. See the
  [confirmation boundary](live-walkthrough.md#when-a-service-report-is-saved).
  `GuidedWrite` prepares encrypted bytes off the UI actor. It commits
  selected item records, observations, captures, upload requests and
  a local confirmed-only review together. A durable reservation allows
  recovery of matching abandoned files after interruption. Multiple
  decisions using the same sample reuse one stored photo. Household
  sync still applies. Closing discards unconfirmed suggestions and
  their unretained samples. It cannot recall earlier online requests.
- **[Pack a box](pack-one-box.md)** (`box_contents_step`, class S).
  A camera pass sends prepared stills, box number, room kind and
  selected context from the current checks. A separate opt-in includes
  a preview of shareable planned names, counts, fragile marks and
  ranges under temporary references. Only the latter can link to
  planned records. Private labels and separate records photos stay out
  of recognition. A confirmation can retain selected lines, service
  metadata from contributing responses and one encrypted picture
  with the box (class H). A separate picture never becomes a
  recognition source. Household sync can include the saved records.
  Automatic checks cannot remove private details visible in images.
- **FMCSA lookup** (`POST /v1/lookups/fmcsa`, docs/briefs/phase-1d-fmcsa-lookup.md): a deterministic
  integration, not a model - no task, no router, no provider adapter. The only thing that leaves the
  gateway for the registry query is one public USDOT or MC number from a quote or an explicitly
  requested [shortlist check](shortlist.md), sent to FMCSA to retrieve the mover's registration: to
  its QCMobile API when `FMCSA_WEB_KEY` is set, and otherwise to its open data on
  data.transportation.gov, which needs no key. Homer names the columns it wants there. Officers'
  names and email addresses aren't among them. `FMCSA_WEB_KEY` is never
  logged and never appears in an error response. The result (legal name, authority status, out-of-service and household-goods
  flags) is public registration data, cached in memory for up to 24 hours (a "not found" result for 10
  minutes) - not user data, and not subject to the household record's own deletion rules. A per-instance
  budget caps upstream GETs to FMCSA at 30 per minute (60 for the open data), after which the route 503s rather than add to
  whatever is straining FMCSA or this instance. Fix round 1: an upstream value this client can't map to
  a known shape resolves to "unknown"/null rather than a guessed answer, logged as a metadata-only
  `fmcsaUnrecognizedShapeFields` flag (which field, never the value) so an upstream shape change is
  visible in production; the cached `checkedAt` is rounded down to the hour.
- **Mover check** (`POST /v1/errands/mover-check`, [how it works](mover-check.md)): the paper goes to
  a model provider like every other document. Its text goes nowhere else. Swytchcode, which decides
  each step, receives and keeps the step's own fields: a random check id, the USDOT number, the
  office phone on the federal record or the number a step was addressed to, amounts, the public
  record, and the words of a question. Phone numbers, street addresses, email addresses, codes and
  words like "password" are taken out of a question before that, by the patterns of the rule that
  forbids them. A name in a question isn't recognized, so the prompt has to keep it out. The file in
  which Swytchcode's program writes down its requests is deleted after every call on the server.
  An alert email says which kind of step a rule stopped, and nothing from the paper. Swytchcode's
  two keys (`SWYTCHCODE_TOKEN`, `ALERT_SWYTCHCODE_TOKEN`) are Fly secrets like the others, and its
  program is started with its own key and no other.
- **Website practice** (`POST /v1/try`): no sign-in, so it only knows the made-up mover. What a visitor
  types goes to the model provider after access codes are taken out. Nothing of it is kept or logged.
- **Evidence checks** are described in [ADR 0011](decisions/0011-handoff-record.md).
  Compare saved capture and document bytes on request. Linked records follow a sequence
  per writing device and move. A reference covers the entries currently present,
  including unlinked legacy records. Server time and device time remain separate.
  A match cannot authenticate a person, establish a handoff or guarantee completeness.
- **Box labels and custody scans** (docs/briefs/phase-2d-diy-and-container-moves.md part 2d-2,
  class S/H): a printed label's QR code encodes only the box's own opaque id (`"homer:box:<id>"`) -
  never its contents summary, the household, or an address, since "anyone can read a label"
  (`BoxQRCode`/`BoxLabelContent`, HomerDomain). Scanning a label (`BoxScannerView`, a thin VisionKit
  `DataScannerViewController` wrapper) reuses the existing camera permission
  (`NSCameraUsageDescription`) - no new entitlement. `box.custody_recorded` has no field for GPS or
  live location at all, so there is nothing for the device to leak even by mistake (class E, CLAUDE.md
  invariant 8). The record describes the handoff step. The printed iPhone
  label uses a room type and short stable code anyone can see. A readable QR identifies
  a carton to a device that already knows it. It carries no authority.
- **[Helper handouts](helper-handout.md)** use a private household selection and a separate
  public copy. Only that copy reaches print or text sharing. Default choices omit all entered
  names and notes. Separate choices can add checked names, short notes for loose pieces
  and a supported destination street on iPhone. The address excludes the second line
  and coordinates. Recheck the move, active owner and selection before presenting
  a one-use system sheet. The app creates no shared temporary file. The guide
  can add room and loose item names. Its separate detailed labels can include
  contents. Pattern checks cannot find every private detail. Recipients, the OS,
  pasteboards and browser print headers can retain or reveal information. Keep
  the household view private, read the final copy and disable headers and footers.
- **Sharing links** (later): content encrypted on device; the gateway holds only ciphertext with a short
  TTL; the key travels in the URL fragment, so we can't read what is shared.
- **`packing_guidance`** (docs/briefs/core-2-3-packing.md Core 3, class S): the gateway receives one
  item's (or small identical group's) own already-recorded facts - label, category, quantity,
  fragile, disassembly notes, its measured dimension/volume/weight ranges, the room kind, who packs
  it, the move's date window, and (this phase) never a photo, even though the schema and the
  resize/orientation-bake/compress pipeline (`PackingGuidanceImagePrep`) support one - no photo is
  wired into the UI yet. No access code, address or any other class E/S data beyond those item
  facts reaches the model. The model's own text output (every card's free-text field) goes through
  the same `redactClassE` pass every other path into or out of a prompt gets, as defense in depth
  against an item's own label or notes having had something sensitive typed into them. The result
  is never committed to the household log (`domain-model.md`'s "Advice is not a fact") - cached in
  memory only, keyed by a fingerprint of the item facts the prompt used, regenerated once they
  change.
- **"Questions to send this mover"** (docs/briefs/phase-2c-questions-to-send.md, class S): the drafted
  email (`message.drafted`) is a deterministic template built entirely on device from already-committed
  facts - no model call, so nothing about it goes through the gateway. It syncs like any other household
  fact, in the document's own encrypted event stream. **Homer never sends mail itself**: "Send from Mail"
  only ever hands the drafted subject and body to `MFMailComposeViewController` (or a share sheet when
  no mail account is configured). It records `message.sent` only when the Mail composer reports the
  message as sent, or when the user taps "I sent it" after using the share sheet, which can't tell
  whether anything reached the mover. The send itself always happens in the user's own mail app, never
  on our server or in this app's own network layer. Homer never stores free text the user typed into
  the preview: when they edit it, `message.drafted` keeps the template for the selected questions with
  `userEdited: true`, and their own words exist only in their mail app. Class E redaction is
  pattern-based and best-effort, so it runs as a second line of defense on the stored subject and
  body. If the current text contains a recognized code, the preview remains available for
  correction and Homer stops before offering Mail or the system share sheet.
- **Payments**. Residents can record money paid to others. Homer does not take or transfer payments.

## Pause Homer requests on this device

[Decision 0023](decisions/0023-provider-consent.md) names the provider
in the client at the point of sharing. That is now Adaption
([decision 0028](decisions/0028-open-models-on-adaption.md)). It and requires the current
notice on continuing PDF permissions. An earlier permission without
that notice stays inactive after the upgrade. Check actual deployed
services and the provider agreement before distribution.

**Privacy and online tools** is available while looking for a household, before
creating a move, under the sync status and in Your moves. It is also reachable
from covered features while paused. Manual work is always available.
See [ADR-0012](decisions/0012-cloudkit-and-service-controls.md).

GRDB migration 24 places a device-local revision beside the pause. Each explicit
quote permission also has an independent grant ID. Pausing changes the revision
and clears all grants in one transaction. A stale screen cannot resume a later
pause. No setting is an event. Relaunching neither grants nor resumes anything.
A device may have different preferences than another device using the same account.
Approving one booking selection does not enable future quote processing.

`HouseholdStore.authorizeOnline` captures the revision, owner, move and task
scope before async work. It rechecks the live source, including a document’s
digest and applicable grant, on every handoff. A direct registration check is
limited to the chosen identifier. A quote can check only its own verified
identifier for a current interstate route. A different task cannot use either
permit. Sensor sessions keep their original authority across frames. A new grant
cannot revive the old one, including during a token refresh.

The app shares credential management across requests. A revoked operation can
end a shared authentication attempt. An unrelated caller may need to try again.
Local cancellation does not put that caller into authentication backoff.
Both service and authentication use a private
[ephemeral session](https://developer.apple.com/documentation/foundation/urlsessionconfiguration/ephemeral)
with cookies, cache and credential storage disabled. The per-task delegate
[refuses redirects](https://developer.apple.com/documentation/foundation/urlsessiontaskdelegate/urlsession(_:task:willperformhttpredirection:newrequest:completionhandler:)).
Only a local test module can build an unscoped transport.

A committed preference change blocks future checks and stops the next automatic
handoff, including a retry. A task between its last check and network submission,
or already handed to the system, can still send. A late reply must pass the
same permission check before use. Stopping does not erase previously committed
work, tokens, files or export copies. Review disclosure, provider terms and
signed behavior separately. No physical device or third-party account is
needed by `OnlineToolsTests` or the URL protocol tests in `OnlinePermissionTests`.

## Document review on this branch

Import and local reading require no provider call. Quote analysis is a separate per-document
preference on this device. It starts off. Turning it on can send the first pages for classification
and the extracted text for a quote. The service can see names and prices. The device removes
recognizable contact and address lines and access-code patterns before sending. The gateway repeats the
filters. These heuristics can miss personal details or remove useful context. Keep sensitive
documents local. Turning off processing blocks future work and suppresses late results. It cannot
recall an earlier request.

The booking reader has a one-time, initially empty line selection. It shows the text a person can
send. It omits common address, access, order and contact patterns, and rejects hidden controls.
The booking request contains just the selected lines grouped by original page number and the page
count. There are no raw files or household IDs in this payload. The gateway repeats the check and
rejects a request with no readable lines. The response, excerpts and selections live only in memory.
An ordinary `task.run_recorded` event holds usage metadata. Reviewed terms can include a source page,
line, model and run ID. This request never grants background processing permission.

Calendar files, QR labels and dispute PDFs are explicit exports. A saved browser guide
can be [protected by a file password](decisions/0013-protected-seattle-copies.md).
Plain JSON is a separate explicit choice. A password protects that file alone. Keep
downloads, printouts, evidence and the unlocked screen private. Anyone with access
to a file can copy it. Deleting a move cannot recall copies shared outside Homer.

The [portable guide](../../kit/README.md) accepts the original `homer.seattle/1` book.
Version 2 adds worksheets, version 3 adds planning and counts, version 4 adds
method choices and version 5 adds delivery reports with optional earlier sections.
Versions 6 through 10 extend this with crew logs, utility dates, rental visits,
separate arrivals and mail reviews.
An empty sheet is an empty array. Unstated prices, quantities and dates stay null.
Zero remains a reported value where allowed. A file cannot make a call, supply an
action URL, authorize a model, insert a tombstone or choose the destination household.

Both readers bound the move to 3 MiB and its protected wrapper to 4 MiB + 1,024
bytes. They reject duplicate names including escaped equivalents, limit container
depth, check exact keys and validate references by record class. They reject
unsupported versions, unknown choices, inconsistent units or ranges and common access
secrets. A valid password and structurally valid file still provide no evidence of
authorship or accuracy. Review the preview, dates and source documents independently.
The browser keeps only the comparison result from a pair of telephone inputs. Reopened
checks need a new independent review even when the date is recent.

iOS reads a local file once, closes its scoped handle, previews the decoded values and checks the
active household again at commit. Fictional demos are excluded. `SeattleImport` derives fresh IDs
from a new command, remaps references and records the source version. Replaying one command is
idempotent. Intentionally opening another copy creates another move. The file supplies reported
times only. The household clock assigns event order. Earlier reservations and date corrections are
history. A home placement after a receipt correction stays out of the active room until receipt.
Homer fills absent size axes for loose inventory with a labeled low-confidence heuristic. A
snapshot cannot reconstruct an inventory at a past bid, so historical estimates are unavailable.

A [protected list from a phone](decisions/0018-taking-a-list.md) is a separate
inventory transfer. Its authenticated label, 176 KiB file cap and 128 KiB inner
table distinguish it from a whole move. The private choice screen can show more
than the output. Only the selected room and item labels, quantities, types,
dispositions and fragile flags travel. Original carton numbers can appear in
the labels. Check for hidden details even after filtering. Opening or unlocking
keeps the current move. Approval adds reviewed rows with new identities and the
same storage and sync implications as entering a room list by hand. Files,
screenshots and unlocked tabs are outside the original move’s deletion scope.

[The shared vector](../../schemas/vectors/seattle-portable.json) exercises the guide's actual form
handlers through a native store import. Only synthetic timestamps and identifiers are normalized.
Keep it synchronized with `kit/test/portable.mjs` and `SeattleGuideTests.swift`.

## Threat model: gateway authorization

ADR-0008's own "Consequences" section says the counter-enforcement gap below "is named in the
threat model" - this is that threat model (SECURITY_BAR item 3), carried over from PR #23's
description since this is the first place it's needed outside a PR body. Each gap names the
threat, the mitigation already in place, and the residual risk accepted for now.

- **Used-challenge set is per-instance and lost on restart.** A replayed challenge from before a
  restart would be accepted once more. Mitigation: a challenge is good for only 5 minutes, so the
  window is bounded to a restart happening inside that window, and a fresh challenge is needed for
  the next attest/refresh regardless. Acceptable because `homer-gateway` runs one machine
  (`fly.toml`) and restarts are infrequent.
- **A refresh credential's counter is enforced only against the credential presented, not a
  global record.** Replaying an *old* refresh credential (with its own, lower counter) still
  requires a fresh App Attest assertion signed by that same device's Secure Enclave key - an
  attacker without the device's key material gets nothing from having an old credential's bytes.
  The gap: if a device is compromised enough to sign arbitrary assertions, an old credential could
  be "revived" with a counter reset to whatever the attacker chooses, since the gateway never
  remembers the real highest-ever-seen counter once rotated past. Residual risk accepted for now
  (no key database - ADR-0008's own "Alternatives considered"); a compromised Secure Enclave key
  is already a total loss for this scheme regardless of counter tracking.
- **A stolen access token works for up to 30 minutes** with no server-side revocation (stateless
  by design - ADR-0007). Bounded by the 30-minute lifetime; shortening it trades off more
  refresh/assertion calls (each a real ECDSA operation on the device). `GATEWAY_TOKEN_SECRET`
  rotation invalidates every outstanding token immediately (MAC no longer verifies).
- **`keyId` in `AuthAttestRequest`/`AuthRefreshRequest` is attacker-supplied and not re-derivable
  independently by the gateway before parsing the attestation.** It's used only as the value to
  *compare against* `SHA256(0x04 || X || Y of credential cert public key)` and `credentialId` -
  both read from the signed attestation object itself - so a mismatched `keyId` simply fails that
  comparison; nothing is looked up or trusted from it before that check runs.

Gaps named by the fix round 1 and fix round 2 security reviews, added here per SECURITY_BAR item 3:

1. **Dev token coexisting with App Attest in production.** Threat: a static bearer token left set
   after a deploy would bypass attestation entirely and indefinitely. Mitigation: `loadEnv` refuses
   to start at all when `NODE_ENV=production` and `GATEWAY_DEV_TOKEN` is set, unless
   `GATEWAY_ALLOW_DEV_TOKEN_IN_PRODUCTION=1` is also set, and logs one metadata-only startup line
   when that override is active. Residual risk: only if someone deliberately sets the override and
   leaves it set on a long-running deploy - a visible, intentional misconfiguration (both in the
   startup log and in this document), never a silent one, and acceptable because it requires
   deliberate action against the documented warning.
2. **Unbounded per-IP limiter keyed by `Fly-Client-IP`.** Threat: a flood of rotated or arbitrary
   IP values grew the limiter's own map without bound, and an attacker could rotate within one
   IPv6 /64 for free. Mitigation: the header is trusted only when this instance is actually running
   behind Fly's edge (`FLY_APP_NAME` set) and the value passes `net.isIP()`; a valid IPv6 literal is
   collapsed to its /64 (an IPv4-mapped one keys on the embedded IPv4 address instead, so it can't
   share one bucket with every other IPv4 client); the limiter's own map is capped at 50,000
   entries with oldest-first eviction. Residual risk: a single IPv6 /48 (free from tunnel brokers)
   gives 65,536 distinct /64s, enough to cycle the whole 50,000-entry map in about 50,000 cheap
   challenge requests and force eviction of legitimate entries. Accepted because eviction only
   fails open: an evicted legitimate caller just gets a fresh bucket, indistinguishable from its
   first-ever request, so this bounds memory without letting an attacker lock anyone out.
3. **Development attestations accepted on the deployed gateway during device testing, with
   credentials outliving the flag.** Threat: a one-off device test with
   `GATEWAY_APP_ATTEST_ALLOW_DEVELOPMENT=1` temporarily set on the deployed gateway would leave a
   development-environment refresh credential that could keep refreshing forever afterward (a
   refresh credential has no expiry of its own). Mitigation: the credential carries which
   environment it was attested in, and a refresh of a "development" credential is rejected outright
   once the flag is off. Residual risk: none beyond the device-test window itself, which is bounded
   by whoever runs the test and remembers to unset the flag afterward - plus up to 30 minutes of
   already-issued access tokens, which carry no environment field of their own and so keep working
   for the rest of their normal 30-minute lifetime even after the flag is turned off.
4. **Used-challenge eviction at 100,000 entries.** Purging starts from the front of the map and
   stops at the first unexpired entry, rather than scanning every entry on every call - a
   performance optimization, not a change to the 100,000 hard cap or its oldest-evicted-first
   behavior. Gap: with the per-IP limiter's own 50,000-entry bound, an attacker who fills the
   used-challenge set toward 100,000 could still force eviction of the oldest still-unexpired entry,
   re-opening single replay of that one specific challenge (which itself requires a captured
   attestation or assertion computed over that exact challenge). Separately, the front-purge
   optimization can leave an already-expired entry un-purged if a later-expiring challenge happened
   to be *consumed* (and so inserted) before it - a memory-bloat cost only, never a
   replay-protection weakness. Accepted as a per-instance, bounded, documented gap - this document
   already names "per instance and lost on restart" as acceptable given the 5-minute challenge
   lifetime.
5. **One genuine device can mint unlimited installs.** Each new App Attest key gives a new
   `installId`, so a device that keeps generating fresh keys gets a fresh 60-request bucket on the
   task routes every time. The task-route limiter is itself bounded (100,000 entries,
   oldest-evicted-first) so this can't grow its memory without bound either, but only the per-IP
   auth limiter and the global daily spend cap bound the *request volume* this lets through.
   Because the spend cap is the backstop, one attacker can also exhaust it and deny service to
   every user until UTC midnight. Residual risk, accepted until the Phase 3 StoreKit checks or
   Apple's own fraud-risk metric (which this device's rising attested-key count already feeds into)
   arrive.
6. **Apple's newer validation-category and bundle-version extension checks
   (`apple_validation_category_01` / `apple_bundle_version_01`) aren't done.** The gateway makes
   room for these extensions in authData (walks past them with the bounded CBOR decoder) without
   reading or enforcing their values. Deferred follow-up - production can't yet reject a
   development-signed or otherwise-invalid binary beyond what the `aaguid` check already gives.
7. **No caller for `resetCredentials()`.** The capability exists
   (`GatewayCredentialStoring.delete()`, `GatewayAuthenticator.resetCredentials()`,
   `GatewayClientProtocol.resetCredentials()`, each tested), but nothing in the app calls it yet -
   there is no "delete all data" flow to wire it to. Until one exists, a device that's had its local
   state reset still has an old credential the gateway would still accept (the gateway itself
   stores nothing, so this is purely about the device's own Keychain hygiene, not a server-side
   gap).

## Threat model: mover checks

- **Hostile paperwork steers the model.** It can ask for anything, and the rules decide. For each
  rule a test shows its attack getting through with that rule alone switched off. Residual risk: a
  step the rules allow can still be a silly one, like a question that makes no sense.
- **A fooled or replaced model.** It never names what the rules compare. The office number, the
  standing and the code come from the lookup, the price from plain code, the approval from the app.
- **Somebody with the app's token.** The route has the same rate limit, body limit and spend cap as
  the other document tasks. A real mover can only be looked up and drafted to.
- **A stranger on the public page.** Only the named websites, one check at a time for each address,
  1,000 checks a day, and a model budget of its own. Residual risk: with many addresses somebody can
  use up a day's practice, or the owner's dozen alert emails for that day. The app's checks go on.
- **Weaker rules in Swytchcode's workspace.** Whoever is signed in to that account can change them. The
  server compares them with its own every ten minutes and stops when they differ. Residual risk: up
  to ten minutes, and an hour if Swytchcode doesn't answer the comparison but still answers calls.
  The provider's own two locks hold meanwhile.
- **A leaked key.** With `SWYTCHCODE_TOKEN` somebody can read that workspace's rules and use up its
  calls. They can't change the rules, and reach no step, because those are inside the gateway. The mail key can send email from the connected account, so it is the more
  sensitive one. Neither is in git, in a log, in an error or in a reply.

## Deletion

- [Erasing one move](move-removal.md) requires review and confirmation. It removes the selected
  move’s local records and keeps separate copies, other moves and the household. The database
  retains a content-free `move.erased` marker and subject markers to reject stale edits. Encrypted
  file cleanup retries locally. iCloud and other devices update when sync succeeds.
- Deleting a capture removes its events, including observation links, its projection and
  its encrypted file. Content-free tombstones identify the deleted record.
- Deleting a document removes its events, projection, proposals and blob (local file and CloudKit
  record) the same way, on every device, leaving only the content-free `subject.deleted` tombstone -
  classification, extraction and review decisions all carry verbatim document content, so they go
  the same way the blob does (fix round 1, M2, security review; reverted from an earlier, narrower
  version of this paragraph that kept the event history - see `domain-model.md`'s own "Privacy
  deletion" section).
- Whole-household deletion would require removing its CloudKit zone. A move erasure never deletes a zone.
- Deleting a box (docs/briefs/phase-2d-diy-and-container-moves.md part 2d-2) removes its events,
  projection and local Proposals the same way, on every device, leaving only the content-free
  `subject.deleted` tombstone - like a document, a box has no blob of its own (a contents photo is
  a separate capture subject, deleted independently through its own `capture.deleted`/
  `subject.deleted` pair).
- Inventory removal clears the line, its revisions and the affected local suggestion
  reviews. It also clears affected labels, inventory comparisons, condition reports,
  claim updates and private home details. The review shows the consequences and
  asks which photos or room scans should also go. Other confirmed items, original
  documents, independently written notes, correspondence and earlier exports are
  separate. Homer cannot remove a copy someone already shared, printed or sent.
  The [domain model](domain-model.md#privacy-deletion) describes replay and retry.
- A gateway is not a household backup. Apple's retention applies to iCloud. External services and recipients can have separate retention policies.

### Comparing condition photos

[Compare photos](photo-inspection.md) uses the selected pickup and delivery
images on this device. Derived grayscale samples and suggested areas stay
in memory and clear with the view. The comparison never submits to the
gateway. A new photo enters the household through the resident’s separate
save action. A claim export uses only the selected stored copies.

Condition reports, reviewed walkthroughs and packing photos use a
[local recovery journal](photo-inspection.md#saving-while-another-phone-checks-the-truck).
Only the ID and encrypted file digest enter the reservation. Every
prepared file must be readable with the current key before the writer
can commit the new record. Recovery stays local. Keep keychain access,
disk protection, restoration and account changes in the device review.

### Choosing survey photos

Room recognition starts with an empty selection for each request. Only the chosen
survey photos for this room and move can go to the online service. Ten is the limit
per request. Previously used images and retained sources of removed items are
identified separately. Measurements require a separate choice. The device strips
image metadata. The pixels themselves can still depict people or personal papers.
A fresh scan of a retained image can suggest the same object again.

Check the source files and removal history when preparing the request, just before
dispatch and when accepting a response. Losing a selected photo requires a fresh
selection. New files are never silently added to fill a batch. A request already
sent cannot be recalled. Confirmations update the local review and the resulting
inventory events in one transaction.

## When a security review is required

`security-reviewer` (Opus) reviews any change that touches encryption or keys (the household key, blob
encryption, the Keychain), App Attest or purchase verification, CloudKit sharing and permissions, class E
handling, telemetry, the relays, or what the gateway sends to model providers or other outbound
integrations (for example `FMCSA_WEB_KEY` and `POST /v1/lookups/fmcsa`). Everything else gets the
normal correctness review.

### Temporary Apple Maps checks

Typing in a form, entering a unit or starting a move never looks up an address. On a full
address form, **Check on Apple Maps** previews a numbered street, city, region and country.
**Search Apple Maps** submits it. The pins are for comparison only. Correct the original
fields and confirm the address separately. No suggestion, label, place ID, map image or pin
is copied into the move. Existing user records with coordinates are readable as before.
Editing a geocoded street or locality clears its old pin.

**Plan your trips** works with plain numbers before the resident has set up a move.
From a move it also offers **Check a car route**. By default the only search terms are two
US city and state pairs with the country. Including street lines is a separate explicit
choice. The search omits apartment, ZIP, contacts, household identifiers, saved coordinates
and current location. `PostalEntry` and `TripPlaces` check the allowed components and
common access-code, coordinate, contact and unit patterns. No filter can detect every
private detail in text. Check the preview or continue offline.

After **Look up both stops** Homer checks the country, city, state and any supplied house
number on each result. The resident chooses two distinct pins and confirms them. Only
**Get car routes** asks for directions. MapKit receives those two map items. No gateway,
analytics, lead or model service receives the addresses. A result stays in memory with the
corresponding Apple map. Closing the lookup, backgrounding or changing the reviewed places
cancels pending results. The practice app makes no requests. Apple's own service handles
its own data. See [the Apple developer agreement, attachment 6 sections 2.4 and 2.5](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/),
[geocoding](https://developer.apple.com/documentation/mapkit/mkgeocodingrequest)
and [directions](https://developer.apple.com/documentation/mapkit/mkdirections).

An optional switch tries the car estimate as the outward range. Homer rounds the smallest
and largest distances and ideal [travel times](https://developer.apple.com/documentation/mapkit/mkroute/expectedtraveltime)
out to whole miles and minutes. A single route can yield just one number. This range
describes the returned alternatives, without a traffic or truck allowance. Show route
notices, toll indicators and low confidence. Never set a price, billing band, date,
jurisdiction or inferred arrival from this result. It cannot be saved to the event log,
exported to a calendar, or added to a portable file.

### Independent company checks

The [UTC directory](https://www.utc.wa.gov/companies?exposed_select_industry=568&page=0)
and [FMCSA mover search](https://ai.fmcsa.dot.gov/hhg/search.asp) links send no names,
address or quote details in the URL. Open the company details and read the relevant industry
row. The optional WA shortcut accepts one complete line starting with industry 207, including
status, permit and permanence. It cannot tell where a copied row came from. The caller must
review the fields. A registry number can be copied. See
[FMCSA’s identity theft guidance](https://www.fmcsa.dot.gov/mission/help/broker-and-carrier-fraud-and-identity-theft).

The entered phone numbers and copied line live in form memory. The optional inquiry on
`mover.check_recorded` keeps a comparison outcome, the reported authority and the result of
contacting an independently listed office. For a separate carrier, the event can also keep
the boolean result of comparing its own written number with its listing. Discard the extra
transcription. A portable file never supplies evidence of that comparison. See
[registration review](registration-review.md). These stay attached to one offer and one party.
A mismatch, inactive authorization or denial surfaces before custody and in the payment log.
A user may always log something that already happened. The default field set, any unknown,
a match from a portable file or a check older than 30 days needs follow-up. Thirty days is a
product reminder. It conveys no regulatory deadline.

### What a mover check sends

One tap sends one text, after the person had it on screen. The app reads the paper on the
device. Lines with an address, a contact, a sign-in detail or an access code are dropped by the
same filters a booking uses, with one deliberate difference: a line that says how to pay, asks
for a code or an ID, or talks to software goes whole, with its phone number, handle or link. The
ordinary filter drops any line holding a phone number, and would drop the sentence the check
exists to catch. A line with a street, or with the household's own label on it, still stays.
Card numbers are masked in such a line, and Social Security numbers in every line.
`MoverCheckRequestTests` holds both halves, and `schemas/vectors/mover-paperwork.json` ties the
phone's filter to the gateway's.

The permission belongs to that exact text, number and practice choice, and needs no household.
Pausing refuses it before and during the request, and a reply that arrives after a pause is
dropped. A check of a saved quote also stops when the saved file was replaced or deleted. It
grants nothing further: the quote's own online permission stays as it was.

The paper and the receipt live in memory and go when the screen closes. No event holds a mover
check, so keeping one is the person's own share or save. The phone checks the answer again:
a mark whose words aren't on the cited page is not shown, a practice answer never stands in for
a real mover, and the only number offered is the one on the federal record. A made-up mover's
number can't be called.

### Offline launch and restoration

The Seattle app opens SQLite and both durable media directories before it accepts entries.
If any store is unavailable, it offers a retry and public resources without opening a temporary
household. The older flat SQLite layout is migrated only when the source set is unambiguous.
A manifest of suffixes permits an interrupted move to resume before opening SQLite. Conflicting
or missing members fail closed. A move on one device is still vulnerable to device loss, deletion
or storage failure. Keep original evidence independently, especially without an iCloud copy.

`HouseholdLaunch` reads the household and its local flag in one transaction. A returning
household can work before network activity finishes. New devices cannot create a replacement
while restoring a chosen remote zone. An explicit local start during discovery writes the
creation event and local-only flag atomically. A failed flag write rolls back the entire creation.
A local-only session uses a null transport for local deletion. Confirmation rechecks the
household ID and removes the flag in a separate transaction before creating live transport.
Foreground discovery remains read-only. A late response cannot replace a confirmed household.

See `SeattleStartupTests` for interrupted migration, write failure, offline saves, late discovery,
a simulated account change, and retry after local recovery. Signed-device checks still need
iCloud, protected data lock/unlock, low storage and actual process termination.

### Home records and phone reminders

The [household design](after-delivery.md) covers the lifetime of private item cards, paid work,
optional device-only reminders and selected PDF fields. Inventory labels can be sensitive. No
label, serial, price, agency link, service note or location belongs in a local notification.
Only the reviewed inventory copy can reach the PDF renderer. Printed and exported copies
have a lifetime independent of the underlying records.

### Incoming estimates and requests

[ADR 0010](decisions/0010-reviewed-incoming-items.md) defines the separate share queue,
activation rule, byte limits and failure cases. Treat all pending content as sensitive.
The source app or system provider owns the original. The extension reads a provider file
during the callback. It prepares filtered terms and payment topic keys in a hidden,
protected directory under the inbox marked for backup exclusion. It exposes that batch to Homer only after review.
Do not put payment matches, mail headers, account details, sender identity, body or a
message fingerprint into a household event. Explicit decisions can store a company,
reviewed prices and dates, a shipment size and a source line pointer. A correctable
human record cannot prove authorship. Unknown structures require manual review.

### Private entry and draft boundaries

A full address in a private home record is different from a city in an estimate request.
Homer checks city text when recording a short route, reading a portable file or preparing
a draft. Company and registration inputs reject recognizable phone numbers, street addresses,
links and email. Telephone comparison is transient. The same checks cover manually recorded
offers, named carriers, registries, booking vendors, shortlist profiles and cost titles.
A registered number with an explicit HG or THG prefix has a distinct format. Retaining a
number says nothing about whom it belongs to.

[Shared patterns](../../kit/src/codes.mjs) recognize common access labels in English and Spanish.
The device, guide and gateway test a compatibility-normalized copy with hidden formatting
removed. If a code matches, the model path receives a masked value or omits the row. The
original spelling survives a clean scan. A separate hard stop on edited copy, save, print
and share actions lets the resident correct the text without echoing the value in an error.
Keep private facts out of every free-form field. The patterns cannot recognize arbitrary
credentials, handwriting, photographs or details already copied by other software.

[Fixtures](../../schemas/vectors/public-fields.json) exercise misplaced contact details,
ordinary company names, cities and permits. `GatewayClientTests` reads the encoded request
stream using a local URL protocol. The model tests inspect the final prompts. Neither makes
a paid call. The filters do not give Homer control over screenshots, the system clipboard,
printed material, manually edited mail, browser menus or any copy outside the app.
