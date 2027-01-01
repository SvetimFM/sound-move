# Time the crew and ask about a bill

For B293–B323.
A renter is standing at a truck. The dispatcher says the crew worked three
and a half hours. The renter saw a break and an elevator wait. Homer can help
reconstruct the work and ask what the bill includes. A device clock cannot
establish who was there, who caused a delay or what someone owes.

## Start with the next change

**Time the crew** works from setup or the truck screen. Start with work,
driving or an earlier typed time. A mark begins the named activity. Choosing
**I’m away** explicitly records an interval the resident could not observe.
Choose **Finish** to close the last interval. Start a separate log for a
different crew or visit. Keep a single shift together so its minimum is applied
once. No location, background service, camera, account or hourly price is
necessary. A phone can sleep between taps.

On the phone, saving each mark commits it to the local household. The move
screen offers the active log again after relaunch. In the browser, the tab is
the working record. **Save copy** and check the result before closing. An open
log in that file resumes with the same mark. A message or printout is
independent of a move file.

## A comparison the resident can reproduce

Use the [practice copy](../../schemas/vectors/seattle-shifts.json) or the
[protected practice copy](../../schemas/vectors/seattle-shifts-locked.json).
The practice password is `Practice only 🌲 · Mudanza del café`. It is public.
Never use it for a household record. The copy also contains unrelated delivery,
planning, inventory and payment records to check what stays private.

| Seattle reading | What started | Until the next mark |
| --- | --- | ---: |
| 09:05 | Work | 77 min |
| 10:22 | Crew break | 15 min |
| 10:37 | Work | 30 min |
| 11:07 | Drive | 25 min |
| 11:32 | Wait | 12 min |
| 11:44 | Work | 46 min |
| 12:30 | Finished | |

Try entering 10:37 after 11:07. Correct an old 12:28 finish to 12:30.
The superseded finish stays in **Earlier readings**. The closed intervals
add to 205 minutes. They include 153 work minutes. The drive counts once in
this example. Leave waiting undecided, exclude the crew break and enter 0
minutes of outside travel. That gives 178–190 minutes. Choose the nearest
quarter hour and a 60-minute minimum to get 180–195 minutes. At $180 per
crew hour that is $540–$585. A bill for 3:30 and $630 shows 15–30 minutes
and $45–$90 above this comparison.

The time rule, price, travel and minimum are examples. Consult the
[written terms and Washington sources](hourly-charges.md). One shift may
have a flat trip charge, different people, overtime or more than one rate.
Ask for a breakdown. Never deduct this illustration from a demand.
Record the amount requested, what was offered and any payment separately.

## Reuse a rate from planning

For B324–331,
choose **Use an hourly rate from planning** in the log. Expand the list and
review the numbered worksheet line. This is optional. The manual editor
remains available. Only empty rate and recording fields receive suggestions.
Even an explicit zero minimum prevents replacement.

Offers and stages must match exactly, including when there is no offer link
on either record. An hourly line must describe transport or labor and have
a single exact rate. Current sources, a complete revision history, an
unchanged move and rechecking an imported worksheet are prerequisites.
No worksheet approval or verification of the company is implied. A person
can still have unchecked costs elsewhere. Review each suggestion against the
written terms. A stale selection cannot commit.

The shift gets an independent price after confirmation. Copied fields are
the unit, price, rule, any custom increment and minimum. Worker count, drive,
wait, extra travel and billed amounts are specific to what happened. Existing
entries for this shift stay available. The worksheet and its title stay out
of the saved shift. Editing or erasing a plan later cannot change that price.
If the written rate changes, review the bill and edit its terms.

For the [practice estimate](../../schemas/vectors/seattle-hourly.json),
review the rental option. Loading uses $55.37 per person per hour and a
65-minute minimum. The plan assumes two workers. If three actually work
61 minutes each with no additional travel, the comparison rounds to 60
minutes then applies 65 once per worker. The exact result in cents is
5,537 × 65 × 3 ÷ 60 = 17,995.25. Homer shows $179.95–$179.96. Unloading
uses a different $180 crew rate. These numbers are fictional.

## Model and failure boundaries

* `CrewMoment` and `crew.mjs` store a whole UTC minute, original offset,
  activity, source and a separate entry timestamp. Taps use the device clock.
  A manual entry uses Seattle civil time or an explicit offset. An ambiguous
  autumn minute needs a choice. A missing spring minute stays invalid.
  Travel across an offset change uses elapsed UTC time. Replay consults no
  current clock. The supported range covers 2000–2099 UTC.
* One move can have 30 logs. Each spans up to 24 elapsed hours, 64 active
  marks including finish and 64 excluded readings. Back-to-back identical
  activities, duplicate minutes and a mark past a finish are refused.
  Correct within the neighboring marks or exclude a mistake. When a break
  separates two work intervals, joining them needs explicit confirmation
  of both the break and restart. Both stay in the excluded record. A
  mistaken finish can be undone. Removing the only mark requires erasing
  the log. Starting a new shift never auto-closes an old one.
* `CrewReview` and `Crew.review` only count adjacent closed intervals.
  An unfinished shift, unseen time or no observed work leaves the bill
  comparison open. Unknown driving and waiting widen one interval estimate.
  Outside travel and minimum need explicit amounts, including zero.
  Clock-style durations such as 3:30 and exact decimal hours such as 3.5 h
  both mean 210 minutes. A bare 3.5 is ambiguous and rejected.
* `HourlyShift` and `rates.mjs` apply the rule once to the sum, then the
  minimum once. Whole-crew hourly prices already cover the crew. A
  per-worker price needs a fixed count. Changing the basis clears the
  price and worker count. Price bounds retain fractional cents until
  rounding outward. Time and dollar comparisons work independently.
  A change recomputes the whole result from the observations.
* `MoveShiftRecorded` snapshots name the prior versions. A root owns
  the deletion unit. `CrewSeries` checks the parent graph, identity and
  every log before reading a result. A missing parent or inconsistent
  history prevents comparison, even when the last record looks usable.
  Each local edit rechecks the series inside the write transaction.
  Concurrent heads require an explicit review of every version and
  confirmation of one choice. The new record references all competing
  heads. A later branch requires another review. Choices are neither
  automatic nor based on a phone clock. See the
  [handoff decision](decisions/0011-handoff-record.md).
* A link names an exact offer. A newer version cannot change a recorded
  rate. Removing the original leaves the independently entered values.
  The native app marks the missing version. The guide warns and drops
  the link during removal. No shift changes a payment or files a claim.
  Erasing a log covers earlier versions and late edits. Erasing a move
  also covers every owned log. Independent files and shared copies remain.
* The private PDF or print view is one log, including historical readings,
  original offsets, assumptions and prices. The default itemization request
  contains no numbers. Each of observed totals, figures from the bill and
  comparison details needs a separate choice. The request omits addresses,
  party names, individual timestamps and earlier marks. Review the selected
  text. No message is sent automatically.
* A [version 6 move file](../../schemas/common/SeattleShiftFile.schema.json)
  contains the current shifts, earlier readings and any present earlier
  sections. Older files retain their original shape until a shift is added.
  Removing the last one restores the appropriate older format. A browser
  export does not carry a native sync graph. The
  [protected wrapper](decisions/0013-protected-seattle-copies.md) stays
  the same. Each phone import creates a new move, remaps exact links and
  marks roots as imported. A later local edit does not turn imported
  times into authenticated observations.

## Verification

Run from the repository root. Python uses independent civil-time and
rational arithmetic checks. Both engines consume the same
[325 examples](../../schemas/vectors/crew-time.json). The browser tests
check stale writes. The standalone script adapter covers an earlier start,
the corrected comparison, a private print path and erasure.

```sh
python3 scripts/crew-vectors.py
node --test kit/test/{crew,clockbook,reuse,shifts,locked,bundle}.test.mjs
swift test --package-path ios/Packages/HomerDomain --filter 'Crew|CostCalculation|CostOption'
swift test --package-path ios/Packages/HomerData --filter 'Crew|SeattleDemo|SeattlePlanner|MoveRemoval'
```

The [rehearsal](../testing/ios-rehearsal.md#crew-time-exercise) includes
the physical controls and interruption checks. A linked app, component
tests, generated paper and Safari accessibility observations each cover
different parts of this exercise. Separate device validation remains necessary.
