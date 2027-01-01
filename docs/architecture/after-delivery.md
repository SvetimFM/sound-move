# The household after delivery

An iPhone user who closes a move can open **Home record**, check unfinished delivery, review
the next decision or search the rooms. Closing changes navigation. It never certifies receipt.
The web companion can save placements for iPhone import. Service history, selective inventory
PDFs and phone alerts are native features.

## Keep three questions separate

| Question | Evidence | Effect of correcting the answer |
| --- | --- | --- |
| What arrived on that move? | Original inventory and reviewed condition events | A recount can suspend a card, home reminder or export. The service history remains available for erasure. |
| What is at this home? | Complete received groups and separate destination additions | A room assignment changes the home list. A later purchase has no effect on the old quote, cargo totals or claim. |
| What did we do or pay later? | Confirmed work and private card history | Unknown price, zero and a positive amount have distinct meanings. Service costs stay out of the moving balance. |

A carton does not count again as its contents. A partially checked group remains outside the
room list. A reported damaged group can be recorded in a private home inventory when fully
received. The copy states how many pieces were reported damaged at delivery. A later repair
does not rewrite that history. **Move again** separately requires a resolved report and a new
review of that item.

`HomeAcquisition` adds to the destination home, using an ordinary item stream and a generic
room. Optional private labels and details live on the card. A possible duplicate requires
explicit confirmation. The home, item and optional details commit atomically. A later move
creates a separate copy only from the reviewed selection. An edit or deletion on one home
does not reach a copy already made elsewhere.

## Versions, work and reminders

`move.home_item_recorded` replaces the entire card for one item. `previousIds` names every
version reviewed, while `seriesId` links subsequent edits back to the root. The first card
has no root and an empty predecessor list. Legacy cards without edit links keep their earlier
total ordering. A missing predecessor stops editing. Parallel edits are separate heads, so the
review can display both, require a starting version, then save one confirmed correction.

`move.home_service_recorded` keeps its own predecessor list. When two devices finish the same
planned visit, the root and original due day identify one visit. Its disputed cost stays out
of the known total until review. Independent visits have their own identities. Checking off a
timeline task cannot create a job or charge. Recording work leaves another reminder alone
unless the resident chooses to finish, replace or repeat it. Month arithmetic starts from the
actual completion day and clamps to the last valid day. The proposed date is visible before save.
A correction to earlier work leaves today's care plan alone.

`HomeSnapshot` ties a form to the household, move, phase, item, delivery, checklist marks and
all visible versions. `saveHomeChange` checks again inside the same SQLite write as the entire
batch. A failed service save cannot advance the date. Erasure of one job removes its revisions.
Erasure of the card removes private versions, service entries and related task marks. The original
inventory, handoff, pictures, charges, claims and separate appointments survive. Item removal has
a wider review. Parent tombstones prevent late dependent edits from restoring erased content.
A genuinely independent record created offline before seeing any earlier card has no parent link.
Check the household again after disconnected devices synchronize.

## Local reminders

The phone settings screen is available in **Timeline** and **Home record**. Every choice starts
off. The migration `v21_phoneReminders` keeps three per-move flags in local storage. Sync replay
cannot opt in another device. A household wipe clears these rows. Saving an enabled selection
can [ask for notification permission](https://developer.apple.com/documentation/UserNotifications/asking-permission-to-use-notifications).
Launch, observation, clock changes, incoming sync and opt-out never prompt. Denial leaves the
timeline and iCalendar export available. Revocation pauses saved choices. Turn them off in
Homer to prevent resumption after system access returns.

| Choice | Scheduled days |
| --- | --- |
| Service and home care | The confirmed next service day and manually recorded home maintenance appointments |
| Warranty | The resident-entered end date and 30 days earlier |
| Other dated checklist tasks | Open, dated move tasks, including planning suggestions and appointments |

A competing date suspends booking-dependent reminders. Direct item dates remain independent.
Days are combined across opted-in moves. Use 9 AM in the device zone at the last refresh.
A zone change replaces earlier identifiers at the next refresh. Elapsed times have no catch-up
alert. Homer budgets 45 upcoming days across this installation, leaving space for unrelated
pending requests. Additional days wait for a refresh as the earlier dates pass. The settings
screen reports capacity, failures and permission. No time-sensitive entitlement, sound, badge,
remote scheduling, background timer or location tracking is used.

[Local notification requests](https://developer.apple.com/documentation/UserNotifications/scheduling-a-notification-locally-from-your-app)
receive a fixed title, a generic sentence and a calendar trigger. The opaque identifier is a
truncated digest of the household identifier, day, zone, hour and format version. The system can
see the application's identity and scheduled times. Anyone with notification access may see
the generic message. A tap opens the current list of timelines after the household opens. It
does not embed a path to a person, home or item.

The notification center has one writer. GRDB tracks enabled moves. Revisions invalidate stale
operations, including a system add still in flight. Stale callbacks cannot authorize a different
household or reenable an opted-out move. Cancellation targets only Homer's checklist namespace.
No system API guarantees delivery at an exact time. A disconnected phone cannot know about
remote changes until sync. Check the timeline and original sources before acting on a date.

## A copy to keep or share

Choose a purpose, select individual lines or a room, and optionally include room names, make
and model, warranty, purchase details and serials. Beyond room names, extra detail groups require
a second confirmation. Changing the purpose, lines or fields clears that confirmation. The
default order hides room grouping. Recheck source identities before and after rendering and
withdraw an open preview on a change. Only the selected fields reach the letter-size renderer.
They are prepared in memory without a gateway, photo fetch or original document attachment.

Labels remain free text. Filters cannot recognize every private fact. Inspect the actual PDF,
including any selected serial numbers. The exported PDF has no password and anyone with access
to it can read it. The resident chooses whether and where to send, print or save a copy.
Erasing a record in Homer cannot revoke shared or printed copies.

See [the simulator rehearsal](../testing/ios-rehearsal.md) for the synthetic flow. The package
tests cover rollback, reverse replay, permission races, layout, document text and a 247-piece
inventory. Real notification delivery, permission UI and account transitions still require a device.
