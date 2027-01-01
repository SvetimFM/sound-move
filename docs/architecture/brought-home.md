# Belongings that came home in the car

**At pickup**, “Kept off the load” records a decision about the
shipment. The camera could still be at the old home. **At delivery**,
“I have it at home” records a separate household observation. It
can be true even when nobody has seen the moving truck.

See the [household walkthrough](../product/journey.md#the-camera-came-in-the-car),
[portable instructions](../../kit/README.md#bring-something-home-yourself)
and [decision about differing versions](decisions/0016-belongings-brought-home.md).

## A move you can inspect

The [plain Seattle to Kent copy](../../schemas/vectors/seattle-off-load.json)
and its [protected copy](../../schemas/vectors/seattle-off-load-locked.json)
are fictional test data. Open either in the guide or preview it on
iPhone. Only this test file uses the published password
`Test only - lamps in the reading room`.

| Line | What happened | What to expect |
| --- | --- | --- |
| Camera | Came home separately, then the resident withdrew the check | Off the load. No active studio placement or care date. Earlier room information is still private history. |
| Reading lamps × 2 | Household checked both pieces | Both in Reading room, one care date. Look up B-003 or B-004, including the zeros. |
| Records | A carton checked separately | One carton at home. No inferred arrival of its contents. |
| Chairs × 4 | Two corrections to pickup. Three loaded. Two arrived, including one damaged. One is missing. | One still needs checking. The group stays out of rooms. |
| Desk | Loaded and reported missing | A separate, open loss. |
| Rug | Earlier delivery damage conflicts with the pickup | Keep the submitted $94.32 request, make the discrepancy visible and withhold that line from new demands. |
| Stool | For donation | Outside the shipment and the new rooms. |

**Shipment.** Six expected pieces, four loaded, three received, two
missing and one unchecked. The two damaged pieces are already in the
three received. The rug is one of the three. Its delivery statement
remains part of the shipment record under review.

**Off the load.** Four pieces including the carton. Three of those four
are confirmed at home. The iPhone reports two items and one carton as
separate subtotals. The confirmed total is a subset. Never add it to the
off-load total.

The file also carries a final Seattle service date of April 22, 2027
and a Kent start date of April 19. Both dates and their related tasks
are checked. On import, all four checks refer to the newly created
move. Opening another copy in the same household produces different
local IDs. The importer reads the utility records in a newer envelope
even when a later feature determined the file version.

**After an edit.** Return the lamps to the shipment list. Expect eight
pieces on the shipment, still four loaded and three received. The reading
room and the related reminder no longer appear as current. Reopen the
fixture for another run. Resolving the rug discrepancy on its own leaves
the shipment count at six and makes the original report available for
further review. It does not reopen a submitted claim.

## Where the decision lives

| Layer | Behavior |
| --- | --- |
| [Browser](../../kit/src/separate.mjs) | The guide reduces a sequence for one subject and pickup. The current form compares the visible evidence, selected offer, sticker assignments, room history and shipment count again before editing a copy of the move. |
| [iPhone](../../ios/Packages/HomerDomain/Sources/HomerDomain/SeparateArrival.swift) | A typed inventory or carton key locates the pickup. Each household check records the versions the resident reviewed. Incomplete history, a changed quantity or two concurrent versions suspend the home confirmation. |
| [Shipment](../../ios/Packages/HomerDomain/Sources/HomerDomain/MoveDay.swift) | The same projected line supplies counts, photo history, the claim source, crew selection, the stage review and the room search. A new pickup needs its own check. |
| [Home](../../ios/Packages/HomerDomain/Sources/HomerDomain/HomeRoomIndex.swift) | Room and sticker lookups reuse the load index. A missing placement suspends current reminders. Home inventory and the start of another move recheck the arrival. |
| [Storage](../../ios/Packages/HomerData/Sources/HomerData/HouseholdStore.swift) | One write checks the active household and evidence, inserts the decision, then verifies the actual resulting line. Import verifies every rewritten entry in the same transaction. |
| [Erasure](../../ios/Packages/HomerData/Sources/HomerData/ItemCleanup.swift) | The store follows typed item, carton and pickup links. A transaction-local index keeps long histories from causing repeated reads of all possible children. A delayed check encounters the same removal marker. Independent reports on a removed box stay on file. |

## What the failure tests caught

The database can ignore an insert without throwing an error. The
regression test drops the deletion of the pickup, the first arrival
or its correction in turn. The first implementation lost part of the
history and failed 16 assertions across those three trials. The store
now verifies each deletion marker and rolls the entire transaction back
if one is missing. A separate test removes 360 corrections and replays
them out of order while keeping another item's decision.

On import, verify every record that survived the write. Compare dates
using the saved representation when they differ in memory. Otherwise a
fraction of a millisecond can cause a valid retry to fail. The test
suite includes ignored inserts and both earlier and current file types.

After adding the two new rehearsal routes, the 247-piece debug exercise
terminated twice with signal 10. Splitting its setup into smaller
scenario functions fixed the failure in isolation and in the larger
suite. The four focused storage suites passed 32 tests. The full
storage rerun passed 794, with ten prior environment failures excluded
by name. All 171 targeted domain tests passed. The guide passed 530
tests at this checkpoint. This evidence
covers data and decisions. Device checks are still required.

## Reproducing the checks

The first probe against the earlier code had two shipment pieces and
one camera off the truck. Saving an ordinary **unchecked** note made
the shipment three. An ordinary “missing” entry then permitted a loss
draft for the camera. Four guide tests and both native regressions
failed before the fix. The fixtures also exercise time going backwards,
a replacement pickup and an actual report that must survive review.

| Acceptance plan | Evidence |
| --- | --- |
| B1357–1373 | `SeparateArrivalTests`, `separate.test.mjs` and the [19 shared histories](../../schemas/vectors/separate-arrival.json). Counts, deliberate corrections, untouched evidence, conflicting receipts and blocked claims. |
| B1374–1378 | Home, crew, next-move and schedule checks. Compare withdrawn private dates with the actual generic calendar output. |
| B1379–1386 | `SeparateArrivalStoreTests`, generated fixture suites and the ordinary removal tests. Include ignored inserts, a restart, a queue of dependent erasures and reversed delivery to a second store. |
| B1387–1391 | The shipped script in `bundle.test.mjs`, malformed records, exact sticker search, hidden controls, canceled decisions and protected round trips. |
| B1392–1396 | `off-load.test.mjs` rebuilds the move with real handlers. The storage suite opens both copies and checks two independently allocated imports, actual issues and calendar output. |
| B1397–1400 | A thousand inventory lines, screen projections, fake-sync practice households and the [native interaction script](../testing/ios-rehearsal.md#what-came-home-in-the-car). Actual screen-reader and device behavior still needs the indicated hardware checks. |
| B1401–1404 | Compare both clients, review the schema and rebuild the distribution from clean source. See the working branch verification record for run results. |

```sh
node --test --test-concurrency=1 kit/test/{separate,off-load,bundle}.test.mjs
swift test --package-path ios/Packages/HomerDomain --filter SeparateArrival
swift test --package-path ios/Packages/HomerData --filter 'SeparateArrivalStore|SeattleDemo'
```

The browser harness runs the inline script with a controlled page and
real file bytes. It cannot confirm screen-reader announcements, a native
download prompt or how a hardware keyboard behaves in a particular
browser. Rehearse with the blank offline guide and fictional move.
Do not use this published test password for a household copy.
