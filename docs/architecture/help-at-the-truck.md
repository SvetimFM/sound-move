# Help at the truck

A sudden change at delivery is the wrong time to require a login, a route, a
registration lookup or a list of possessions. **Goods held or price changed?**
and **Ayuda en español** work before setup. **Help at the truck** is also
available inside a move. Use the phone symbol from an unfinished quote or
money entry. The guide offers six situations, each with a first step and
words you can read aloud. In Spanish the English request is available
alongside the translation. You decide whether it is safe to use it.

For **My movers haven’t arrived**, the [pickup plan](missed-pickup.md)
checks custody before the office response and optional time calculation.
Ask about a deposit separately. A transfer to a suspected scammer
needs a different response from a routine question about a credit.

For **The price went up**, there is a [short timing check](estimate-changes.md)
for an estimate replacement, new inventory, additional work, changed
measurements or a demand for payment. It works even over a private editor.
It never assumes the trip from a saved route. Go back once to the price
section or choose the held-goods response directly.

Under **Calling an agency** the [short call prompts](agency-call.md)
leave space for the actual problem. Confirm when and where it happened.
The separate preparation screen on a saved delivery report is available
in both languages. The public sheet has no access to that report.

## Information and limits

Checked December 27, 2026. Hours and procedures may change. These are
consumer agency lines. In immediate danger in the US, get to safety and
call 911. [Seattle CARE](https://www.seattle.gov/care/9-1-1-communications-center/what-to-tell-9-1-1)
explains what to tell the call taker and how to request an interpreter.

* For a household shipment within Washington, check the
  [UTC moving guide](https://www.utc.wa.gov/MovingGuide) and
  [complaint instructions](https://www.utc.wa.gov/FileComplaint).
  The UTC lists **1-888-333-9882** and two weekday call windows,
  9 am to 12:30 pm and 1:30 to 4 pm Pacific, with the line closed
  Tuesdays and Thursdays. If safe, try the company's supervisor first.
* For a household move between US states, see the
  [FMCSA FAQ](https://www.fmcsa.dot.gov/protect-your-move/faq)
  and [complaint center](https://complaint.fmcsa.dot.gov/).
  FMCSA lists **1-888-368-7238**, Monday through Friday, 8 am to
  8 pm Eastern. For a report about goods withheld, compare your
  records with the [federal evidence requirements](https://www.fmcsa.dot.gov/consumer-protection/protect-your-move/what-information-required-submit-household-goods-hhg-hostage).
  Ask about another category if some evidence is unavailable.
  Ask the carrier separately about [a written claim for loss or damage](https://www.fmcsa.dot.gov/consumer-protection/guidance-qa-question-1-what-if-there-are-problems).
* Ask about the entire shipment, including an interstate trip with
  a separate local leg. For a move within another state, start with the
  relevant state consumer or transport office. For a rental, separate
  storage or labor service, check the provider and its terms.
* For a payment or code already sent, contact the relevant financial
  institution or account provider independently. See the FTC's recovery
  guidance in [English](https://consumer.ftc.gov/articles/what-do-if-you-were-scammed)
  or [Spanish](https://consumidor.ftc.gov/articulos/que-hacer-si-lo-estafaron).
  Homer cannot reverse a payment or predict an outcome.

## State and permissions

The guide has no network client. Opening a fixed telephone link requests the
system dialer where supported. Following a web link opens the official site.
A call needs phone service and a site needs connectivity. No report, claim,
message or payment is submitted by Homer. A call or visit can have a history
in the other app or service.

`kit/src/assistance.mjs` owns the two languages, hours, numbers and links.
Run `node kit/make-assistance.mjs` and `node kit/make-cautions.mjs`
after edits. The payment guidance shares several lines with `TruckGuide.swift`.
`TruckLine.both` orders the two contacts using only an optional route
category for hired movers. A category cannot remove the second number.
Other steps with access to the household, including seeing recorded terms
and logging a demand, require a separate action.

The iOS cover takes the full screen. The offline file uses a second modal
dialog with an opaque backdrop. The browser guide cannot read the move or
the open editor. Its print view has public instructions only. Browser print
settings may add the file path to a header or footer. Check the preview
before sharing. Closing this guide forgets the language and topics. The
form underneath stays open. Leaving the app can still clear temporary
word checks or results, and closing a browser tab can lose unsaved work.

A copy opened without script execution already includes both languages,
the evidence checklist and the two blank PDF downloads. A file previewer
may not support links, downloads, forms or JavaScript. Use a current
browser and save separate copies of important records.

## Repeatable checks

1. Run `node --test kit/test/urgent.test.mjs` and the Swift `TruckGuideTests`.
   Check the source numbers again before release. Static parity checks do
   not establish that a line is staffed.
2. In the narrow local Safari fixture enter a fictional quote of $1,475.08.
   Open the phone symbol, expand the price change, switch to Spanish and
   press Escape. Verify that focus returns to the phone button, both fields
   survive and leaving the editor still asks before discarding them. Repeat
   with a $655.99 charge and the withheld-goods response.
3. Remove only the script from a temporary built copy. Navigate to the
   Spanish section from the initial links. Confirm both lines, local time
   zones, requests, evidence and the two blank worksheet links. Do not dial.
4. On the separate iOS rehearsal target, run
   `testPublicHelpWorksWithoutStorage` and
   `testTruckGuideHidesPrivateDraftAndRestoresIt`. Verify large text, dark
   mode, phone and iPad layouts and the reading languages with VoiceOver.
   These checks require a simulator or device. A successful link is
   insufficient evidence of the behavior.

## Moving day phone guide

A person helping with the move can send the same [public phone PDF](../../ios/Homer/Paper/Moving%20day%20-%20Seattle.pdf)
as someone planning on a desktop. The guide opens at the beginning,
even when downloaded from an expanded question. It never includes the
open question, unfinished text, private links, recipients or route.
The browser does not change the user's verified or pending move copy.
The app offers a ShareLink limited to a public bundle resource. The user
controls the next step. Neither client initiates a phone call or files a
report when saving.

The phone pages use the shared request text, numbers, office hours and
agency destinations. Reviewed December 29, 2026 with the sources above.
For a late truck, check the [federal pickup guidance](https://www.fmcsa.dot.gov/protect-your-move/how-to/subpartF)
when applicable. Compare identities with the [UTC carrier directory](https://www.utc.wa.gov/companies?exposed_select_industry=568&page=0)
or [FMCSA mover search](https://www.fmcsa.dot.gov/protect-your-move/search-mover).
Use [FMCSA's impersonation guidance](https://www.fmcsa.dot.gov/mission/help/broker-and-carrier-fraud-and-identity-theft)
and [complaint categories](https://www.fmcsa.dot.gov/complaint-center/FAQs).
The FTC explains [verification codes](https://consumer.ftc.gov/consumer-alerts/2024/03/whats-verification-code-why-would-someone-ask-me-it)
and [recovery scams](https://consumer.ftc.gov/articles/refund-and-recovery-scams).
The summary helps someone decide whom to ask. It cannot establish
authority, fault, the amount due or the outcome of a dispute.

Use the [handout procedure](../../kit/paper/README.md#moving-day-on-a-phone)
for revisions. Keep the full-size worksheets available separately.

## Open the ZIP with only a phone

A resident may have the ZIP, a file viewer and no laptop or data
connection. The first version of B2463 kept the four original files
together but required finding the handouts inside the HTML. An HTML
previewer may not run the guide or offer to save a download. The
current check
keeps the four existing entries and allows exactly two additions.

- **Moving day - Seattle.pdf** opens a list of six situations.
- **Rent help - Seattle and King County.pdf** opens the rental and
  shelter directory.

Use page 1 in English or page 2 in Spanish for either handout. Both
files must match the copies embedded in the HTML. A computer with
only the HTML should still be able to retrieve all four PDFs.
[Try the ZIP](../../kit/README.md#take-help-on-a-phone) from a files
app without opening a browser. Keep the filled worksheets out of it.

## When only the text file opens

The first 18 lines of the [start sheet](../../kit/start.txt)
fit the two route labels and consumer numbers, with immediate danger
first in each language. The introductory section uses lines of at
most 40 characters. A large text setting can still wrap them. The
public worksheets open independently. Page 1 is for the truck,
page 3 compares offers and page 4 records one problem. Keep any filled copy
private. The later instructions explain where to find questions to
ask, with or without a saved report.

Checked in Seattle on December 29, 2026. [911.gov](https://www.911.gov/calling-911/)
explains when an emergency call is appropriate. For a household move
entirely inside Washington, check the [UTC moving guide](https://www.utc.wa.gov/MovingGuide)
and [consumer line schedule](https://www.utc.wa.gov/get-help-utility-or-transportation-service/consumer-complaints).
For travel between states, review the [whole shipment](https://www.fmcsa.dot.gov/consumer-protection/protect-your-move/are-you-moving/what-interstate-move).
The [FMCSA complaint FAQ](https://www.fmcsa.dot.gov/complaint-center/FAQs)
gives its phone service hours. See the [evidence list](https://www.fmcsa.dot.gov/consumer-protection/protect-your-move/what-information-required-submit-household-goods-hhg-hostage)
and [complaint and claim distinction](https://www.fmcsa.dot.gov/protect-your-move/what-if-problems).
The numbers are printed so that a person with voice service can use
them offline. There is no live availability check.

The next text block after the two public handouts covers a payment
or login code. Both languages come before the longer instructions.
The guidance separates reporting a suspected payment scam to the
payment provider from securing a compromised account. It gives
no new numbers or links. Use trusted contact information. Before a
deposit, check the [listed office](shortlist.md#before-a-household-or-offer-exists).
Ask in writing who issued the estimate, who will handle the goods
and who gets paid. The guide cannot verify an answer.

Rechecked December 30 with the [UTC hiring guide](https://www.utc.wa.gov/hiring-mover),
[UTC complaint hours](https://www.utc.wa.gov/FileComplaint),
[FMCSA hotline information](https://www.fmcsa.dot.gov/complaint-center/FAQs)
and [federal warnings](https://www.fmcsa.dot.gov/protect-your-move/red-flags).
The FTC has advice on [verification codes](https://consumer.ftc.gov/consumer-alerts/2024/03/whats-verification-code-why-would-someone-ask-me-it)
and [reporting a payment](https://consumer.ftc.gov/articles/what-do-if-you-were-scammed).
See the Spanish guidance on [códigos de verificación](https://consumidor.ftc.gov/alertas-para-consumidores/2024/03/que-es-un-codigo-de-verificacion-y-por-que-me-lo-pediria-alguien)
and [qué hacer después de un pago](https://consumidor.ftc.gov/articulos/que-hacer-si-lo-estafaron).

The [text tests](../../kit/test/start-file.test.mjs) compare the
routes, numbers, labels, hours, agency destinations and emergency
wording with the public tools. [Distribution tests](../../kit/test_distribute.py)
extract the actual first file and try 16 incorrect versions, including
instructions that would redirect a call, delay a report or encourage
sharing a code. The [packager](../../kit/distribute.py) checks the
entire approved sheet before replacing an archive. Try a files app on each supported phone,
listen to the digits in both languages and check the small screen with
large type. A file check cannot tell us what a screen reader will say.
