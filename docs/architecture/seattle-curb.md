# A place to load in Seattle

Luis needs a moving van at his apartment on Friday at 8 am. He has a free spot
across the street. His sister can lend her sedan, and a container company could
drop off on Thursday. Checking those three possibilities must give three
different answers. The delivery address needs its own check.

**Plan Seattle parking** works before creating a move in the iOS app and the
portable guide. The timeline also has **Check pickup parking**, **Check pickup
notice** and their delivery equivalents. Pick **En español** on the worksheet
for the same prompts, dates and links in Spanish. City websites and phone
services have their own language options.

## What to check

The following sources were checked on December 27, 2026. Consult the live
pages for availability, eligibility, deadlines, fees and processing times.

| Situation | First question | Source |
| --- | --- | --- |
| Mailing address in Seattle | Is this stop inside the city? Check who controls the street. Ask the building manager separately about the loading dock, hours and overhead clearance. | [SDOT help and timelines](https://www.seattle.gov/transportation/permits-and-services/permits/permitting-customer-service-support) |
| Moving truck | Does it have eligible plates and a Restricted Area Permit to occupy a temporary zone? A passenger car cannot hold the spot. Observe peak-hour restrictions. | [Temporary no-parking conditions](https://seattle.gov/transportation/permits-and-services/permits/tnp) |
| Ordinary unpaid space | Who will get and mark the easels? Place them before the application, record the actual posting time and attach the printed notice on at least two signs per block. | [SDOT reservation instructions](https://www.seattle.gov/transportation/permits-and-services/permits/parking-permits/temporary-no-parking-permits) |
| Paid space | Which space IDs and address? Check installation dates, weekends and holidays and notify adjacent buildings. | [City map instructions](https://seattlegov.zendesk.com/hc/en-us/articles/360040785074-How-to-Check-Curb-Space-Availability-or-Search-for-Temporary-No-Parking-Reservations-Using-a-Map) and [the conditions](https://seattle.gov/transportation/permits-and-services/permits/tnp) |
| Portable residential container | Has Street Use approved the location and clearances before placement? Reserving the curb is separate. A paid space needs both steps. A trailer must stay attached. | [Storage containers and residential dumpsters](https://www.seattle.gov/transportation/permits-and-services/permits/storage-container-and-residential-dumpster-permits) |
| Loading zone, unknown equipment or uncertain space | Where can the provider legally load? Call Traffic Permits about the vehicle and space or Street Use about the container. The ordinary reservation instructions stay hidden. | [Agency contacts](https://www.seattle.gov/transportation/permits-and-services/permits/permitting-customer-service-support) |

No suggestion reserves a space, establishes permission or asks for a plate,
street address or GPS location. No estimate of the city's processing time or
the price of a permit is stored here. Only the person can open a link or start
a call. There are no answers in a destination URL. The worksheet keeps its
answers in memory for that presentation. Switching languages retains them.
Changing the use, city or space clears the time. Closing clears the form.

## Three time references

1. For an unpaid reservation, plan to post signs and notice 72 elapsed hours
   before use. The city describes a separate 24-hour enforcement minimum on
   its [reservation page](https://www.seattle.gov/transportation/permits-and-services/permits/parking-permits/temporary-no-parking-permits).
   For a reserved container space, confirm the 72-hour notice arrangements
   against the [specific instructions](https://www.seattle.gov/transportation/permits-and-services/permits/storage-container-and-residential-dumpster-permits).
2. The [zone application conditions](https://seattle.gov/transportation/permits-and-services/permits/tnp)
   give a 24-hour minimum for applications. Allow for processing and sign work.
   With a paid truck space, only the zone application reference is shown.
3. The checklist suggests starting the check 14 calendar days ahead for parking
   and 21 for a container. Homer chose those lead times to encourage an early
   call. The all-day sign reminder allows for a midnight start. It can land four
   calendar days before a spring move. Exact clock values are transient and
   never appear in reminders or calendars.

Start with Seattle local time even on a phone in another country. Given a day
and four digits, try the possible offsets on both sides of the local clock
change. Keep only instants that map back to the exact minute. If no instant or
two instants match, ask for another time. For 8 am Monday, March 15, 2027,
the 72-hour reference is 7 am on Friday, March 12. For Monday, November 8 it
is 9 am on Friday, November 5. Recheck the actual time before you act.

## Changes after the first check

The starting suggestion is the earliest applicable pickup or delivery window,
offer, parking arrangement or origin container placement. Do not assume the
container collection day at the old home means delivery to the new one.
Conflicting concurrent bookings leave the suggestion open. Users can choose
another day and time without changing any part of the plan.

The native checklist scopes each completion to one stop. Address and move date
edits are read in the same database snapshot as the move. Only event IDs,
the effective route data and the relevant records contribute to the completion
key. Even returning to a prior address or resolving two offline bookings in
favor of the original calls for another check. Payments, an unrelated booking
and budget edits leave it alone. The store rejects a stale completion in its
write transaction. A generic calendar uses an all-day label.

The browser guide has one writer. A plan change reopens the affected tasks in
the same update. Addresses are deliberately absent there. Mark a change of
sites on the profile even if the city is the same. Versions 1 through 4 of the
guide remain readable. The app asks for a new street check after import,
because the guide's checkmarks carry no proof about the new site.

## Reproduce the checks

- `python3 scripts/curb-vectors.py` builds the independent calendar and decision
  table using Python's `zoneinfo`. Review the diff when the time-zone data changes.
- `node kit/make-streets.mjs` regenerates Swift copy and references from
  `kit/src/streets.mjs`. Keep legal guidance short and review both languages.
- `TZ=Asia/Tokyo node --test kit/test/{streets,parking}.test.mjs` exercises all
  75 decisions, 27 calendar cases, time boundaries, bilingual results and task
  changes. Use `StreetReviewTests`, `SeattleStreetScheduleTests` and
  `SeattleStreetTests` for the Swift equivalents and persistence tests.
- For phone and tablet checks use the [rehearsal instructions](../testing/ios-rehearsal.md).
