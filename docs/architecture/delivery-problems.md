# A delivery problem that stays open

B251–260 cover a missed delivery, an unanswered call, a refusal to deliver,
a refusal to give a location or both refusals together. The resident chooses
the observation. Delay alone makes no allegation. The app needs no mover,
address, document, amount or connectivity to record it. In an emergency use
[Help at the truck](help-at-the-truck.md) without opening a private record.

## Rehearsal

1. With a new move, choose **Record a delivery problem**. With a saved move
   open **Truck** or **Issues**. Leave the date and city blank if necessary.
   Choose what happened. For a move with several offers, link the reviewed
   estimate or agreed version that applies. A proposed change is ineligible.
2. Enter a $7,250 request for release, an offer of $5,335 and a payment of
   $200. Leave **Money** alone. The report shows three separate recollections.
   The ledger is unchanged. These could overlap with a receipt. No part of
   this example calculates what the resident owes or advises payment.
3. Open **Review delivery request**. The default text asks the carrier for
   the current location, delivery status, reason for a hold, terms and a
   supervisor. It includes the reported request, linked version and requested
   outcome when present. The offered amount, paid amount, notes, contact
   history, inventory and independent ledger records are absent. Add only
   necessary details. Check the recipient and every word. No button contacts
   a company or submits a complaint.
4. Record an agency contact and a partial delivery. The report stays open.
   Check actual pieces on **Truck**. A release note cannot receive a shipment,
   mark damage, change a price or settle the report. If the first account
   was wrong, add a **Correction**. Review the history including the original
   entry. Subsequent drafts ask a neutral question without repeating the
   original observation, reported party or amounts. Details of any explicitly
   linked offer stay visible. Each update remains optional.
5. The resident selects open, submitted or resolved. A follow-up made after
   closure does not reopen the report. Reopen explicitly if appropriate.
   Removal lists the affected records and preserves the independent ledger,
   papers and truck checks. Copies already printed or saved remain separate.

For an agency, choose [**Prepare for an agency call**](agency-call.md)
on that specific report. Check the latest facts and have your originals
ready. An uncertain date, a missing document or no demand for money can
all be part of the conversation. No call checklist changes the record.

## Which account am I reading?

A caller first records “They declined delivery and the location.”
Then a correction says the location is known. A day later an office
worker phones. Reopening the move used to repeat the allegation.
The last phone note also displaced the reminder about the correction.

The guide and phone now project a current heading from the status and
**all surviving updates to that report**. The heading appears in the
main action, secondary reminders and editors. The original remains
available under **Original report before correction**. The report number
and recording time help identify the record locally. They cannot establish
an incident date or an agency reference.

| First condition that applies | What the resident sees |
| --- | --- |
| At least one correction | Review the correction. If there is a release note, check pieces only if something arrived. |
| Resolved | Review the saved outcome under Issues. No unresolved reminder. |
| Partial or full release note | Review the reported delivery and check each piece separately. |
| Submitted | Follow up and check for any response and reference. |
| Any follow-up | Review delivery updates. A phone note alone cannot establish what happened. |
| Original account only | The resident’s own description of the initial delay, silence or refusal. |

Closure always removes a report from unresolved work. Its correction
remains visible in the private record. A corrected refusal no longer
selects the specific federal document list. The general agency route
and the original papers stay available. An officer can clarify which
facts and documents apply.

A follow-up number is its position in a single report, counted from
the oldest entry in the saved sequence. Removing one entry may renumber
the others. Commands use the record IDs and checked revision. Before
deleting a correction, look for the warning about another correction
or restoring the original account. Deleting a phone note alone never
restores original figures while any correction remains.

See [37 shared histories](../../schemas/vectors/delivery-updates.json),
the [guide sequence](../../kit/test/agency-flow.test.mjs) and the
[phone rehearsal](../testing/ios-rehearsal.md#b23892404--a-later-call-after-a-correction).

## Open one report

From the home action or a secondary reminder, open the report mentioned
there. **Open report 2** means the second delivery record in this move.
Both the spoken and visible label change if another record is removed
and the sequence changes. The link still identifies the original event.
New follow-ups, outcome changes and explicit closure leave this report
in view. **All issues** returns to the broader list. With a missing
target, the resident sees an explanation and can choose another report.

On the phone a prompt can carry an `IncidentTarget` scoped to a move
and household. A charge, item observation or shipment report is read
again from the active incidents. A condition later replaced by a receipt
doesn't authorize a new item question. Each editor still needs a fresh
revision. The guide binds its reminder button to the active copy and
render. The selection lives only in memory and clears on file replacement.
Neither client puts a name or note into the link or transfers agency
checkmarks from one report to another.

## Find a report

With four or fewer issues, review the cards in place. A longer list
shows 12 summaries at a time. Choose a report to open its actions.
The unresolved count includes submitted reports. The **Open** filter
is narrower and includes only records still in that specific state.

The [guide](../../kit/src/incident.mjs) and
[phone](../../ios/Packages/HomerDomain/Sources/HomerDomain/IncidentDirectory.swift)
search their current list by number, label, title and room. An exact
report number uses its position among delivery records in this copy.
Item numbers refer to local tags. Numbers can change when records change.
Only the underlying ID opens a report. The search omits private text,
prior demands, remedies and contact notes. A room or item name may
still be sensitive. Check what is on the screen before showing anyone.

An extra charge shows a local number in the directory, with the
amount and reason inside the chosen report. Payments, refunds and
other expenses do not count toward that number. In Money, the review
link targets that charge. On iPhone a contact in activity history
leads to the delivery report that owns it. A fifth delivery still
opens the right record after a failed refresh. The saved ID survives
the retry without another write.

Returning to **All issues** finds the same ID in the current order.
If the edited report left the selected set, the list clears the
filter and explains why. Removed reports have no replacement target.
A change in the active copy or household invalidates the old selection.

Long reports show eight follow-ups and eight outcomes at a time, newest
first. **Go to latest correction** opens the group containing it.
Follow-up numbers count from the beginning of the complete record.
Changing pages changes neither the current status nor the scope of
the correction check. All notes remain eligible for explicit inclusion
in a draft. A portable file contains the full history. Check it for
sensitive material even when the screen displays a single match.

[Shared examples](../../schemas/vectors/issue-finder.json) cover the
number and text rules. See [rendered checks](../testing/guide-controls.md#b24212452--find-a-report)
and [device rehearsal](../testing/ios-rehearsal.md#b24212452--find-a-report).

## Which records to look for

For a household shipment between US states and a reported refusal, the
[federal document questions](https://www.fmcsa.dot.gov/consumer-protection/protect-your-move/what-information-required-submit-household-goods-hhg-hostage)
cover a written estimate, bill of lading, evidence of payment made or offered,
refusal to deliver or disclose the location after payment and the amount
demanded to deliver. A local note, a linked PDF or any payment alone cannot
answer them. Ask FMCSA about the appropriate complaint category if information
is missing. The [FMCSA FAQ](https://www.fmcsa.dot.gov/protect-your-move/faq)
and [claims guidance](https://www.fmcsa.dot.gov/consumer-protection/guidance-qa-question-1-what-if-there-are-problems)
explain separate processes. Contact the carrier directly about filing a claim.

For a household move wholly within Washington, see
[UTC complaint help](https://www.utc.wa.gov/FileComplaint). If safe, contact a
supervisor first. Confirm the whole shipment with the regulator. For a rental,
an independent storage service or an unknown route, check which service and
process apply. No entry establishes jurisdiction, eligibility or liability.

## How the records fit together

Each `move.release_recorded` owns a separate issue. Its optional offer ID
stays attached to that one version. If the version is removed, the payment
history is unavailable on the draft. A different selection cannot replace it.
Each `move.release_contact_recorded` belongs to exactly one report. Existing
`move.issue_updated` events record the resident's outcome. Each action is a
different stream. See [the receipt boundary](decisions/0011-handoff-record.md).
Device times and cloud receipt times are distinct. Follow-up order follows
event order on the phone and entry order in the browser.

The most recent unresolved report takes priority. After move closure it is
the first reminder alongside the household summary. Neither app treats the
device clock as the authority on current status. The store reads the report,
its linked offer, status history and follow-up IDs together again in the save
transaction. Older edits fail. A prepared PDF depends on the selected evidence
and the same revision. A later update invalidates the PDF even when its text
does not change. A parent deletion generates dependent tombstones for the
contacts and outcomes before committing, including late arrivals.

The portable version `homer.seattle/5` has one ordinary v1 move, fields for the
optional v2 worksheets, v3 planning and v4 choices, and three separate arrays.
Use null for an omitted section. Planning requires worksheets and choices need
both. Keep 1–100 reports, 0–500 contacts and 0–500 outcomes within the existing
3 MB limit. No references cross the version boundary except reports linking a
reviewed v1 offer. Empty reports use the original format for the move. The
browser preview groups contacts and outcomes by report. Native import validates
and remaps all IDs in a single transaction. A guide copy is user-supplied,
can have been edited, and carries no native receipt or proof of submission.

## Evidence

* [81 input cases](../../schemas/vectors/release-reports.json) cover exact
  cents, unknowns, explicit zeroes, invalid amounts, contact details and access
  codes. [Full file](../../schemas/vectors/seattle-release.json) exercises all
  earlier sections together with a Washington shipment and a partial delivery.
* `ReleaseReviewTests` and `ReleaseStorageTests` cover both fixture routes,
  stale decisions, reversed arrival, repeated delivery, deletion before
  arrival, PDF text, cold start and a failed transaction.
* [Browser tests](../../kit/test/releases.test.mjs) include older envelopes,
  corrected drafts, payment isolation and HTML escaping. At 320 × 600 in
  Safari, the example above retained all three amounts through validation,
  included only selected notes, preserved two outcome changes across reopening
  and removed three updates after explicit confirmation. This was a practice
  move. No call, submission, external message or payment took place.
* The [native rehearsal](../testing/ios-rehearsal.md) includes empty and
  existing household scripts. Type checking these scripts is separate from an
  interactive simulator or device run.
