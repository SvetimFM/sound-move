# A change of address without an address book

A Seattle household had marked its mail task complete for a January 8
move to Bellevue. Editing the plan to Tacoma and January 23 left the
old check in place and the new calendar **silent**. A person following
that calendar could miss mail for the new home. Another person arriving
with a surprise charge needed a different place to start.

[Resident instructions](../../kit/README.md#mail-and-address-changes) ·
What matters to the household ·
[Shared decisions](decisions/0017-shared-mail-reviews.md) ·
[Practice on iPhone](../testing/ios-rehearsal.md#mail-and-address-changes)

## Three independent checks

1. **Mail.** Before opening postal guidance, someone can ask about
   a private address or an unexpected letter or charge. A change to an
   existing order, a non-mover dispute, a charge to a card and a report of
   suspected mail fraud have separate paths. The household and duration
   questions explain which instructions to consult. They never create
   an order or ask for an identifying field.
2. **Senders.** Important things can go missing even with forwarding.
   Eight prompts and a sample question help the resident talk to the
   right organizations. One person may tick a bank, another a pharmacy.
   There is no record here of who sends mail to whom.
3. **Records.** Someone with an existing Washington license or ID gets
   different guidance from a new resident. Check vehicle records one
   at a time. Local elections and property tax links are optional. A city
   or a quote never determines which rules apply.

Use either language at any time. A person can read, visit an official
site, consult help, come back and print a blank list without changing
the timeline. Marking a step in a plan creates a draft. Only a separate
save changes the move. The guide works in memory until the resident
downloads a new copy. The iPhone writes to the household store. A whole
timeline check remains one general decision, even on older imports.
Reopen it before marking separate steps. An ended move shows information
only. Quitting loses unsaved work. The guide offers a confirmation for
an edited list. The iPhone prevents an accidental swipe dismissal.

## One task on a changing trip

The planning suggestion is fourteen days before the first pickup day,
when known. It is independent of any agency deadline. The task stays on
the calendar until the whole reminder or all three steps are checked.
Reopening one step brings it back. Individual steps, postal choices and
accounts do not appear in calendar summaries.

* In the guide, compare both cities and states and the effective pickup
  and delivery dates or windows. Respect an explicit move date ahead of
  a quote. A same-city change requires the resident's **An address
  changed within the same city** check because the guide has no street
  addresses. Invalidate an open editor at transitions as well as on a
  fresh file, even when a household changes dates and changes back.
* On the phone, [MailReminder](../../ios/Packages/HomerDomain/Sources/HomerDomain/MailReminder.swift)
  ties the check to the two homes, route revisions and relevant appointment
  and selection history. A new commitment or resolution of competing dates
  calls for another look. A switch of carrier alone with the same windows
  leaves the task alone. An unrelated expense, home check or box does too.
  The move's general completed set, timeline, agenda and calendar use the
  same decision. A check from a previous route can remain in activity
  without completing this task.
* Two devices may save different steps from one starting point. Keep the
  versions apart until someone explicitly chooses the steps to retain,
  including an explicit option to keep none. The store checks inside the
  transaction for changes since the sheet opened. Read the
  [decision](decisions/0017-shared-mail-reviews.md) for deletion,
  version references and interrupted sync.

## What can travel

The only new portable value is an ordered, non-empty subset of
`post`, `senders`, `records` in a [v10 file](../../schemas/common/SeattleMailFile.schema.json).
The ordinary `address` marker is present in that file exactly when all
three steps are present. Files with a manual whole check or without
step detail stay in the earliest compatible format. User-selected
protection encloses the same payload. Opening is local. Import creates
an independent move, even on the second import of the same file.

No names, forwarding address, contact book, household choice, sender
ticks, safety selection, license status, order code, charge or dispute
are accepted by this tool as saved data. An existing move may contain
other sensitive data. Broad checkmarks can still be personal. Handle a
saved file or printed list accordingly. A printed list does not show
which screens were visited.

## Where the guidance comes from

Reviewed 29 December 2026. The links are public agencies. Some pages
require scripts. Verify terms with the agency when using them. In
particular, old warnings may quote an earlier fee. No screen embeds
a dollar amount or a payment destination.

| Decision | Public source and fallback |
| --- | --- |
| In person or online, identification, processing after approval, short and temporary moves, missed senders, notice at the old address | [USPS forwarding](https://www.usps.com/manage/forward.htm) and [USPS change of address questions](https://faq.usps.com/s/article/Change-of-Address-The-Basics). Check individual, family and representative rules at a Post Office. Allow processing time. A suggestion to plan ahead is independent of the service start. |
| Check a current order, changed plans or a notice for a non-mover | [USPS Manage My Move](https://managemymove.usps.com/). Use the non-mover dispute path for a request you didn't make. For uncertainty or missing mail contact [USPS through USA.gov](https://www.usa.gov/postal-service-complaints) at 1-800-275-8777. |
| Lookalike service, payment, suspected mail fraud | [Postal Inspection Service warning](https://www.uspis.gov/news/scam-article/change-of-address-scams), [reporting options](https://www.uspis.gov/report) or 1-877-876-2455. For a card charge [the FTC advises contacting the issuer](https://consumer.ftc.gov/articles/what-do-if-you-were-scammed). The card company and postal authorities handle different problems. |
| A protected address | [Washington Secretary of State](https://www.sos.wa.gov/statewide-programs/address-confidentiality-program-acp) at 1-800-822-1065 or 360-753-2972. Read the [participant instructions](https://www.sos.wa.gov/statewide-programs/address-confidentiality-program-acp/participants/updating-acp-information) with [key information for participants](https://www.sos.wa.gov/sites/default/files/2025-09/Key%20Information%20FINAL%209-5-25%20-%20Accessible.pdf). A current participant should arrange the change with the program in advance. When using forwarding, check the substitute address and PMB instructions. Get individual help for an order to a home. |
| Existing Washington license or ID | [State law](https://app.leg.wa.gov/rcw/default.aspx?cite=46.20.205) and [DOL address update](https://dol.wa.gov/driver-licenses-and-permits/update-driver-license-information/change-your-name-or-address-your-driver-license). The ten-day period follows the actual move. Handle [each vehicle or boat separately](https://dol.wa.gov/vehicles-and-boats/vehicles/vehicle-registration/change-your-address-vehicle-or-boat). |
| Driving as a new Washington resident | [DOL guidance on moving here](https://dol.wa.gov/moving-washington/vehicle-registration-and-plates). Check the 30-day period and any exceptions. License first, then registration. |
| Local offices | [King County Elections](https://kingcounty.gov/en/dept/elections/how-to-vote/register-to-vote/change-my-address) and [King County Treasury's property tax FAQ](https://kingcounty.gov/en/dept/executive-services/buildings-property/treasury-operations/property-tax/faq). Use only if the office applies to the person or property. |

The guide and app share the same English and Spanish words and static
destinations. [Source text](../../kit/src/mailwords.mjs) and the
[generator](../../kit/make-mail.mjs) keep the list auditable. No lookup
is made on open. Visiting a link leaves Homer. The destination, phone,
browser, print system and operating system may leave their own records.

## Evidence and open checks

| Standards | Exercise |
| --- | --- |
| B1441–1458, B1477–1481 | Run [mail.test.mjs](../../kit/test/mail.test.mjs) and [MailReviewTests](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/MailReviewTests.swift). Use the [shared questions and trip edits](../../schemas/vectors/address-change.json). Check optional guidance, language changes, static allowlisted links, unexpected charges, privacy and return. |
| B1459–1470 | Exercise 64 before/after combinations of reviewed steps and 17 changes of plan. [Reminder tests](../../kit/test/mail-reminder.test.mjs) started with the stale completion above. Test a changed last day, a date from an offer, a new appointment, a same-city move, a return to earlier values and preservation of other checks. |
| B1471–1474, B1493–1495 | [Portable tests](../../kit/test/mail-copy.test.mjs), [native file tests](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/MailFileTests.swift), [cross-language examples](../../schemas/fixtures/SeattleMailFile) and [storage tests](../../ios/Packages/HomerData/Tests/HomerDataTests/MailStoreTests.swift). Include earlier versions and a 1,000-item move in the guide. Both clients read the same plain and protected mail examples. Exercise ignored writes and restore a stored move after closing its database. |
| B1475–1478 | The print generator receives a language only. Rendered and inspected both pages per language from the iPhone code, including blank checkboxes and handwriting space. Verify text, media size, prompts and bounds with PDFKit. Test blank browser markup and focus behavior with the [bundled script](../../kit/test/bundle.test.mjs). |
| B1482–1484 | Run the exact single-file script in the Node harness, rebuild from a clean source tree and inspect the ZIP. For physical layout, screen readers, a browser print preview and the three new UI cases, follow the [rehearsal](../testing/ios-rehearsal.md#mail-and-address-changes). The harness does not exercise a browser layout engine. |
| B1485–1492, B1496 | [MailSharedTests](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/MailSharedTests.swift) and independent temporary SQLite databases replay offline edits, late parents, missing branches, invalid graphs, stale decisions and deletions. Live iCloud, account transitions and old-client behavior still require separate signed-device tests. |

Check with fluent Spanish readers and residents using assistive
technology before public release. These exercises cover fictional
examples. No postal, card, vehicle, elections or program transaction
was attempted.
