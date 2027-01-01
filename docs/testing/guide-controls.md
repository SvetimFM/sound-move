# Control and contrast review of the Seattle guide

## Visual patterns

**Pass with one repeated label to address.** The guide uses its paper,
pine and umber palette, serif headings, familiar form controls and
explicit words for money differences. Figures have equal weight.
There are no animated counts, decorative charts, glass panels or
gradient text. In the new rental check, every narrow deduction row
repeats the selected reason beneath the field, even when the reason
fits. At 20 entries this wastes reading space.

## Before the corrections

December 29, 2026. This is an engineering review of the offline guide
up through B1986. The score applies to the technical sample. It does
not measure success for a person with a disability.

| Area | Score out of 4 | Evidence |
| --- | ---: | --- |
| Accessibility | 2 | Controls have name sources. Light input borders miss the contrast threshold. One page skips a heading level. |
| Performance | 3 | No remote font or script. A change to a nonstructural radio group replaces a long form. |
| Responsive layout | 3 | Flexible controls and short-screen fallback. The general note height applies to even a one-line price. |
| Theming | 3 | Shared semantic colors and separate dark colors. Light field edges need a consistent minimum. |
| Visual patterns | 3 | The new short-screen reason label can show twice. |
| Total | **14/20** | Good, with a major issue before release. |

The initial scan found **zero P0**, **one P1**, **three P2** and
**one P3**. Prioritize field boundaries, heading order and editing a
long list. Then reduce unnecessary redrawing and repeated text.

### Observed findings

| Priority and category | Location at review | Consequence and next action |
| --- | --- | --- |
| P1 · accessibility and theming | [style.css](../../kit/src/style.css) lines 11 and 604, [cleanbase.css](../../kit/src/cleanbase.css) line 10 and [cleanout.css](../../kit/src/cleanout.css) line 287 | A text box on the same paper color relies on its edge to identify the input area. The main light edge against the field is 2.72 to 1. The separate cleanout date edge is 2.95 to 1. Use `/normalize` to darken the shared control token and verify adjacent colors in both themes. |
| P2 · structure | [pages.mjs](../../kit/src/pages.mjs) line 452, [style.css](../../kit/src/style.css) lines 1076 and 1118 | On Movers the leading supplier jumped from the page title to a third-level heading. A reader jumping through second-level headings skips that offer. Use `/arrange` to put the leading supplier at level two and keep other suppliers under the group heading. |
| P2 · responsive layout | [style.css](../../kit/src/style.css) line 675 and [deposit.css](../../kit/src/deposit.css) line 55 | Each deduction uses a one-row field to keep pasted line breaks. It inherits a six-rem note minimum. In a long breakdown this can take almost a screen of extra vertical space. Use `/adapt` to restore the control minimum and retain multiline paste rejection, zoom and manual resize. |
| P2 · performance and focus | [depositview.mjs](../../kit/src/depositview.mjs) line 260 and [app.mjs](../../kit/src/app.mjs) deposit input handler | A location or checklist choice replaces up to 89 controls even when the field set stays the same. The reader can lose orientation because the title gets focus before the replacement control. Use `/optimize` to update in place for these choices and retain the row confirmation reset. |
| P3 · visual repetition | [depositview.mjs](../../kit/src/depositview.mjs) deduction row and [deposit.css](../../kit/src/deposit.css) line 131 | Short reasons such as Utilities appear twice on narrow screens. Use `/polish` to show the full reason only once while retaining a labeled native select, keyboard focus and readable long choices. |

### What the checks covered

The initial code sample took the help directory and all 17 destinations
in each language, each of the eight housing sections, four long-list
or draft states per language, setup, and six example move tabs.
Those **67** outputs contained **1,586** instances of buttons, links,
summaries and form controls including temporarily hidden actions.
Names, label references, ID uniqueness, heading levels and positive
tab indices were checked in rendered markup. Hidden **Clear** and
**Go to field** controls have real labels. The scan found no missing
name source or broken ID reference in that sample. It is a structural
check, not the browser's computed accessibility tree.

For plain text on paper, field, wash, soft and warm backgrounds, the
lowest sampled full-opacity light ratio was 5.28 to 1, and the dark
minimum was 6.21 to 1. The light placeholder against a field at 88%
opacity was about 4.74 to 1. Focus rings used the blue theme tokens.
The dark edge reached at least 3.18 to 1 on the five surfaces.
Decorative separators in the script-free housing handout do not define
an input and were excluded from the control-edge finding.

The original single file was 2,741,741 bytes, including 2,212,441
script bytes and 120,366 style bytes. The embedded resources make a
copy usable offline. The 20-row Spanish correction view generated
46,042 HTML bytes. The test measures markup and the number of controls
replaced. It makes no synthetic claim about frame rate or latency.
The surfaces have explicit focus rules, native buttons, reduced motion
support, flexible layouts and 44-pixel button height targets. A
computed size, hit test and focus traversal require a rendering engine.

### References and follow-up

The [W3C text contrast guide](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html)
describes the 4.5 to 1 minimum for ordinary text. [Non-text contrast](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html)
covers the 3 to 1 boundary for information needed to identify controls.
The design aims for a larger touch surface than the [24 CSS pixel minimum and its exceptions](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html).
Repeat the review on devices at 320 CSS pixels, zoomed text, forced
colors, long Spanish labels and with keyboard and screen reader.
Check whether focus stays on the changed item and a person can reach
the whole letter without horizontal scrolling.

Follow-up order is `/normalize`, `/arrange`, `/adapt`, `/optimize` and
`/polish`. These checks can run one at a time, together or in any
preferred order. Repeat `/audit` after the fixes.

## After the corrections · B1987–B2006

**17/20** in the same inspection on December 29. All five findings have
a code change and a check. There are no outstanding findings from this
sample. The three points still open depend on a browser and user testing.

| Area | Score out of 4 | Recheck |
| --- | ---: | --- |
| Accessibility | 3 | The featured offer is an h2. Its changes use h3. Other offers and changes remain h3 and h4 under a separate h2. The 67 samples pass the structural checks. Confirm names and navigation by ear. |
| Performance | 3 | Changing the location or checklist keeps the same 20 pairs of controls and the current radio. It clears acknowledgment and updates guidance. Changing the field set still replaces controls. Measure latency on an older phone. |
| Responsive layout | 3 | Each price field starts at a 3.12-rem minimum, can grow vertically and still rejects pasted rows. The picker retains the text of long choices. Test actual text zoom, keyboard focus and touch. |
| Theming | 4 | Light field contrast is now 4.14 to 1 against the sheet and at least 3.49 to 1 on the sampled surfaces of both pages. Dark mode stays above 3.17 to 1. |
| Visual patterns | 4 | The labeled native picker keeps one visible choice. A wrapping text layer is hidden from assistive technology. Forced colors and browsers without the media query use the native rendering. |

To reproduce, run `python3 -B scripts/check-guide-controls.py` from a
source checkout with Python and Node. The same test runs in
`scripts/check-seattle.py`. Eight broken markup examples and one
invisible edge per stylesheet verify that failures are detectable.
The check includes IDs shared between each background tab and a sheet.
For interaction on a simulated control surface, run
`node --test kit/test/guide-controls.test.mjs`. The full kit suite also
checks dismissal, print boundaries, and stale and interrupted reviews.

The corrected file measured 2,743,374 bytes including 2,212,890 script
bytes and 121,550 style bytes. The scan again counted 1,586 control
instances. These are snapshots at B2006, not permanent file budgets.
The parser and fixture tests cannot evaluate how an operating system
voices a select, whether the native popup covers adjacent content,
the browser's tab sequence or a person's ability to use a long list.
Before distribution, repeat the device checks above including recovery
from an interrupted 20-entry review.

## Following inventory during packing and delivery · B2153–B2196

The [inventory rehearsal](../architecture/finding-pieces.md) adds both
ends of a 247-line list, a one-line filter and an empty result on
Belongings and Truck. The markup checker requires the actual list,
search, count and page wrapper, expected row count and appropriate
presence of a selector. It checks the IDs against the public help
sheets. At this revision 86 fragments and 3,059 control instances
pass. That count includes the earlier tools.

The generated-script checks cover a second copy with identical IDs,
a changed query, an old picker, a disabled or covered checkbox, a
reassigned control, changed modes, a pending group, a separately
carried group, a corrected loss, printing every intended line while
filtered and returning to an item added during delivery. The earlier
test for 247 mounted rows now compares the 247 ordered identities
across all pages, including the specific late tag, and keeps the checks
on urgent actions. The original script fixture now issues a search form
and dispatches input from the current field. It derives the quick truck
button from the current row. A fabricated matching button outside the
list cannot record a condition.

The keyboard target is a rendered control or a row with a visible focus
outline. The narrow view puts the native page menu before the direction
buttons in visual and document order. Test the platform picker, spoken
status, scrolling, large text, help return and short landscape screens
in a browser. No browser or assistive technology result is inferred
from the test adapter.

## B2197–2248 · the pickup plan

The [pickup plan](../architecture/missed-pickup.md) adds 11 samples
per language. Each comes from opening the actual inline script,
searching, selecting a topic and using the controls on that page.
Those samples include the two questions, six responses and blank,
invalid and completed worksheets. A state with identical markup
after a different office answer only needs one structural sample.
Together with the earlier tools this gives 108 fragments and 3,343
control instances. The name, reference, heading and theme checks
passed in the December 29 Seattle review.

The time fields have persistent labels and separate instructions.
Changing an entry removes the previous result. On review, focus goes
to the first invalid field or the heading that describes the time
remaining. Switching language after a result preserves the amounts.
Back and Escape have different destinations. Check both using the
[rehearsal](ios-rehearsal.md#late-or-missed-pickup). This structural
pass cannot establish that mobile keyboards, speech or wrapping work
on a particular device.

## B2301–2388 · Records, dates and agency calls

The fixture reader checks Washington permit comparisons and their
private recap, four states of a federal date, and five versions of a
delivery call in each language. The December 29 Seattle pass inspected
130 fragments and 3,648 controls. It included the maximum supported
request, a deliberate zero payment, cleared figures after a correction,
and a rental without a suggested phone number.

The check also rejects a missing federal warning, an unrelated agency
number and exposed figures in a hidden view. The browser script test
uses a previously replaced button after switching languages and
reports. Check an actual screen separately with the
[device protocol](ios-rehearsal.md#b23532388--prepare-for-an-agency-call).

## B2389–2420 · Report and return

The assembled guide test activates two reminders with the same title
and date. It follows the older one through a correction, an agency
check, resolution, reopening and removal. Another example returns to
a disputed charge or missing carton. It checks the return target by
ID after rerendering and rejects an obsolete trigger after reopening
a file with the same record IDs.

Six additional views exercise the two reminders, the full list, each
individual report, resolution and removal. A figure from a different
report or a draft button on a closed or missing report fails the check.
This pass inspected 136 samples and 3,834 controls. Confirm actual
keyboard focus, scrolling, touch targets and spoken order separately.

## B2421–2452 · Find a report

The check now reads 142 fragments with 4,061 controls. The six new
samples cover the first and last pages of 100 reports, one match,
zero matches and both ends of a 500-entry history. They test the
number of results, named controls, unique IDs, absence of private
notes from the summaries and limits on simultaneous removal actions.
[Guide tests](../../kit/test/issue-directory.test.mjs) exercise
the built script separately. They check stale controls and focus
destinations with a scripted adapter. Actual scrolling, reach with
the keyboard up, reading order and spoken labels still need a
browser and [phone trial](ios-rehearsal.md#b24212452--find-a-report).

## Naming a help window · B1991–1992

A check with an HTML5 parser found five broken references on the page
before any dialog opened. The dialogs were closed and empty. Each
named a heading that would appear only when the tool opened. The
[dialog helpers](../../kit/src/ui.mjs) now put the heading in the
dialog and set the reference before opening it. On dismissal they
remove the reference along with the dialog contents. Closing a second
window must preserve the heading of the first one.

[The tests](../../kit/test/bundle.test.mjs) check all five dialogs in
English and Spanish at opening and after Escape. They also check
headings for each of the 17 topics in both languages. With a quote
under the price questions, changing language and leaving help must
restore the same draft with its title intact.

For the local check, html5lib 1.1 accepted 142 fragments and the four
full pages in both parsing modes. The controls and their attributes
survived parsing. Eight deliberately broken samples raised findings.
This is an extra structural check. In a browser, confirm that the
screen reader announces each title in the right language, reads
only the topmost dialog, and returns to the interrupted task.

## Two requests with the same amount · B2481–2488

Four more [samples](../../kit/test/guide-samples.mjs) open the guide
with 18 requests of $2,400 at the same time. The ledger shows one
resolution and 17 requests needing follow-up. The print sheet offers
two checkboxes. The status and the free-text reason each start off.
The English and Spanish file previews show the first changed status
at Charge 14, out of view of the first three numbers. They leave
the private outcome text out of the comparison.

The [control checks](../../scripts/check-guide-controls.py) then inspected
146 fragments with 4,235 control instances. They included the controls
behind the sheet when checking repeated IDs. An independent HTML5
parser accepted the same 146 fragments and all four standalone files,
with scripting on and off for the complete files. It caught eight
deliberately broken examples.

Test the numbers and statuses with a screen reader. On a narrow screen
check the longest summary line, both print choices and each charge's
button. On paper, check the numbers against the current list. Delete
one charge in the example and check what changes. No numbers from
different copies should be treated as permanent identifiers.

## Four questions before paying · B2489–2500

The [sample generator](../../kit/test/guide-samples.mjs) now exercises
the temporary mover check with both a Washington and an interstate
route selected in each language. The four warning signs must also
be available before the route is known and after reviewing a match.
The first screen offers a link to federal warning signs when the
route is uncertain or interstate.

That run examined **150 fragments and 4,295 controls**.
The optional [HTML5 check](../../scripts/check-guide-html.py)
uses html5lib to build an independent document tree and compares
the fragments' control tags and attributes to their source order.
It checks IDs, references, label targets, nested controls, disclosure
headings, jumps and links. It also parses all four standalone pages
with scripting both on and off. These are parser settings. No scripts
run in this parser. Twelve deliberately broken samples triggered
the expected findings. See [how to repeat it](seattle.md#can-i-hand-someone-this-blank-guide).

On a narrow screen, open **Warning signs before you pay**, switch
languages, then return to English. Confirm that the disclosure stays
open, that the reader speaks each question with its advice, and that
you can reach the comparison and the close button. Repeat on the
last screen. Close, reopen and check that it starts fresh.

## Find gaps in a quote · B3085–3091

The [guide samples](../../kit/test/guide-samples.mjs) include the menu,
one fictional estimate, the result and a correction without item names.
The parser checked 170 fragments and 5,071 controls in this run. The
[control check](../../scripts/check-guide-controls.py) verifies three
column headings, four row headings, three named inputs and both count
differences. It looks for item names in the first draft and checks for
repeated IDs between the sheets and the views behind them.

At a narrow width and high zoom, look for wrapping without clipped
numbers. Read the table in both directions with a screen reader. On a
keyboard, enter a row number first. Check that the other answers survive,
that the correction can be found and that closing the example returns to
the setup you left. Try [card H](first-use.md#h--a-one-page-estimate)
without coaching before showing the answer. None of those human checks
is established by parsing the fragments.
