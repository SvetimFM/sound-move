# From the first plan to the truck

## Design review at 210f76d

**Pass on visual clichés.** The paper background, serif headings, ink,
specific dates, restraint with color and ordinary native controls fit a
household organizer. The route and a concrete question lead the page.
No score dial, gradient, chat, decorative metric or generic feature grid
stands between the person and the task. The risk is an accumulation of
perfectly relevant tools that all ask to be used at once.

The strongest moments are an empty move with a single first step, an
estimate that can be checked against its page, and the count that survives
a walk away from the truck. The weakest moment is a return to the same
company after its offer changed. The household already recorded the
problem. Homer should take them straight back to that evidence.

This is a design inspection, using the project’s criteria, local fictional
moves, source review and the portable edition in Safari. Scores are judgments.
No field participants, iPhone screenshots, tap timings or screen reader
results are inferred. Rehearse the native screens on hardware before release.

## Through a move

| Moment | What helps | Where the work falls |
| --- | --- | --- |
| Choose a plan, start a room | Date and city are optional. A pasted pair and list reuse everyday notes. Quick picks count groups. | Several starts compete. The first screen has to keep public help reachable even during setup. |
| Consider a company | Check a mover can start privately. A registry entry never authenticates a caller. A shortlisted firm can receive the same reviewed request. | A one-use public check stays separate. Carrying it into a household without a choice would change its privacy promise. |
| Read offers and an agreement | The linked versions, change list, independent company checks and range assumptions provide context. | A long version history and a changed carrier make the generic Movers destination a poor answer to a specific warning. |
| Arrange dates, pack, load | A compressed week, reviews, labeled cartons, searches and unfinished counts reduce memory work. | The day gets busy. A crew log, a charge and a company warning can all compete with pickup. |
| Confront a price change | A demand, a payment and withholding goods stay separate. A request can be drafted without sending. | A later phone mismatch can push an earlier office denial out of the lead position. |
| Reconcile and settle | Unchecked pieces stay separate from losses. Reports and remedies survive a move into the new home. | Welcome and open follow-up need to coexist. Keep old sales prompts out of the settled home. |

## Ten usability heuristics

| Heuristic | Score out of 4 | Evidence |
| --- | --- | --- |
| Visibility of system status | 3 | Counts, phase and unresolved reports are explicit. A company question can vanish at pickup. |
| Match with the real world | 3 | Crew, payee, booking, loading and handoff refer to different events. Contract labels still take work. |
| User control and freedom | 3 | Cancel, review, clear and undo paths. A dismissed temporary exercise has no saved draft. |
| Consistency and standards | 2 | Company questions at pickup differ between the guide and iPhone. |
| Error prevention | 3 | A checked phone alone cannot clear a dispute. The most consequential fact can still lose prominence. |
| Recognition over recall | 2 | Bid comparison points to versions. Home asks the resident to remember which one. |
| Flexibility and efficiency | 3 | Paste, batch counts and direct urgent tools. Recovering the earlier party requires hunting through offers. |
| Minimalism | 2 | One lead action. The mover indexes put many unrelated actions before records. |
| Error recovery | 3 | Strong recovery from conflicting counts and edits. It is easy to investigate the wrong version. |
| Help and documentation | 3 | Bilingual public help and call scripts. Context can be lost en route to the relevant call. |
| **Total** | **27/40** | **Acceptable. The route from risk to action warrants work before release.** |

### Load while investigating an office denial

Four of eight checks fail, a high load. Grouping, one decision at a time
in the independent check, progressive disclosure of history and focus on
the home task pass. Chunking, minimal choices, hierarchy of concerns and
memory fail. In the guide the mover index can begin with eight actions.
On iPhone the desk also puts checks, prospects, comparison, adding and
reading tools above saved offers. The first warning may direct attention
to a name change while a denial is lower in a collapsed list.

### Priority findings

1. **P1 · Show the most consequential unresolved check.** With the family
   example, add agreed terms from a different carrier using the original
   as a baseline. A changed shortlist name wins. The recorded office
   dispute is third. On iPhone the home prompts skip offer reviews
   altogether during pickup, transit and delivery. Preserve the stage
   action, reserve an attention slot and lead with the office dispute.
   Suggested review `/clarify`.
2. **P1 · Follow the warning to its own record.** Both home links lead
   to a desk. On iPhone the truck shortcut starts with the seller on the
   current offer. For a substituted carrier, that can be two decisions
   away from the right party even after finding the right offer. Bring
   the source and the check for that party together. Suggested review
   `/distill`.

**Jordan, first move.** A payment warning says to revisit an earlier
offer. Two offers share the same vendor name. The version number and the
party should travel with the finding.

**Casey, one hand at the truck.** An office denial, late crew and extra
request coincide. Going to the generic company directory loses the thread.
One press should show the evidence, with a clear way back to the count.

**Sam, sequential navigation.** A link called “Open movers” gives no hint
which record it concerns. Landing at the top of a long index repeats
the navigation cost. Announce the party and version on the control, focus
the review, then restore the caller on return.

Minor observations include repetitive warning copy and a completed crew
log above the main step. Reassess the latter against the need to resume a
running clock. The immediate order is `/clarify` for triage, `/distill`
for the direct route and `/polish` for labels and focus. Recheck these
findings against the same example after implementation.

## Repeating the same move

After [tracing the active warning](../architecture/disputed-call.md), the
same offer change leads with the earlier dispute. The reason and the two
versions are available from the warning. The question belongs to the
original party. The independent form leaves every answer to the resident.

| Repeated inspection | Result |
| --- | --- |
| Alex or Casey returning from a call | One press from the truck to the evidence, then one for the fresh check. No menu search. Escape and Cancel returned to the originating button in Safari. |
| Jordan reading the newer proposal | Two different dollar amounts with the same issuer are tied to numbered versions. A different carrier has its own path. |
| Sam following the warning | Two same-named buttons distinguish the later proposal. At 320 CSS pixels Safari reported a focused heading and a complete destination label including the version, kind and amount. Screen reader testing is still pending. |

For this specific task, hierarchy and memory now pass. The new route
also avoids both the crowded desk and its long list of decisions.
One possible failure remains for chunking if many competing company
links need reviewing. One out of eight is low load on the direct path.
The full mover index still needs simplification. On the original ten
heuristics this changes consistency, recognition and efficiency by one
point each, to **30/40** overall. The follow-up score is an inspection
of these changes, with no claim about actual completion time.

## Finding a tool before a plan exists

The original walkthrough followed one offer. Here the resident hasn't
entered anything yet. On a small keyboard Sam is trying to find help in
Spanish after a surprise forwarding notice. A translator may type in
English while Sam reads the options in Spanish. Alex is standing at the
truck and wants the shortest path to an independent call.

### Controls in document order

The baseline uses the guide from before the new header. Count enabled
buttons, links, summaries, inputs, selects and text areas inside the
initial rendered app, starting at one. Keep **Add cities or a date**
closed and include the expanded moving tools. Exclude hidden inputs and
the skip link before the app. This comparison is reproducible in
[the navigation test](../../kit/test/help-search.test.mjs).
Actual Tab behavior depends on disclosures, browser and keyboard settings.

| Goal | Earlier position | Current position | New route |
| --- | ---: | ---: | --- |
| Open a saved copy | 1 | 1 | Same |
| Direct truck help in English | 3 | 4 | First action after Skip to content |
| Direct truck help in Spanish | 4 | 5 | Next action |
| Check a mover in English | 5 | 6 | Same direct button |
| Mail in Spanish | 28 | 29 | 3, then type *correo* and choose the first match |
| Claims in Spanish | 34 | 35 | 3, then type *reclamo* and choose the first match |
| Rent and housing help in English | — | 41 | 2, then type *shelter* or *eviction* and choose the topic |
| Housing help in Spanish | — | 42 | 3, then type *albergue* or *desalojo* and choose the topic |
| How Homer works | 2 | 43 | Help link after the tools |

### Where the interaction costs changed

**Find help** and **Buscar ayuda** now sit together at 2 and 3. Opening
either puts focus in the field. With a specific match the next two focus
stops are the field and the desired topic. Enter or Return moves to that
result. A second, deliberate activation opens the tool. List browsing
involves more navigation and doesn't require typing. If Sam doesn't know
the English word for a claim, *me rompieron la mesa* is enough.

There is a cost. Direct actions below the masthead are one position later.
The first pair after the skip link is unchanged. The long menu and the
footer remain for people who already use them. The more technical help
link is now further away, including for readers who need saving instructions.
After adding [rent and housing help](../architecture/housing-help.md),
the two new direct entries come after the previous tools. This moved
the footer help link another two places. A separate privacy label
remains available in a move. A search for a
topic will not find anyone's boxes.

The numbered positions come from markup. The focus and navigation checks
execute the inlined app against a local test surface. These are not
measurements of time saved, keyboard reach on a particular phone, or
speech output. Recheck each path on narrow screens and with a screen
reader. See [how the lookup works](../architecture/finding-help.md)
for the questions, results and remaining trials.

## A long list of quotes

After the [version search](../architecture/offer-search.md), getting to
the selected agreement takes the same number of controls in the delivery
example and in a 40-version history. The [later desk review](../architecture/offer-search.md#long-histories-in-the-offline-guide)
also considers moving through the rest of the offers. With the list
collapsed, each ordinary older version now has one disclosure for its
cautions, checks, terms and actions. Disputes retain a separate button
and earlier receipt exclusions stay visible.

There is still a reading cost. A person reading every row of a long
dispute history meets the same office denial on multiple revisions.
Keep that evidence with each affected record for a resident going
directly to one of them. Someone comparing several unrelated bids
needs a shorter way to answer who takes custody, what work is missing
and whether known additions change the price comparison.

## From 247 lines to one lamp

Kelly is switching between the box number on a household label and a
mover’s sticker. Asking Kelly to choose a page first would require
remembering the list order. Both [lookups](../architecture/finding-pieces.md)
now consider every line from every page. Once selected, the lamp is
visible with its own observation and sticker controls. Folding a group
into one line still leaves the group count available. A quick mark is
reserved for an unchecked single piece.

The counting screen keeps the total load and any active warning before
the pages. A sighted keyboard user can search once, turn pages and follow
the next match after a check. In a 1,000-line example across eight rooms,
the first Belongings page contains 99 controls and Truck contains 94.
The earlier versions contained 4,045 and 3,042. These are markup counts.
The first visible page still asks someone to navigate the action buttons
on up to 16 different lines. Test spoken tags, reach and focus on hardware
before changing that page size or adding another row action.

The last check goes beyond the truck. With the lamp's sticker active
in **Find what arrived**, adding a carton used to leave the lamp on
screen. The guide now opens the new carton for review. An overlapping
name search stays in place, and the original room list keeps its own
query. This prevents a stale search from appearing to contradict a
successful save.

## When the first account changes

A resident corrected a reported refusal and then recorded an office
call. In a replay the home action still stated that the company had
declined to deliver or disclose the location. A second report moved
the same allegation into the reminders. Both routes now use the
[history of the selected report](../architecture/delivery-problems.md#which-account-am-i-reading).
The person can reopen the original when needed. A correction stays
visible after an ordinary phone call. The confirmation for removing
one explains whether earlier details will return to a draft.

The two links used to open the same list at the top. That made the
wrong buttons easier to reach when the reminder referred to the
earlier report. A [reminder now opens its own record](../architecture/delivery-problems.md#open-one-report).
This also works for a missing carton or an extra charge. A link to a
replaced observation needs an explanation and a way back to the list.
Test the first spoken control and scroll position on real devices.

## Asking about Report 72

Calling about a delivery delay used to mean passing every other
report's removal buttons first. A large move made it hard to find
the right one even with the exact number. The
[issue directory](../architecture/delivery-problems.md#find-a-report)
now lets the resident use the number from the current copy. The first
four reports still fit the original short path. Try two with identical
titles before reading out the amount. Check the date and details in
the actual report.

| Fictional move | Initial controls before | Initial controls after |
| --- | ---: | ---: |
| 1 report, 1 contact and 1 outcome | 31 | 31 |
| 5 reports, 4 contacts and 4 outcomes each | 90 | 29 |
| 100 reports, 5 contacts and 5 outcomes each | 1,520 | 38 |
| 1 report, 500 contacts and 500 outcomes | 530 | 42 |

Counts use buttons, inputs, selects, text areas, disclosure summaries
and links in the guide's Issues markup, including collapsed content.
This comparison uses a repeated correction and a submitted outcome,
starting at revision `80b530ee`. It doesn't measure time to complete
the task. Try locating the report during a call, correcting its status,
returning to its new position and finding an earlier call without
losing the resident's place in outcome history.
