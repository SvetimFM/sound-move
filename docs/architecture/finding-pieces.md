# Find and keep a place in a long inventory

Release checks B2153–2196 · [Guide directions](../../kit/README.md#find-a-box-or-piece) · [iPhone search](find-a-box.md)

A friend calls out **007** at the truck. It could mean the household’s
Box 07 or a sticker on Item 173. **Find a box or piece** looks for the
household tag. **Find a mover sticker** looks for the number printed by
the carrier and preserves leading zeros. The two lookups can disagree.
Check the physical piece before recording anything. Search and page
changes create no movement or condition record.

In **Try an example → Find missing chairs**, a reader who puts
`B-003` in the household search sees no result. The empty result now
names **Find a mover sticker** if it is available on the page. That
field stays empty until the reader enters a code. Use `B-003` to reach
the six chairs, then `B-03` to reach the carton of cookbooks. The
record still shows four of seven received. The [practice tour](../product/try-homer.md)
and [tests for both searches](../../kit/test/piece-flow.test.mjs) cover
the distinction with a small list and with multiple pages.

## What one page means

The offline guide keeps up to 16 lines available at once on **Belongings**
and **Truck**. One line may represent six chairs. The truck total covers
individual pieces in the whole load. The result count covers all matching
lines and pieces. The range shows which lines and how many pieces are on
this page. A group stays together even when a room spans several pages. For up to 16 lines there is no page menu.

**Belongings** keeps rooms in first appearance order and preserves each
room's original order. A room can appear on more than one page. The room
heading, count action and add action belong to that room on each page.
**Truck** keeps the shipment order, including lines kept off the load or
awaiting a review of conflicting evidence. A count belongs to pickup or
delivery. A different list never changes the actual move stage.

### Reading and changing a result

- Enter a name, room, tag or combination. Search always considers the
  full list. Press Return to reach the first visible match or the empty
  explanation. A new filter starts at the beginning. Previous, Next and
  the page menu keep that filter.
- When a check still qualifies, keep the visible line in place. When it
  drops out, move to the result now at its former position or to the
  last remaining result. With none left, focus the explanation. This
  applies to a group count, a quick check and a packing mark.
- Save a correction or addition on **Belongings** to see the revised
  line. A search or packing filter that hides the saved line clears. On
  delivery and at home a moving piece goes through the existing
  [unpacking review](unpacking-at-home.md). The original room list and
  **Find what arrived** maintain independent searches. If a new entry
  is hidden by a sticker or room query, the arrival review clears that
  query before it selects the new entry.
- An exact mover sticker jumps to its current page. An unrelated
  search or pending filter clears only if necessary. A failed sticker
  lookup leaves the list alone. Editing stickers requires the physical
  check. A saved number cannot belong to two lines.
- **Change stage** with an unchecked count reopens the corresponding
  unfiltered work list. Closing the stage sheet or changing the list
  saves no count. A conflict or a group still requires the reviewed flow.
- A list deletion shows the next result or the final remaining result.
  Deleting the last item returns to the page heading. The existing removal
  screen names the records that will be lost before confirmation.

## How the pieces fit together

1. [Pages](../../kit/src/pages.mjs) builds one ordered index and maps IDs
   to source lines for the active revision. The packing warning and
   [truck summary](working-at-the-truck.md) still see all the records,
   including the final page. The separate arrival decision stays with
   its original pickup. The renderer receives an ordered slice of IDs.
2. [Finder](../../kit/src/finder.mjs) runs the existing tag rules and
   matches before slicing. It stores the text, pending or separate filter,
   first position and neighboring result only in the active view. The
   source file, calendar, registry checks, device transfer and print
   choices acquire no new fields. Loading a new copy clears the context
   even if its IDs match. Leaving the page clears search fields.
3. [List pages](../../kit/src/piecepages.mjs) bounds explicit page
   requests, locates the target by identity and counts whole groups. A weak
   map associates each issued control with the current render, record,
   page, list mode and action. The event must still belong to that
   visible owner. A checkbox must also start at the saved value and change
   exactly once. A delayed press has no authority after the list changes.
4. [The application](../../kit/src/app.mjs) checks the actual active
   layer before handling clicks, form submissions and marks. It restores
   the selected page or checkbox on a refused change. It validates the
   new move before replacing the old one. A full edit redraws the active
   screen. A search or page turn replaces only the list fragment on long
   inventories. The search and result announcement stay mounted.
5. [Printing](printing.md) reads the reviewed move directly with the
   selected disclosure choices. Filtering, an empty result or a final
   page never trims the output. In the 247-line example one donated line
   leaves 246 moving labels. The default truck sheet omits personal names,
   contents, notes and sticker numbers.

## Measurements

Use `node kit/test/measure-pieces.mjs` in the repository root. The
ordinary workload uses labels Archive 1 through Archive 1000, assigned
to eight rooms, with one loose piece per row. The figures compare the
initial UTF-8 markup for a dirty plan in pickup mode with the same
workload before pagination at `3507ad12`. A control is a button, input,
select, text area, link or summary, including those in a disclosure.
No time, memory, screen reader speed or scroll distance is inferred.

| Lines | Rooms | Screen | Earlier bytes | Current bytes | Earlier controls | Current controls |
| ---: | ---: | --- | ---: | ---: | ---: | ---: |
| 247 | 8 | Belongings | 379,380 | 37,866 | 1,033 | 99 |
| 247 | 8 | Truck | 275,917 | 37,554 | 783 | 94 |
| 1,000 | 1 | Belongings | 1,473,493 | 39,575 | 4,031 | 99 |
| 1,000 | 1 | Truck | 1,064,311 | 39,295 | 3,042 | 94 |
| 1,000 | 8 | Belongings | 1,480,283 | 39,616 | 4,045 | 99 |
| 1,000 | 8 | Truck | 1,064,311 | 39,295 | 3,042 | 94 |
| 1,000 | 1,000 | Belongings | 2,455,774 | 54,121 | 6,029 | 129 |
| 1,000 | 1,000 | Truck | 1,066,204 | 39,303 | 3,042 | 94 |

The mixed example includes 247 lines with 252 pieces, one group of six,
a sticker, a carton and a warning at the end. Belongings fell from 379,897
bytes and 1,033 controls to 38,344 and 99. Truck fell from 276,165 and
784 to 38,128 and 96. All the examples begin with 16 rendered lines.
The earlier counts included every line. These counts reflect the first
page rendered before further display or search changes.

The limits of fewer than 100,000 bytes and fewer than 155 controls apply
to the eight-room first screen. The line limit applies in all cases. These measurements include
the rest of the screen. Long descriptions, separate arrival histories
and repeated corrections to a single piece can still make one row long.
The full index, warnings, size calculations and printed set still require
work proportional to the move. Search and copy operations run in the
current tab. Closing without saving can still lose a working change.

## Rehearse with a keyboard and phone

Use fictional entries. For the scripted cases run
`node --test --test-concurrency=1 kit/test/piece-*.test.mjs`. The
[adapter](../../kit/test/piece-adapter.mjs) runs the generated script,
tracks element identity, changes and focus targets, verifies the saved
download and reopens the copy. It cannot measure actual layout, native
popups, reading order, printing or speech.

1. At 320 CSS pixels, a wide screen and 200% text, try each orientation.
   Give a room and two labels long names. Use keyboard only, then touch
   and VoiceOver. Check a visible focus ring, 44-pixel minimum targets,
   no horizontal scrolling and logical reading order after each turn.
   A reader should hear the tag and count with the relevant action.
2. Enter 33 lines in one room. Check **Still to pack** and turn to the
   last page. Pack line 33. Expect line 32. Mark 24 and then 17. Expect
   25 and then 18. Finish the remaining lines and hear the empty state.
   Clear the filters and undo one mark. Save, check and reopen.
3. Try the sticker example above. Check the load count before and after.
   Review a partial group at pickup. Change to delivery and correct a
   count. Reopen history and read both observations. Repeat with a
   separate arrival and an unresolved damage report.
4. Leave a report open. Visit urgent help, return and cancel. Keep the
   page, report and totals unchanged. Return to the main truck actions
   and check the company notice, running clock and charge shortcuts.
5. Turn to a deep page and print the labels. Filter to zero results
   and print again. Compare every intended tag, check the private
   exclusions and open another copy. Expect the first page and no text
   from the first household.

Record device, OS, browser, viewport, text size, commit, steps and
outcome. Earlier [Safari work](working-at-the-truck.md#rehearsal-results)
predates the 16-line controls. The new device checks remain open.
