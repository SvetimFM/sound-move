# Whose registration is this?

Resident checks B1191–1216
follow the [disputed call](disputed-call.md). A legal business’s public
details can be copied. A match is one person’s account of comparing two
sources. It cannot identify a caller, authorize service or approve a
payment.

To use the company page you found, [preview the listing and fill
blanks](using-a-listing.md). This step leaves the paperwork number and
the authority, phone confirmation and any resolution for you to check.

## When a broker sends someone else

A household gets an estimate from a broker. On arrival, a carrier presents
its own paperwork. Check the company named on the estimate against the
brokerage record. Check the company that will transport the goods
separately, even when both names are the same. If a company says it is
the carrier but the paperwork names a second one, resolve the two names
with the office first. Preserve each discrepancy.

* **Company on the estimate** uses its printed number. Ask for complete
  written terms if the number is missing. If this company is also the
  named carrier, a previous call recorded separately against that
  same carrier still has its own history.
* **Separate carrier** needs a number from **its own paperwork** and a
  number from the independent record. Both are blank in a fresh check.
  Neither comes from an earlier phone conversation. A number that also
  identifies the seller requires review. Ask for an explanation even
  when the difference may be legitimate.
* **Uncertain, incomplete or conflicting details** can be kept as an
  observation. Record adverse calls even without numbers. The original
  question stays open. Correcting the paperwork can require a new
  version. Checking the new version cannot silently resolve an earlier
  disagreement.

## Supported entries

These are conservative transcription limits in Homer. They do not
determine jurisdiction, legal permit validity or what every regulator
prints. Check where the entire shipment is going, the exact service,
dates, household goods authority and complaint history with the
appropriate office.

| Paperwork | What to compare | Independent check |
| --- | --- | --- |
| Within Washington | HG, THG or a manually entered CC from the **207** row, with 3–8 digits | [Washington UTC hiring guide](https://www.utc.wa.gov/hiring-mover). Compare the [permit row](https://www.utc.wa.gov/company/44460), the [temporary term](https://www.utc.wa.gov/company/44237) and the [example of different statuses on two 207 rows](https://www.utc.wa.gov/company/40126). Check effective dates. Company status, UTC ID, UBI and the USDOT column are different fields. |
| Between US states | Carrier’s USDOT with 1–8 digits. For the broker’s own entry, its stated USDOT or MC with 1–8 digits | [FMCSA search](https://www.fmcsa.dot.gov/protect-your-move/search-mover), [brokers and movers](https://www.fmcsa.dot.gov/protect-your-move/movers-vs-brokers), [search options](https://www.fmcsa.dot.gov/protect-your-move/faq) and [the distinction between registration and authority](https://www.fmcsa.dot.gov/consumer-protection/protect-your-move/are-fmcsa-registered-moving-companies-same-fmcsa-authorized). |
| Other routes or other formats | Keep details and questions open | Ask the appropriate regulator for help. A route change can reopen a question. |

The state shortcut accepts a single supported HG or THG row.
[Several 207 rows](using-a-listing.md#several-207-rows-on-one-utc-page) can
be read side by side. A distinct number, including its prefix, needs its
own check. A multi-row copy cannot supply a registration or resolve a call. Recheck a
temporary term. Common row status and account status cannot substitute
for what the resident confirmed. A copied active row never sets a
positive service answer. A restricted row warns the resident. A business
listing does not confirm who sent an estimate or who should receive money.

Require a prefix and at least one nonzero digit. Never drop leading
zeros to establish equality. A repeated seller number in the same
system also needs attention when the only difference is padding.
Names retain accents, punctuation, suffixes and word boundaries. A
listing may use an unfamiliar spelling or trade name. Ask the office.
Use ten US phone digits with an optional 1 and supported separators.
A format check cannot confirm a line is in service.

## Evidence retained

1. Native `CompanyCheckDraft` holds the comparison text in memory. The
   command recomputes the comparison and checks the same offer, party,
   prior calls and route inside the transaction. The existing name and
   registration are public details the resident chose to record. The
   extra carrier transcription, pasted row and both phones are discarded.
2. The native `mover.check_recorded` payload adds nullable
   `carrierNumberMatched`. Independent paper comparison is represented by
   true, false or no result. An older payload without that field
   decodes with no result. The portable importer never supplies it.
   The guide holds this comparison and the earlier IDs reviewed only
   in memory in the tab. It exports the individual observations. A
   difference survives export as a discrepancy. A copied file cannot
   close a call. The portable formats stay unchanged.
3. A new check cannot resolve the earlier discrepancy unless its
   current number, name and separate paperwork agree. Check the
   service and role, compare the phones, call the independent office,
   confirm the offer and payee, then deliberately resolve the observed
   concerns. Recheck crew and payee changes. The projection checks
   the same evidence on replay before closing any previous entry.
   A deleted correction, an incompatible old record or a missing
   carrier comparison leaves the earlier question open. History
   distinguishes the resident’s reported match from applied closure.
4. Name matching for this decision is separate from the looser
   similarity checks used to flag possible related companies. Historical
   file compatibility is separate from current review in both clients.
   An offer, a payment, a handoff and a call remain separate observations.

## Rehearsal evidence

At b06236d a separate Washington carrier’s check could close an office
denial using the seller’s UTC ID, a single digit or an irrelevant
registration. The tests first reproduced the write in both clients.
`RegistrationTests` and `registration.test.mjs` use the same
[107 fictional cases and phone comparisons](../../schemas/vectors/registration.json).
`SeattleCompanyTests` also checks the draft, stale decisions, legacy
records, replay and deletion. `SeattlePlannerTests` exercises a real
SQLite store and reordered replication. The test for the bundled guide
submits both incorrect and corrected independent checks.

In desktop Safari at 320 CSS pixels, **Spot a disputed offer** opened
the earlier $4,280 estimate from the $5,475 proposal. The recheck
for Fictional Ferry was blank. Omitting a leading zero produced a
warning while typing. Changing the written number cleared the
favorable answers and the resolution choice. Submitting contradictory
numbers with every favorable answer left both entries editable and
the denial visible. Matching entries with all checks and an explicit
resolution cleared the reviewed warning. Money still showed Fictional
Cedar, $4,850 selected and $0 paid.

Repeat the [device rehearsal](../testing/ios-rehearsal.md) with
VoiceOver, large text and delayed sync before distribution.
