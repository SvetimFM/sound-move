# Checking a payment request

A Seattle resident gets a text asking them to send money to a new person while the crew is
waiting. Homer has two useful jobs here. Help the resident reach a trusted channel quickly, and
make discrepancies in their own records legible. Homer never takes a payment, decides whether a
mover is legitimate or communicates with anyone on the resident’s behalf.

## A request or a recovery

From public help, the money ledger or an offer, open **Payment help**. No saved move or
connection is needed. The first action is to pause and check with the office independently.
For a payment already sent, contact the provider immediately through a trusted channel. The
resident can read instructions for their payment method, or for a code or password, without
entering any personal information. The links are fixed destinations, never derived from
the request. External agency sites and phone calls need a connection.

The [checklist](../../kit/src/cautions.mjs) and [payment instructions](../../kit/src/paywords.mjs)
supply the same text in English and Spanish to the guide and phone.
After editing the copy run `node kit/make-cautions.mjs`, `pnpm kit:test` and the Swift tests.
The guide test checks the generated Swift copy byte for byte. It needs no separate resource
download or runtime parser. Review agency wording and link targets before a public release.

**Optional phrase spotting.** The resident can paste a short, scrubbed excerpt. The scanner
processes at most 4,096 UTF-8 bytes, applies compatibility decomposition, lowercases, removes
combining and formatting characters, and separates runs of ASCII letters and digits. It
compares complete tokens against a bounded set of English and Spanish phrases.
It will miss unusual wording, split letters and most other languages. It cannot understand
negation or intent. A match only moves a question up the list. The person independently
selects observations. An empty result never means the request is safe.

The input field clears after a check. There is no contact extraction, automatic clipboard
read, AI task, account lookup, saved flag, database event, move export, crash log or analytics
event for this activity. The guide excludes dialogs from printing. As with any input, the
operating system, browser, keyboard, clipboard history or screen capture can retain text.
Prefer the manual list whenever sensitive information is involved.

## What happens to a message

On December 29, 2026 we added the same check to urgent help in both
languages. [PayPanel](../../kit/src/paypanel.mjs) contains no move or
company lookup. The private offer route supplies rendered company text,
the first outstanding concern and a separate route to its evidence.
Changing the language of the instructions leaves the original English
record intact and announces its language. A missing reference never
selects a different offer. Going to the evidence clears the answers.

Both interfaces separate three things.

- **Manual choices** are observations selected by the resident.
- **Word matches** only reorder the questions and label the matches.
  No matching term can turn on a switch or supply an answer.
- **Recovery sections** open independently for multiple methods. Money,
  sign-in codes, identity information and access to a device can need
  different responses.

Changing language discards the unsent excerpt and preserves the relevant
keys. Changing task or ending the visit clears the answers. The phone also
clears them on backgrounding. The browser clears the excerpt on a hidden
tab, before printing and before opening mover help. It never prints an
excerpt, a selected answer or a company from this screen. A browser or
printer can retain a job already sent. Help above an editor omits the
input entirely. It can’t read the amount being edited or submit it.

The native [session](../../ios/Packages/HomerDomain/Sources/HomerDomain/PaymentHelpSession.swift)
uses an identifier for each screen and rejects commands from earlier
ones. In the guide, the current DOM nodes belong to a single render.
Only current controls can check a phrase, change the language or move
between request and recovery. No operation verifies the sender, opens
a pasted link or uses pasted contact details.

After updating either language, run the generator and check the
[56 snippets](../../schemas/vectors/payment-topics.json), including
warnings, boundaries, unsupported phrasing and accented text. Print the
blank checklist from both entry points with a fictional company already
selected. Leave a known name and amount in an unfinished charge.
Use the [phone rehearsal](../testing/ios-rehearsal.md#payment-help-in-spanish)
to check the same interruption on iPhone.

## Primary references

Reviewed December 26 and 29, 2026. Guidance may change.

- The FTC covers [pressure and demands for particular payment methods](https://consumer.ftc.gov/articles/how-avoid-scam)
  and [verification codes](https://consumer.ftc.gov/consumer-alerts/2024/03/whats-verification-code-why-would-someone-ask-me-it).
- The FTC gives [immediate reporting and recovery steps by payment method](https://consumer.ftc.gov/articles/what-do-if-you-were-scammed)
  and warns about [follow-up recovery scams](https://consumer.ftc.gov/consumer-alerts/2026/08/have-you-lost-money-scam-watch-scammers-who-say-they-can-help).
- FMCSA describes [warning signs before hiring](https://www.fmcsa.dot.gov/protect-your-move/red-flags),
  [blank paperwork and fields determined later](https://www.fmcsa.dot.gov/protect-your-move/blank-document-warning)
  and [impersonation of real carriers and brokers](https://www.fmcsa.dot.gov/mission/help/broker-and-carrier-fraud-and-identity-theft).
- The FTC also publishes Spanish guidance on [avoiding scams](https://consumidor.ftc.gov/articulos/como-evitar-una-estafa),
  [protecting codes](https://consumidor.ftc.gov/alertas-para-consumidores/2024/03/que-es-un-codigo-de-verificacion-y-por-que-me-lo-pediria-alguien),
  [acting after a payment](https://consumidor.ftc.gov/articulos/que-hacer-si-lo-estafaron)
  and [recognizing a second request for a fee](https://consumidor.ftc.gov/articulos/estafas-de-reembolso-y-recuperacion).
- Distinguish [exposed data](https://www.identitytheft.gov/databreach)
  from [identity misuse](https://www.identitytheft.gov/). For access to a device,
  see the FTC’s [tech support guidance](https://consumer.ftc.gov/articles/how-spot-avoid-and-report-tech-support-scams)
  and [instructions for regaining control](https://caldwellcounty.texas.gov/government/sheriff/cyber-safety).

## Two requests at the same price

The driver mentions a shuttle and stairs at the same time. The office
then withdraws the shuttle request. A reader of the old printed ledger
could see two identical amounts, down to the minute, with neither
a reason nor an indication of the withdrawal.

The [guide](../../kit/src/incident.mjs) and [Apple app](../../ios/Packages/HomerDomain/Sources/HomerDomain/IncidentDirectory.swift)
use the current order of the extra requests alone. A payment, refund
or expense never takes a charge number. The number matches Issues
and stays attached to the right row in a reverse display. The stored
ID joins the row to its current outcome. A removed request can
renumber later rows. Never use the display number to apply an edit
or to match two files.

**All extra requests** remains the sum of the requests on record.
It can include repeated demands or an amount later withdrawn. An
open or submitted request needs follow-up. Only a recorded resolution
removes it from that count. Reopening it restores it. A remedy,
delivery statement or change of status cannot pay a request. The
app does no arithmetic to infer a debt from these statuses.

The total and follow-up count use the same snapshot. A short summary
shows the first three relevant charge numbers, then an ellipsis if
there are more. Two copies can have the same count, or even the same
summary, and differ elsewhere. Keep both files until you have reviewed
the records. The [copy comparison](../../kit/src/fileview.mjs) explains
the count in both languages. For each position, it also checks the
amount and status until it finds a difference. In a test with 18
requests, the summaries start with the same three charge numbers but
Charge 14 has changed. It shows that first discrepancy without
displaying reasons or remedies. A difference in notes alone will
not be flagged. The [iPhone preview](../../ios/Packages/HomerDomain/Sources/HomerDomain/SeattlePreview.swift)
also displays each status before import. Labels are recalculated
from the new IDs after a confirmed import.

The [ledger print options](printing.md) keep status and free text
separate. Omitting the status still leaves each charge number visible
and the history labeled. A request’s remedy, amount sought, calls
and follow-up notes never appear in this output. A personal reason
typed into the ledger can contain anything. Review the selection.

For a [guide rehearsal](../../kit/test/request-history.test.mjs) use
two $2,400 requests and a $149.22 payment. Keep the payment between
requests and try a refund. Use [the protected exchange](decisions/0018-taking-a-list.md#bring-back-a-later-delivery-record)
to check a payment followed by both equal requests and eleven delivery
reports. The [restart check](../../ios/Packages/HomerData/Tests/HomerDataTests/DeliveryReturnTests.swift)
compares the reopened charge status with the original preview.

## One bill and a separate question about delivery

The temporary worksheet is available from public help without creating a record. Its only
inputs are the resident's full bill before payments, the credits printed on that bill and the
**whole** amount now requested. Never fill these fields with a separate demand or a deposit.
The resident can leave unknown amounts blank. A zero means the resident actually saw a zero.

1. Subtract stated credits from the full bill. Report an excess credit as an inconsistency.
2. Compare the amount requested now with that subtraction. Ask about omitted charges or a
   deferred balance. No amount calculated here is presented as the amount someone must pay.
3. Compare stated credits with the net payments on the selected agreement and earlier
   [revisions with the same parties](receipt-links.md). Count refunds negatively. Exclude other offers,
   unassigned payments, expenses and separate price demands. If there are no linked receipts,
   keep that absence visible when someone reports a credit.
4. Offer a read-back containing only the three supplied figures and a request for an explanation.
   Nothing is saved, approved, submitted or sent. A person can also record an actual transaction
   separately. A mismatch must never prevent recording what happened.

### Eligibility for the arithmetic example

The [Washington UTC consumer guide](https://www.utc.wa.gov/MovingGuide) and the
[Washington household goods tariff, items on estimates and payment](https://www.utc.wa.gov/sites/default/files/2026-01/TV-250890%20-%20Tariff%2015-C%20-%20Effective%2020260101.pdf#page=14)
describe release of goods for covered intrastate household moves. FMCSA addresses
[estimates for interstate moves](https://www.fmcsa.dot.gov/protect-your-move/how-to/subpartD)
and [price changes after loading](https://www.fmcsa.dot.gov/consumer-protection/protect-your-move/what-happens-if-my-household-goods-mover-increases-agreed).
The [FMCSA handbook](https://www.fmcsa.dot.gov/sites/fmcsa.dot.gov/files/2023-10/FMCSA_R%26R_Handbook_Web_v1.pdf#page=14)
also distinguishes partial loss. These sources describe different regimes. Delivery, final
billing, credit terms and loss claims are different questions. The sources do not establish the
rules for a particular user's shipment.

The worksheet only illustrates the 110% arithmetic that appears in both sets of guidance. Homer
makes the following conservative product choices. They are **not** a statutory eligibility test.

- Require an active delivery by a professional household carrier on a confirmed WA or interstate
  US route. Check the selected positive written nonbinding agreement and independent office
  confirmation. A recent name match, a broker or an imported verification alone cannot qualify.
- Withhold the illustration for missing paperwork, unacceptable credit differences, a request
  higher than the invoice net of credits, altered or supplemental terms, unreviewed services and
  recorded shipment discrepancies. A copied estimate marked agreed with the same terms can
  qualify. A changed baseline needs review. A separate demand with a new measurement needs
  shipment reconciliation.
- The resident must separately confirm the entire trip, original signed terms, one complete
  delivery, absence of added work or tariff exceptions, and invoice and receipt checks. Escalate
  uncertain facts to the regulator, particularly later requests for work, unusual access or
  tariff-defined impracticable operations. We never estimate an exception allowance.
- Illustrate **11 × written cents ÷ 10** against the **whole bill before credits**. When it
  falls between cents, show both adjacent cents. Never apply the ratio to a demand, subtract a
  presumed deposit from the example, round in favor of a party, pronounce a price lawful or
  unlawful, or instruct a person to pay or refuse payment.
- A new input or change to the underlying record clears the previous review. Recheck agency
  guidance before release. Review all referenced policies as they can change.

Cross-platform cases are in [delivery-bill.json](../../schemas/vectors/delivery-bill.json)
and [payment-topics.json](../../schemas/vectors/payment-topics.json). The reproducible
[delivery example](../../kit/samples/delivery.json) is wholly fictitious.
