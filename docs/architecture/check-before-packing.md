# Check before packing

Two decisions can easily get mixed up. A household wants a reliable list
of everything it owns. A person preparing a box needs a narrower list of
what can go in that particular box. Nobody can make the second decision
from an item name. Homer can interrupt a packing suggestion long enough
for someone to check.

## One kitchen and a garage

1. Bring in a list with six mugs, a paint brush, paint, a potted plant,
   keys and medicines on the same line, a plant stand and a box
   described as holding a hissing battery. Use fictional data for a
   rehearsal. No actual hazard or camera is needed.
2. Read the urgent action first. Check which lines need attention and
   why. The ordinary brushes and stand should stay in the regular flow.
   Use the language switch and ask the mover for written restrictions.
3. If the actual item is paint, ask about both shipping and local disposal
   as applicable. The county directory answers a different question from
   the carrier. Opening it starts a blank lookup. Going back keeps the
   chosen language and the original review.
4. If a name or disassembly note is wrong, correct the original. A note
   can be cleared even if it came from the older 500-character field.
   New edits use the 200-character correction format. The prior record
   stays in household history. A correction never retires outstanding
   measurements or counts as a disposal or a handoff.
5. Plan boxes for the remaining pieces. Record actual contents, partial
   counts, separate packing and earlier receipts accurately. Keep any
   valuables and private information off external labels. Confirm any
   exclusions, declarations, restrictions and handling directly.

When other people help with loading, use the [helper handout](helper-handout.md).
Names, reasons for a hold and decisions about what to keep back belong
on the household side of the review.

## Information boundaries

| Surface | What the person sees | What changes |
| --- | --- | --- |
| Before setup | English and Spanish questions, official links and local disposal help | No inventory access, save, personalization or network call on opening |
| Offline guide, Belongings | Reminders by the tag number of a moving piece or box, including an individual check | No extra fields in the move or selection in the supplied printout |
| iPhone, Rooms or Packing | Separate item or box count, reasons, private names on request and a path back to corrections | Advice exists in memory. Revealed names collapse on losing the active scene |
| iPhone item guide | A possible exception takes precedence over ordinary packing instructions | No packing advice request for such an item. No packing request includes disassembly notes |
| Local and optional online plans | The person sees the excluded scope separately from eligible items, editable groups and fit warnings | A held item cannot be added to an automatic carton by an edit. A saved plan binds to its original scope |
| A box already on the list | Check the label text as well as linked inventory. Keep the manual record available | No automatic unlink, transfer, disposal, receipt, photograph or safety certification |
| Camera review | A possible exception in the original, the draft or a suggestion pauses the camera path | A matching reply drops the queue and pending prompts. The user still controls which descriptions or existing view to keep |
| Crew handout | A partial list when an item or carton needs a separate decision | The clue, matching note and held entry stay off the handout. Resolve exceptions directly before loading |

A private move file still contains the original inventory names. The
browser can intentionally print those names in the **plan** or an
explicitly detailed label. Use the separate **Print general checklist**
inside this tool for a blank public copy. Turn off browser headers and
footers if file paths must stay private. The website behind a link can
receive normal connection information. No pasted inventory or inferred
category is placed in its address.

## How it works

- `kit/src/packingwords.mjs` owns the English and Spanish wording, links,
  fixed cues and neutral accessory phrases. Run `node kit/make-packing.mjs`
  for the Swift table. A byte comparison in the test suite rejects drift.
- `packcheck.mjs` and `PackingAttention.swift` normalize compatibility
  characters, case and combining marks, split words and look up phrases
  by the first word. A specific accessory clue consumes just that phrase.
  The next product and the note are checked independently. Match order
  puts urgent help first. Multiple clues can point to the same item.
- The iPhone also recognizes the household’s existing valuable flag
  and looks at disassembly notes locally. Neither exists in the smaller
  browser inventory. Linked items roll up to their existing carton. A
  disassembly note never becomes an explanation in the public tool.
- `PackingSelection` keeps the original scope, eligible pieces, exceptions,
  room identities, packing role and dates together. `BoxPlanner` restricts
  additions, splits and merges to eligible pieces. `BoxLabelPlan` checks
  freshness, request identity and label numbers before commit. This check
  leaves original ownership and condition evidence intact.
- `PackingBasics` varies with responsibility, recorded dimensions and
  type. Equipment and screens need manufacturer instructions. The volume
  heuristic excludes furniture, appliances and lines categorized as boxes.
  It can overlap with existing cartons. It never counts actual boxes or
  certifies a lift or fit. Room completion keys survive changes in wording.
- `BoxPackingSession` checks the original box and keeps a local index of
  exceptions for draft selections. `CartonRun` serializes recognition.
  A reply with a possible exception wins over a late Finish or Pause.
  Previously sent frames cannot be recalled. Detection here only covers
  some words in descriptions. A camera may miss or misidentify anything.

These are English and Spanish reminders. Negations, other languages,
abbreviations, brands, euphemisms, absent descriptions and recognition
errors can all mislead. Matching a name never identifies a substance or
authorizes shipping, handling or disposal. A missing match provides no
clearance. No claim about the physical state of an item follows from a
screen, an edited name, an unanswered question or a completed checkbox.

## Verification

See B917–946.
Run the following from the repository root.

```sh
node --test kit/test/packcheck.test.mjs kit/test/bundle.test.mjs
swift test --package-path ios/Packages/HomerDomain --filter 'Packing|Carton|BoxPlanner|CrewBriefing|OpeningPlan'
swift test --package-path ios/Packages/HomerData --filter 'Carton|PackingReminder|OnlineTools|SeattleSizing'
```

- **B917–926 and B938–944** use the [shared expected cases](../../schemas/vectors/packing-attention.json),
  `PackingAttentionTests`, `packcheck.test.mjs` and `bundle.test.mjs`.
  They check 302 explicit cases, every phrase, mixed labels, a thousand
  records, long and unusual strings, public links, tag summaries,
  independent print output, focus state, closure and file round trips.
- **B927–936** use `PackingSelectionTests`, `CartonDecisionTests`,
  `CartonRunTests`, `PackingReminderStoreTests`, `PackingMaterialsAggregatorTests`
  and `SeattleSizingTests`. These exercise the planner and storage paths,
  manual decisions, nonempty and all-held scopes, a multi-view queue,
  stale selections, corrections and replay. An intentionally malformed
  supply range cannot inflate a valid shopping list.
- **B937, B941–942 and B945–946** include the real Safari file rehearsal
  on December 28, 2026. A fictional seven-line bilingual paste produced
  three reminders. A single tag had two reasons. The stuffed dog and
  plant stand stayed ordinary. Language, nested county lookup, Escape,
  focus return, a clear-tab reset and the generic print preview were
  checked. The US Letter preview used two pages in each language.
  Dark layouts were inspected at 320, 375 and 1024 CSS pixels. Print
  dialogs were cancelled. No jobs were sent.
- [The iPhone rehearsal](../testing/ios-rehearsal.md#check-before-packing)
  lists the remaining interactive checks. A build or unit test cannot
  verify VoiceOver, camera behavior on a phone, hardware performance or
  a real crew’s handling of a shipment.

## Sources and maintenance

Reviewed December 28, 2026. Recheck the official pages and the
[separate county schedule](king-county-cleanout.md) before distributing
an update. Use the authority for the actual route and product.

- Washington’s [Utilities and Transportation Commission moving guide](https://www.utc.wa.gov/MovingGuide)
  describes protections, paperwork and exclusions for Washington moves.
  For interstate shipments, [FMCSA’s liability and hazardous materials guidance](https://www.fmcsa.dot.gov/protect-your-move/how-to/subpartB)
  explains the need for advance disclosure and special treatment.
- [Seattle Fire](https://seattle.gov/fire/safety-and-community/lithium-ion-battery-safety),
  [its personal device safety memo](https://seattle.gov/documents/Departments/Fire/Business/CAM1200-LithiumIonBatterySafety.pdf)
  and [AlertSeattle](https://alert.seattle.gov/hazmat/) inform the urgent
  exit and emergency prompts. The guide gives no repair or shipping method.
- USDA APHIS distinguishes [plants and soil](https://www.aphis.usda.gov/plant-pests-diseases/hungry-pests/how-stop-them/think-you-move-plants-or-soil)
  and [pets traveling between states](https://www.aphis.usda.gov/pet-travel/state-to-state).
  Destination requirements and mover acceptance need separate checks.
- [Washington’s medicine return program](https://doh.wa.gov/you-and-your-family/safe-medication-return)
  and [King County’s household hazardous waste directory](https://kingcounty.gov/en/dept/dnrp/waste-services/hazardous-waste-program/household/disposal-facilities)
  are for disposal questions. Medication and equipment needed during the
  move require a personal plan with the relevant provider or pharmacist.
