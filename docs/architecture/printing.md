# Printing from a shared computer

A resident should be able to print a blank truck checklist while a private
move is open. A neighbor waiting at the printer should never receive the
itinerary because a form lacks a print view. [Instructions for residents](../../kit/README.md#print-the-right-page)
include the two file menu languages.

## What goes to paper

| Visible work | Browser Print command | Deliberate choice in the guide |
| --- | --- | --- |
| Home, journey, ordinary editor or private print options | Blank checklist and directions for printing a move | Review a plan, ledger, cost comparison, offers or truck list. Confirm the options for this job. |
| Labels | Tags, room codes, counts and fragile marks | Optionally add the permitted names and contents. Review what others can see. |
| Crew log or edited draft | Blank checklist | Print only the current log after opening its preview, or the draft after text checks. |
| Rental inspection | Public assistance | Print the reviewed space only. Descriptions begin off. |
| Urgent and payment help | Public steps in the chosen language | The same public steps. An edited charge or disputed offer stays private. |
| Files and transfer | General instructions or the blank checklist | Use the file menu to request a plan or truck list. |
| Helper checklist, weight question, loss letter | The tool’s approved output, or its own restricted fallback | Check the actual preview. These pages can contain personal information. |
| Utilities, cleanout, mail, packing, first night and housing | The tool’s print view | Check the preview. Some checklists use the selected answers. |
| JavaScript unavailable | Public information in both languages | Use the original blank forms. No move can open. |

### Print two similar requests

On **Money → Print ledger** the current charge numbers remain visible
even when notes are omitted. For a private copy the resident can
choose **Include each extra request’s status**. The choice applies
to this job only and starts off even if ledger notes were selected
before. The optional statuses are the household’s record. A payment
requires a separate entry. Avoid a shared printer for private records.

[Try two requests](delivery-checks.md#two-requests-at-the-same-price)
with the same amount and time. Print once with status, again with
both choices off, then with notes alone. Check the print preview
and actual paper, including the last page. Check the browser’s own
print command again after each job. [The built-script exercise](../../kit/test/request-history.test.mjs)
checks the chosen text and reset. It cannot test the spooler or
remove a retained print job.

## When a page can be reused

[Printing controls](../../kit/src/printing.mjs) bind each print button and
review form to the exact render and move. A replaced, covered or hidden
control cannot confirm a different job. The [page builder](../../kit/src/pages.mjs)
requires a known target. An unknown one cannot become a plan.

The [event handlers](../../kit/src/app.mjs) empty the print area before
each preview. Public help on top wins. A launched job can use its exact
page while the call is active on the same screen. Changing a screen,
returning from the call, an exception and the end of printing all
invalidate the page. There is no queue of private jobs and no private
print preference in a saved copy. Short print media can match height
queries. The stylesheet keeps live dialogs out of print even in that case.

The [HTML printing steps](https://html.spec.whatwg.org/multipage/timers-and-user-prompts.html#printing)
allow the browser to ignore a request, postpone one until loading finishes,
or create a copy without waiting for the dialog to close. The guide can
prepare a page. It cannot detect whether a person accepted the print,
erase a spool file or recall a PDF. [Before printing](https://developer.mozilla.org/en-US/docs/Web/API/Window/beforeprint_event)
and [after printing](https://developer.mozilla.org/en-US/docs/Web/API/Window/afterprint_event)
describe preview events. If the requested page is missing, cancel, let
the guide load and reopen the intended print option. Review the preview
again. Check system headers, footers, copies and printer destination.

## Repeat the check

Run `node --test --test-concurrency=1 kit/test/printing.test.mjs kit/test/bundle.test.mjs`
and the [archive checks](../testing/seattle.md). The bundled-script tests
inspect the print area during the call, after it returns, after a refusal
and after moving from a Bellevue example to a Tacoma household. These
are DOM simulations. They do not operate a printer.

On an actual desktop using only the included fictional moves, try all of
the following with both keyboard and pointer.

1. Choose **Print plan** and include the personal descriptions. Inspect
   the preview. Cancel and issue the browser Print command. Expect only
   the blank checklist. Print the plan again. Descriptions start off.
2. Repeat with **Archivos → Imprimir el plan**. Use Escape on the options
   before printing. Verify focus and the saved-file status.
3. Type a fictional charge, open public payment help over it and print.
   Check that no amount, location, company, draft, file path or previous
   job appears. Inspect the path again after disabling browser headers.
   Return to the same charge.
4. Repeat on US Letter, A4, landscape and short paper. Inspect every
   page, especially when a helper or cleanout dialog is open. Verify all
   rows fit. Also check the page when scripts are unavailable.
5. On a machine with an authorized private printer, try a real job.
   Collect all copies. Check accessibility and the browser’s own print
   preview in Safari, Chrome, Firefox and Edge before distribution.
