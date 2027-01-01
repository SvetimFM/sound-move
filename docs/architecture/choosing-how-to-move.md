# Choosing how to move

The decision belongs to the household. A professional crew, a container, a truck rental
and a household vehicle are always visible in a stable order. The comparison never
books a service, changes a payment, contacts a company or resolves a safety concern.

## How a suggestion is made

1. Leave an unanswered driver, vehicle or placement question open. Only a clear no
   rules out a path. Crew transport can still be explored if nobody can drive.
2. Use complete cost worksheets that match the current inventory, route, timing, help
   and sources. Treat every missing or reopened price as unknown. For each method
   take the minimum low and maximum high across its worksheets. This is a range of
   household scenarios, with no assigned probability. One incomplete worksheet stops
   a cost comparison for that method.
3. Reconcile versions and scope first. Flag an optional limit below every feasible
   range. For time-sensitive moves check whether both days are settled. Surface
   outstanding scheduling, handoff and extra-payment questions. Keep warnings visible
   even when another issue is the headline.
4. For less work, start with a written full-service scope. For timing, a suitable
   vehicle and driver can give the household control if it packs and arranges the
   loading itself. Ask about dates when a crew is involved. If the relevant range
   crosses the limit, point out the tradeoff. No answer implies a company is safe or
   has space available on a particular day.
5. For cost, require complete evidence on every method still in play, including
   unanswered feasibility questions. A winner's high end must be strictly below every
   alternative's low end. A tie or overlapping interval gives no winner.

The spending limit uses exact USD cents. The upper end at the limit counts as within it.
A lower end above the limit is entirely over. All other partial overruns are shown as
such. Missing figures have no verdict, including with a deliberate zero limit.

## Changes and replay

`MethodChoice` takes a local snapshot. The store rebuilds the comparison basis inside
the transaction before creating the human `move.plan_selected` event. A changed basis
requires reopening. An offer can be released only after a separate acknowledgement.
The agreement, money, bookings and issues remain. Removing offer-derived dates
exposes any independent plans underneath.

Budget edits do not change a reviewed price or acknowledge an arrangement. The iPhone
checklist uses the start of the current run of equivalent plans, trip date revisions
and a move-specific home fingerprint. A changed home reopens container placement. The
guide clears relevant completions as it changes its in-memory copy. Because the guide
retains no street addresses, a resident can flag a change within a city explicitly.

An export contains the preferences and any limit. The app reviews them and regenerates
all identities and home fingerprints on import. If the person changes packing or
priority during import, old plan tasks start unchecked. Price and company checks must
be repeated on imported data. Calendars and printouts omit the limit. The app may
sync the saved preferences through the household's private database like other move
records. Nothing here is sent to a model.

## Rehearsal

- [36 shared decisions](../../schemas/vectors/moving-methods.json) cover ties,
  missing prices, unresolved versions, invalid amounts, timing and priorities.
  `MethodChoiceTests` and `kit/test/methods.test.mjs` also enumerate all 243
  combinations of the five three-way answers.
- [Seattle to Tacoma](../../schemas/vectors/seattle-choices.json) is assembled by
  `kit/test/decisions.mjs` using the actual forms. `SeattleDecisionTests` imports it
  three times, changes the packing decision and checks the calendar and address edit.
- `SeattleMethodTests` covers stale saves, rollback, relaunch, date changes and
  completed steps. `testChangingMethodNeedsAcknowledgementAndKeepsTheDispute`
  is the [simulator rehearsal](../testing/ios-rehearsal.md).
