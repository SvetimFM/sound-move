# 0025. Review a scan as a list or keep a copy of the paperwork

Proposed · 30 December 2026

## Context

One person wants to turn the mover’s inventory into a room list.
Another needs a faithful copy of an agreement before the truck leaves.
They can start from the same piece of paper. A guessed quantity can
inflate a move, and a clipped line or missing page can hide a charge.

## Decision

Let the person choose the destination first. Offer Apple’s
[document camera](https://developer.apple.com/documentation/visionkit/vndocumentcameraviewcontroller)
only when it [reports support](https://developer.apple.com/documentation/visionkit/vndocumentcameraviewcontroller/issupported).
Check camera permission on request. A regular photo, a selected image
and ordinary manual entry remain available as appropriate. A scanner
check only reports support and permission.

| Start | Before proceeding | Effect |
| --- | --- | --- |
| Scan a paper list → Scan one page | Exactly one page. Check its preview and opt in to local reading. | Only selected [printed lines](0021-printed-inventory.md) reach ordinary list review. The page stays temporary. |
| Photograph paperwork → Scan document pages | One to eight pages in total. Order, rotate, replace and inspect each page of the actual generated PDF. | A separate save stores the reviewed PDF with its type and move. The Inventory type adds no items. |

The [delegate](https://developer.apple.com/documentation/visionkit/vndocumentcameraviewcontrollerdelegate)
hands off once. Keep the [scan](https://developer.apple.com/documentation/visionkit/vndocumentcamerascan)
on the main actor. Never request Apple’s suggested title. Validate
the count before requesting any image. Pull pages lazily, normalize
orientation on a white canvas and encode fresh pixels. Bound provider
files to 40 MB before reading. Process one page at a time with a
2,500 pixel long-edge ceiling. Check cancellation between pages.
If any page fails, preserve the previous set unchanged.

Each page has an identity independent of its position. A confirmation
refers to a specific render of one page in one PDF. A stale check cannot
approve the following page. Editing returns to the page set. On entering
the background, interrupt reads and clear review progress. A submitted
save can still finish. If it fails while suspended, review the same bytes
before retrying. A successful storage receipt takes precedence over a
subsequent display error.

Before save and again during intake, verify the move, both homes
and the household. One ticket binds the reviewed bytes, classification
and destination. The existing
document intake handles encrypted storage and repeat submissions. No
automatic online analysis or grant. A saved original can sync with the
linked household. Typed or visible personal data can remain in a PDF.

## Alternatives considered

Silently taking the first of several inventory pages loses items. Joining
all recognized text risks merging unrelated columns, totals and codes.
Filing a document during recognition keeps information the household
may never have intended to save. A single final checkbox cannot show
which page was skipped.

## Consequences

The resident checks each page and can zoom the full PDF. A scan still
needs a real legibility check. Keep the original. Verify a saved copy
offline before relying on it. Follow [the hardware exercise](../../testing/room-scan.md#check-the-document-camera)
and record the release criteria
separately from the generated rehearsal.
