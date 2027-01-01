# Three offers for the same household

A Seattle household requests three estimates. One broker later proposes
a substitute carrier. A low figure and a completed check against a
broker's name can both be real while leaving the actual truck, payee and
cost unresolved. The product scenarios
ask what the household needs in hand before it can decide.

The [FMCSA moving checklist](https://www.fmcsa.dot.gov/protect-your-move/moving-checklist)
suggests at least three estimates for an interstate move. For an in-state
move, follow the [Washington UTC guidance](https://www.utc.wa.gov/hiring-mover)
on written estimates. Three is a useful comparison size. It has no
effect on the regulator, the householder’s rights or the status of an offer.

## Work the example

Open **Spot a disputed offer** in the portable guide or the
[isolated example on iPhone](../testing/ios-rehearsal.md#read-three-offers).
Go to **Movers → Compare three offers**.

1. On the second offer the broker was checked. The named carrier’s
   office did not confirm the offer or payee. Open that check and
   verify what was recorded. A different broker names the same carrier
   on #3. The two records merit separate independent calls. A possible
   connection never transfers a favorable check.
2. Here is what the household has to compare so far.

| Figure or question | A · #1 | B · #2 | C · #3 |
| --- | --- | --- | --- |
| Company | Fictional Cedar | Fictional Juniper | Fictional Maple |
| Role | Carrier | Broker | Broker |
| Named carrier | Itself | Fictional Ferry | Fictional Ferry LLC |
| Quoted | $4,850 | $4,280 | $4,020 |
| Separately priced shuttle | Included | $650–$1,100 | Unchecked |
| Known subtotal | $4,850 | $4,930–$5,380 | $4,020 |
| Requested deposit, kept separate | $0 | $900 | $900 |
| Assembly | Included | Excluded | Unchecked |
| Elevator | Included | Unchecked | Unchecked |
| Boxes quoted / planned | 40 / 40 | 30 / 50 | Unknown |
| Delivery during booked access | Fits | Check full window | Check full window |

3. B quotes $570 less than A. If the shuttle is separate, B comes out
   $80–$530 higher. Ask whether it is already in the written total and
   request a price for the other services. C’s unpriced services stay
   open. The household can take the item counts and one box plan back
   to all three. The comparison cannot predict the bill.
4. Change B to proposal #4. Read which carrier would take custody and
   follow the original warning back to #2. Return to the comparison and
   open A and C. C becomes B in this pair. The offer numbers and version
   types remain visible. A question draft for one company uses its own
   figures. Returning keeps the original three and #1 is still the planning
   reference.

## How the decision is assembled

The [two-offer review](offer-choices.md) supplies the per-version
questions, provider grouping, date conflict checks and interval
arithmetic. Both clients build the three-offer review on demand.
No new event, stored field, query to a mover or message is created.

- Start at the household’s planning reference or the first entry.
  For B, use the same opening logic as the existing pair. When the
  household came from a pair, preserve both IDs and their order.
  For C prefer a provider with no apparent link to either, first among
  qualifying estimates and then among the rest. If all are connected,
  prefer another qualifying estimate, then the first remaining record.
  These ties use entry order. A price never determines the order.
- Count only qualifying records among these three and group them using
  evidence across the household’s list. A revision, common registration,
  party name, carrier name or indirect connection can reduce the count.
  Keep the reason for excluding a version next to the company. Three
  versions of the same paperwork are a valid comparison.
- Collect each selected record's most pressing unresolved company
  warning, then the primary warnings on related paperwork. Group repeated
  references by source and order by seriousness. A disputed callback
  precedes a simple mismatch. Show at most three actions at once, then
  provide the rest under one disclosure. The original offer opens the
  complete set of findings. A fresh independent check is a separate save.
- Show the written amount and price type, selected separate extras, their
  subtotal when available, the deposit and any missing work. A receipt
  omitted from the credit chain stays explained separately. A recorded
  zero remains visible. Zero and missing base amounts cannot establish
  a lower subtotal. A reversal needs a strictly lower quote **and** the
  full resulting interval above the other interval. Do this for A/B, A/C
  and B/C. Touching endpoints cannot establish order.
- Match loose lines by current inventory ID. Any recorded difference from
  the current quantity counts as a difference even if another paper is
  silent. An otherwise matching line needs all three answers. Count the
  remainder as unchecked. Display earlier counts outside this list
  separately. Keep the planned and quoted carton counts apart. Neither
  comparison establishes volume, weight, final price or truck capacity.
- Check appointment coverage against the full window. Show just the
  conflict and dates. Keep private booking labels, addresses, room names,
  inventory labels, check notes and contact details out of the summary.
  Business names and identifiers are still visible. The resident should
  check the screen before showing it to anyone.

### Leaving and returning

The guide holds the current book and the identity and number of each
record. Its controls are linked to the active sheet. A replaced control
or underlying comparison cannot act through another sheet. The stack
can contain a starting pair, a trio, a child pair and a draft or check.
The child has no further **Add a third offer** action. Opening an
original in the guide exits to that specific expanded record.

On iPhone `OfferIndex.Row` resolves a captured number only for the same
household, move and offer ID. `BidPair.Display` and `BidTrio.Selection`
preserve these rows. A new offer at the end leaves the active review
valid. Changes to counts and needs update the derived findings. A
removed or renumbered selection requires an explicit restart. An option
from a stale menu must still belong to the current list. Swaps and
question drafts remain bound to the original comparison. The detail,
evidence and draft screens also apply their own checks.

## How to check the bars

| Product scenarios | Evidence |
| --- | --- |
| B2033–2040, B2065–2071 | Try the first choice, a swapped pair, 40 identical prices, new versions and an earlier deletion. See [guide state](../../kit/test/three.test.mjs) and [Swift tests](../../ios/Packages/HomerDomain/Tests/HomerDomainTests/BidTrioTests.swift). |
| B2041–2048, B2072–2075 | Check the carrier substitution, payment warnings, proposed terms, excluded credit and private draft. The [bundled guide tests](../../kit/test/three-flow.test.mjs) open and close the actual controls. The [store test](../../ios/Packages/HomerData/Tests/HomerDataTests/SeattleDemoTests.swift) rereads all four records. |
| B2049–2063, B2077 | The same [45 examples](../../schemas/vectors/three-offers.json) cover 18 starting choices, 7 load groups, 10 box plans and 10 price triples in six orders. Both test suites also exercise all 4,374 small count combinations. |
| B2064, B2076, B2078–2080 | Exercise the closed and expanded guide, the phone rehearsal below, accessibility text, VoiceOver, renumbering during sync and the original controls. |

Use `node --test --test-concurrency=1 kit/test/three*.test.mjs` after
building the guide. Run the HomerDomain tests with `--filter BidTrioTests`
and HomerData with `--filter SeattleDemoTests`. The archive check in
`scripts/check-seattle.py` includes the portable walkthroughs and
[40-offer budgets](offer-search.md#measurements-at-b2032). One new
action brings the initial 40-offer delivery example to 52,063 bytes,
80 controls and 72 stops. The disputed example reaches 79,873 bytes,
119 controls and 111 stops, including all 38 direct alerts. These are
markup counts. The [device script](../testing/ios-rehearsal.md#read-three-offers)
covers the interactions that command-line tests cannot establish.
