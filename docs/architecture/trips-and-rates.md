# Bringing the truck back and checking a price

Luisa needs two loads. A friend can help with the driving. The truck
has to be back in 90 minutes. She knows roughly how long the stairs
take. She has no good estimate for traffic yet.

These are the two short paths behind B1757–1786.
The portable guide and iPhone use the same examples. Neither needs a
new household to begin.

## What can we rule out already?

Open **Find help** and choose **Plan your trips**. Or try *devolver el
camión* in **Buscar ayuda**. Two loads between the homes normally need
three drives. The drive back between loads is empty. The last drive to
the rental counter belongs in extras, unless it is exactly the return
to the first home and the final return box already counts it.

| What Luisa knows | Each | Repetitions | Counted |
| --- | ---: | ---: | ---: |
| Miles between homes | 11 | 3 | 33 mi |
| Loading and unloading a full load | 45–55 min | 2 | 90–110 min |
| Everything else, including the rental office | 30 min | 1 | 30 min |
| Driving between homes | unknown | 3 | open |

That is **at least 30 minutes too long** before the first drive. The
120–140 minutes include only the work already entered. If she has
more time, leaving the drive blank never produces a promise that she
can make it. Extra miles and extra minutes have separate inputs.

Now allow 180 minutes. Enter 10–20 minutes per drive. Three drives add
30–60 minutes, for 150–200 in all. One end leaves 30 minutes to spare.
The other misses the return by 20. Confirm the actual return time,
location and any after-hours arrangements before choosing a rental.

The old calculation used driving as the prerequisite for the entire
time subtotal. The new calculation sums each known pair independently.
A missing time can hide a delay. It cannot cancel work that already
takes too long. The minimum of the known pairs is safe for detecting
an overrun even while the final maximum remains unknown.

* A resident supplies minutes or miles for a loaded trip. A pair with
  no high uses the low. Handling and extras may be explicitly zero.
  A high without a low, a backwards pair or a zero-minute drive needs
  correction. Mileage and time can be entered independently.
* With no driving and no positive time supplied, the duration stays
  unknown. A missing return estimate is an error only if a distinct
  return was requested for a dimension in use. The hidden fields
  cannot affect a trip with no returns.
* A complete estimate compares both ends to the available minutes.
  Equality at one end is reported as no margin at that end. With no
  deadline, there is no surplus or shortfall to display.

## What did the price include?

Open **Check a rate** or search for *tarifa por hora*. Try 100 minutes
of work and 12 extra travel minutes at $180 per crew hour. The price
covers the whole crew. A separate test uses three people at $60 per
person-hour. The fictional minimum in the paperwork is 120 minutes.

| Recording rule | Before the minimum | Billable time | Charge |
| --- | ---: | ---: | ---: |
| Each minute | 112 min | 120 min | $360 |
| Nearest quarter hour | 105 min | 120 min | $360 |
| Always round up to 15 minutes | 120 min | 120 min | $360 |

A matching total can hide different terms. Repeat with zero minimum
to see $336, $315 and $360. Check separate travel rates, waiting
time and overtime against the written agreement. The last rule is
available for a contract that specifies it. The app makes no finding
that a carrier is entitled to use it.

The other choices cover one price, units by the day or month, mileage
after a trip allowance, mileage after pooling several daily allowances,
and fuel. If unused miles expire each day, calculate each day separately.
For fuel, use all miles, including covered miles, and US gallons. More
miles per gallon lowers cost. The engines keep fractions through the
calculation and enclose a fractional cent between adjacent cents. The
[hourly charge design](hourly-charges.md) covers saved lines.

## What changes when two people read the same figures?

| Step | Data used | Effect |
| --- | --- | --- |
| Pick a help result | Tool and language | Clears the search. The worksheet never receives the query. |
| Change language | Current entries, including partial text | Keeps quantities, units and the selected rule. A previously requested result or error is presented again in the new language. |
| Change a number | That worksheet | Clears the old portable result. On iPhone the preview updates while typing. |
| Change the billing unit | New unit | Clears inapplicable quantities, prices and time rule. Review the new unit before entering money. |
| Ask a route question | Route and optional billing distance | Changes the guidance. No billing rate or mileage is drawn from a map. |
| Clear or close | Temporary entries | Discards them. No cost line, appointment, payment, file or trip is created. |

The guide uses a temporary form with local validation. On a language
change it reads that form, rebuilds its controls and restores the
current values. It cannot submit a previous form into a new editor.
After a field-specific error **Go to field** or **Ir al campo** returns
to the entry. A saved price editor has its own explicit add or update
action. Follow it with the usual review and save-copy steps.

The iPhone views own transient inputs. With places from a move, the
optional car check previews what would go to Apple. The resident
requests possible matches and reviews the endpoints before asking for
directions. The screen cancels obsolete lookups. A car route cannot
establish truck clearance, a delivery window or a carrier's billing
distance. The portable guide does no geocoding. Both accept manual
figures offline. English and Spanish cover the two tools and their
help. They do not translate household data, the saved-plan editor,
Apple results or outside sites.

## Washington and interstate questions checked December 29, 2026

Start with the route of the entire shipment. The tools include no
government price table or compulsory minimum.

* The [Washington UTC consumer guide](https://www.utc.wa.gov/MovingGuide)
  describes crew and time pricing for in-state household moves through
  55 miles and shipment weight and distance from 56 miles. Use the
  carrier's billing distance in whole miles. With no reliable number,
  ask which rule applies. This example excludes truck rental and
  labor-only help.
* For a local move, check [Item 230](https://www.utc.wa.gov/sites/default/files/2026-06/TV-250890%20-%20Tariff%2015-C%20-%20Effective%2020260101.pdf#page=65)
  and the [UTC alternate filing](https://www.utc.wa.gov/sites/default/files/2023-07/Item%20230%20-%20Alternate%20Time%20Recording%20Form.pdf#page=1).
  Ask about the nearest quarter hour, any election to record by the
  minute and the applicable minimum. For overtime, ask for the written
  estimate and proof of prior approval under
  [Item 240](https://www.utc.wa.gov/sites/default/files/2026-06/TV-250890%20-%20Tariff%2015-C%20-%20Effective%2020260101.pdf#page=67).
  Check the [current tariff and forms](https://www.utc.wa.gov/MovingCompanies)
  before relying on a dated version.
* For moves between states, compare the
  [FMCSA estimate guidance](https://www.fmcsa.dot.gov/consumer-protection/protect-your-move/how-can-i-avoid-unexpected-moving-costs)
  with the written services and any changes. A rate calculation by
  itself cannot settle the amount due.

## Checks and open work

| Bars | Evidence |
| --- | --- |
| B1757–1763, B1782 | [65 shared trip cases](../../schemas/vectors/trip-planning.json), `TripWorksheetTests` and [independent arithmetic](../../kit/test/worksheet.test.mjs). Four load counts, two last-return choices, eight missing-time combinations and six deadline cases give 384 checks in each client. |
| B1764–1769 | `HelpSearchTests`, `PriceChangeTests`, `TripPlaces` coverage, [help directory](finding-help.md) and [compiled form exercises](../../kit/test/bundle.test.mjs). Both tools used to be intentional English exceptions. The tests now require the selected language across all 16. |
| B1770–1777 | [16 calculations and 26 invalid inputs](../../schemas/vectors/worksheet-prices.json), `WorksheetPriceTests`, cost and hourly tests. Includes cents, MPG, crew size, price format, minimums, distance boundaries and an unknown route. |
| B1778–1781 | `kit/src/tripwords.mjs` and `kit/src/ratewords.mjs` generate the Swift phrase tables. Worksheet tests check regeneration, localized errors and escaped text. The [event adapter](../../kit/test/worksheet-adapter.mjs) tracks focus, language, submission and edits. It cannot measure layout or model a screen reader. |
| B1779, B1783–1785 | Household cost, crew and price tests plus the archive checks described in [the portable guide](../../kit/README.md). Swift compilation is separate from the [iPhone rehearsal](../testing/ios-rehearsal.md#trips-and-rates-in-two-languages). |
| B1786 | The two worked examples, sources and boundaries above. |

On a 320 px screen, with enlarged text and in a short landscape window,
check the two mileage options and the hourly rules. Tab from the title
through a language change, a reversed range, the correction button and
the result. Close and check where focus returns. Repeat with VoiceOver,
a hardware keyboard, airplane mode and a real optional map query using
public places. These observations still need a real browser or device.
