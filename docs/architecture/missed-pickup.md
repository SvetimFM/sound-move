# When the movers haven’t arrived

Mari is at the loading door. An unfamiliar number offers a replacement
crew in 40 minutes if she pays a second deposit. She has the paperwork
and a neighbor can help in Spanish. The first question is who has the
goods. Money already paid, a message about a cancellation, physical
custody and the time available are four separate facts.

## Try it

In **Find help** type *missed pickup*. In **Buscar ayuda** type *no
vinieron a recoger mis cosas*. Both show the pickup topic first.
Open it. Read the immediate safety instruction, confirm the original
window and call an independently verified office. The first request
is available without answering anything. The browser copy also has
a printable version and a short guide with scripting turned off.

Open **Make a pickup plan** or **Preparar un plan de recogida**.

1. A carton from an earlier trip may be with the carrier. Choose
   **I’m not sure**. Find the handoff record. Get a written account
   of what left and who has it. There is no timing worksheet here.
   If the carrier refuses to release the goods, open that topic.
2. Start over. This time Mari knows everything is still in the unit.
   Choose **No, we have everything**, then **They offered a different
   crew**. Check who would take custody, who would get paid and how
   any deposit is being handled. The request doesn't accept a change.
   Spanish includes an English request to show to the office. An
   answer to a deposit question need not involve a fraud allegation.
3. A request for a code or a new payment can take priority. The
   payment-pressure action opens **They want money or a code now**.
   If money or a code is already gone, open the provider guidance.
   If the caller made a threat, the safety action is always at the
   top. No question must be answered to leave or reach the phones.
4. The building confirms 90 minutes of access remain. The crew
   estimates 60 minutes to load and clear the space. Use **Check the
   time left** and enter 90, 40 and 60. Only 50 minutes would be
   available. That leaves a 10-minute shortfall. Ask about another
   arrangement. Changing a pickup window does not itself arrange
   keys, a dock, an elevator or permission to park.
5. Remove the 40. The old conclusion disappears. With arrival unknown
   the crew would need to be ready within 30 minutes. Change language
   to read the result together. Leave the step. The numbers are gone.

From the matching result, one selection opens the first action. Opening
the plan takes one further selection. From public truck help, expand
**My movers haven’t arrived** and enter the plan. Once there, one
answer gives a handoff question. If nothing has left, two answers give
an office request. A third opens the optional time check. The remaining
actions are entering the known durations and selecting **Check these
times**. These counts describe the interface. They do not predict how
long a caller, carrier or building manager will take.

## What the two implementations decide

The choices in [the portable guide](../../kit/src/pickup.mjs) and the
[iPhone model](../../ios/Packages/HomerDomain/Sources/HomerDomain/PickupReview.swift)
start from an empty list. Each transition must be possible from the
preceding answer. Two custody answers end in a request for facts.
The remaining answer opens four office responses.

| Office report | Ask for | Avoid assuming |
| --- | --- | --- |
| No answer | Assignment, active booking and window | A missed call cancels the job |
| Later time | Delay notice, new windows and price impact | An update means the resident agreed |
| Reported cancellation | Who canceled, terms, fees and deposit treatment | A guaranteed refund or an instruction to reverse payment |
| Different crew | Actual carrier, authority, payee, truck, terms and credit | Another deposit verifies a caller |

The worksheet takes one to four ASCII digits per known duration. Include
setup, loading and clearing in the work estimate. Enter time to the
earliest relevant cutoff. Enter the wait to the point the crew can
start, including any delay between arrival and readiness. Blank means
unknown for wait and work. Zero wait means ready now. Work must be
positive. A duration may not exceed 1,440. Reject invalid entries
in full, including pasted line breaks. The inputs are elapsed minutes.
A local time of day, travel distance, permit duration, fees, billable
time and clock changes never enter the calculation.

| Known information | Rule |
| --- | --- |
| Zero access left | Show that access ended, even if both optional fields are blank |
| Positive access with neither other value | Ask for at least one more value |
| Only work duration known | Subtract work from access. Give the latest start, a need to start now, or an existing shortfall |
| Wait at least as long as access | No loading time at that start |
| Only wait known | Give the remaining loading window. Ask about work duration |
| Both known with time to start | Compare the remaining window with work. Report the shortfall, exact fit or margin |

A positive result is conditional on the entered estimates. Nothing
ticks down in the background. Recheck after an interruption. The
worksheet cannot establish permission to stay, a safe pace, a right to
compensation or a new booking.

## Scope and sources

Reviewed December 29, 2026 in Seattle. Delays can occur without fraud.
The requests are short questions a resident may choose to ask. Terms
and legal remedies depend on the shipment and agreement.

- For covered interstate household goods carriage,
  [49 CFR ` 375.605](https://www.ecfr.gov/current/title-49/section-375.605)
  addresses a carrier unable to meet the pickup or delivery dates or
  periods in the bill of lading. It covers notice and expected dates
  or periods. A building's loading slot alone does not establish that
  the carrier missed that window. [FMCSA's discussion of delay expenses](https://www.fmcsa.dot.gov/protect-your-move/how-to/subpartF)
  supports keeping receipts and asking about recovery. Eligibility
  depends on the facts.
- Check the [broker and actual mover](https://www.fmcsa.dot.gov/consumer-protection/protect-your-move/pym-movers-vs-brokers-fact-sheet).
  A company that arranged transportation may not be the carrier.
  For a move within Washington, consult the [UTC mover check](https://www.utc.wa.gov/hiring-mover)
  and [household goods guide](https://www.utc.wa.gov/MovingGuide).
  [Tariff 15-C](https://www.utc.wa.gov/sites/default/files/2026-06/TV-250890%20-%20Tariff%2015-C%20-%20Effective%2020260101.pdf)
  addresses conditions at pickup, including access. A labor-only
  job, a rental, storage or an entirely different state can have
  other rules.
- [Seattle temporary no-parking zones](https://www.seattle.gov/transportation/permits-and-services/permits/tnp)
  and [restricted area permits](https://seattle.gov/transportation/permits-and-services/permits/rap)
  involve separate checks. The city calls for advance applications,
  including at least 24 hours for extensions. Check the vehicle,
  signs, permit and current restrictions with SDOT. See also the
  [parking walkthrough](seattle-curb.md). A private building may
  impose earlier cutoffs.
- For a suspicious payee, see the FTC’s [moving scam guidance](https://consumer.ftc.gov/consumer-alerts/2024/09/avoid-scams-when-you-hire-moving-company).
  If fraud is suspected after a transfer, use the provider’s own contact
  information promptly. The [FTC’s recovery guide](https://consumer.ftc.gov/articles/what-do-if-you-were-scammed)
  distinguishes methods. The worksheet never diagnoses fraud or
  requests a password, access code, bank detail or address.

## Privacy and maintenance

The public plan receives a language and a return path. The iPhone host
checks the visit. The reducer checks the page revision and, when doing
arithmetic, the current entry revision. The browser binds each render
to the controls it actually issued. It checks the owner, action, field,
disclosure, focus and availability. Replacing the language, page or
plan revokes old controls. An input event withdraws the old reading
and replaces the calculate button. The HTML contains only fixed prompts
and computed output. Entry strings go back through each control’s value
property so a line break can never become part of the markup.

Going back from the worksheet, hiding it or printing clears the
durations. Switching language inside the visible step preserves them.
The public printout cannot include a search term, decision, draft or
duration. Returning to the directory or closing the guide clears the
plan. The underlying editor keeps its earlier contents. A full page
unload follows the guide’s ordinary rules for unsaved work. A phone
call or external visit can leave history outside Homer.

The [word source](../../kit/src/pickupwords.mjs) supplies both clients.
Run `node kit/make-pickup.mjs` after changes. Changes to the first
responses and search also require `node kit/make-assistance.mjs`,
`node kit/make-cautions.mjs` and `node kit/make-tools.mjs`. Use the
[shared decision cases](../../schemas/vectors/pickup.json) and
[search questions](../../schemas/vectors/help-questions.json).
Use `node --test --test-concurrency=1 kit/test/{pickup,pickup-flow,urgent,help-search}.test.mjs`,
`python3 -B scripts/check-guide-controls.py` and
`swift test --package-path ios/Packages/HomerDomain --filter 'PickupReviewTests|HelpSearchTests|TruckGuideTests'`.

The cases cover all 12 reachable pages, 16 impossible paths, 26
valid time examples, 13 error combinations and 51 invalid pastes.
Each client also compares 81,356 combinations of remaining access,
start and duration with an independent finish-time calculation. The
guide tests exercise the bundled script with synthetic controls. They
cannot establish how a phone speaks the labels or where an on-screen
keyboard obscures an action. Follow the [device rehearsal](../testing/ios-rehearsal.md#late-or-missed-pickup)
and the [release checks](../testing/seattle.md) before distribution.
