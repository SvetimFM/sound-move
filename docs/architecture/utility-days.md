# Two homes, three dates

Ari starts moving into a Seattle apartment on Friday, January 8, 2027.
The truck arrives Sunday, January 10. The old lease runs through Wednesday,
January 13. The lease, utility and truck dates can all differ. Ari checks
each service with the account holder. Homer can keep a day for each home
and suggest when to start checking. Only the provider can confirm service.

## The conversation

1. A caller demands payment to avoid a shutoff. Hang up. Leave links,
   codes, financial information, prepaid cards and payment apps alone.
   Find a number independently on a trusted bill. For City Light and
   Seattle Public Utilities (SPU), Seattle lists **206-684-3000**.
   [City Light's scam alert](https://seattle.gov/city-light/start-or-stop-service/scams)
   and [SPU customer service](https://www.seattle.gov/utilities/about/contacts)
   are the references for this route.
2. Check who supplies power, who holds the account and who provides water,
   sewer and waste services. The city in the move never answers these
   questions. A new home opens with all four answers unknown, even if
   the resident just checked the other home. Switching languages preserves
   a draft. Closing the sheet clears the answers.
3. Ask the account holder and each provider to confirm the days in writing.
   For Seattle City Light, owners and tenants should report changes of
   occupancy or ownership within **10 business days**.
   [City Light's moving instructions](https://www.seattle.gov/city-light/start-or-stop-service)
   are the source for that notice. No calculated legal deadline appears.
4. A tenant can have an electric account. Owners open residential SPU
   water, sewer and waste accounts. A tenant can still owe a share under
   a lease. Ask the owner how it is divided, which days count and for a
   copy. [SPU's guidance for tenants and owners](https://www.seattle.gov/utilities/your-services/accounts-and-payments/start-or-stop-services/new-to-the-area)
   also explains removal of a tenant's prior online access.
5. Confirm the first day, any fees and how to avoid a gap. At the other
   home, ask about a closing reading, where the last bill goes and how to
   verify responsibility has ended. Give the forwarding address only
   through an independently verified channel. See
   [Seattle's start and stop instructions](https://seattle.gov/utilities/your-services/accounts-and-payments/start-or-stop-services)
   and its [utility portal](https://myutilities.seattle.gov/).
   Ask [Seattle customer service](https://seattle.gov/utilities/your-services/discounts-and-incentives/utility-bill-assistance)
   for free help in your language and about payment plans or the Utility
   Discount Program. The worksheet makes no determination of eligibility.

Sources reviewed December 27, 2026, Seattle time. Before distributing
a revision, check the number, account rules, language access, portal and
notice wording again. Other providers have their own rules. Nothing in
Homer contacts a provider, makes a payment or changes an account. Tapping
an official link or telephone number leaves the offline guide.

## En español

Si te llaman y exigen un pago inmediato para evitar un corte, cuelga.
No sigas enlaces, no compartas códigos ni pagues con una tarjeta
prepagada o una aplicación. Consulta una factura de confianza. Para
City Light o SPU, llama directamente al **206-684-3000**. Puedes pedir
[ayuda gratuita en tu idioma](https://seattle.gov/utilities/your-services/discounts-and-incentives/utility-bill-assistance).

Abre **Servicios y cobros sospechosos**. Elige la vivienda anterior o la
nueva. Comprueba quién suministra la luz y a nombre de quién está la cuenta.
Si es City Light, tanto propietarios como inquilinos deben informar de
cambios de ocupación o propiedad en un plazo de 10 días hábiles, según
[las indicaciones de City Light](https://www.seattle.gov/city-light/start-or-stop-service).
En SPU, solo los propietarios pueden abrir cuentas residenciales de agua,
alcantarillado y residuos. El contrato puede asignarte parte de los gastos.
Pide el desglose y una copia al propietario. Consulta
[la guía de SPU](https://www.seattle.gov/utilities/your-services/accounts-and-payments/start-or-stop-services/new-to-the-area).

Confirma por escrito la fecha de inicio, la última lectura y las facturas
que correspondan. El cambio se solicita al proveedor. Si usas el
[portal de Seattle](https://myutilities.seattle.gov/), verifica primero
que sea el proveedor correcto. En Homer puedes guardar una fecha de
servicios por vivienda. Las respuestas desaparecen al cerrar la hoja.

## Timeline rules

- An early planning check for each home appears during the move. Its
  reference is the resident's own utility day, or the first planned day
  of pickup at the old home or delivery at the new one. A missing date
  stays open. The truck day never prepopulates the utility date field.
  A competing truck date suppresses its fallback. An independent utility
  day survives a change in the truck booking.
- Start checking **14 calendar days** before the reference if possible.
  This is a product suggestion. It carries no cutoff, service delay or
  holiday calculation. A passed suggestion displays **Start now**.
  The day itself stays fixed, including on the other side of a year
  boundary. Check the provider's dates immediately, even on a late move.
- A saved day adds a separate dated check that survives the move to
  **At home**. Verify any other service on a different day with an
  ordinary reminder. The general **Utilities** appointment continues
  to support a label and date range and carries no inferred side.
- The normal calendar preview still controls what gets exported. Native
  upcoming events exclude the past. The portable calendar can include
  past days. Both use generic titles and the recorded dates. **Start now**
  never changes the saved date. Updating a move cannot rewrite a calendar
  someone already imported. Phone notifications remain opt-in with the
  same generic text and date-conflict rules as the rest of the timeline.
- A changed city, street, trip day or service date reopens the affected
  home's checks. The guide keeps just the cities and states. Its explicit
  within-city address change reopens both homes. Changing only a utility
  date leaves the comparison, the truck and any parking or elevator date
  alone. A change to a room or a cost leaves utility checks alone.
- A tick describes a personal reminder. A historical joint tick stays in
  completed reminders during the move. It cannot supply either new tick.
  Household members who choose different dates for the same home see a
  choice in the iPhone timeline. Neither service date or its dependent
  reminder goes into the calendar until they resolve it.

## Where the state lives

The guide's [wording and rules](../../kit/src/services.mjs) generate
`UtilityReview.swift` with `node kit/make-services.mjs`. The generator
permits only fixed Seattle HTTPS destinations. No account, role, answer,
address or billing dispute enters a URL. The guide's temporary editor
uses only selections. The print shortcut inside it prints the selected
advice, including the applicable renter or owner guidance. It does not
print the move. Print privately. The truck-help detour stays in the chosen
language.

Dates are a separate, explicit write. A date uses a single-day
`move.booking_recorded` with kind `services_old` or `services_new` and a
fixed label. It can replace only this home's current service day. Ordinary
appointment editing cannot write these kinds. Each service slot supports
concurrent first writes, competing corrections and an explicit resolution.
A stale editor is rejected against the active household and move within
the write transaction.

A `move.task_changed` key for the early check or the day itself includes
a local digest of the relevant home and date versions. A correction, a
return to an earlier address, or a deliberate date choice gets a new
version. A removal that can restore a prior day writes a same-batch
reopening for the relevant planning check. Its event identity changes
the version without retaining the removed day or booking ID. Earlier
activity remains visible until deleted. A restored date needs another
review. Checks belonging to a stale version are never displayed as current.

A [version 7 copy](../../schemas/common/SeattleServiceFile.schema.json)
uses the earlier itinerary shape with two additional booking kinds and
two allowlisted service checks. A day-of tick references an active
booking. Inactive service ticks, two active dates for one side, ranges,
custom labels, foreign keys and older envelopes with this new vocabulary
are rejected. Empty crew logs are represented by an empty array in v7.
A move without these additional dates or checks still saves in its earlier
format. Use this edition to open v7 files. On import, the resident sees
the dates and reported completions, and the phone rebuilds local keys
from its new household, move, date and booking identities. The password
wrapper is unchanged.

## Evidence for B651–675

- [Calendar, version and deletion checks](../../kit/test/utilitydays.test.mjs)
  take copies through all six earlier versions, correct and undo dates,
  exercise password protection, and reject malformed records.
  [Worksheet tests](../../kit/test/services.test.mjs) cover 162 answer
  combinations in both languages, language changes, the phone and
  portal routes, print boundaries and generated Swift equality.
- `SeattleUtilityDates` exercises independent corrections, replay,
  competing first edits, an undated plan, date boundaries, a legacy
  reminder, calendar data and source labels. `UtilityReviewTests`
  exercises the 162 combinations on the phone's domain model.
  `SeattleUtilityStorageTests` opens the [Friday example](../../schemas/fixtures/SeattleServiceFile/seattle.json)
  and its [password-protected counterpart](../../schemas/vectors/seattle-services-locked.json)
  in a temporary store. Only the fictional vector uses the test phrase
  in the test source. Do not reuse it.
- Safari's accessibility tree showed the customer service number and
  separate renter instructions at 320 pixels. Switching to Spanish,
  opening truck help and returning retained the draft. Switching homes
  reset all four choices. At 375 pixels an empty day failed, January 8
  and 13 stayed separate, and changing the 8th to the 9th reopened the
  new home only. At 1024 pixels a late December suggestion showed
  **Start now** while retaining January 8. These were keyboard and
  accessibility-tree checks. Physical phone, VoiceOver and human
  translation review are separate [rehearsals](../testing/ios-rehearsal.md).
