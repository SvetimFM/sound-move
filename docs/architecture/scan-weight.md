# What the phone can tell about a sofa

For the RoomPlan flow
and B1691–1714.

A household has a 7 × 3 × 3 ft sofa. The scan gives an approximate
volume of 63 ft³. Homer keeps an 8% margin on either side and reports
57.96–68.04 ft³. Apple supplies high, medium or low
[confidence in the object category](https://developer.apple.com/documentation/roomplan/capturedroom/object/confidence).
Homer uses 0.95, 0.80 or 0.60 internally to rank suggestions. The size
allowance is a planning assumption. A high-confidence match cannot tell
us how many inches off the scan is. The app names the object type next
to the size and uses qualitative terms for combined inputs. The sofa could have a hollow frame or
a sleeper mechanism. The phone cannot tell what it weighs from that
volume.

## A tape beside the scan

A resident can choose **Feet**, **Inches** or **Centimeters** in the
selection and in a saved scan. Read the 7 × 3 × 3 ft sofa as 84 × 36 × 36 in
or approximately 213 × 91 × 91 cm. Both alternatives come straight from
the same three feet measurements. Compare each side with a tape and
measure the narrowest part of the actual path. No shape or clearance
calculation follows from the bounding dimensions.

[RoomMeasurement](../../ios/Packages/HomerDomain/Sources/HomerDomain/RoomMeasurement.swift)
formats each axis in its recorded order and names it in speech. Whole
centimeters and tenths of an inch are display choices. Neither adds
precision to the original tenth of a foot. Missing sizes and positive
values below the displayed precision have separate descriptions. A new
review starts in feet. There is no preference, extra event, derived
item or field in the saved summary. [Check the units on a phone](../testing/room-scan.md#change-the-scale-without-changing-the-scan).

## What changed

`InventoryCandidateFactory` already multiplied the central volume by
two category densities from `RoomPlanWeightPriors`. The old function
called those pounds `measured` and copied the scan score. Even a unit
test required this label. The revised test keeps the bounds, tolerance,
longest side, category, capture and scan quality checks and exercises
the same object at three confidence levels. Its weight range stays the
same, with method `roomplan_category_estimate` and no numeric
confidence. Those density limits remain rough planning assumptions.
There is no new fitted model or calibration.

## Reading older households

| Evidence still available | How Homer reads it |
| --- | --- |
| Pending scan and an old measured weight | Keep the original range. Show that the estimate used size and the category at scan time. Keep the capture link when confirming. |
| Older confirmed item with an ambiguous measurement claim | Give the weight a neutral inventory description and unknown confidence. Its event may not identify the original method reliably. |
| Separate heuristic with a valid score | Preserve that score, including a weight estimate made alongside stronger geometry. |
| Photo response that says measured or claims household input | Identify the visual source and withhold any borrowed weight score. The method string cannot promote an estimate to a measurement. |
| Household review of both totals | Use the new ranges with a household label and unknown confidence. |
| Quantity changed since sizing | Hide both old ranges until the household reviews that count. An unknown is never added to a total as zero. |

The stored event and the unsaved candidate are the sources for replay.
No database upgrade, backfill or event rewrite is needed. During an
edit the previous weight stays attached to the original estimate.
Changing just a category name does not recalculate a historical range.
For a new basis use **Review item** to set totals or estimate per piece.

## Following the number

1. `InventoryEstimate` checks each original range before dropping a
   questionable score. Both current item projections and preview text
   use those checks. Review and confirmation still check the raw input,
   including private data in a method. An invalid value cannot become
   valid by losing a field. An unfamiliar method has no authority to
   supply display copy.
2. Both stored and guided reviews show each usable unit with its own
   basis and confidence. A single count means the entire line. The
   English and Spanish crew sheets use the same fixed descriptions.
   Text supplied by a packing provider cannot label materials, time
   or a suggested box weight as verified.
3. A manually assigned line can be missing a weight. A carton shows
   a total only when every selected line has a current weight. Known
   contents alone can still trigger a warning. Removing an item
   restores the total for the remaining items. A planned line still
   requires a person to mark it present during the contents check.
4. The minimized packing advice, plan and carton requests have an
   inventory label. A scan cannot recover its old weight score in a
   request, the household totals, an equipment comparison, a saved
   request for extra money or the next move.
5. A mover's stated weight comes from the paperwork the household
   records separately. No scan updates a stated figure, charges,
   payments or decisions. There is no new external disclosure, field,
   upload or inference call.

## Evidence

The revised RoomPlan tests, `InventoryEstimateTests` extensions,
`GuidedSaveTests` and `WeightSourceTests` cover older data,
review, invalid inputs, aggregate and individual displays, request
contents, replay in reverse order, deletion and the next move.
A focused run passed 323 domain tests and 56 database tests with
synthetic data. A test for manually assigned lines also checks that
unchecked planned items do not count. Two
[screen rehearsals](../testing/ios-rehearsal.md#check-a-room-scan-and-a-weight-estimate)
use the existing synthetic room. They still require a simulator run.
The camera, assistive technology and the physical load still need a
person to check them.
