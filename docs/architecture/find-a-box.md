# Find a box or piece

An open carton on the kitchen floor presents three separate questions.
What did we call it? What did we list inside? Which checks did we
record? The mover's sticker and the household's printed box number
are also separate. A search is read-only.

## On a phone

Open **Find a box or piece** from Belongings or the manifest. At the
truck, use a name, room or exact number. Open a linked carton from an
item, or carry the search into **Find box contents without recording**.
Try **Check links** to find repeated numbers, pieces with several
locations, links to items held back and unavailable references. Try
**No linked box** for moving lines without a linked carton. A mark
for separate packing is visible there.

- A carton search matches its own number, description and room. A
  description is a clue. An item search matches the current item
  name and its room. Only membership IDs join an item to a carton.
- The list shows a group once. Every linked carton can be inspected,
  including a second "Box 7". The displayed ordinal is temporary.
  Open the record and compare the QR label, contents and photos.
  A number alone cannot distinguish two such boxes.
- **Read a Homer label** waits for a tap on a detected QR code.
  It looks for an existing ID in the current move. It has no custody
  command. [Recording handoffs](match-a-carton.md) is separate and
  requires a tap or a reviewed batch.
- A checked carton can have six unchecked mugs. A checked mug can
  have a missing carton. Look at the two sets of checks separately.
  Filtering a list never removes a disputed link or resolves a loss.

## In the portable guide

The guide has independent carton and item lines. It cannot show
links that the file never collected. The household search works in
**Belongings** and at the truck. **Find a mover sticker** looks up the
carrier's code separately. If a matching line is hidden, that lookup
clears filters to show it. The user must still count and save.

On a [long list](finding-pieces.md), use the page menu to move through
the results in groups of 16 lines. The tag lookup reaches the same
records from every page. When a mark removes a pending result, focus
follows the next match, the last one or the empty explanation.

In an earlier 320-pixel Safari test frame, the chairs example began with four
of seven received. **Box 02** found only the cookbooks. **B-003**
found the hidden chairs without changing the count. With **Delivery
unchecked** and **chairs comedor**, changing received from three to
four left zero unchecked. Two pieces remained missing and one damaged.
Clearing filters restored two lines, seven pieces. Exiting the example
restored the empty plan.

## Data flow

`MoveBoard` scopes the origin inventory. `TruckListIndex` uses a
single `Reconciliation` to build `BoxFinder` and `StickerIndex`.
The finder groups printed numbers before filtering and builds reverse
membership from the current live cartons. It indexes labels, rooms
and identities once per board. Each search token checks a literal
substring. Drop the view's search state when the move changes.

The separate finder observes the move, builds its index off the main
actor and checks household identity again before presenting it.
A detail points to an ID. It cannot transfer to whichever record
happens to occupy the same list position after sync. No database
column, network request, export field, analytics signal or new event
stores a query.

In the guide, `finder.mjs` works on the current page's rows. User input
changes visibility and accessible status text. It never becomes HTML,
a selector or a regular expression. Exports, printed manifests and
summaries use the complete plan. Changing pages, replacing the plan
or leaving the page drops this temporary state.

## Checks

- [Shared cases](../../schemas/vectors/box-search.json) exercise exact
  tags, Latin accents and other scripts, word order, punctuation and bad
  input. Printed numbers run from 1 to 9999. Sticker spelling preserves
  the distinction between B03 and B003.
- `BoxFinderTests` covers wrong homes, duplicate numbers, conflicting
  membership, missing rooms, stale descriptions, portable tags and QR
  payloads. `BoxFinderStorageTests` exercises two SQLite stores, a cold
  reader, deletion replay and item counts. `SeattleLargeMoveTests`
  checks lookup on a closed 247-piece move with 21 cartons.
- [Guide tests](../../kit/test/finder.test.mjs) include pending-only
  filters, counts and a 247-piece list. DOM test doubles are supplemented
  by the Safari exercise above.
- [Device rehearsal](../testing/ios-rehearsal.md#find-an-item-during-delivery)
  covers the remaining camera, sync and accessibility checks.

To verify a few of the linked pieces at pickup or delivery, see
[Checking the contents](checking-the-contents.md).
