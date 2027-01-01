# Talking to an agency about delivery

Jo saved a note on Wednesday about a delivery expected on Monday.
Jo hasn't heard from the office. No money has changed hands. Here is
one way to start the call.

> My household move is from Seattle to Kent. The delivery window ended
> Monday. I called the office twice and haven't heard back. I made a
> note on Wednesday. Can you help me check what to do next? Is there
> a deadline?

Tess is moving from Seattle to Portland. After pickup she gets a
request for money and cannot find out where her boxes are. An early
note says $7,250 was requested, $5,335 was offered and $200 was paid.
Those are three recollections. The account doesn't establish when
anything was paid or whether any of the amounts overlap. Tess brings
the original request and receipts. A correction arrives before she
calls. The call sheet leaves out the old explanation and all three
figures. She checks the latest documents first.

> Necesito ayuda con una entrega de Seattle a Portland. Corregí unas
> cifras y quiero explicarle lo que muestran los documentos. ¿Qué
> datos necesita? Si me falta un recibo, ¿qué puedo presentar?
> ¿Cuándo debo volver a llamar?

Use your own words. In an emergency, get to safety and call 911.
A checklist can wait.

## Two ways in

* Without a move, open **Help at the truck → Calling an agency**.
  In Spanish choose **Ayuda en español → Al llamar a la agencia**.
  Check the [public phone directory](help-at-the-truck.md) first if
  you need to reach someone right away. This route includes short
  prompts without using a household. The browser's static fallback and
  public print version contain the same questions.
* With a [delivery report](delivery-problems.md), open that report in
  **Issues** and choose **Prepare for an agency call**. Use **Español**
  or **English** at any time. The business, address and reference
  numbers stay off this screen. Check the original records yourself
  before discussing them with a verified agency.

Two reports can have the same heading and time. **Report 1**, **Report
2** and the spoken button labels use the order of reports in this move,
before sorting by urgency. These local numbers can change after removal.
They never identify an agency case. **Recorded** means when the note was
made. The private call sheet omits both the number and the timestamp.

Tell the person who answers what happened, when and where. Say if
you're unsure about a date. Distinguish the company that sold the move
from the one that picked things up. Ask how to provide records, whether
there is a deadline and when to expect an answer. Ask for a reference.
You can return to the report and add a follow-up separately.

After a correction, [review the original and later entries](delivery-problems.md#which-account-am-i-reading)
together in Issues. A new office call cannot undo that correction.

## What changes the questions

| Information from the chosen report | What you see |
| --- | --- |
| Late delivery or no answer | A description of the original observation. No refusal assumed. |
| A refusal to deliver, disclose a location or both | Which problem was reported. For an interstate mover, conditional questions about the original documents. |
| A later location, reported refusal or agency contact | A reminder to check the later information or any reference. No assumption about what the agency did. |
| A correction | Review the changed facts. Omit earlier assertions, the linked role and all figures from this conversation. |
| A release or partial delivery entry | Check each piece again. The truck count and report status stay as recorded. |
| Submitted or resolved | Treat this as the resident's own status. Ask the agency about its records. A resolved matter has no money to reveal here. |
| No reliable route, another state or a separate rental | Establish the service and whole trip first. No agency line selected. No federal refusal checklist. |
| **Show amounts from this report** | Earlier requested, offered and paid amounts only if recorded. A reported zero remains visible. A correction, release entry or closed report hides the option. |

Use the checkmarks only to gather originals. They start empty even
with an attachment, an offer or a payment on file. You can ask for help
with none checked. There is no score, qualification result or automated
filing. Switching languages retains the marks. Closing the notes or
leaving the active screen clears them and hides the figures. If
opening another app to call, have the originals handy.

## Agency references checked December 29, 2026 in Seattle

* Washington's [Utilities and Transportation Commission](https://www.utc.wa.gov/FileComplaint)
  explains the informal complaint process. The [published instructions](https://www.utc.wa.gov/ar/node/111)
  suggest trying the company first, including a supervisor. Do so if safe.
  Have the company name, service and account information if applicable,
  your contact information, steps tried and questions handy. Give private
  details directly to the agency. Check the [whole shipment](https://www.utc.wa.gov/MovingGuide),
  even if one leg is local.
* The [FMCSA Complaint Center FAQ](https://www.fmcsa.dot.gov/complaint-center/FAQs)
  distinguishes the incident location from the origin and destination.
  It asks people to explain uncertainty about a date. For a household
  shipment, the bill of lading number is required for the category
  FMCSA calls *hostage goods*. Other complaint types can proceed
  without that number. Check with FMCSA about the appropriate category.
* The [FMCSA evidence instructions](https://www.fmcsa.dot.gov/consumer-protection/protect-your-move/what-information-required-submit-household-goods-hhg-hostage)
  cover the estimate and bill of lading, proof of payment or an offer
  of payment, the demand for release, and documentation of refusal
  to deliver or disclose the location following payment. Ask about
  another category if records are missing. The checklist makes no
  finding about a refusal or chronology. The [complaint center](https://complaint.fmcsa.dot.gov/)
  is separate from this guide.
* FMCSA explains the difference between [filing a complaint and
  resolving a claim](https://www.fmcsa.dot.gov/protect-your-move/what-if-problems).
  For loss or damage ask the carrier about a [written claim](https://www.fmcsa.dot.gov/consumer-protection/guidance-qa-question-1-what-if-there-are-problems).
  See [one letter for several losses](loss-letter.md). Do not wait for
  a response to a complaint to check your other deadlines.

Hours and procedures can change. A published number cannot establish
whether anyone is available right now. An outside site or the dialer has its
own privacy behavior. No agency receives an entry from Homer.

## How the record stays separate

The public directory reads only the fixed words and official contacts.
The private entry reads the selected report's category and figures, its
own follow-up types, local outcome, linked role and current route.
The view never receives the note, contact detail, attachments, actual
timestamps, personal addresses or business text as prompts. The same
screen can show published contact options without sending the report
in a URL.

The iPhone binds a session to its household, move, route revision, service
and report revision. It checks the observable workspace when rendering
and acting. A changed record invalidates the view. The portable guide
binds each control to one document and one screen. A changed issue,
linked offer, route or status cannot reuse a prior button. Figures
aren't in the sheet markup until requested. The print area stays
separate. No call choices, temporary disclosures or checkmarks are
written to an event or included in a household download. Existing
entries in the report itself remain there. Close the underlying move
as well before leaving a shared computer.

## Verification

The acceptance plan
uses [28 fictional cases](../../schemas/vectors/agency-call.json).
`AgencyCallTests` and [the guide checks](../../kit/test/agency-call.test.mjs)
exercise the same decisions. `ReleaseReviewTests` checks the selected report,
contact history, report state and selected service. The [compiled guide
exercise](../../kit/test/agency-flow.test.mjs) drives the distributed
script, clears marks, tries stale buttons and reads a saved copy.

The guide harness supplies DOM events. It cannot assess layout, audio,
the native dialer, or an interaction with an agency. See the [phone
rehearsal](../testing/ios-rehearsal.md#b23532388--prepare-for-an-agency-call).
Use fictional reports. Do not call a public line to test a button.
