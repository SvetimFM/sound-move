# Four days before the truck

Tests B676–698 compare the
same dates, methods and checkmarks in both clients. The week is a planning convention.
The resident should check the times in agreements and the rules at each stop.

## What Kai sees

Seattle to Seattle, starting January 6, 2027. Pickup and delivery are January 10.
Before this change the rental guide led with starting a room. Nine of its 16
checks had dates before January 6, beginning with a suggestion about supplies.

| Starting point | First three preparation checks |
| --- | --- |
| Rental or self move | Transport, building access, Seattle loading space at pickup |
| Hired movers without an offer | Washington permit, comparable bids, building access |
| Container without method answers | Transport, building access, Seattle container placement |
| Rental, transport already checked | Building access, loading space, supplies |
| Rental, truck tomorrow | Transport, first-night essentials, building access |

With the truck four days away, all 16 rental checks or 18 professional checks remain.
A confirmed day at only one end leaves the other open. On iPhone each recorded appointment
also has its own checkmark. A delivery appointment and inspecting a delivery serve different
purposes. The guide shows a survey, follow-up or equipment handoff as a link to the
original record. It creates no new type of portable checkmark.

**Jules with a broker** has an offer with a cancellation date two days away.
The next action asks Jules to check that date, cutoff and terms. No cancellation
right is inferred. Checking this reminder brings back the independent registry
check. Checking the registry reminder leaves every carrier question, mismatch
and callback record intact.

## How an action moves

1. Start with the existing schedule. Keep each check's identity, completion key
   and date. Use the device's local date once, then compare Gregorian calendar
   days. March and November clock changes cannot move the boundary.
2. In planning, use the first potential pickup day through the last day of
   the window. Activate the short list at seven days. Another saved day today
   or tomorrow, or a selected offer's recorded cancellation day within seven
   days, can bring dates forward even without a known pickup. A move date does
   not change the phase. Open delivery stays open.
3. Place appointments and other dated actions for today and tomorrow first.
   Show an open window with both days. Separate dates in the next week and
   earlier dates to review. A past date alone says nothing about whether the
   person attended. The resident can record changes directly.
4. For an imminent pickup with consistent dates, choose up to three distinct
   topics from suggestions through tomorrow. Use a stable order, then the
   earlier suggestion, then the pickup or old home on a tie. There is one
   slot per topic even with 30 rooms. A chosen bid brings its terms forward.
   A pending day decision, a driver or permission for a container can change
   this order. A disagreement pauses the top three until the resident reviews
   it. Remaining suggestions stay visible.
5. Keep the truck, current phase, an open request and release issues in their
   existing flow. An open extra demand takes priority in planning even with
   a provider or belongings. A submitted request stays in the follow-up list.
   A pending release problem takes precedence. Keep deliberate starts for
   a list, walkthrough, estimate and mover. Actual commitments can interrupt
   preparation. A conflict with no earlier action points straight to dates.
6. Display elapsed suggestions as **Start now** or **Check notice now**.
   **Show in date order** restores the original dates, labeled as suggestions.
   Checked items remain available for undo. Completion moves keyboard focus
   to the same place among the remaining rows, or to Completed at the end.
   Undo follows the reopened row. No ordering preference is saved.

The rules and brief coaching live in [agenda.mjs](../../kit/src/agenda.mjs).
Run `node kit/make-agenda.mjs` to regenerate the ordered rules and labels in
HomerDomain. The grouping implementations run independently. The guide tests
check the generated source and both suites read the
[shared examples](../../schemas/vectors/agenda.json). No new event, database
table, file field, account, permission or network request is involved.

## Privacy and time

The default paper plan retains the original reference dates, the groups and
generic appointment labels. Private names need an explicit choice. The calendar
remains independent. The [calendar review](calendar-windows.md) in both clients
starts with current and future dates. Earlier dates can be included explicitly.
Ordering never reschedules a calendar or a phone notification.

A one-day appointment opens with the optional end empty. Editing the first day
moves the entire appointment. A genuine window keeps its end. Clearing a day
submits an explicit empty value while removing the native date control from
form validation. This matters in Safari, where a cleared date could block Save
with no visible error. Setting a day restores the native picker.

## Evidence and remaining verification

- Both runtimes check the same 16 examples, including leap day and open dates.
  The guide also checks 700 combinations of method, day and progress, then
  runs the embedded script with a keyboard and focus test adapter.
- Native unit tests exercise position after a mark or undo, an appointment that
  spans today, conflicting elevators, priority changes, a broker and an open
  demand. The isolated GRDB rehearsal loads the plan after each command and
  compares calendar entries and the original schedule after undo.
- In local Safari at 320 × 600, a Seattle rental with only pickup set had five
  undated tasks. Completing transport focused access. Undo in date order focused
  transport. The access and parking tools opened from the relevant rows.
  A December 28 lift conflicted with December 31 pickup. Rescheduling to
  December 31 restored three preparations and all 17 checks. Moving it earlier,
  creating a December 29–31 window, then clearing its end retained December 29
  and the previous window. **Check access and dates** replaced the room prompt.
- Safari checks used the accessibility tree. The screenshot surface did not
  show page content. The separate [device exercise](../testing/ios-rehearsal.md#four-days-before-pickup)
  still needs a simulator or phone, including larger text and VoiceOver.
  No field test with residents has been claimed.
