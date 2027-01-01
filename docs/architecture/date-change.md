# A mover asks to change a date

“I need to move pickup from Tuesday to Wednesday.” Which Wednesday?
At 9 pm, the resident needs a question to send, the consequences for
the other companies, and a way to come back after a phone call.

On iPhone open **Timeline → Review a date change → Read dates from a message**.
In the guide choose **Plan → Review a date change**. Start with just the
change lines. A private date on the calendar can be changed by hand even
without a message. A second action is required to use the reviewed
suggestion on the timeline.

## One conversation, four different records

1. The **offer** lists the mover's terms. Keep the version and check the original.
2. The **timeline** contains the dates the household plans around. Until there
   is an override it can use a date from the selected offer. On iPhone pickup
   can also come from the original plan.
3. **Reservations** cover specific days or ranges. An elevator, truck, helper
   or permit still needs its own confirmation and change. The resident
   reschedules a confirmed appointment separately.
4. **Activity** records what happened. A new plan leaves actual custody
   events, crew timestamps, expenses, charged amounts and their sources alone.

For a weekday shift the earlier day must match a single exact date for the
right stop. The two options are the adjacent occurrences of the requested
weekday on either side, bounded to 1900–2199. For Tuesday, February 29, 2028,
the adjacent Wednesdays are February 23 and March 1. Neither has priority.
The **Draft a question** action asks for the exact date, year and arrival
window and asks the sender to hold the booking. Its only variable words are
the service and weekday. The **keep my dates** draft is different. It names
the changes being compared, so the resident should check those dates and
the recipient before choosing to share. Neither draft books or sends anything.

## Reading rules

- `kit/src/daychange.mjs` supplies a small set of phrases and month and
  weekday names. `node kit/make-daychange.mjs` regenerates
  `DateVocabulary.swift`. After that each runtime checks real calendar
  dates independently. `schemas/vectors/date-requests.json` supplies 90
  expected outcomes in both languages. A generation test detects drift.
- The guide accepts one change per line, one per stop, bounded to short
  excerpts. The native date reader also accepts explicit date windows.
  Use a full ISO date or month words. Numeric slash dates need a full
  year and a second number larger than 12. A named weekday has to match
  the calendar. A missing year requires one possible date within 60 days
  of an exact existing day. It is marked for review even if the year was
  inferred only on the earlier side of a change.
- “Pickup from June 17 to June 18” can be a window. Supplying a change verb,
  e.g. “Move pickup from June 17 to June 18”, gives a direction. Omitting
  the earlier weekday, asking for “next Wednesday”, using an approximate
  day or including extra alternatives does not select a week. Enter a
  confirmed day by hand if the phrasing isn't supported.
- A filtered native share or email preserves eligible terms with line numbers.
  A rental's “Pickup date” still has its reservation meaning. “Drop-off
  date” can be a return. Inspect the original and select a specific action.
  Copying dates to a timeline, accepting an offer and recording a truck
  reservation are independent decisions. No mailbox, calendar read or
  online inference is involved.

## A correction outside the labeled line

A careful filter can hide the sentence that makes a clear date unusable.
For example, copy these four lines together.

```text
Total: $800
Pickup date: 2028-02-29
Delivery: 2028-03-07
Recogida cancelada.
```

Keep the price and delivery in review. Leave pickup blank in the offer,
any rental reading and the timeline suggestions. No date is accepted
automatically. A note retracting the delivery instead should leave the
pickup available.

1. Collect only dates found by each reader's existing grammar. Keep the
   line positions of possible values. A request to choose a weekday is
   also a proposal. An unsupported line can withdraw a proposal, never
   create one. For typed messages stop at an earlier email or signature.
   A city and state or route that could be a “From” or “De” header also
   puts the current dates in doubt.
2. Inspect the supplied text before excluding private passages or
   unsupported lines. The agreement, reservation and date readers use
   `ScheduleContext`. The guide uses `schedulecheck.mjs` on pasted
   agreements. Its separate **Review a date change** form already
   requires every line to parse. It declines a whole selection if a
   correction cannot be understood.
3. Check named pickup, delivery and cancellation deadlines separately.
   “Delivery canceled” concerns the delivery. “New cancellation deadline”
   concerns the last day to cancel. Equipment and labor have start and end
   windows. A return is independent of household delivery. “Or Thursday”
   belongs to the preceding date label, or the first label if no earlier
   one exists. A dual-purpose pickup label does not make the other
   reader skip over a later delivery or return. A schedule-wide change
   can withdraw both stops. A different version can affect all dates.
4. Inspect common obscured labels, changes of mind, alternatives and
   unconfirmed days in English and Spanish. The spelling used to raise
   doubts cannot fill a field. A fee, address, policy or ordinary reminder
   alone can leave dates intact. Report the first two locations per
   affected field and indicate additional possible conflicts. Count blank
   lines from the start of each extracted page. Line numbers refer to
   the extracted reading order, which can differ from the visual layout.
5. Check up to 16,384 nonempty lines outside the accepted labels.
   A possible line longer than 4,096 UTF-8 bytes or an incomplete pass
   leaves all date proposals open. The smaller message, document and
   field limits still apply. No skipped text enters a date warning.
6. A filtered native inbox item retains the label with its value removed.
   A direct reading can point to two lines. A reopened inbox cannot
   recreate the omitted text. Use the original in both cases. Temporary
   format 3 checks schedules before filtering. Opening either older
   format leaves all dates open and version 1 prices also stay open.
   Previously recorded history is unchanged.

This is a bounded language check. It cannot establish which revision is
current. It can miss paraphrases, corrections in a different message,
unreadable pages or handwritten changes. An independent appointment
can also look like an alternative. Read the entire original and obtain
a current written confirmation before relying on a day.

### Rehearsal

Regenerate the vocabulary with `node kit/make-schedulecheck.mjs`. Run
`node --test kit/test/{schedulecheck,agreement,bundle}.test.mjs` and the
`ScheduleContextTests`, `ScheduleMessageTests`, `SeattleBookingChecksTests`
and `SharedQueueTests` suites. The [examples](../../schemas/vectors/schedule-context.json)
include 293 offer readings, 64 rental readings and 34 more message
cases. The offer examples exercise the guide and the native pasted and
paginated readers. The native tests also compare paste, share, plain mail
and a reopened filtered copy. These deliberately difficult samples cannot
estimate real-world accuracy.

In Safari at a 320-point width, start **Check a quote** and add a company
above the four lines. The correction appeared at line 5, the disputed
pickup at line 3. Both pickup controls offered **Choose date**. Delivery
started and ended March 7 and the total stayed at $800. Cancel returned
to the initial screen. The built file test also opens a protected copy
after saving that offer. It checks for the approved fields and for the
absence of the canceled day, pasted correction and synthetic access code.

## Preview and save

A proposed day is compared with the other stop **as shown in the form**,
including unsaved changes. The checks compare access appointments and the
offer, the helper's position within the trip, available truck days and the
return deadline when stated. An existing issue remains tied to the same
reservation when its wording changes. If delivery opens before pickup but
can still finish after pickup, check the actual days. If the whole delivery
window ends before pickup, saving is blocked. Complete the second date or
withdraw the choice.

Changing the proposal removes the previous message's suggestions. Undoing a
choice restores the manual value it covered. Editing by hand removes the
message label. Editing back to an identical date does not recover that
label or the acknowledgment. On iPhone the selected weekday, an inferred year
and a corrected manual day have different source records. A chosen date can
add a line reference and decision type to Activity. On the guide the line
explanation lasts through review only. No message body enters either plan.

- **iPhone**. `DateChange` checks the move, phase, plan, route revision,
  selected offer, dates, appointments, reservation versions and access
  requirements. Competing versions must be resolved. `HouseholdStore.saveDates`
  rereads the household and board, checks the preview including its revision,
  then appends the reviewed `move.booking_recorded` events together in one
  write transaction. A changed reservation or calendar choice requires
  another review. Completing an unrelated task does not.
- **Guide**. `DateReview` ties its approval to the starting schedule, the
  chosen dates, method and proposal lines. It checks choices against the
  current text again at submit. `engine.update` applies the edit to a copy
  and validates the result. A superseded day goes to earlier dates. Clearing
  a date and its history takes separate confirmation. Save a new file to
  retain changes after closing the tab.
- **After saving**. Compare earlier dates, check the access warnings and
  reopen the relevant Seattle parking and sign checks. A task already done
  for a different purpose stays done. Reconcile any previously exported
  calendar independently. It is a snapshot. The app never changes a
  third-party booking or a calendar already in use.

## Rehearse B489–503

Use `node --test kit/test/{daychange,dates,bundle}.test.mjs`. The bundled
form test changes both stops, edits a proposed date manually, tries to
submit an expired confirmation and reopens a password-protected copy.
The eleven focused planning tests have run with `TZ` set to
`America/Los_Angeles`, `Pacific/Honolulu`, `Pacific/Kiritimati` and
`Europe/Berlin`. The tests exercise civil dates across leap day, the new
year and seasonal clock changes.

In Safari at 320 × 600, a fictional move had both stops, elevator, truck
and helpers on February 29, 2028, and parking on February 28. An English
request showed both Wednesdays before selection. The guide kept parking
under **Still to check**. March 1 crossed delivery and disabled save.
Adding a Spanish delivery request cleared the previous choice. After
reselecting both stops, a manual change from March 2 to March 3 withdrew
approval. Choosing March 2 and undoing restored March 3. After a fresh
confirmation both February 29 dates appeared in history. The appointments
were still on their original days. The example was exited without sharing.

Native comparisons run in `DateRequestTests`, `DateChangeImpactTests`,
`WeekdayChangeTests` and `SeattleDateTests`. The database and replay
paths are in `SeattleDateChangeTests`, `WeekdayPersistenceTests` and
`SeattleMessageTests`. `SeattleDemoTests` validates the isolated rehearsal
seed. The [iOS rehearsal](../testing/ios-rehearsal.md) also has a separate
UI case. Compiling that case does not establish its runtime result.
