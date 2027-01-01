# Compare two offers

A Seattle household is moving to Portland. An estimate for $4,280 looks
lower than $4,850. The carrier named by the broker has disputed the
estimate or the requested payee. A shuttle, excluded work and a short
elevator booking also need a decision. Use **Movers → Compare two offers**
to check the call first. This works offline without a purchase.

To open a specific version, use [Find an offer](offer-search.md).
A search or comparison cannot change the household’s selection.
Use **Select this offer** or **Use for planning** to compare the
dates, method and credits before making that change.

## Who is asking for money?

1. Follow the disputed check to the exact version. Independently find
   the office and check which company issued the offer, who is taking
   custody and who would receive a payment. The original record and
   the regulator are the sources. A name, USDOT or incoming call can be
   misleading. Confirm which rules cover the whole shipment.
2. Use [Washington UTC](https://www.utc.wa.gov/hiring-mover) for a
   Washington move or the [FMCSA checklist](https://www.fmcsa.dot.gov/protect-your-move/moving-checklist)
   and [warning signs](https://www.fmcsa.dot.gov/protect-your-move/red-flags)
   for a US interstate move. Check the actual carrier separately from a
   broker. Unknown routes leave agency selection open.
3. Check the other provider and confirm the delivery window. The booking
   covers March 12. The lower offer allows arrival through March 14.
   Use the offer’s full stated window even when another date is in the plan.

The [check behind the warning](disputed-call.md) remains available from
the original offer, the later proposal and the selected mover on move day.

## What do these amounts include?

| USD | A · carrier | B · broker |
| --- | ---: | ---: |
| Quoted total | $4,850 | $4,280 |
| Shuttle | Included | $650–$1,100 separate |
| Subtotal for known work | $4,850 | $4,930–$5,380 |
| Requested deposit, shown separately | $0 | $900 |

B starts $570 lower and ends $80–$530 higher on the amounts entered.
Confirm that the shuttle is additional. If the written total includes
it, change its treatment to **Included** and review again. B still
excludes assembly. Elevator service, the carton plan and the short and
missing pieces need checking. Check valuation, survey, billing method,
blank fields, payment restrictions, cancellation and dates against
both originals. No recommendation, final-bill prediction or amount
due follows from this arithmetic.

[BidPrice](../../ios/Packages/HomerDomain/Sources/HomerDomain/BidPrice.swift)
and [bids.mjs](../../kit/src/bids.mjs) use the same arithmetic in the
individual scope worksheet and two-offer review. Keep amounts in USD cents.
Start with the recorded total. Add each fully priced separate service
on the current needs list once, with low and high endpoints summed
independently. Keep removed, excluded, unknown and unpriced work visible
outside the subtotal. Unknown totals and explicit zero totals need a
check before subtraction. A deposit or payment never enters the sum.

The difference is B minus A. For subtotal intervals [a, b] and [c, d],
its inclusive bounds are c − b and d − a. A strict reversal requires the
entire difference to fall on the side of zero opposite the quoted difference.
A tie, identical nonzero-width ranges, an endpoint in common and partial
overlap have distinct meanings. Reversing the order negates and swaps
the bounds. See [25 examples](../../schemas/vectors/bid-prices.json) and
the independent cent-by-cent oracle for all 3,969 pairs of small intervals.

## How many bids are there?

The two selectors use permanent offer IDs. Numbers follow display order
and help distinguish repeated names. Start with the planning reference
or first entry. Prefer a different apparent provider with a qualifying
written total for the second entry. Every version remains available.
Neither selector, swapping the entries nor looking at drafts changes
the plan or any history.

[BidComparison](../../ios/Packages/HomerDomain/Sources/HomerDomain/BidComparison.swift)
connects versions with their parent, names, named carriers, registration
IDs and shortlisted aliases. Mark all connected records before counting.
For example two brokers naming the same carrier can be connected through
a third piece of paperwork even if the brokers have different names.
Keep prefixes and leading zeroes in numbers. A shared street or phone
number cannot join the records. Grouping can miss links or count two
independent companies as one. It does not authenticate them.

Require written estimate or agreed terms, positive USD total, no flagged
blanks, an identifiable party and a named carrier or direct carrier role.
Proposals, broken revision chains and other incomplete entries have
individual reasons outside the count. Still consider them when looking
for overlaps. Follow even malformed references with a visited set.
[26 families](../../schemas/vectors/bid-families.json) test both directions
and differing input orders.

## What changes when the source changes?

[BidPair](../../ios/Packages/HomerDomain/Sources/HomerDomain/BidPair.swift)
and [decide.mjs](../../kit/src/decide.mjs) derive this reading from the
surviving records. Only the two chosen IDs get a full load review. Ask
about unresolved discrepancies first. Surface an earlier denial under
its source number even after substitution. A possible relationship merely
points to another check. Never carry a match, payment, complaint or
authorization to another offer. Reopening a file requires fresh checks.
See [the shortlist](shortlist.md) and [count reconciliation](compare-inventory.md).

Up to three actions appear first. **Questions for A** and **Questions for B**
open editable previews. Only fixed questions and the corresponding
version’s amounts can enter these short drafts. The longer request stays
available with the original. Private comparisons, pasted source lines,
other prices, names, item labels and call notes do not go in a short
draft. A stale pair cannot share the preview. Files printed or saved by
the user remain outside Homer. There is no new event or portable format.

## What does Risk mean on an imported quote?

On iPhone, **Movers → Original documents → Compare quotes** opens a
different comparison for two or more quote documents. The app
[rechecks each document](../../ios/Packages/HomerDomain/Sources/HomerDomain/CurrentQuote.swift)
against the current terms, inventory, route and registration evidence.
Earlier analysis stays in the history.

Tap **Risk** to see the reasons. [The table](../../ios/Packages/HomerDomain/Sources/HomerDomain/QuoteComparisonBuilder.swift)
shows **High** for any critical or high warning, then **Medium** for
a medium warning. The detail keeps the other warnings and the open
questions. An unfamiliar severity needs review. If there is no known
level, an open question or unrated warning gives **Review**. Only an
analysis with neither gives **No flags**. Check the company and who
will carry the shipment independently.

In the [interstate example](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/CurrentQuoteTests.swift),
open the warning about authority. Check that the nonbinding estimate
and the question about protection both remain visible. A retired
payment claim must stay out. [Additional checks](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/QuoteComparisonBuilderTests.swift)
pass future severity values directly into the comparison. Live
documents use the current app’s own rules.

## Rehearsal

The browser [form sequence](../../kit/test/movingBids.mjs) produces a
[fictional example](../../kit/samples/bids.json) and a
[portable test copy](../../schemas/vectors/seattle-bids.json). Both contain
synthetic values. The latter uses the real importer with an empty SQLite
store in `SeattlePlannerTests`. Check the values above, reverse the events,
then change the shuttle term. The dispute and the saved plan must remain.
The [native rehearsal](../testing/ios-rehearsal.md#two-offers-and-a-disputed-payee)
uses independent commands. B357–376
cover both clients and the limits of these checks.
