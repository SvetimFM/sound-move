# Finding a topic before or during a move

A resident with a new demand at the door should be able to ask for
help before entering a city. A resident with two moves should be able
to ask the same question without showing either household. The directory
opens local tools in the portable guide and in the iPhone app. It does
not answer open-ended questions or judge a carrier.

## Three routes to try

1. With no plan, choose **Buscar ayuda**. Type *me piden un código*.
   Open the first topic to see payment pressure. Repeat with *ya di mi
   código* for recovery. Both routes start with the same safety guidance
   and keep the other actions available. Review the
   [truck response and sources](help-at-the-truck.md) before changing
   advice or contact details.
2. Enter a city and leave setup unfinished. Ask *inspection* or *correo*.
   Switch the display language while keeping the same results. Opening a
   public tool, then dismissing it, should leave the city in place.
3. Open a saved move. Look up *parking permit*, then *weight ticket*.
   Read whether the tool can use this move before selecting it. A
   separate action inside the tool is needed to make a change. Close
   the move and repeat. Closed-move restrictions belong to each tool.

The direct urgent and mover buttons remain independent of search.
The portable guide keeps the full list in **More moving tools**.
On iPhone the magnifying glass is also available from setup, a move,
the household chooser and the recovery screen if storage can't open.
The default labels there follow the device language. Choosing
**Buscar ayuda** during setup starts the lookup in Spanish.

## Catalogue and routing

| Group | Destinations |
| --- | --- |
| Moving day and delivery | Truck help, weight tickets, missing or damaged things |
| Movers and prices | Company check, charge arithmetic, a rate, coverage for a loss |
| The old or new home | Mail, utilities, rental condition, rental deposit refunds, rent and housing help, last look and first night |
| Packing and transport | Parking, packing restrictions, cleanout, trips |

The first group is always first in browse mode. Both languages can
accept the same input. All 17 destinations open in the selected
language. The [trip and rate worksheets](trips-and-rates.md) also
let two readers switch language after entering their numbers.
Scope labels describe **possible** access. Checking a company, adding
up independent charges, exploring loss coverage, reviewing a rental deposit, finding housing help or planning a cleanout
can run separately. An existing move can inform the truck and trip
screens on the phone and the packing review in the portable guide.
The public truck contacts in the guide do not read a saved offer.
The portable **How Homer works** link uses the selected language to
open [file and privacy help](keeping-a-copy.md). The link is always
available below the results and is separate from the 17 topics.
It receives no search term or file contents.
The remaining tools support an active move in both clients.
See [navigation before and after](../product/through-a-move.md#finding-a-tool-before-a-plan-exists).

[helptopics.mjs](../../kit/src/helptopics.mjs) contains labels, detail
text, scopes and the fixed bilingual vocabulary. Run
`node kit/make-tools.mjs` after changing them. It checks keys, groups,
urgent options and the independence of paired clues, then generates
`HelpLibrary.swift`. The JS routing switch and SwiftUI switch map a
fixed key to a real sheet. The search text never supplies a parameter
such as a URL, script, phone number, file or record identifier.

### Ranking

[JavaScript](../../kit/src/helpmatch.mjs) and
[Swift](../../ios/Packages/HomerDomain/Sources/HomerDomain/HelpSearch.swift)
normalize punctuation, straight and curved apostrophes, case, accents
and compatibility characters. They compare ASCII words in a field
bounded to 160 UTF-16 code units. This bound can be reached in fewer
than 160 visible characters. A blank field lists all tools. Overlong
input clears the text and offers a retry.

Each distinct exact term contributes five points. A final unfinished
word of four or more letters can add three once. Complete supporting
words do not act as prefixes. A matching phrase contributes 16 and
a pair of independent clues contributes 19. A supporting word alone
cannot select a topic. At most three supporting points add to the score, with catalogue
order deciding ties. Each destination occurs once, with up to four ranked
matches. Urgent help remains available separately whenever it doesn't
appear. No confidence score is shown.

A second kind of pair uses whole phrases from two lists. Match one
from each list in either order, with an optional list of exceptions.
An entry gets 40 points once if any such pair succeeds. This puts a
rental truck **sent by the mover** ahead of two ordinary vehicle
clues. *My rental truck* can rule out that pair. The generator rejects
a phrase from one side that contains an entire phrase from the other
side. These weights only order the list. They cannot tell whether a
mover is legitimate.

An explicit danger phrase puts the existing conditional US safety
instruction first. It uses the same wording as the truck guide and
does not call anyone or imply that a crime occurred. A street number
of 911 in an address is not itself an emergency query. The list is
deliberately limited and may miss wording or surface an irrelevant
reminder. See [Seattle CARE](https://www.seattle.gov/care/9-1-1-communications-center/what-to-tell-9-1-1)
and the [National 911 Program](https://www.911.gov/calling-911/frequently-asked-questions/).
The app cannot detect whether a situation is dangerous.

For some statements about being prevented from leaving, the phrase
must end the query or have a specific continuation, such as *the
room*. Compare *they won't let me leave* with *they won't let me
leave a review*, and *no me dejan salir* with *no me dejan salir del
contrato*. An unexpected continuation can still hide a real emergency.
Keep the [direct truck help](help-at-the-truck.md) available.

A second ranking within ordinary truck help can suggest one of six
topics. The label describes a topic in neutral terms. Choosing it
expands a section after the safety instruction. Other sections remain
available, including the distinction between already paying and being
asked to pay. Emergency queries open general help. A number, name or
personal detail is never necessary.

An explicit [late pickup](missed-pickup.md) can bring up truck help
even when the text says nothing about a truck. Clearer clues about
money or a code already sent, held goods, payment pressure, an
unfamiliar crew or a higher price can change the suggested section.
Delivery, waste and vehicle rental terms can rule out the pickup
suggestion. A deposit dispute alone does not imply withheld belongings.
The safety and housing routes still take priority.

Similar precedence applies to [a missing office](shortlist.md#before-a-household-or-offer-exists)
or an unfamiliar crew. When truck help is among the matches, a
direct clue about a transfer already made, withheld belongings
or pressure to pay can move that section ahead of a company or
crew question. A sent payment takes precedence over a new demand.
Explicit rental deposit returns, urgent housing and safety retain
their separate routing.

A fixed renter section can also be suggested. These eight sections
use ordered rules. A complete clue, phrase or pair scores at least five.
A prefix alone does not reach that threshold. Phrases about a mover
or a vehicle can exclude a coincidental pair. Immediate safety language
takes precedence, followed by a specific renter match, then the other
suggestions. Broad housing words take the regular route to the directory.
See [housing sources and tests](housing-help.md).

A [rental return](rental-deposit.md) match of 16 or higher moves that
tool ahead of the generic walkthrough and suppresses the move-in
deposit shortcut. Safety and other specific housing routes still win.
Five help questions and one housing question about getting deposits
back now expect this worksheet. Generic inspection examples remain
with the walkthrough. Explicit mover, vehicle and installment phrases
suppress ambiguous pairs. The results remain choices.

## Containment

The JavaScript input lives outside saved forms. The controller records
the identity of live buttons and consumes the chosen destination
only while its opener is still present and no other sheet covers it.
An older copy picker is invalidated. Enter moves focus and does no
work on the household. Exit, page departure, a replacement render or
choosing a tool clears the input. A temporary tab switch can leave
it present. A print request during lookup prepares the blank public
checklist. Already downloaded files and existing print previews remain
independent.

On iPhone, the lookup checks household, move and closed state. New
input and language changes invalidate the previous set of choices.
Only a selected tool receives the current workspace. The field lives
in the presented view, with a privacy cover on interruption and no
restoration across relaunches. The lookup adds no database event,
portable format, model call, user preference, clipboard write or
network request. It cannot control a third-party keyboard, screen
recording, browser extension or device backup. Leave sensitive
information out of the field.

## Development checks

[The bilingual examples](../../schemas/vectors/help-questions.json)
are written by the developer. They include expected first topics,
leading truck sections, intentional misses, emergency terms and
ordinary look-alikes. They contain no resident data. These checks can catch regressions. They cannot measure user success.

| Set tested before the next revision | First topic as expected | Target absent from the ranked list |
| --- | ---: | ---: |
| Second set of 211 after the first 188 | 139 | 59 |
| Another 124 after the initial 507 checks | 91 | 24 |
| Another 90 after the next vocabulary revision | 70 | 17 |

The revisions added vocabulary for such cases as an unrecognized
vehicle and a Spanish rental deposit. They removed a false match for
payment pressure in *I want to rent a truck* and avoided treating the
whole word *move* as an unfinished *mover*. All those samples now
belong to the development set. A real resident could use different
words. In particular, a simple word match can miss negation, timing
and the direction of a transfer.

The [before-hiring checks](../../schemas/vectors/before-hiring.json)
add three sets of 199, 160 and 80 English and Spanish questions.
Each asks for a first topic, for the specific section of truck
help or for the absence of an emergency suggestion. Examples include
a crew in a rental van, a sight-unseen quote, payment demands, a
deposit on a home and a transfer followed by a new demand. See the
results and limits.

The original vocabulary suite has **761** first-topic checks, **194** section checks,
**45** empty matches, **28** safety queries and **19** routine queries.
Another 41 phrases must never offer the missed-pickup section.
It also uses each of the 34 translated titles alone and in 238 short
requests. Some questions appear in more than one type of check.
The packaged test runs both languages and all 17 routes, interruption
and keyboard paths, protected and ordinary files, stale buttons and
printing against a test surface. It cannot certify mobile browsers,
small-screen layout, large type, real keyboard focus or VoiceOver.

- Public checks run with `node --test --test-concurrency=1 kit/test/help-search.test.mjs kit/test/housing.test.mjs kit/test/bundle.test.mjs`.
- Swift checks run with `swift test --package-path ios/Packages/HomerDomain --filter 'HelpSearchTests|HousingGuideTests'`.
- Run the [iPhone rehearsal](../testing/ios-rehearsal.md#find-a-moving-topic)
  and a desktop screen reader check before publishing.
- Resident standards cover the
  lookup at B1497–1540, ambiguity at B1601–1606 and warning signs at B2489–2500.
