# A first plan with or without a delivery day

Checks B699–718
cover three different needs. Kai is driving a rental and wants a plan.
Morgan knows a pickup day and is waiting for a carrier's delivery window.
A resident at the truck needs to record a demand right away.

## Kai's first minute

Count decisions, including the final save. A date is one entry, regardless
of how many native calendar controls a browser or phone uses. These counts
describe a path through the controls. They do not measure human completion time.

| Starting point | Steps before entering any belongings | Result |
| --- | --- | --- |
| iPhone, no route or date | Choose **First step → Plan my move**, **Rental truck**, review the visible household packing and lower cost choices, then **Make my plan** | Three choices. **Confirm transport, help and equipment** opens the rental desk |
| Guide, no route or date | Choose **Rent a truck**, then **Make my plan** | Two choices. A plan with dates open and rental arrangements available |
| Guide, Seattle to Seattle | Choose **Rent a truck**, expand **Add cities or a date**, paste `Seattle, WA → Seattle, WA` in From, choose **Use both cities**, enter a pickup day, choose **Delivery on … too**, then **Make my plan** | Seven steps. Both dates have independent values. No contacts, items, photos, account or transfer |
| Same route with pickup only | Skip the delivery choice | Six steps. Seattle curb space, sign timing and utilities at the new home, delivery checks and receipts still have open dates |

With four days until pickup the guide leads with transport, building access
and pickup parking. All 16 rental checks are initially incomplete. The
five checks that need delivery become dated if Kai chooses both days.
The native timeline includes the same 16 basic checks and an additional
**Check the delivery time** reminder for the day Kai recorded. Confirming
time, inspecting the delivery and reconciling receipts are separate tasks.
No person, building or company receives a reservation or confirmation.

The guide's rental method does not imply who packs. The iPhone start
shows **Who packs?** and **What matters most?** before creating the move.
On either client, a later comparison can refine the choices. A suggested
next step is never permission to commit, call, pay, book or change stage.

## Date ownership

- During setup, an optional date belongs to pickup. A partial date cannot
  silently become today. The phone starts at **Around this date** and
  offers same-day delivery only for an exact, single, real date.
- A check identifies that day. A different, absent or approximate pickup
  cancels it. Returning to the old day still requires another choice.
  Editing other fields leaves it alone. A draft restored after a fictional
  exercise uses its own dates.
- After saving, there is no link between the two days. A carrier's proposed
  change still goes through the existing review. Neither the end of a rental
  nor a route distance chooses a delivery day. A selected offer can supply
  windows if a day is open. Check which state the offer has in the timeline.
- On iPhone the route summary uses the civil day and year. The plan lives in
  `move.plan_selected` with no chosen offer, driver, budget or placement
  assertion. A same-day start adds one `move.booking_recorded` for delivery.
  The original pickup continues to use `move.created`. The two homes, move,
  any first record and any planned delivery commit together.
- Each command has stable event identifiers. The SQLite writer checks the
  active household, the matching stored events and the active first record.
  A repeat cannot append an extra record to an existing move or undo later
  changes. A refused save leaves the original move intact.
- The guide stores only `profile.pickupOn` and `profile.deliveryOn`. The
  setup checkbox is absent from saved files. All existing file versions
  keep the same format. Only a completed move can be downloaded. Save it
  before closing the tab.

## Shortcuts and privacy

A pasted pair is a suggestion. In a guide shortcut the resident chooses
the two stops with the dates shown, or the displayed states alone without
dates. An incomplete date still permits a report without the unfinished
details. For lists and room counts this choice comes before data entry so
the reviewed counts stay tied to a single move. A confirmed date is visible
in the shortcut. Closing it leaves the original fields untouched.

On iPhone a first charge or release report can keep both displayed dates
or neither. The crew clock shows the dates it uses. These starts do not
record hidden method answers. A household change discards the setup.

## Evidence

- `OpeningPlanTests` covers all method, packing and priority combinations,
  calendar changes, each first record, urgency, changes and the actual rows
  in the private calendar. `OpeningStoreTests` injects a failure on the last
  write, reopens SQLite, changes a date and checks retries after removal.
- `kit/test/opening-days.test.mjs` and `kit/test/bundle.test.mjs` test
  matching dates, approval, list entry, malformed input, example isolation,
  cancellation, reopening, and the actual bundled script.
- Safari, 320 CSS pixels, December 27, 2026 local time. Entered a December 31
  pickup. The delivery option appeared unchecked. Reviewed the pasted route
  in **Bring in a list**, canceled and accepted the two cities. Changing
  pickup to December 30 and back cleared the check. Confirmed it again.
  Exiting **Find missing chairs** restored the rental, cities and both days.
  The saved plan showed **Pickup in 4 days**, transport first, 0 of 16 done
  and zero open dates. Cleared only this fictional setup.
- [Native rehearsal](../testing/ios-rehearsal.md#from-a-blank-screen-to-a-rental)
  covers screen-reader announcements, large type, switching households and
  opening again on a phone. Linking a test app cannot establish those results.
