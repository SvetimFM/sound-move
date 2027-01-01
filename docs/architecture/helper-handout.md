# One copy for a helper

A neighbor will meet you at the truck. You need her to take two kitchen
cartons and leave a desk for a later trip. She needs the right tags and
a warning about the dishes. Keep the household plan, photos and receipts
on your side of the conversation.

## Make the list

1. Count each standalone group once. Give each carton its own number.
   Keep anything that needs a [packing check](check-before-packing.md)
   separate. Compare the physical labels with the tags on screen.
2. On iPhone open **Packing & labels → Prepare a crew briefing**. In the
   [guide](../../kit/README.md#make-a-helper-checklist) use **Belongings**
   or **Truck → Make a helper checklist**. Read the exceptions privately.
3. Pick the kitchen or choose individual jobs. An unchecked line can
   represent a pending decision. Selecting it affects only this copy.
   Confirm one carton as a whole, including anything packed inside it.
   Never add a loose group as well if some of it is inside that carton.
4. Review the copy and its totals in English or Spanish. Match each room
   code to a real room with your helper. Confirm what stays behind and
   who handles anything missing from the list. Check any names or notes
   you choose to add. Anyone with the copy can keep it.
5. Print or share the text. In a browser, disable print headers and footers
   to keep the file path private. On iPhone a PDF preview is available
   before opening the share sheet. At pickup and delivery, use the separate
   truck records to document what actually happened.

No step changes a shipment, clears a safety concern, signs a contract,
records custody or proves delivery. The list can be incomplete and can
go out of date. Confirm handling, weight and placement in person.

## What a helper sees

| Detail | iPhone | Free guide |
| --- | --- | --- |
| Loose pieces | Group quantity, category, room type and code, current group estimates with method and confidence if available | Printed tag, group quantity and room code |
| Cartons | Number, room type and code | Number and room code |
| Handling | Fragile, possible heavy group, suggested loose order | Fragile as marked on the individual tag |
| Extra choices | Loose names, custom room names, short disassembly notes and a supported US destination, separately | Loose names and room names, separately |
| Transfer | Plain text or US Letter PDF in one activity | Plain text or printable page |
| Labels | 4 × 6 inch PDF with an opaque box QR, number, room marker and fragile warning | Number, group count, room code and fragile mark. Detailed labels have a separate opt-in |

The street option omits unit, coordinates and all pickup details. A
missing or unsupported destination has no switch. Both editions omit
box contents from the helper list. The guide’s optional detailed
**labels** can show contents. Never assume those labels are private.
User-entered text is left in the original language. Pattern checks can
miss secrets and can also hide innocent words. The plain defaults
prevent every entered name or note from appearing unless selected.

## How it works

### iPhone

- `MoveBoard` scopes the move and its homes, rooms, pieces and cartons
  to one owner. `HouseholdStore.helperBoard` checks the active household
  and wipe state in the same read. `CrewList` builds one private view
  of the eligible work and omissions using that snapshot. Pickup counts,
  corrections and later activity come from `Reconciliation`.
- A linked group appears only through its carton. The group’s fragile
  mark carries through. Duplicate numbers, duplicate or missing links,
  ambiguous room markers, review holds and a record of pickup or delivery
  can remove a job. An undecided group requires the household’s explicit
  choice. After loading the handout closes for that move.
- `DescribedPieces` handles a second case. A partial set recorded by
  description alone can say “4 × Blue mug” when six mugs remain in the
  inventory. An exact name match holds the loose line and asks the
  household to verify the carton. A conflict such as unmarked fragile
  contents stops the carton too. No inferred remainder is entered.
  Spelling changes and arbitrary descriptions can defeat matching.
- Loose groups sort by current upper weight, upper volume and a stable
  tie break. The quantities are group counts. The weight is already a
  group range. Never multiply it again or infer a loaded carton weight.
  A mixed room subtotal appears once on its first loose line. Cartons
  follow in room groups with ascending numbers.
- A five-character room code derives from a room ID, so renaming or
  adding a room leaves printed codes stable. Ambiguous codes are held.
  A code is visible and reusable across copies. It has no authority.
  `BoxLabelContent.reviewed` and the public text use the same marker.
  The QR contains only an opaque box reference. A successful scan
  still requires a local match and a separate custody decision.
- `CrewText` checks individual fields and normalized text for unsafe
  input, private patterns, unsupported characters and packing concerns.
  `BriefingReview` authorizes one immutable `CrewHandout`. Its preview,
  plain text and `CrewHandoutPDF` use that same value. At approval
  the store is read again. A changed basis, missing owner, replaced
  preview, consent change, background transition or cancellation ends
  the review. A fresh choice is needed before another transfer.
- PDF generation runs outside the view. A group heading stays with
  at least its first job and repeats on subsequent pages. A job stays
  on one page. Failures leave the text path available. `HelperActivity`
  uses a distinct in-memory payload per sheet. The operating system
  or receiving app may retain bytes after handoff. Changes in Homer
  cannot recall a transferred copy.

### Browser

`handout.mjs` starts from `cargo` and the quantity and condition
records. It selects only eligible remaining jobs in planning or pickup.
A packed loose group or exact possible name overlap starts unchecked.
Check both rows physically. A carton matching an excluded group, missed
fragile mark or pickup discrepancy stays out. There are no durable
contents links in this format. Homonyms can require manual review.
A room code uses the lowest tag associated with that exact room name,
including tags that are outside the current selection. Check existing
labels after changing a room or tag. The codes belong to this guide,
independent of iPhone IDs.

The private choices live in the modal. A new book object or changed
selection basis makes the copy unavailable. `copy` returns only the
chosen fields. Print preview, the print shortcut and text rendering all
use it. An empty or stale print target explains the problem. The private
plan never substitutes for it. A clipboard refusal selects the checked
text for manual copying. Text copied to a system clipboard can be read
elsewhere. No inventory, evidence, booking, file or preference changes.

## Verification

See B947–976
and the [iPhone rehearsal](../testing/ios-rehearsal.md#one-carton-for-a-helper).
Run these checks from the repository root.

```sh
swift test --package-path ios/Packages/HomerDomain --filter 'Crew|BoxLabel|BoxQRCode|LoadOrder|PieceCount'
samples=$(mktemp -d)
HOMER_TEST_BRIEFING="$samples" swift test --package-path ios/Packages/HomerData --filter 'BriefingStore|CrewHandoutPDF|BoxLabelStorage'
python3 scripts/check-carton-label.py "$samples"
node kit/build.mjs
node --test kit/test/handout.test.mjs kit/test/bundle.test.mjs
```

- **B947–962 and B974–975** use `CrewHandoutTests`, `CrewBriefingTests`,
  `CrewReviewTests`, `BoxHandoffTests` and `PieceCountTests`. Check
  loaded, withheld and corrected groups, duplicate labels and links,
  partial contents, mixed private choices, missing sizes and malformed
  text. Rehearse the same choices with and without a supported address.
- **B963–969** add `BriefingStoreTests`, `CrewHandoutPDFTests` and
  `BoxQRCodeTests`. Verify two independent previews, a pickup during
  review, unchanged inventory and 91 jobs on a multi-page printout.
  The explicit sample directory receives only fabricated test fixtures.
  PDFKit checks bounds, text and metadata. A separate Python check
  uses `pdftoppm` to read the QR directly from clean page pixels at
  144 and 216 dpi. This checks orientation and payload in both languages.
  Physical labels still need a real camera and printer.
- **B970–976** use `handout.test.mjs` and the shipped-script tests in
  `bundle.test.mjs`. Check 1,000 tags, stale and empty choices,
  print cancellation, the browser shortcut, denied or late clipboard
  results, page exit and byte-identical household data.
- On December 28, 2026 the local guide ran in desktop Safari with the
  **Compare quotes** example. From the private selection, Command-P
  showed two loose pieces and two cartons on one Letter page, without
  the private names. Cancel preserved the choices. Removing the table
  and adding loose names showed one lamp and two cartons in Spanish.
  The kitchen filter showed just two cartons with a partial-list warning.
  Escape returned focus to the launch button. Reopening from Truck
  cleared both name choices. Dark Safari layouts at widths 375 and 320
  showed the English selector and Spanish review with reachable controls.
  Safari can add the document path to the page independently of the
  handout. The guide warns before print. Both dialogs were cancelled.
  Clipboard tests used a substitute. No copy was sent.
