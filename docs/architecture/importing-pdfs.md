# Keeping the PDF a resident reviewed

## The two copies

A directory entry means someone chose **Keep** in the share extension.
It belongs to this device. A saved original belongs to one household
and one move. The [incoming items decision](decisions/0010-reviewed-incoming-items.md)
describes the boundary for the extension and the message reader. The
[offline file checks](offline-files.md) apply to a saved original later.

Imagine two Seattle moves to Bellevue. One closed in September and
one starts in February. Both movers sent an attachment called Estimate.
Even a byte-for-byte match doesn't choose the move. A resident can
read a pending copy before setup, then open the February move, compare
the route, dates and short reference, and add the chosen PDF there.
A message can produce several separately reviewed facts. Recording one
leaves the pending message in place for the other decisions. A household
change, unlock or return from the background never assigns an item.

| What happened | What the resident sees | What the app can remove |
| --- | --- | --- |
| Pending share | Received time, type and size or expiry. No source filename. | An explicit discard removes one checked copy. Temporary message expiry still applies. |
| Changed destination or copy | Return to the current move and reopen the pending item. | Nothing on that old review. |
| Locked, damaged, empty or oversized PDF | Request a readable original or enter the terms by hand. A locked preview never needs the password. | Nothing. The pending item has its own discard control. |
| Unable to save | Keep the original and check storage, the household or the selected file. | Only a new, uncommitted file whose stored fingerprint still matches. |
| Already on this move | Verify that the saved original opens here, or restore the missing bytes from the selection. | One reviewed queue entry after local verification. |
| Local save completed | An encrypted copy in Movers & agreements. If cleanup fails, the receipt calls out the pending copy. | The exact checked inbox entry. Never a second matching file or the original in the provider. |

## What runs on the phone

The app keeps an independent household session, a gate for each active
inbox entry and a gate shared with document analysis. The destination
is frozen at presentation. It includes the household and move identity,
city labels, pickup window and stage. A second check uses the current
stored board. Ending the session invalidates readers even if the new
household has the same route. A message editor keeps the target it
displayed when opened.

The extension writes under new random names. It cannot replace a
published batch. Only the containing app consumes its contents.
`SharedQueue.Preview` checks the entry, protection against link
substitution, time limit and current digest. Calling `remove` repeats the
check. Never use a digest search to authorize queue deletion.

`DocumentIntake` runs outside the UI actor. It has no service client.
The initial choice enters one of three paths.

1. For a new original, load the existing household key. Derive the
   command identity in the move's namespace. A prior tombstone selects
   the next namespace. Repeated reads for the same new request see the
   same identity until that document too is deleted. Reserve one attempt
   in SQLite before invoking the PDF reader.
2. For an existing record on that move, check the subject, move,
   household, byte count, digest, local file and deletion state. A
   matching readable file needs no download. An absent file can accept
   the exact PDF from this selection under the existing identity.
   An unexpected file stays in place. Use **Offline files** to review
   recovery choices. A restore adds no event, upload or network grant.
3. Scans made on this phone use the checked page count. The resident's
   classification and the received event are one transaction. Saving
   the scan does not require successful text recognition.

For a new file, prepare the encrypted bytes in memory. The first
transaction reserves an absent filename with a digest of those encrypted
bytes. The next transaction rechecks the active owner, fresh reservation,
destination, event, size and content. It applies the received event,
any paper classification and the pending upload together. It installs
only into the vacant location and checks the stored file using the
household key before it can commit. Receipt handling verifies the
original again before attempting to remove a shared copy.

Filesystem installation and SQLite commit are separate operations.
If the writer stops between them, the journal remains. The next
`HouseholdStorage` opening checks that exact filename. A committed
document or blob row takes precedence. Without either, recovery only
removes the prepared ciphertext if it still has the same fingerprint.
It never scans for similar documents or touches the preserved copies.
A lookup, cancellation or late completion cannot authorize a new import.

## Warnings and follow-up

An attempted import and a later request to analyze a saved PDF have
different states. A known permanent read failure needs one attempt.
The budget for temporary failures is three. An interrupted final attempt
consumes its slot. The next explicit attempt shows the warning before
doing the work. **Allow another try** resets the temporary budget.
The person must select the PDF again. **Dismiss warning** removes just
that warning. Neither action opts the document into online tools.

Migration 32 adds a move, byte count and review identity to local
attempts. It reduces unrecognized pre-document errors to one generic
code. Old warnings remain marked **Move unknown** within their household.
New ones appear only on the attempted move. Actions compare the entire
displayed record, including its revision, in the store transaction.
An erased move drops its scoped attempts. A remote receipt that wins
against a running local reader clears the unfinished state. Migration
33 adds the prepared file journal. The two changes are local and have
no CloudKit record type.

The attention summary still holds at most three cards. Each additional
issue can be reached without clearing another. A concealed critical
quote issue appears by name on the disclosure. Questions open against
the quote from which the concern came.

## How to repeat the checks

See the release criteria at
B1901–1950 and the [iPhone rehearsal](../testing/ios-rehearsal.md#shared-pdfs-across-households).

- `SharedDestinationTests` checks the visible review and the chooser.
  `AttentionCardBuilderTests` crosses counts of failed imports with
  quote severities and different originals.
- `DocumentImportReviewTests` uses a version 31 database, fresh and
  stale attempts, an actual locked fixture, separate moves, erasure
  and two identical pending copies. `SharedQueueTests` covers provider
  races, message expiry, cancellation and file replacement.
- `DocumentIntakeTests` exercises the production writer, encrypted
  files and SQLite in disposable folders. It checks the committed and
  interrupted states of the journal at the next store opening. This
  simulates the durable states of a stopped process. It cannot test
  iOS terminating a share host or the operating system locking files.
