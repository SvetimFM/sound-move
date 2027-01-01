# Labeling real room photos for inventory_from_capture

`synthetic-living-room/` (committed, synthetic - see its `notes.md`) proves the eval pipeline
runs end to end. It is not a quality measurement. Real quality numbers need real room photos,
which - like every other task's real-world cases (`packages/evals/corpus/README.md`) - never go
into git. Put them in `packages/evals/corpus-private/inventory_from_capture/<case>/` instead
(gitignored by the repo root's `.gitignore`, pulled or placed there by you, never committed,
never pushed).

## Layout (identical to the committed corpus above, just under `corpus-private/`)

```text
corpus-private/inventory_from_capture/<caseId>/
  input/
    images/*.jpg      the room's photos, JPEG, long edge at most 1568px (same limit the gateway
                       enforces - schemas/ai/InventoryFromCaptureImage.schema.json). Loaded in
                       filename-sorted order, so name them so that order matches how you'd
                       describe them (01-wall.jpg, 02-corner.jpg, ...) if order matters to you.
                       Remove location data (and any other metadata you'd rather not keep around)
                       from each photo before adding it here - the gateway's own image path always
                       strips EXIF/XMP/GPS and every other metadata segment before a photo reaches
                       a model provider (security review M1: packages/ai/src/jpeg.ts,
                       `sanitizeJpegForProvider`), but this corpus is loaded straight off disk for
                       evals, so nothing here does that stripping for you first.
    meta.json          { "roomKind": "<RoomKind>", "roomPlanSummary": <RoomPlanSummary or null> }
                       RoomKind values: living, kitchen, dining, bedroom, bathroom, office,
                       garage, storage, outdoor, other. roomPlanSummary is null when the case has
                       no RoomPlan scan, or a structured RoomPlanSummary object (dimensions,
                       surfaces, objects - schemas/common/RoomPlanSummary.schema.json) when it
                       does; see synthetic-living-room-roomplan/ for a worked example. When
                       present, the gold `expected.json` below should omit any item RoomPlan's
                       own `objects` already measured - inventory_from_capture is expected to
                       skip them (packages/ai/src/tasks/inventory-from-capture.ts).
  expected.json        your ground truth for this room - see shape below.
  notes.md             optional, like every other task's corpus: why this case exists.
```

## `expected.json` shape

```json
{
  "items": [
    { "label": "Blue sofa", "category": "furniture", "quantity": 1, "volumeCuFt": 45 },
    { "label": "Moving boxes, medium", "category": "boxes", "quantity": 6, "volumeCuFt": 18 }
  ],
  "roomTotalVolumeCuFt": 63
}
```

- One entry per distinct item or counted group you can identify in the photos yourself (the same
  "count a group as one entry with a quantity" rule the model itself follows -
  `schemas/ai/InventoryCandidateItem.schema.json`). `category` is one of ItemCategory's values
  (`schemas/common/ItemCategory.schema.json`).
- `volumeCuFt` is your own best real-world estimate for that item (or group, for its whole
  quantity) in cubic feet - a single number, not a range. The scorer checks whether the model's
  *predicted range* actually contains this number (docs/briefs/phase-1c-inventory-task.md:
  "volume-range coverage: the true volume falls inside the predicted range").
- `roomTotalVolumeCuFt` is your estimate for the room's total moving volume. The scorer checks
  whether the sum of every predicted item's range contains this number ("room-total coverage").
  It does not need to equal the sum of the `items` above - a room usually has more in it than
  what you bothered to itemize by hand.

See `packages/evals/src/inventory-scorers.ts`'s `InventoryFromCaptureExpected` type for the exact
shape this is validated against.

## Running it

Once you have at least one case here and `ADAPTION_API_KEY` is set:

```sh
pnpm evals run inventory_from_capture
```

This automatically prefers `corpus-private/inventory_from_capture/` with the real `anthropic`
adapter over the committed smoke case, and writes the aggregate comparison report to
`packages/evals/reports/<date>-inventory_from_capture.md` - commit that report, never the photos
or `expected.json` it was computed from (see `packages/evals/.gitignore` and
`docs/architecture/privacy-and-security.md`). Pass `--candidates adapter:model,...` to compare
specific candidates instead of the router's own default list.
