# 0010 • Review shared items before assigning a move

Proposed in the Seattle branch, December 26, 2026. Refines the share-sheet delivery in
phase 1b under [ADR 0007](0007-icloud-record-stateless-gateway.md).

## Context

A quote attached to an email, a new pickup date and a money demand have different consequences.
A person can have an old move, a new one, or no open household yet. The old share extension
copied just the first PDF and the app could automatically ingest it into the only visible move.
A digest by itself cannot identify which copy the resident meant. A single PDF can be shared
more than once. Mail headers and quoted threads often include more private information than the job.

## Decision

Use the system share extension as a protected, device-only queue. Require an explicit, separate
decision in Homer before anything from that queue can enter the household. Allow file selection
and direct text in the app as well. The PDF itself can be the durable original if the user keeps
it. On the message path, keep only the user-reviewed facts and source line pointers. The source
email or selection remains the resident’s responsibility.

The extension depends only on the pure Swift domain and two shared IO files, selected in
`ios/project.yml`. It does not construct a database, syncer, gateway or user identity. The app’s
reader and the extension run the same deterministic code. The in-app paste and message-file
paths keep the filtered proposals in memory. Companion and paper workflows remain independent.

## Flow and failure handling

1. Count *all* providers and choose one supported representation each. Prefer a PDF to email,
   then plain text. A text-only extension item can instead supply its attributed string. A caption
   on a provider is not a second attachment. The activation predicate only advertises common
   representations. The controller independently checks count, type and size. A source app can
   still decline to vend bytes.
2. Use a temporary file provided by the OS within its callback. Stream PDFs in 64 KiB blocks.
   Never copy a raw mail file, message or original name to the queue. A provider might also expose
   an NSString selection. Limit the batch to 10 items and 60 MiB in total, each PDF to 50 MiB,
   each email to 1 MiB and each decoded message to 40,000 UTF-8 bytes. Accept UTF-8 and marked
   UTF-16, as well as explicit native or external UTF-16 representations. A PDF header check
   catches mislabelled data, without claiming that the whole PDF is readable or authentic.
3. For mail, accept a single inline UTF-8 or US-ASCII plain body. Decode 7bit, 8bit,
   quoted-printable and base64 in a bounded MIME subset. Walk mixed, alternative and related
   multiparts to depth 4, 32 parts total. Skip HTML, attachments, remote content and mail
   inside mail. Decline flowed prose, unsupported encodings and multiple possible plain bodies.
   Use a current selection when a sender used another format. A PDF attached inside email must
   be selected separately. Parsing templates follow [message syntax](https://www.rfc-editor.org/rfc/rfc5322),
   [transfer encodings](https://www.rfc-editor.org/rfc/rfc2045), [multipart boundaries](https://www.rfc-editor.org/rfc/rfc2046)
   and [attachment disposition](https://www.rfc-editor.org/rfc/rfc2183).
4. Limit the active body to 500 lines and 100 recognized terms. Stop at common history or signature
   markers. Preserve decoded line numbers across omissions. Exclude unrecognized prose, identifiers
   outside the permitted shapes, links, unsafe controls and unconstrained notes. Keep only the
   recognized label when a value fails, so removing a private or malformed value cannot turn a
   conflict into a proposal. Check the current body for [competing prices](../check-an-agreement.md#when-one-price-contradicts-another)
   and [schedule changes](../date-change.md#a-correction-outside-the-labeled-line) before
   discarding unsupported clauses. Version 2 introduced the price check. Version 3 adds dates,
   including questions about a particular weekday. Store only the label of a withheld term.
   On read, clear prices from version 1 and dates from versions 1 and 2. A discarded line
   cannot be checked again. Match payment phrases locally. Keep
   their topic keys separately from answers. These are intentionally narrow heuristics. They
   can miss contacts, disguised secrets, older text and nonstandard phrasing. A labelled name
   can still refer to a person. The sender does not become a verified company.
5. Show each retained line and match to the sharer. Prepare files with randomized names under a
   hidden, protected directory inside the backup-excluded App Group inbox. Mark copies with
   complete file protection. Only **Keep** publishes the batch, using a rename. A failed input or
   cancellation abandons the whole selection. Sweep incomplete writes on a later scan after
   10 minutes. Expire filtered message copies after seven days on scan. PDFs wait for explicit
   review. Legacy flat PDFs remain visible.
6. Reject non-regular files, links to another file and changed copies. Verify the reviewed
   identity and content digest before saving or removing. The app owns all queue mutations
   after publication. The source app owns the original. Every failed
   import leaves the pending PDF for an explicit choice. Dismissing an
   error does nothing to inbox copies. Before deleting a share, check
   the [encrypted local original](../importing-pdfs.md), including for
   a duplicate or a missing download. A new saved PDF starts with
   optional online analysis off. The preview ignores external link actions.
7. A reviewed message can contribute to independent human events for offers, bookings, timeline
   dates and extra requests with measurements. Reuse the normal domain commands, transaction
   and erasure rules. Only unchanged facts keep rule-derived line pointers. Require the week
   before a weekday change can become an exact calendar date. Recheck the timeline and the
   set of similar money requests inside the write. No reply is sent, no payment is made, and
   no company becomes verified. A person can discard the inbox copy after one or more decisions.

## Alternatives considered

Automatic ingestion into the only open household is convenient when the route is obvious. A
closed move, partial restore or shared device makes that inference unreliable. Keeping full mail
as an attachment would retain headers, signatures, recipients and past negotiations outside the
selected scope. Asking a hosted model to find the current terms would also defeat offline review.

## Consequences

A message is never verified documentary evidence. A resident needs the original to substantiate
a claim. Check filenames and types on signed hardware with Mail, Files, Messages and third-party
share providers. The [Apple provider callback](https://developer.apple.com/documentation/foundation/nsitemprovider/loadfilerepresentation%28fortypeidentifier%3Acompletionhandler%3A%29)
and [extension data sharing](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/ExtensionScenarios.html)
matter here. Test the [PDF link delegate](https://developer.apple.com/documentation/pdfkit/pdfviewdelegate)
with actual URL annotations. A synthetic activation test and linking an extension do not exercise
the host process, App Group entitlement or locked-device protection.
