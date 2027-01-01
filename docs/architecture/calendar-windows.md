# Moving dates on a shared calendar

Acceptance checks B719–737

Ari has an offer with March 13–15 for pickup and March 16–19 for delivery.
The first day passes. At breakfast on March 14 Ari opens the schedule and
exports a calendar for a housemate. Both windows must still be there.

## A missing day

Before this change, a guide export contained just March 13 and 16. A native
probe with a flexible March 13–15 pickup showed the checklist ending March 15.
The calendar showed a single day on March 13, then dropped the event on
March 14 and 15. The old export read the end of a separately booked appointment.
The schedule also had an end from the offer itself.

| What Ari knows | Calendar preview | File start | File end |
| --- | --- | --- | --- |
| Pickup window | Mar 13–15, 2027 | 20270313 | 20270316 |
| Later, Ari selects March 14 | Mar 14, 2027 | 20270314 | 20270315 |
| Delivery still open within the offer | Mar 16–19, 2027 | 20270316 | 20270320 |
| Check receipts after the last possible arrival | Mar 19, 2027 | 20270319 | 20270320 |

Calendar apps interpret [RFC 5545 section 3.6.1](https://www.rfc-editor.org/rfc/rfc5545.html#section-3.6.1)
dates with an inclusive start and exclusive end. A date ending on Friday has a
Saturday boundary, including across clock changes. Add one **civil day**. The
UTC time in `DTSTAMP` describes file creation. The move stays on local dates.
`TRANSP:TRANSPARENT` asks calendars to leave this time free. `CLASS:PRIVATE`
requests private display. Anyone with the file can still read it.

## From a move to a file

1. Take the active plan, chosen terms and current appointment revisions. A
   resident's pickup or delivery date takes priority for that end. Clear it
   to restore the offer. A booking edit opens a single day in one field.
   A real range keeps both. Conflicting synced revisions on iPhone require
   a decision. Ordinary scheduling warnings remain visible on review.
2. Read the date window of each unfinished check. Show an inclusive range
   once, including on its last day. Split open days, earlier dates and checks
   without dates. A suggested sign day, appointment, cancellation deadline or
   receipt check is independent. Later reminders to unpack and gather warranty
   records follow the last possible arrival. Neither calendar creates bookings.
3. Show titles and dates before sharing. Allow earlier dates explicitly.
   With no dates selected there is no export. On iPhone a date that cannot be
   represented in the file, including a missing valid end boundary, gets a
   separate explanation. The guide checks supported dates on import and edit.
4. Keep a review local to the open sheet. No account, calendar permission,
   notification change, activity log, download history or shared preference in
   Homer. The operating system may keep a file or sharing history.
5. Export only the reviewed rows. Once imported, a calendar controls visibility,
   alerts and duplicates. Homer cannot withdraw a calendar copy when a move
   changes or is erased. Recheck older imports and shared calendars directly.

### iPhone

`MoveCalendar.Review` reads `MoveBoard.schedule` and stores the move and
household identifiers, local day, warnings, omission counts and the available
event titles and boundaries in memory. The selectable `MoveCalendar` contains
only titles chosen for the file. A changed preview, even a changed private
label, requires fresh review. Updating the list resets both choices. A
household change closes off sharing. The system sheet can already hold a copy
once a person starts sharing.

The default title names an action. It distinguishes collecting from returning
equipment and signs at pickup from signs at delivery. Other tasks with
household names use fixed copy. The explicit names switch includes labels after
the device's access-code filter. People still need to read each title.
Task IDs are mapped to repeatable event UIDs without exposing raw move or
record IDs. Text is escaped on one logical line and folded at UTF-8 scalar
boundaries within 75 bytes per physical line.

### Offline guide

`tasksWithWindows` serves Plan and the export. `CalendarReview` freezes
generic titles and date spans. The earlier-dates switch rerenders only the
list and count. The submit handler checks the choice, the same move object,
the current local day and a new projection before writing. Programmatic
`calendar(book, now)` still includes historical dates for existing callers.
The exporter omits names. The guide and phone
can have different supporting checks since their records differ. For example,
the phone keeps an explicit appointment in addition to the pickup checklist.

### When a browser cannot issue IDs

Every calendar event gets its own fresh [UUIDv4](https://www.rfc-editor.org/rfc/rfc9562.html#section-5.4).
Calendar IDs contain no household or move identifier. A second
export has new IDs and can create duplicates. The [record writer](../../kit/src/engine.mjs)
uses the same method for individual entries inside a move.

A browser can expose [random bytes](https://developer.mozilla.org/en-US/docs/Web/API/Crypto/getRandomValues)
without [randomUUID](https://developer.mozilla.org/en-US/docs/Web/API/Crypto/randomUUID).
In that case the guide asks for 16 bytes per entry, sets the version
and variant, and writes the usual lowercase ID. If both methods are
missing or the browser refuses the call, the action stops. Keep the
tab open while you review the current move. Keep written records on
the worksheet. The browser still needs separate support to protect
a copy with a password.

The [guide tests](../../kit/test/record-ids.test.mjs) use the distributed
script with controlled browser features. Refusing the second calendar
ID leaves all reminders in the preview and creates no download. A
retry exports the complete calendar. Refusing an ID for an extra
charge keeps the request editable. A retry saves it once, still unpaid.

## Verification

`CalendarRangesTests` and `kit/test/calendar.test.mjs` use the same
[14 inputs](../../schemas/vectors/calendar-ranges.json). They cover a range in
progress, the last day, the first day after it, both clock changes, a move
across New Year, leap day, February 2100 and the guide's final supported day.
The guide suite exercises the actual inline script in `bundle.test.mjs`,
including reopening a copy, canceling, choosing earlier reminders, rejecting a
changed selection and inspecting the download. Run the calendar tests with
`TZ=America/Los_Angeles`, `TZ=Pacific/Kiritimati` and `TZ=Pacific/Honolulu`.

From the repository root, run `python3 -B scripts/check-handoffs.py` on a Mac.
That rehearsal pairs the production calendar exporters with fictional reminders
and a separate Python reader. To check only the calendar, use a fresh folder
for the synthetic exports.

```sh
set -e
scratch=$(mktemp -d)
node scripts/calendar-snapshot.mjs > "$scratch/guide.ics"
HOMER_TEST_CALENDAR="$scratch" swift test --package-path ios/Packages/HomerDomain --filter CalendarRangesTests
python3 scripts/check-calendar.py "$scratch/guide.ics" "$scratch/phone.ics"
```

The independent Python reader checks an exact all-day file profile. It checks
the field set, text, line endings, privacy, date math, timestamp, distinct IDs
and the entire multiset of dates. Three different reminders share the same
range. Ten deliberate changes per file must be rejected. This is a fixture
check. Import behavior in third-party calendar apps still needs a device trial.

In the local 320 × 600 Safari rehearsal on December 27, 2026, a December 31
Seattle truck rental with same-day delivery showed seven current and nine
earlier checks. Option-Tab reached the checkbox, Space selected all 16, then
Option-Tab reached Cancel and Download. Escape returned to the unchanged plan.
Reopening showed seven again. Ordinary Tab skipped controls on this Mac.
The accessibility tree exposed both dates and titles. This check does not
establish VoiceOver behavior, visual clipping, saving to an iOS Files location
or a real calendar import.
