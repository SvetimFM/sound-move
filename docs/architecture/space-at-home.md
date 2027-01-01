# Try a smaller load

Alma wants to move to a studio without deciding today whether to sell her
guest mattress. She can compare several versions of her list and leave
without changing a single record. If she chooses to act, changing a plan
for an item does not arrange collection, storage or disposal.

## Work the studio example

The comparison uses the inventory already entered. The portable
[example](../../kit/test/space-example.mjs) uses these four loose lines.
The ranges are fictional **totals for each line**.

| Room | Line | Count | Space in ft³ | Weight in lb |
| --- | --- | ---: | ---: | ---: |
| Den | Sectional sofa | 1 | 95–125 | 20–90 |
| Garage | Shelf | 1 | 38–50 | 20–90 |
| Bedroom | Guest mattress | 1 | 48–60 | 20–90 |
| Garage | Tools, marked fragile | 12 | 110–130 | 20–90 |

15 pieces in four groups occupy an estimated 291–365 ft³. A studio's
rough band is 150–250 ft³. The smallest excess is 291 − 250 = 41 ft³.
The largest is 365 − 150 = 215 ft³. The midpoint comparison is 164%.
It does not say 64% of the pieces must go.

Try leaving out the sofa, shelf and mattress. Their combined volume is
181–235 ft³. Directly sum the groups still on the moving list. The tools
take 110–130 ft³. The new midpoint comparison is 60%. Putting the shelf
back yields 148–180 ft³. Removing both endpoint estimates from the
original interval as if they varied independently would give the wrong
answer. Removing all four lines leaves no load to assess.

The [iPhone rehearsal](../testing/ios-rehearsal.md#try-a-smaller-load) also
uses a separate five-line demonstration with 270–360 ft³. Its last two
groups are a table and ten boxes sharing one size estimate.

## Interpreting ranges

Both clients use the [same examples](../../schemas/vectors/space-at-home.json).
These low-confidence home estimates come from the existing
[capacity rule](../../ios/Packages/HomerDomain/Sources/HomerDomain/HomeCapacityEstimator.swift).
They have no measured geometry. A larger room count or storage space does
not settle questions about a doorway, turn, loading area or actual layout.

| Bedroom count | Lower ft³ | Upper ft³ |
| --- | ---: | ---: |
| Studio | 150 | 250 |
| 1 | 250 | 400 |
| 2 | 400 | 600 |
| 3 | 600 | 850 |
| 4, also the 4+ choice | 850 | 1,150 |
| Recorded count ≥5 | 1,150 | 1,500 |

A missing choice means the household can compare volumes without a
capacity verdict. A trial never records bedrooms, floor area or storage
facts. Recording a home size on the phone uses the separate
`home.size_set` action. The bedroom band also supplies a rough area
range, marked `size_band`, which stays out of the capacity math.

- A load whose upper end is at or below the lower capacity is within
  the estimate. This still calls for checking large pieces and entrances.
- When the load's low end reaches the top of the capacity band,
  preserve the existing conservative category. At equality show
  “At capacity or up to … over.” At a positive difference, show the
  excess range. Avoid losing an excess of 0.01 ft³ to display rounding.
- Any intervening overlap may be tight. Round the midpoint ratio only
  for display. A percentage is neither the decision boundary nor the
  probability of fitting.

## Recording either home

The iPhone move overview keeps urgent actions, warnings, help and the
active crew ahead of **Will it fit?**. The shortcut needs at least one
inventory line and two distinct homes in the planning stage. The room
list also keeps the link when every item is set aside. A trial can start
without recording a size.

Open **Home sizes** inside **Make everything fit**. Choose **Moving
from** for a reference or **Moving to** for the destination. Pick one
bedroom band and check the garage, basement or attic and rented storage
switches. The preview includes the derived floor area and its source.
Only the destination bedroom count sets the capacity for this move.
Cancel or skip to leave both homes alone.

The [edit](../../ios/Packages/HomerDomain/Sources/HomerDomain/HomeSizeEdit.swift)
keeps the chosen home and its role together. A change to storage alone
keeps a prior bedroom count, including a count above the visible 4+
band. It preserves the original floor area. An explicit change of
bedroom band updates a previous band-derived area. A separately entered
area and its method stay intact. Unchanged settings produce no save.

A home belongs to the household and can be reused on multiple moves.
Before a save the editor states how many moves share this home.
The in-memory [review](../../ios/Packages/HomerData/Sources/HomerData/HomeSizeTicket.swift)
keeps the actual set of move identities and the latest size event for
the selected home. The transaction compares those facts again, checks
the stage and home projection, appends one ordinary `home.size_set`
event and reads the applied record before commit. It rejects an
identical-looking newer decision. An unrelated edit at the other home
does not invalidate this one. The trial, guide, sync format and generic
question for a mover require no extra property fields.

See [editor examples](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/HomeSizeEditTests.swift)
and [real store checks](../../ios/Packages/HomerData/Tests/HomerDataTests/HomeSizeTicketTests.swift)
for B2129–2152. Exercise `HomeSizeEditTests` and `HomeSizeTicketTests`
alongside the suites below. Repeat the two-home phone rehearsal for
touch, speech and synchronization.

## How a trial works

The [phone review](../../ios/Packages/HomerDomain/Sources/HomerDomain/SpaceReview.swift)
counts undecided and moving groups. One group range covers all of its
pieces. A linked box label adds no further size. If a group size is
missing or no longer applies to its quantity, leave its total unknown.
Indicate the affected count and the rooms with entries. Room coverage
does not establish that each room was completely recorded.

The [portable review](../../kit/src/space.mjs) uses the same quantities
and measurements as Equipment & help. A numbered box is itself a line.
An entered whole-line volume replaces that part of the rough name-based
estimate. A missing weight cannot erase an entered volume. Distinguish
entered volume from the fallback and show any gap between quoted box
counts and the boxes currently listed. No extrapolation fills that gap.
A client can only account for the information on its own list.

The original brief suggests
ranking by size. Because the volume already includes quantity, use the
midpoint once. Apply multipliers of 1.5 for garage or storage, 1.25 for
a similar name after the first by identity, and 1.25 for the words
“guest” or “spare”. The phone uses category plus the last noun and
structured room kinds. The guide has no furniture category or room kind.
It uses the final word and room text. These are clues. Neither client
merges two similar-looking lines or infers personal importance.

The proposed trial appears only with a chosen size and a load whose upper
estimate exceeds the lower home band. Try at most three eligible lines
in rank order and stop at the lower band or with one line left. Exclude
fragile, packed, specially handled or unclear groups where recorded.
The phone also excludes approximate counts and high-value pieces.
The guide requires entered weight and volume for automatic suggestions.
The resident must start the experiment explicitly. A manual selection
takes precedence, can include the last piece and always applies to the
whole group. Labeled, linked and physically handled pieces need their
original records checked first. A plan can be changed back later.
Restoring an undecided line to the moving list chooses **Take it**.

## Save boundary

1. Show the active list, the trial, what leaves and what returns.
   Unanswered plans block saving. A return explicitly puts the line
   back on the moving list. The offer and its quantities stay intact.
2. On iPhone, the in-memory [ticket](../../ios/Packages/HomerData/Sources/HomerData/SpaceTicket.swift)
   covers the household, move, homes, items, rooms, box links, packing,
   custody, paperwork identities and latest targeted disposition events.
   Recheck in the same database transaction that will write the
   `item.disposition_set` events. Reject another move sharing this
   origin, a changed list or a newer decision even with the same label.
   Verify the latest events and complete item projection before commit.
   A failed second change rolls back the first and its pending sync.
3. In the guide the opening plan and its original contents must still
   match. [Controls](../../kit/src/spaceview.mjs) belong to their
   exact render. Search and review show at most 12 rows at once.
   Choose each destination on the way to the final page. Apply changes
   to a validated copy. Check the resulting item decisions, piece total
   and both endpoints against the preview. Existing cost comparisons can
   be flagged for rechecking by the normal edit path. Save a fresh copy
   to retain changes after closing.
4. If a mover already gave an estimate, ask for the revised inventory,
   services and price in writing. The generic question has no labels,
   dates, company names, addresses or prices. No message, print,
   download or arrangement results from running a trial. There are no
   new stored fields, network lookups, telemetry or model calls.

## Checks

| Bars | Repeatable check |
| --- | --- |
| B2081–2092, B2123–24 | [Range tests](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/SpaceRangeTests.swift) and [guide arithmetic](../../kit/test/space.test.mjs) cover 26 boundaries and all 208 subsets of three lists. |
| B2093–2106 | [Phone choices](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/SpaceReviewTests.swift) and guide arithmetic cover first proposals, unclear sizes, returns, packing and partial lists. |
| B2107–2117 | [Database tests](../../ios/Packages/HomerData/Tests/HomerDataTests/SpaceStorageTests.swift) include a second-write failure, identical-looking newer choices, a changed home and another move at the same origin. |
| B2118–2125 | [Distributed script](../../kit/test/space-flow.test.mjs) runs the studio trial, hidden and stale controls, file reopen and restoration. The long-list case checks rendering and changes on 1,000 lines. |
| B2126–2128 | Run [the guide and release checks](../testing/seattle.md) and [device exercises](../testing/ios-rehearsal.md#try-a-smaller-load). A script event adapter cannot exercise a screen reader or show whether the keyboard hides an action. |

Run `node --test --test-concurrency=1 kit/test/space*.test.mjs` at
the root. In HomerDomain use
`swift test --filter 'SpaceRangeTests|SpaceReviewTests'` and in HomerData
use `swift test --filter SpaceStorageTests`.
