# When a local save outlives the screen

Lee has recorded $250 in **Money** and has a new $46 receipt. The store
accepts the entry, then the display read fails. If the editor still has
a Save button, trying again with the same amount produces a second valid
command and $342 on the screen. A $2,400 extra request belongs in a
different total throughout.

The phone needs to say **Payment entry saved** and offer **Reload move**.
Once the read succeeds, Lee can inspect the $296 net payments and the
request together. If the other member of the household corrected an entry
in the meantime, that newer history is what Lee needs to review.

## One write and a separate read

| Moment | Result | What the person can do |
| --- | --- | --- |
| Entry fails validation or storage rejects the transaction | No receipt | Correct the entry in the editor or cancel |
| Local write returns and the move loads | Success | Check the new ledger |
| Local write returns but the first read fails | Saved on this device | Close the editor and reload the move |
| Another read fails | Same receipt and another explanation | Reopen later or retry the read |
| The household changed | No cross-household read | Return to the correct move |
| The move is available again | Use the current projection | Review it before making a separate entry |

[MoveSaveStatus](../../ios/Packages/HomerDomain/Sources/HomerDomain/MoveSaveStatus.swift)
distinguishes these outcomes. The write closure carries the original
validation, command context and transaction. Only its return authorizes a
successful submission. A filed report, completed payment to a company or
cloud copy would need separate evidence. No money changes hands here.

The status kept for a failed read contains only the kind of change and
whether the user has tried again. It stores no draft, amount, identifier,
exception text or command for replay. The next read uses the same move
and checks the current household. The application may observe new records
in the meantime. The receipt stays visible until the person asks to see
the current record or leaves the move. Closing the app also clears this
temporary notice. The normal log remains the source on relaunch.

[MoveWorkspace](../../ios/Homer/Features/MoveWorkspace.swift) uses that
boundary for the main move commands, crew starts, visits, home records,
box plans, room and item changes, date reviews, issues and removals.
The app already initiates sync for some operations. Those callers do not
request it twice. Imports perform their existing asynchronous storage
checks and use the same read-only recovery step once the import returns.
Reviewed messages can complete their existing handoff after a successful
write. An editor must never discard a message after a rejected action.

[The recovery screen](../../ios/Homer/Features/SavedMoveNotice.swift)
hides the previous controls and totals while keeping public help available.
The rental editor also ends the previous visit and clears consent to share
descriptions if the exact visit cannot be opened. A second visit with the
same contents is a different record.

## Limits

This handles a completed local operation followed by a failed display read.
A crash before the caller receives the result of storage is a different
problem. Review the current ledger and original receipts before reentering
anything. Homer cannot decide whether two equal, independently submitted
amounts were the same payment. It also cannot identify an unreported
payment or guarantee a successful upload. A person can reopen the move
and enter another amount.

The offline guide stores a plan in its tab and uses a separate
[download and verification step](../../kit/README.md#save-check-and-reopen).
The phone notice says nothing about that file.

See the acceptance criteria,
[tests](../testing/acceptance.md#recovering-after-a-save) and
[rehearsal](../testing/ios-rehearsal.md#saved-on-this-device).
