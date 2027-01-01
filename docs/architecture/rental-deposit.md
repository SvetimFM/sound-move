# What happened to the rental deposit?

A household left a Seattle apartment and has both the landlord's statement
and a transfer. A neighbor left with no statement. A third renter paid a
monthly fee instead of a deposit. Any of them can use **Find help → Rental
deposit refund** or **Buscar ayuda → Devolución del depósito de alquiler**.
No address, move, agreement upload, signature, account or internet connection
is needed. Official sites require a connection. A call requires phone service.

The same entry is available in the [rental walkthrough](rental-walkthrough.md)
and while reviewing a home being left. It opens a blank check. The earlier
visit stays intact, including unsaved answers. A mover deposit, a rental
truck hold, rent paid in advance and a security deposit for the next home
are separate payments.

## What the numbers mean

The first household has a written refund and has received money. Use
the same household throughout, with all roommates' amounts or none.
Do not count a check and the matching bank entry as two payments.

| What the household knows | Amount |
| --- | ---: |
| Refundable deposit actually paid | $1,800.00 |
| Carpet cleaning, repair and utilities | $160.00 + $120.00 + $95.00 |
| Deductions listed | $375.00 |
| Deposit minus those deductions | $1,425.00 |
| Refund printed on the statement | $1,375.00 |
| Total received so far | $1,275.00 |

The statement shows **$50 less** than the subtraction. The household
received **$100 less** than the statement. Ask how the statement was
calculated, and independently ask whether a payment is still in transit.
Never add those two figures to a third comparison of the endpoints.

With a $910 deposit, $30 for utilities, a blank printed refund and $890
received, compare $890 directly to the remainder of $880. The receipt is
**$10 higher**. A blank printed amount is unknown. An explicit zero is
a number. No money received and an unknown receipt are different answers.
Deductions larger than the deposit trigger a question about the breakdown.
There is no projected debt, repayment direction or finding of fault.

If there is no statement, use **No statement** to ask for it and for the
delivery record. A person who has a page with mixed credits or extra bills
can instead request a separate breakdown. Neither choice treats missing
rows as zero. **A statement with no deductions** is the explicit zero case.
You can ask about payment terms without choosing a refundable deposit.

## Washington information and its limits

Checked against the following public sources on December 29, 2026. Confirm
coverage, later amendments and any special housing arrangements with a
qualified adviser. The worksheet does not calculate a legal deadline,
determine abandonment or decide whether a deduction is supported.

- For a Washington tenancy within scope, the ordinary 30-day return period
  depends on both ending the agreement and vacating. Abandonment has its
  own trigger. Timely personal delivery or first-class US mailing with
  postage prepaid to the last known address can satisfy the delivery rule.
  Keep the envelope. Ask for an explanation of deductions, supporting records
  and the refund due. See [RCW 59.18.280(1)–(2)](https://app.leg.wa.gov/RCW/default.aspx?cite=59.18.280)
  and [Renting in Seattle](https://seattle.gov/rentinginseattle/renters/moving-out/return-of-your-security-deposit).
- Check damage against estimates or paid invoices. For the landlord's own
  work, ask about hours, the rate and supplies. Check ordinary wear, carpet
  documentation and which part of the item was affected. Rent and utility
  balances unrelated to damage have different documentation rules. Ask
  for the ledger or bill and the covered dates. See [RCW 59.18.280(1)(b)–(c) and (4)](https://app.leg.wa.gov/RCW/default.aspx?cite=59.18.280).
- Check the dated move-in checklist signed by both parties. A renter can
  request one free replacement. If there never was a signed copy, consult
  a tenant counselor. A room report in this app cannot replace a required
  signed checklist. See [RCW 59.18.260](https://app.leg.wa.gov/RCW/default.aspx?cite=59.18.260).
- For an uncertain fee, request the written terms and receipts. Check how
  the agreement identifies a nonrefundable charge under [RCW 59.18.285](https://app.leg.wa.gov/RCW/default.aspx?cite=59.18.285).
  For a fee in place of a security deposit, check the separate acknowledgment,
  insurance claim and dispute instructions. Ask which amounts the landlord
  already received under [RCW 59.18.670](https://app.leg.wa.gov/rcw/default.aspx?cite=59.18.670).
  Do not assume every fee is refundable or that an insurer's bill is correct.
- Seattle adds [Renting in Seattle](https://www.seattle.gov/rentinginseattle/contact-us)
  at **206-684-5700** with language assistance. Seattle and the rest of
  King County include the [Dispute Resolution Center](https://kcdrc.org/housing-disputes/)
  at **206-443-9603**. Ask about coaching or mediation and whether someone
  else will be contacted. Washington includes [Solid Ground Tenant Services](https://www.solid-ground.org/housing/for-tenants/)
  at **206-694-6767** for tenant information. Check when messages are
  accepted. These are public listings, with no live call or availability
  guarantee. Unknown or outside Washington omits state-specific guidance.

Use a known way to reach the property manager. Verify new payment
instructions independently. If using the former mailbox or giving a new
address could be unsafe, ask an advocate about safe delivery first.

## Information flow

1. [DepositReview](../../ios/Packages/HomerDomain/Sources/HomerDomain/DepositReview.swift)
   and [deposit.mjs](../../kit/src/deposit.mjs) use bounded US dollar input
   and integer cents. A plain decimal comma with one or two following digits
   also works. A row needs both a category and a positive amount. Same
   reason and cents marks all matching row numbers, with no automatic
   merging. Confirm the whole list after the last edit. For more than
   20 deductions, request a full breakdown and avoid using a partial sum.
2. [DepositSession](../../ios/Packages/HomerDomain/Sources/HomerDomain/DepositSession.swift)
   and [depositform.mjs](../../kit/src/depositform.mjs) keep temporary
   answers. Hidden fields do not contribute. Replaced controls cannot
   edit another row or authorize a later draft. Return to the review or
   change language to remove amounts from the request. Closing or clearing
   a changed check asks before discarding it. Leaving the file or terminating
   the process can lose the temporary check.
3. A fixed set of questions and, by request, the reviewed totals form the
   exact plain-text preview. No location, address, visit text, link, raw
   field value or bank instruction is included. A user can manually select
   text. iPhone has a separate system share control. The guide prints
   only the current, explicitly requested draft. Keyboard print gets the
   public help page. An earlier print, screenshot or other app's copy is
   outside Homer's control.
4. There is no rental calculation event, sync record, URL parameter, saved
   form, download field, analytics or inference. The public contact links
   have fixed targets. The review never receives the household ledger.
   The open visit is retained by its presenter. Calling or following an
   official link remains a separate action.

## Evidence for B1951–1986

See the acceptance criteria
and [phone rehearsal](../testing/ios-rehearsal.md#rental-deposit-after-moving-out).

| Checks | Repeatable evidence |
| --- | --- |
| B1951–1959 | Search the [bilingual directory](finding-help.md), switch language, compare geographic routes and review the sources above. |
| B1960–1975 | [Shared cases](../../schemas/vectors/deposit-review.json) include 63 money strings, 20 accepted situations, 18 incomplete or invalid entries and separate expected totals, differences and questions. Each engine also checks 1,200 combinations of five choices. |
| B1976–1982 | Session tests and [the packaged file](../../kit/test/bundle.test.mjs) cover review, optional figures, delayed controls, edits, a canceled discard, hidden inputs and print isolation. |
| B1983–1986 | Verify the paired phrases, source URLs, existing help routes and two rehearsal paths. Real-device type sizes, VoiceOver, printer behavior and resident comprehension still need human checks. |

Regenerate public copy with `node kit/make-deposit-words.mjs` and search
terms with `node kit/make-tools.mjs`. Both outputs are checked against
the committed Swift files. No transcript or personal copy belongs in a
fixture.

```sh
node --test --test-concurrency=1 kit/test/{deposit,help-search,housing,rental,printing,bundle}.test.mjs
swift test --package-path ios/Packages/HomerDomain --filter 'Deposit|Rental|HousingGuideTests|HelpSearchTests'
```
