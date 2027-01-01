# Inspect two condition photos

## At the truck

During pickup use **Before photo or pickup note** for a detail such as a corner,
foot or handle. Saving a before photo leaves loading unchecked. If the crew has
loaded the piece, use a pickup record. At delivery, open **Condition, loss or
photo**, or **Count pieces or add a photo** for a group. Choose a new picture
and compare before saving. **Cancel** leaves the draft out of the record.
**Not checked** lets you keep a photo for later without recording receipt.

Check the labels on both pictures. A library picture can be much older than
its save time. A group of six chairs has one line. Make sure it is really
the same chair, side and framing. Choose a third of the frame, zoom or use
the arrows. Both pictures move by the same fraction of their own frame and
retain their original proportions. Use **Earlier** and **Delivery** to look
at one picture at a time. **Reset view** returns to both whole pictures.

Only if the views correspond, confirm that and tap **Check on this device**.
A suggestion points to a place to look. It cannot identify damage or decide
when something happened. A reflection or a shadow can be enough. It can
miss marks at the edge, fine scratches, color changes, broad damage or
anything outside the photos. Always check the whole piece in person.

Close the comparison. Write down what you can actually see and select a
status or count. A changed loss still needs its own confirmation. If the
current delivery photo shows the mark, explicitly choose to reuse it on the
new damage report. The photo keeps its original time and digest. Earlier
checks and corrections stay in history. Inspect the saved pair later from
the truck or **Issues → Review photos and condition**. Selecting exhibits
and including personal notes in the claim remain separate choices.

## Boundaries

- `ConditionPhotoIndex` checks household, move, original home, room, media
  kind, subject ID and type and observation role. A pre-load and a loading
  photo both have the pickup point, so the role matters. The current run
  of a report can reuse a photo through a note correction. A different loss
  normally ends that run. A selected old picture never fills in for a missing
  new one. If two offline devices use a picture for conflicting subjects or
  roles, exclude it from both comparisons and claim evidence.
- `ConditionPair` binds the current review, both source identities and, for
  a temporary photo, one immutable picker or camera selection. The choice
  goes stale after a new correction, changed counts, phase, selected mover,
  attachment, subject, move or household. An unrelated room photo cannot be
  pulled in. GRDB rechecks the review against a single snapshot before and
  after reading. The screen follows the current selection and clears images,
  hints and consent on invalidation, dismissal or loss of scene activity.
- `InspectionPhoto` bounds inputs to 50 MiB, 32,768 on an axis and 120 million
  pixels before asking ImageIO for a transformed preview no larger than
  1,536 on its longest side. The view preserves orientation and color.
  A file on disk must match the encrypted record, size, digest and file
  identity. No automatic download, new household key, file repair, camera
  permission or library scan. The operating system can fetch a selected
  library asset to fulfill a user's picker request. The comparison itself
  has no network path. A missing or inaccessible photo still allows a note.
- `PhotoInspection` is a deterministic visual aid. It runs on demand, uses
  no learned model, sends no image or derivatives to the gateway and has no
  output on the ledger. It leaves the proposed online `compare_condition`
  task unimplemented. No suggested text, scores, outlines or crops enter
  claim packets. A human's separate condition entry remains the source.
- The `ConditionEdit` transaction rechecks the live evidence, subject and
  phase before committing. Explicitly keeping the existing delivery photo
  is offered only for a newly reported damaged piece or changed damage
  counts with a compatible prior photo. A different selection or count
  cannot silently carry that choice to a new report. Ordinary edits to the
  same report keep the current photo under the existing correction rules.

## Saving while another phone checks the truck

See B1141–1168. Jo starts editing
a report for six chairs. A new server timestamp arrives for the original
report. The editor can continue. If Alex corrects the damage count,
changes the claim amount, or reassigns the carton while Jo is writing,
the new decision needs a fresh look. Checking a different lamp leaves
the chair review alone.

`ConditionReview` keeps the displayed line. Compare its actual subjects,
counts, receipt or loss, offer, device times, roles, source references,
phase history, remedy and value, ignoring only server receipt time in
temporary comparisons. Records still contain their server timestamps.
Recheck the active household and the latest board in the writer
transaction. Confirm that a new check, including any associated custody
point, took effect on a second read before committing. A clock behind
an earlier report, a newer scan that would override the status or a
reused event cannot produce a false success. Check the latest activity
and device time if prompted. Keep a separate note if necessary.
Comparisons cover local records available at the time of the write.

For a new photo, the selection binds the preview, source, image and
review. The app prepares a metadata-stripped image and encrypts it in
memory with the existing household key. The saved time comes from the
save action. The timestamp on the original picture can differ. A short
local reservation contains a new identifier and a digest of the encrypted
file. It contains no photo, household name or note.

In one database transaction add the capture, upload row, observation
and any new box scan. Check the projected result. Install the reserved
file, reopen it through the regular checked reader, and clear its
reservation only on success. A missing or changed key can stop the
write at either stage. The same read-back step applies to new reviewed
room and packing photos. One failed file rolls back the batch. At
restart, cleanup can remove only an uncommitted matching preparation.
A different file, registered capture, queued upload or deletion takes
precedence. A failed display refresh after success asks Jo to reopen
the move. No second save is required.

`ConditionReceiptTests`, `SeattleConditionTests`, `InspectionStorageTests`
and `ObservationPhotoTests` use invented records and generated photos.
They cover receipt times, same-name changes, physical file replacement,
a missing key, interrupted writes, an existing upload and a fresh
database connection. Use the [photo rehearsal](../testing/ios-rehearsal.md#saving-a-condition-photo)
for UI, permission and accessibility checks.

## Hand checks and reproducible tests

The small copy has 108 × 108 luminance samples. After checking framing,
size and contrast, adjust for a modest exposure change. Search for a
translation of up to four samples on the same interior with a capped
absolute difference. Reject a minimum at the outer limit, a poor match or
a competing position. In the overlap, keep large differences outside
the nearby range and ignore isolated specks. Report up to two thirds
of the delivery image with a localized cluster. Widespread changes or
low detail get a manual check. Thresholds are conservative design choices,
with no calibrated detection rate. Color-only changes are a known blind
spot. No visual alignment or edits are applied to the displayed photos.

Run from the repository root with Xcode 26 or later.

```sh
swift test --package-path ios/Packages/HomerDomain --filter 'PieceCount|Inspection|ConditionReceipt'
swift test --package-path ios/Packages/HomerData --filter 'Inspection|SeattleCondition|ObservationPhoto|SeattleLifecycle'
swiftc -O -swift-version 6 -parse-as-library \
  ios/Packages/HomerDomain/Sources/HomerDomain/{InspectionFocus,PhotoInspection}.swift \
  scripts/PhotoInspectionCheck.swift -o /tmp/homer-photo-check
/tmp/homer-photo-check
```

The separate synthetic check uses different textures from the unit tests.
On the December 27 branch build, all 54 inserted 8 × 6 sample patches
pointed to the intended third. The 54 pairs with only movement, noise and
light changes produced no suggestions. The other 54 varied the rotated
texture and produced none. This exercise measures known changes on
controlled inputs. There are no household photos or real damage labels
in these numbers.

`InspectionStorageTests` uses generated tabletop JPEGs, the household key
and actual local files. It covers orientation, selection, stale results,
corruption, key loss, deletion, manual corrections and the claim draft.
Try `--homer-seed-seattle-comparison` with fake sync in the isolated
[simulator rehearsal](../testing/ios-rehearsal.md) to inspect the two
tabletops and the top-right mark at actual display sizes.
