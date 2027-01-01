# Company discovery before an estimate

The shortlist belongs to one move. A household member can begin offline with a business name
and a referral. Open **Movers & agreements → Find and check movers**. Start with an official
source, check the proposed identity, prepare a request with the minimum useful details, then
compare written replies. There are no sponsored results or contact submissions.

## Before a household or offer exists

**Check a mover** and **En español** open the same temporary, bilingual comparison
in the iOS app and portable guide. This is deliberately separate from recorded
research. No address, estimate, sign-in, photo, sync or search request is required.
The tools never dial a number supplied by a seller. An agency link leaves the
worksheet on the resident’s initiative. Only fixed public URLs are opened. A browser
or operating system can retain its own history or keyboard suggestions. The worksheet
has no save path, copy button, contacts integration, print view, event or file.
Dismissing it clears the session. The guide’s normal print and download actions
use the plan or a blank form, with no access to these answers.

The first screen and the final comparison both offer **Warning signs
before you pay**. Open it before choosing a route or after comparing
identical details. The four questions cover an office that is hard
to identify, a price given without seeing the goods, a large advance
or cash request and a promise of complete coverage. They suggest
specific things to confirm in writing. They collect no answers.
The signs draw on [FMCSA guidance for moves between states](https://www.fmcsa.dot.gov/protect-your-move/red-flags).
[Impersonation](https://www.fmcsa.dot.gov/mission/help/broker-and-carrier-fraud-and-identity-theft)
can leave a real number on a disputed offer. An unexpected rental
truck is a reason to check the crew with the office. None of these
observations establishes fraud. The [help directory](finding-help.md)
can reach both this check and the separate truck guide.

The [Washington UTC hiring guide](https://www.utc.wa.gov/hiring-mover) advises
checking permit status and complaint history. The shortcut accepts a single
household goods permit record like the **structure** of the
[permanent](https://www.utc.wa.gov/company/45744) and
[temporary](https://www.utc.wa.gov/company/44237) entries. Real company data is
absent from examples. The parser requires a 207 row, recognizes only particular
terms and statuses, and ignores any USDOT column. It can supply a comparison
only when the independently listed permit field is empty. A contradiction or
unreadable row prompts another check. No paste confirms a source or authority.

For an interstate household move, use the
[FMCSA mover search](https://www.fmcsa.dot.gov/protect-your-move/search-mover)
and [broker guidance](https://www.fmcsa.dot.gov/protect-your-move/faq). Confirm
which company will carry the goods. Uncertain routes and other services leave the
registration comparison out. Ask the appropriate regulator who covers that service.

Compare NFC Latin names conservatively, including accents, company suffixes and
punctuation. Some spellings and languages need manual review. A supported US phone
format is a transcription check only. Leading zeros in a permit or USDOT number
matter. The reader does not turn another kind of number into that identifier.
An office denial remains actionable even when typed values agree. A new route
or role resets the fields. Editing compared details invalidates confirmations,
including after undo. Earlier explicit concerns leave a reminder. Start over for
a second party. There is no automatic safety label or endorsement.

`kit/src/identity.mjs` holds both languages and the parser patterns. Run
`node kit/make-identity.mjs` after changing them. `QuickMoverCheck` and the portable
edition independently evaluate [shared examples](../../schemas/vectors/mover-identity.json)
and all 864 categorical combinations. The guide also tests navigation, links,
output isolation and both languages. The iOS rehearsal starts with unavailable storage.
The owner still needs a bilingual review of wording and a VoiceOver pass on hardware.

### Optional listing on the details step

The resident starts on the regulator’s own English site and chooses **Use a
UTC listing** or **Use an FMCSA listing**. The directions, preview, questions
and report support both English and Spanish. Typing the values directly and
the existing one-row UTC check remain available. The goal is to save retyping
and find disagreements. No copied record establishes identity or permission
to operate. Only an independent, current check can answer those questions.

* For Washington, select **Basic Information** through the last row of
  **Permits / Industry**. Keep headings, tabs and empty cells. The
  [company detail layout](https://www.utc.wa.gov/company/44460) separates the legal name,
  trade name, primary contact and 207 permit. The
  [multiple industry layout](https://www.utc.wa.gov/company/32179) can include motor
  freight as well. Fill from only one supported 207 row. With
  [several 207 rows](using-a-listing.md#several-207-rows-on-one-utc-page),
  compare the written number and each status without filling anything.
  Compare the HG or
  THG number including zeros. Check the permit status even if the company
  account says Active. An inactive account, nonactive permit and a
  temporary term each warrant attention. A fax or alternate contact
  cannot fill a missing Primary phone.
* For interstate service use the [FMCSA mover directory](https://www.fmcsa.dot.gov/protect-your-move/search-mover).
  Copy the household goods authority sentence with **(U.S. DOT#**
  through **Telephone**. The legal name and USDOT must agree between the
  heading and the Company Details fields. Four observed statement shapes
  cover [carrying](https://ai.fmcsa.dot.gov/hhg/SearchDetails.asp?ads=a&f=ads%3Da%26lan%3DEN%26search%3D5%26state%3DFL&id=30641647&id2=33189683), [arranging](https://ai.fmcsa.dot.gov/hhg/SearchDetails.asp?ads=a&f=ads%3Da%26lan%3DEN%26search%3D5%26state%3DWY&id=29904599&id2=31613491),
  [either activity](https://ai.fmcsa.dot.gov/hhg/SearchDetails.asp?ads=a&f=ads%3Da%26lan%3DEN%26search%3D5%26state%3DFL&id=31346184&id2=26940062) and [lack of authority](https://ai.fmcsa.dot.gov/hhg/SearchDetails.asp?ads=a&f=ads%3Da%26lan%3DEN%26search%3D5%26state%3DTX&id=29839199&id2=31569670).
  These links illustrate layout only. Records can change. Ask about
  specific authority for the job when the statement leaves that open.
  A [date on the record](using-a-listing.md#date-on-a-federal-record)
  appears with the month in words. Check the original if the date is
  later than today on this device. An impossible date blocks filling
  from the copy. A missing date leaves a question for FMCSA.
  The optional MC and FF numbers never substitute for the USDOT.
  Neither the fleet nor a cargo listing answers the authority question.
  [FMCSA explains the distinction](https://www.fmcsa.dot.gov/consumer-protection/protect-your-move/are-fmcsa-registered-moving-companies-same-fmcsa-authorized).

A deliberate paste creates a **preview**. Review it against the live page.
Only the switch to use a copy supplies comparison values. It fills blanks
without writing the answers into any manual field. The separate permit row
still participates. A conflict between the copy and two matching typed
entries is shown on the affected field. Independent answers about the source,
role, complaints and phone call always remain separate. Any change of copy,
use or comparison reopens those questions. A previously reported problem
leaves a reminder even when another problem remains visible.

The source is processed synchronously. At most 16,384 UTF-16 code units,
96 lines and 1,024 per line are supported. Missing separators, duplicate
companies, unfamiliar formats, unsafe control characters or ambiguous
roles can require manual review. The reader has no way to detect every
alteration or missing page. A failed replacement withdraws the earlier
suggestion. An unambiguous label without a usable phone requires an
independent phone lookup. The worksheet retains only the name, identifier,
available phone and limited role and permit observations until removal,
restart or dismissal. Only the details step shows the phone. The guide
intercepts a user paste, iOS uses a system paste control. Neither reads
the clipboard in the background. Both leave the system clipboard alone.
A browser, keyboard or OS can retain its own copy. Neither the copied
block nor any answer enters the plan, saved file, letter, export,
CloudKit, AI request or print view.

`kit/src/listing.mjs` and `MoverListing.swift` implement this narrow
reader. The heading grammar and vocabulary come from `kit/make-identity.mjs`.
Native and guide tests independently run the [invented records](../../schemas/vectors/mover-listing.json)
with ordinary and malformed selections. See
[the two phone numbers exercise](../testing/ios-rehearsal.md#two-phone-numbers)
for a physical clipboard and accessibility pass.

## Discovery and review

The route selects a starting point. An endpoint pair alone cannot settle which rules cover
the shipment. A local leg of an interstate shipment warrants particular care.

- Within Washington, open the [UTC household goods carrier list](https://www.utc.wa.gov/companies?exposed_select_industry=568&page=0).
  Paste selected rows with tabs or vertical bars or enter the business by hand. A proposal
  includes the company, optional DBA, UTC ID and any public USDOT column. Open Company Detail.
  Compare the specific 207 household goods entry, status and permit. A company-wide status,
  a different industry and another number cannot supply that finding. Verify what was pasted
  against the live record. [UTC's hiring guide](https://www.utc.wa.gov/hiring-mover) explains
  how to check a mover.
- For interstate service, use the [FMCSA mover search](https://ai.fmcsa.dot.gov/hhg/search.asp).
  An optional check through `POST /v1/lookups/fmcsa` takes one reviewed number. The result
  must match all the numbers and business names the resident supplied to record a match.
  QCMobile's cargo list, general role listing and operating status are distinct observations.
  [FMCSA distinguishes registration from household goods authority](https://www.fmcsa.dot.gov/consumer-protection/protect-your-move/are-fmcsa-registered-moving-companies-same-fmcsa-authorized).
  Contact the office independently. Check the broker and the actual carrier separately.
- On other routes Homer directs the resident to local authorities. Labor-only help gets a
  different request and the reservation path. It cannot become a carrier through this shortcut.

An independent check records the comparison of phone numbers without retaining the digits.
None of these checks authenticates the caller. A complete personal review requires the
applicable public identifier, business identity, independent phone comparison, role-specific
service and complaint review. The 30-day freshness threshold is a product choice. A change
to the route or company requires another check. Only a new, complete personal review with
explicit resolution can close earlier questions. An offer, its payee and its carrier still
need separate checks at handoff.

## Recording contact

The message starts without household details. The resident may choose cities and states,
uncontested date windows, structured access conditions, counts and selected services. Dates
use calendar days. Counts exclude packed items from loose pieces. Planned boxes may overlap
with numbered boxes. The letter explains the overlap instead of adding those counts.
The two-sided letter worksheet includes the exact message and a blank reply page.

Links and presentation of a share sheet cannot record a sent request. Only a resident
confirmation writes an update. The request keeps the selected group names and a local digest
of the outbound text, route, move ID and format version for later change detection. It has
no recipient or message body. A fingerprint is a comparison aid and should still be treated
as private. Shared copies are outside Homer. A calendar export drops company names by default.

The [FMCSA checklist](https://www.fmcsa.dot.gov/protect-your-move/moving-checklist) advises
comparing estimates from at least three movers or brokers. Homer's count is a more conservative
aid for comparing carriers. It includes positive written estimates and agreed versions with
no recorded blanks and a carrier role or name. It groups apparent overlaps on names, DBAs,
registration identifiers, revisions and named carriers. This can undercount or miss related
businesses. It cannot prove independence, identity, scope equivalence or suitability.

Use [Compare two offers](offer-choices.md) to trace each concern to its
own record, check separately priced work and see why any offer is outside
the provider count.

## Data and failure behavior

| Event | Owner and lifetime |
| --- | --- |
| `mover.lead_recorded` | New root or version of a public profile. A confirmed unchanged UTC suggestion keeps the source row number only. |
| `mover.lead_checked` | Result for one profile version and route. A reviewed lookup records only the identity comparison, service or restriction, cargo observation, method and check date. |
| `mover.lead_update` | Resident-reported contact, request, decision or survey. New status replaces previous reminder dates. |
| `mover.lead_linked` | Explicit association with a saved offer. Revision history keeps questions visible across substitutions. The billing chain has stricter continuity checks. |

The event store uses distinct streams per entry. Projection uses hybrid logical order for
history and observed predecessor sets for current versions, checks and status. Concurrent
edits remain visible until reviewed. A resolution only closes concerns on branches it saw.
A form, external response or deletion carries the household, move, profile and version set it
started with. The store checks those references and writes related events in one transaction,
including a linked estimate and optional measurement. A change in a shared field withdraws a
pending request preview.

A root deletion removes the profile history, checks, outreach, reminder completions and
associations using dependent tombstones. A late child delivered to a second device encounters
the same rule. Written offers, their own checks, shipments, evidence and money remain separate.
Removing a company's history also removes the warning contributed by that history. The
confirmation explains that consequence before erasure.

Use `MoverShortlistTests` and `SeattleProspectTests` for the acceptance cases in
B48–B55. The physical UI and signed network services
have separate [rehearsal checks](../testing/ios-rehearsal.md).

## When an office disputes an offer

The independent check of a particular offer is separate from a prospect review. The
shortlist, contact panel and private estimate composer also display unresolved offer checks.
A request prepared for a prospect includes a local snapshot of linked offer and check IDs.
A new denial invalidates the share preview and the transaction that records a sent request.
The snapshot and warnings never enter the letter or the saved outbound-text fingerprint.

- A phone discrepancy, denial, role conflict, restriction or unresolved identity discrepancy
  remains open even if a later check matches the public record. Findings from earlier revisions
  name the affected company. Revisit the original offer to address them. A new carrier cannot
  close its predecessor’s findings.
- The [recorded registration comparison](registration-review.md) requires the separate
  carrier’s written number and the independent entry. Both start empty. Check the correct
  registry for that route. The temporary worksheet never supplies recorded answers.
- To close earlier findings on the same offer, the resident must complete a new comparison,
  confirm the offer and payee with the independently listed office, then explicitly acknowledge
  resolution. Changing an answer clears that choice. Other checks may still be recorded.
- Native `mover.check_recorded.resolvedCheckIds` identifies the open checks reviewed for that
  party. Older events decode as nil. Replay checks the source, party, authority, name, number,
  phone result and callback before applying those IDs. A concurrent or late discrepancy on the
  other replica survives. Removing the resolving record exposes earlier discrepancies again.
- The standalone guide holds the ID set in the tab only. Its copy retains the individual
  observations, including the original discrepancy. A new tab and the native importer both
  require an independent review. No saved phone digits or transferred proof of a fresh check
  is needed. The guide’s name-and-number field may say the identity matched while the office
  independently disputed the offer.

See `SeattleCompanyTests`, `MoverShortlistTests`, `SeattlePlannerTests` and
[check-history.test.mjs](../../kit/test/check-history.test.mjs) for B94–B98.
