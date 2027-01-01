# Using the company record in an offer check

Resident checks B1265–1296
start with a written offer and the phone number on it. After independently
finding the company record, a resident can make one deliberate paste,
compare the details on screen and fill up to three blanks without
retyping them. That saves three transcriptions. It does **not** replace
the steps that establish who will take custody and who will get paid.

## Starting from a written estimate

1. Find the [specific offer](offer-search.md). Open **Record check** or
   **Recheck** for the company. If someone else will carry the shipment,
   start a separate check for that carrier with its own written number.
2. Follow the regulator link for the whole shipment. For Washington moves,
   use the [UTC directory](https://www.utc.wa.gov/companies?exposed_select_industry=568&page=0)
   and [UTC guidance](https://www.utc.wa.gov/hiring-mover). For interstate
   moves, use [FMCSA mover search](https://www.fmcsa.dot.gov/protect-your-move/search-mover).
   The guide works offline. The official sites require a connection.
3. Open one company on the English page. Follow the selection directions.
   Paste the detail block into **Use a UTC listing** or **Use an FMCSA
   listing**. Confirm the name, identifier, role, status and phone on the
   original page. Look for missing or changed information.
4. Review the proposed fields. Use the listed phone for comparison if
   appropriate. With the offered number present and a recognized office
   number, the option starts checked and remains visible on an eligible
   record. You can switch it off. A known phone difference prevents
   filling from that copy until the comparison is included. Set the
   whole copy aside to continue manually.
5. Choose **Fill 3 blanks**, or the smaller number actually shown. A
   blank field receives only its own transcription. Answer the
   registration and service questions yourself. Call an independently
   obtained office number. Confirm who issued the offer, who will arrive
   and the intended payee. See [FMCSA on impersonation](https://www.fmcsa.dot.gov/mission/help/broker-and-carrier-fraud-and-identity-theft).
6. Save a check only when ready. A discrepancy can be recorded on its
   own. Closing an earlier concern takes a separate decision and all
   the [independent comparisons](registration-review.md). Booking,
   selection, payment, sharing and calling never happen on paste.

## Date on a federal record

Ruth reads **3/4/2026** under the FMCSA statement. She sees **March 4,
2026** in English and **4 de marzo de 2026** in Spanish. Her sister
could call the office a month later. The data day describes the copy.
Ruth still needs to confirm current authority for this job, the office
number and the people behind the offer.

On December 29, 2026 in Seattle, the [FMCSA search](https://www.fmcsa.dot.gov/protect-your-move/search-mover)
led to the [household goods directory](https://ai.fmcsa.dot.gov/hhg/Search.asp).
The directory disclaims endorsement. An [example of the detail layout](https://ai.fmcsa.dot.gov/hhg/SearchDetails.asp?ads=&f=search%3D5%26sort%3D0d%26state%3DHI&id=29744922&id2=30883396)
showed **The data is from 11/27/2026** between the authority text and the
details. The day greater than 12 establishes the month order for the
supported English layout. Results and page layouts can change. This
observation establishes no refresh interval or expiration rule.

| What the reader finds | What the household sees |
| --- | --- |
| One recognized US calendar day | The month in words and a reminder to check with FMCSA. A later day than the device's local today raises a question about the clock and original record. |
| No date line | An explicit reminder to ask when the data was updated. A date elsewhere on the page cannot fill this gap. |
| A date with an impossible month, day or year | A warning and no option to fill from the copy. A restriction or role conflict stays visible. |
| An altered or repeated date line in the header | The selection is unreadable. Use the original or enter details by hand. |
| A Washington page | No federal date prompt. Review the actual permit and its term. |

The reader retains only the calendar components for a valid date. It
never shifts a day through UTC midnight. The device clock can change
the reminder. It cannot certify, reject or renew authority. Neither
the date nor that reminder goes into the saved check. The resident's
answers and the event time remain separate.

The [shared examples](../../schemas/vectors/federal-data-date.json)
exercise both readers. B2333–2352
also cover changing languages and replacing, discarding and attempting
to use a pending copy.

## Several 207 rows on one UTC page

Cora has **CC000719** in writing. The company page says Active.
Two rows under **Permits / Industry** end in **000719**. The full
number matters more than the common ending.

| Example copied row | What Cora should check |
| --- | --- |
| CC000719 · Canceled · Permanent | This is the number on the document. Ask about its status directly before relying on it. |
| HG000719 · Active · Permanent | Different number. It cannot answer for the first one. |
| THG000719 · Active · Temporary | Different number and term. Ask about the dates and scope for this particular move. |

These are invented examples. On December 29, 2026 the
[UTC directory](https://www.utc.wa.gov/companies?exposed_select_industry=568&page=0)
included [a detail table with two household rows](https://www.utc.wa.gov/company/42430)
and [another example of distinct prefixes](https://www.utc.wa.gov/company/42440).
They illustrate the table layout. Use the live page and
[UTC hiring advice](https://www.utc.wa.gov/hiring-mover) for your move.
A table can change. A copied row cannot authenticate an offer or a caller.

In the independent worksheet, type the offer's permit and copy the
**whole** table with its headings as above. Look for **Number on paperwork**.
If the number occurs twice, ask UTC which record covers the move. If a broker
has sent a different carrier, ask for the carrier's paperwork separately.
In a household check, editing that carrier's number updates the comparison
and withdraws earlier favorable answers. With no carrier document, there
is no comparison to the seller's number.

The copy can show two through six supported household rows. Each must retain
its own prefix, digits, status, term and USDOT column. The display preserves
order and leading zeros. One separate supported motor freight row may appear
when the business lists that service. Freight never takes part in this
comparison. Unsupported tables, missing columns, identical repeated
permits with the same status and term, or an unknown entry take the
manual path. No active row wins by default. A nonactive account and
temporary terms remain cautions of their own.

The result holds only the permit numbers, statuses, terms and an account
warning. The two implementations return either a single candidate, a
read-only set of rows or neither. The multi-row result has no fill
operation. A recorded review stays blocked until it is set aside. In
the private worksheet the summary repeats the question without repeating
the copied numbers. Removing the rows leaves independent manual text
and a reminder of the earlier concern. The app and guide do not keep the
table in the move, a printout or a company profile.

Criteria B2301–2332
use [49 invented tables and 33 written examples](../../schemas/vectors/utc-permits.json).
The browser and Swift tests exercise both delimiters, split industry
labels, unofficial formats, changed prefixes and doubled rows. The
shipped-script tests submit a stale button and a current preview, try a
failed replacement, and change a separate carrier's paper. The browser
adapter represents an open disclosure and a current paste action. It
cannot establish what the actual system clipboard will return.

## Decisions and storage

| Input | What happens |
| --- | --- |
| Several 207 rows | Compare just the permit facts with the written number. No contact or registration fields can be filled. |
| One supported UTC record | Read the business name, 207 permit and primary office phone where available. Keep the term and status visible. A temporary permit needs its effective dates checked. The existing single-row control is separate. |
| One supported FMCSA record | Use the business name and the USDOT number, including prefix and zeros. Keep the statement about transport or brokerage visible. An ambiguous statement leaves that question open. Check an MC number by hand against the corresponding register. |
| Disagreement with the printed or typed record | Stop filling. Keep both entries visible. Preserve punctuation, accents, prefix, zeros and typed formatting. Keep the seller’s number separate from a named carrier’s. Ask the office to explain trade names. |
| Missing or different phone | Never substitute a fax or second contact. Give the missing field by name. Keep the digits transient. A different number sets an alert even if the two written registrations match. |
| Inactive account, restricted status or role conflict | Show the problem before any proposed blanks. No fill action. Verify with the original source. If confirmed, set the copy aside and record what was found under the appropriate question. |
| Unreadable layout, multiple records or excess data | Clear the target, show no raw fallback and offer manual entry. The parser intentionally supports a limited Latin alphabet and specific English page layouts. Preserve the actual spelling when entering a name manually. |
| Uncertain route or a different state | No shortcut. Establish the applicable source first. |

These boundaries are implemented in `ListedFields` and `listed.mjs`.
The [private checker](shortlist.md#before-a-household-or-offer-exists)
shares the text reader only. There is no access to another check’s state.
The iPhone uses a system paste button. The browser uses plain text from
a paste event on the visible target. That target has no form name, raw
fallback or truncating length attribute. No drag import, automatic
clipboard read, phone link, lookup request, server upload or model call
is involved. The device clipboard itself stays under the user’s control.

An accepted transcription can become part of the existing check on
**Save**. The public name and registration, comparison results and
answers can appear in household records and in a saved guide. The
selection, copied address, staff details, both phone numbers and the
independently transcribed carrier document number have no such field.
The browser keeps a distinct carrier comparison only in the open tab.
The native event can keep the comparison as a boolean. No preview IDs,
new event type or new guide format are needed.

The guide records agreement between the written name and registration
separately from the telephone finding. The phone difference still blocks
a current match. A native draft with an adverse finding records a
discrepancy and the specific inquiry result. Both preserve prior adverse
responses. An imported guide always calls for rechecking previous
disagreements. A paste cannot authenticate a company, a person or even
the copied text. A plausible forgery may parse.

## Changes while reviewing

- A pending proposal blocks the ordinary form submission. **Review
  copy** returns to the proposal. **Set copy aside** discards it and
  preserves manual text. Neither option restores a favorable answer.
  Closing the guide dialog, leaving the page or changing the native
  party removes the prior selection. Print while reviewing produces
  the blank guide.
- The browser checks the current book, live form, event target and
  proposal ID. It reevaluates the values on each edit and on use.
  The device checks the draft ID, disclosure revision, open selection
  and current move. Dismissing and reopening the same company makes a
  new draft. A second paste cannot replace a pending restriction.
- The native action checks the household, move, route revision,
  complete written offer, party and its previous checks again in the
  store. Test changing the destination and changing it back. The old
  review is still stale. Packing another chair is unrelated.
- Changes to identity details reopen a favorable match, authority,
  call and resolution. Changes to a phone or authority reopen a
  favorable callback and resolution. An office denial and a recorded
  restriction remain until the resident explicitly reviews them.

## Evidence

| Checks | Repeatable evidence |
| --- | --- |
| B1265–73, B1275–80, B1293 | `ListedFieldsTests` and `kit/test/listed-fields.test.mjs` use 81 reader examples and 57 comparison scenarios in `schemas/vectors`. Check the shared name, identifier, status, phone and conflict cases, including the separate carrier. |
| B1274, B1281–89, B1294–95 | `ListedCheckStoreTests` saves through the real SQLite store and inspects encoded events. `kit/test/bundle.test.mjs` drives the built script, opens protected files again and checks the persistent fields, independent denial, private checker, stale controls, print and dismissal. |
| B1290–92, B1296 | In desktop Safari at 320 × 600, open the delivery example and check #2. Paste the fictional WA record with Fictional Ferry and HG00026 substituted. Choose the optional phone. Tab reaches **Fill 3 blanks**. The three fields fill while the decisions remain unanswered. A one-digit change to the permit produces a warning. Escape after editing asks before clearing and restores focus to the original offer. |
| Recovery | Repeat with a double record, suspended row, long name, unsupported script and missing primary number. Enter on the pending check returns to the preview. On a suspended row the first Tab reaches **Set copy aside**. The fax and other contacts stay out. Saving a phone difference returns to a discrepancy on that version. |

The visual rehearsal also used isolated 320, 375 and 663 px samples,
including enlarged text. These are synthetic records and desktop
browser checks. No real contact, live verification or agency endorsement
is implied. Complete the [iOS rehearsal](../testing/ios-rehearsal.md),
real-device accessibility checks, current agency layout review, bilingual
review and independent security review before release. The recorded
workflow is in English. The separate temporary check remains bilingual.
