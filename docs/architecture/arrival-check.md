# Who arrived at the truck?

Mina booked through a broker. The truck has temporary signs. The paperwork
and the person requesting payment now name a different company. Her phone
is offline. She wants to know what to check first, what to ask on a call
and what she can safely show someone else.

## How the check works

Open **Goods held or price changed? → Check who arrived** or **Ayuda en
español → Verificar quién llegó**. On iPhone use public help. This path
starts empty even over an open plan. The regular help sheet still works
over a draft. It hides the shortcut to another check until that draft is
closed.

In a move, choose **Truck → Check who arrived**. Verifiable facts still
come from the paperwork, regulator and an independently reached office.
Homer makes comparisons and records what the resident reports.

1. If safe, pause before transferring belongings or money. For immediate
   help use the phone symbol. Read the public [emergency and hold guidance](help-at-the-truck.md).
2. Use the whole route. Check the **carrier**, which takes custody.
   Compare the same kind of registration on both sides. A unit number
   identifies a vehicle in the carrier’s own records. Leave a field
   blank when the corresponding number or name is unavailable.
3. Mark any changes, including a new payee, an unexpected price, pressure,
   key terms left open and a refused copy. If the goods are already in
   the carrier’s hands, the office question asks about location, delivery
   and release. For a truck the household supplied, confirm the helpers
   and rental directly with their providers.
4. **Compare now** gives up to three next steps. Read the other concerns,
   any missing information and the question to ask the office. Look up
   the number independently before calling. The question in Spanish also
   has an English version. Nobody is called, messaged or reported.
5. If the office disputes a detail, that response takes priority. An
   earlier denial remains visible after another answer. A confirmation
   recorded without an independent call stays unconfirmed. Checking the
   box afterwards requires a fresh answer.
6. **Edit details** keeps the entries available. A changed comparison
   clears the call. The results and optional note distinguish earlier
   concerns from current entries without copying the strings. **Start over**
   asks before clearing the check. Existing company checks remain.
7. Only an in-move check can **Review a truck note**. Read it, go back,
   close or explicitly save. In the guide it appears under **Truck notes**.
   Save a fresh protected copy to keep it. On iPhone use the receipt link
   to **Activity**. Removing an entry cannot retract a previously shared
   file or an existing printout.

### What a result means

| Observation | Interpretation |
| --- | --- |
| The seller identifies itself as the sole carrier | Show a usable name and explicitly labeled permit or USDOT as editable suggestions. |
| A broker names a carrier | Show the two roles. Suggest only the named carrier’s business name. |
| Two companies both appear to be the carrier | Ask the office to resolve the roles. Leave both expected fields open. |
| Identical markings | The entered text appears consistent. A name or number can be copied. It cannot authenticate a person, a vehicle or permission to collect money. |
| Different text or kinds of numbers | Ask the office to explain. A suffix, a leading zero or a different permit prefix matters here. There is no automatic alias, trade name or vehicle substitution decision. |
| A field is blank or unreadable | Show which pair remains unchecked. Preserve the other pair results. |
| A commercial rental or temporary sign | Request the carrier’s explanation. A short lease could be legitimate. |
| The resident supplied the truck | Set the carrier comparison aside. Keep questions about the helpers and any demands for money. |
| Earlier open company checks | Review them in **Movers**. Nothing in this comparison verifies authority, closes a concern or changes who is booked. |

## What runs locally

The core is `TruckCheck` in [HomerDomain](../../ios/Packages/HomerDomain/Sources/HomerDomain/TruckCheck.swift)
and in the [offline engine](../../kit/src/truckcheck.mjs). Both use the
existing mover check’s conservative normalization. A name comparison
accepts a limited Latin business alphabet and keeps accents, suffixes and
punctuation. The number parser requires a USDOT, HG or THG label and keeps
leading zeroes. A state number and a federal number have distinct types.
An MC number cannot supply either. A unit is a short identifier with a
digit. Common registration labels and long digit strings are excluded.
The app has no way to recognize every plate, number or trade name. Use
only the relevant public business markings and leave uncertain fields blank.

The [English and Spanish wording](../../kit/src/truckwords.mjs) is shared.
After editing it, run `node kit/make-truck.mjs` to generate
[TruckWords.swift](../../ios/Packages/HomerDomain/Sources/HomerDomain/TruckWords.swift).
The check has no lookup, camera, microphone, location, upload, payment or
model dependency. The phone symbol opens the separate official help sheet.
A browser print request during the check uses public guidance. Closing the
check drops the draft from the app. Browser history, keyboards, screenshots
and device-level tools remain under the resident’s control.

The saved summary comes from a small dictionary of fixed phrases. It fits
the existing 500-character limit. It carries no business names, numbers,
prices, photos or private text. Earlier categories remain until a confirmed
reset or close. A later check starts fresh. Prior saved journal entries can
be reviewed separately. Homer never parses a journal entry as an official
check, a delivery scan, an amount owed, a payment, a claim or a resolution.

- The offline guide compares the move, selection, terms, route, stage,
  company checks and unresolved concerns against the opening snapshot.
  An edit, reset, new preview or first save invalidates the old preview.
  Only the explicit save adds a crew entry to the in-memory journal.
- iPhone retains the reviewed note and a command identity for the check.
  The screen rechecks the current household, comparison and preview before
  saving. `HouseholdStore.saveTruckNote` checks the live board and the
  active household inside the SQLite write. A retry of that exact command
  can return the original record. A different payload or an erased record
  cannot be restored by replay. The normal household sync and deletion
  paths apply. Two disconnected devices cannot know each other’s latest
  changes until they sync.

## Basis and limits

Reviewed December 27, 2026, Seattle time.

- [Washington WAC 480-15-565](https://app.leg.wa.gov/WaC/default.aspx?cite=480-15-565)
  covers the permit name, permit number and USDOT markings on the two
  sides of covered motor vehicles. It provides a temporary marking
  exception for certain leases of 30 days or less. This screen neither
  determines coverage nor inspects a lease.
- [49 CFR 375.505](https://www.ecfr.gov/current/title-49/section-375.505)
  covers participating carriers, vehicle identifiers and payment
  information on an interstate bill of lading. See subsections (b) and
  (f) for required details and information that may be determined later.
  Ask about material blanks and keep copies.
- [FMCSA warning signs](https://www.fmcsa.dot.gov/protect-your-move/red-flags),
  [FMCSA moving checklist](https://www.fmcsa.dot.gov/protect-your-move/moving-checklist)
  and [FTC moving scam guidance](https://consumer.ftc.gov/consumer-alerts/2024/09/avoid-scams-when-you-hire-moving-company)
  inform the questions about rentals, paperwork and payments. No risk
  score, legal ruling, payment instruction or assurance of safety follows
  from a comparison.

## Repeat the checks

The acceptance cases
include a brokered move and hired helpers. The two engines run the
[same 32 examples](../../schemas/vectors/truck-checks.json). Tests exercise
both languages, label handling, changed answers, earlier denials, simultaneous
concerns, bounded notes, stale previews, retry, erasure and restart.

```sh
node --test --test-concurrency=2 kit/test/{truckcheck,urgent,bundle}.test.mjs
swift test --package-path ios/Packages/HomerDomain --filter TruckCheckTests
swift test --package-path ios/Packages/HomerData --filter TruckNoteTests
```

The bundled script test uses a UI adapter and real file bytes, including
a protected copy reopened in a fresh session. In macOS Safari the 320 × 600
Spanish public run compared different names and units against equivalent
USDOT text, changed the call answer and language, opened help, returned with
Escape and changed to a household rental. The 375 × 820 fictional move run
checked the expected carrier and reviewed, saved and removed one note. The
original selection remained. These observations use WebKit’s accessibility
tree. Check physical layout, touch, larger fonts and screen reading separately.
See the [iPhone rehearsal](../testing/ios-rehearsal.md#crew-and-vehicle).
