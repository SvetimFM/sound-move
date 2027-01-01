# Journey

The whole product is one continuous object: **the Move**. It has an origin, a destination, dates,
people, physical inventory, constraints, quotes, companies, contracts, payments, valuation, evidence,
milestones, exceptions, and eventually a new household. AI is not the product. It keeps turning messy
reality into a more accurate **Move Model**, and that state is worth far more than any chat transcript.

```text
                    THE MOVE MODEL

 People ─┐
 Dates ──┤
 Homes ──┤
         │
 Photos ─────► Inventory ─────► Volume / weight estimate
         │          │                     │
 Receipts┤          │                     ├──► truck / storage needs
         │          │                     │
 Quotes ─────► Vendor graph ─────► normalized comparison
         │          │
 Contracts ─────────┴────────────► obligations / risk / deadlines
         │
 Messages ───────────────────────► promises / changes / disputes
         │
 Move-day evidence ──────────────► condition + custody timeline
                                           │
                                           ▼
                                New household state
                                           │
                                           ▼
                                      HOUSE GENIE
```

## Rules for every screen

- Open with what we already know and what happens next, never with "How can I help?"
- **AI proposes; the human corrects.** Never make someone type 247 objects, and never fake certainty.
- Any fact can be tapped to show its source ("Section 8, Bill of Lading", span highlighted).
- Exceptions are cards with one to three concrete actions. "Needs your attention" shows at most three.
- Numbers that are estimates are shown as ranges.
- The system never asks for something it already knows.

## The twelve stages

Each stage lists the user's moment, what Homer does, the AI's job, and what gets written to the
ledger. Event names are illustrative until their schemas exist.

### 1. Create the move
**User**: two addresses (`Seattle, WA → Chicago, IL`), an approximate date (`Around June 18`), and one
of three big choices: *Scan my home*, *I already have an inventory*, *Help me estimate quickly*.
"Takes about 5 minutes. You can refine it later." Not a 40-question intake form.
**Homer derives**: distance; interstate vs intrastate (which rules apply); travel time; building and
parking constraints; apartment vs house; seasonal pricing; likely moving methods; a rough cost envelope.
**AI**: none needed. Deterministic derivation plus reference data.
**Writes**: `home.added` (origin, destination), `move.created`.

#### What someone can start on the Seattle branch

Alex is partway through entering a city when the crew asks for a
verification code. Choose **Find help**, type *they sent me a code* and
open the payment-pressure topic. If Alex already shared the code, *I gave
them my code* opens recovery guidance instead. Nothing is sent. Return to
the same unfinished city. On a Spanish phone or through **Buscar ayuda**,
Sam can ask *¿dónde dejo el contenedor?* in Spanish and open the street
review. Both can also browse without typing. [Finding help](../architecture/finding-help.md)
covers the boundaries when the move is already open.

A renter may need help before deciding whether to move. Sam looks up
*aviso de comparecencia* and checks the court route without opening a
household. Sam can keep the English interpreter request in view, ask
about the response and hearing, then share the general handout in both
languages. A helper can open the [standalone directory](../architecture/housing-help.md)
on a borrowed phone. An address, case number and income are unnecessary.

On iOS, choose **First step** to bring in a list, make a plan, check an offer,
walk through a room or estimate with quick picks. For **Plan my move**, choose
the method and check who packs and what matters most. A resident arranging a
rental can go straight to transport without counting furniture or entering
a company. **Places and dates** is optional. A pair
such as **Seattle, Washington to Portland, OR** in the first city offers
**Use both cities**. Check the two stops before creating the move. Choosing
an inventory path with no existing rooms opens either list entry or a room
name prompt as the next action. Creating a room does not activate its camera.
A mover-first start leads to the agreement desk.

In [the portable edition](../../kit/README.md), **Planning for** is an
editable way to organize tasks. Both stops and both dates begin open.
**Make my plan** starts with the current method. A list, an offer, an extra
charge and a delivery report each have their own path from the opening screen.
Trying an example keeps a valid setup separate in the current tab. Closing
the tab ends that session. Save a private copy to keep a move.

The first day is pickup. For a one-day move choose **Delivery on … too**
after setting the day. Choose **Exact** first on iPhone. An approximate
pickup leaves delivery open. Review the dates before saving and change
either one later. See [Kai's first plan](../architecture/first-plan.md).

The checked route directs the resident to sources for the whole shipment.
The city alone cannot establish which rules apply. Neither edition infers
a price or a property type from a place name. Costs require a written figure
or a rate and assumptions the resident can check. An overdue pickup can move
a planning prompt to the truck without changing the stage. A request for
money and a refusal to release goods remain distinct through all these paths.

#### Plan the drives

Open the tools for rates, trips and parking. **Plan your trips** works offline with whole minutes and miles. Try one vehicle,
two loaded trips and a drive back in between. Loading and unloading count per load. Allow
extra time once for collecting the vehicle, breaks and drop-off. A partial total can rule a
window out. It cannot show that the move fits. Inside a move, compare your own estimate
with a temporary [Apple Maps car route](../architecture/privacy-and-security.md#temporary-apple-maps-checks).
Check the actual billing distance with the mover. Only reviewed prices feed the cost options.
Two readers can [check time and price in either language](../architecture/trips-and-rates.md)
without retyping. Compare a 90 minute deadline with 120–140 minutes of loading, unloading and
returns to the rental office. Those figures alone rule out the deadline before counting traffic.

### 2. Walk through your home

Before creating a move, Lee chooses **Check scanning on this device**.
[The sample check](../testing/room-scan.md#check-scanning-without-a-move)
tries a generated list and label. It also checks two picture formats.
Lee can see which camera tools the phone offers without granting access.

With online tools paused, Lee opens **Rooms & inventory**. A LiDAR
phone can [measure furniture](../architecture/decisions/0020-room-scan.md).
**Quick picks** works without it. Lee counts one chair by hand and two
more using a temporary photo. Only the approved quantities go back
to the draft. **Keep a room photo** is separate. Lee chooses to keep
a photo of a shelf and checks the smaller copy before saving it.

With online tools enabled, Lee opens a kitchen on iPhone and chooses **Walk through this room**.
Before the camera opens, Lee can include an earlier room measurement
or selected context from the list. Lee checks which names and counts
would go to online recognition and keeps them private. During the walk,
Homer sends sampled views, asks questions and suggests belongings.

**Finish room** opens the [local review](../architecture/guided-room.md).
Lee sees a lamp, an estimated dish count and a possible repeat of a
measured cabinet. Lee combines two sightings of the same cabinet
without doubling its count, corrects the number of dishes, and adds
the lamp without the photo that shows the whole kitchen. Homer only
keeps the choices Lee confirms. Preexisting photo and measurement
reviews are available from **Earlier reviews**.

For an offline move, Lee can start with a manual list or keep photos
without requesting recognition. The portable guide supports counting
by hand. Guided camera capture is an iPhone feature.

#### Check how a sofa was sized

A room scan can show a clear outline of a sofa without telling Lee
whether it has a steel frame. Lee checks the volume and its scan score,
then a separate [weight estimate](../architecture/scan-weight.md).
The estimate uses the category at scan time. Lee can enter better
totals in **Review item**. The mover's own figures stay separate.

#### Count a room by hand

With **Quick picks**, enter one count for each group or tap plus.
Change the offered names between English and Spanish and add your own.
[Review each line](../architecture/count-a-room.md). Six chairs can
share a count. Four cartons get four numbers. On iPhone the loose
groups are still undecided. The portable guide’s **Count a room**
shows a plan for each line before you add it.

#### Bring in a list you already made

Choose **Use my own list** and tap **Bring in a list** from the new move. The same action is available in Rooms & inventory and in the portable edition. Paste
room headings, copied cells or a note. For a spreadsheet, choose an exported
CSV or TSV file. The [review](../architecture/room-lists.md) keeps the counts
together and shows what goes on the truck. Edit a row, skip a donation entirely
or give it the plan **Donate** to retain the entry. Check duplicates before
adding. Each box keeps a separate number. The guide and the phone both support
English and Spanish column names. No online processing is involved.

For a printed inventory on iOS, Lee chooses **Scan a paper list**,
taps **Scan one page** on a supported phone and checks one column
against the original. A regular photograph works too.
Only [selected lines](../architecture/decisions/0021-printed-inventory.md)
go to list review. A line with a missing count needs an explicit number.
Lee leaves a duplicate chair off before approving the room. One
lamp is under a crease. Lee taps **Type from this page**, moves the
strip, enlarges it and enters one lamp. On days when recognition is
unavailable, Lee can start with this same action from the preview.

The mover later hands Lee a two-page form. In **Movers**, Lee
chooses **Photograph paperwork → Scan document pages**, adjusts the
edges and checks the bottom line of each page. The total was clipped,
so Lee replaces the second page and checks both again. **Save copy
to this move** keeps the [reviewed PDF](../architecture/decisions/0025-document-camera.md).
Lee opens it offline at pickup. The chair count stays the same.

### 3. Homer understands the move
**Shows**: estimated belongings **1,120–1,390 ft³**; destination space **~18% smaller**; "You probably
cannot comfortably take everything as-is. We identified ~210–280 ft³ of low-priority or
storage-suitable items." Then **Make everything fit**: items ranked by space impact. "Removing the
sectional, garage shelving and guest mattress would reduce estimated volume by ~240 ft³ and likely
put you within the comfortable capacity of the new home." Not "would you like some decluttering tips?"
**AI**: ranking and fit reasoning on top of deterministic volume math.
**Writes**: estimate projections; the dispositions the user picks.

#### Try this on the Seattle branch

Alma has 15 pieces in three rooms. She wants to keep all 12 tools.
Open **Will it fit? → Try a smaller load** or, in the portable guide,
**Belongings → Try a smaller load**. Compare the current 291–365 ft³
with a studio. Try leaving the sectional, shelf and guest mattress out.
The 12 tools still take 110–130 ft³. Add the shelf back and see why
148–180 ft³ may be tight. Try a different home size or cancel.

When Alma is ready, she gives each group a plan and updates the list.
No mover is contacted. A saved estimate still describes the old load.
She can draft a question about the new price or bring any group back.
The [worked example](../architecture/space-at-home.md) shows the
deterministic ranking and how the same line is counted in each client.

### 4. Branch the move
**Shows**: a recommended plan (professional interstate mover $4,800–6,700; one small storage unit for
3–6 months at $90–140/mo; you pack boxes, movers pack fragile furniture, saving ~$900) and
alternatives (PODS + local labor $3,900–5,100: more scheduling work, lower custody-chain risk).
Sliders: **lowest price ↔ lowest hassle**, **flexible ↔ exact dates**, **I'll pack ↔ do everything**.
**AI**: works inside the constraints the user set with the sliders. A far better interface for a model
than a text box.
**Writes**: `move.preferences_set`, `move.plan_selected`.

#### What someone can try on the Seattle branch

Open **Timeline → Compare or change your plan** (or **Compare ways to move** on a new
move). Compare hiring a crew, a container, a rental and a household vehicle. Try a household
that needs loading help and has no driver or container space. Try the same route with a driver,
a suitable vehicle and timing as the priority. Only checked, current cost options can establish
a low price. [The rules](../architecture/choosing-how-to-move.md) explain the limits and what
saving actually changes.

Open the transport comparison from move home. Correct an inventory line before relying on the
range. Look at volume and payload separately, especially for books. The comparison allows 75–85%
of nominal volume for packing, a planning assumption with low confidence. Verify the actual
equipment and loading constraints with the provider. The budget accepts ranges and keeps missing
fees visible. It requires the resident's prices.

Open a booking PDF from the document library, paste a confirmation or enter terms by hand.
Labeled lines work locally. The optional online reader asks which lines it may use. Check the
indicated page, correct individual terms, then save. A revised reservation keeps the previous one
available for comparison. A product name opens questions about that equipment and the particular
items in this move. Verify exclusions and deductibles in the actual agreement. See
the acceptance checks for heavy, missing and ambiguous examples.

### 5. Find my mover
**Shows**: "We'll build your shortlist", evaluated for *this* move (route, inventory, stairs and
elevator, date flexibility, volume, specialty items, services). Not "Top movers near you ⭐⭐⭐⭐⭐".
It makes **carrier vs broker vs who actually has custody of your stuff** impossible to miss:

| | Company A | Company B | Company C |
|---|---:|---:|---:|
| Quote | $5,240 | $4,750 | $3,890 |
| Our expected final | $5.2–5.8k | $4.9–6.1k | **$5.8–8.2k** |
| Carrier | Yes | Yes | **Broker** |
| Quote type | Binding | Nonbinding | Nonbinding |
| Inventory match | 96% | 89% | **63%** |
| Risk | Low | Medium | **High** |

The $3,890 quote stops looking cheap. **This is the product earning its $49.99.**
**AI**: fit and risk reasoning. Authority and broker status come from deterministic FMCSA lookups.
**Writes**: `vendor.added`, `vendor.verified`, `move.vendor_shortlisted`.

#### Check someone before paying

**Check a mover** is the first card on the first screen, in English and Spanish, and works
before a household exists. Paste what the mover sent, choose a PDF or a photo, or type a USDOT
number. The phone reads it, keeps addresses, contacts and codes behind, and shows the exact text
before anything is sent. A line that says how to pay a deposit goes whole, phone number and all,
because that line is what the check is for. A saved quote has the same action on its card.

The [receipt](design-system.md#the-mover-check) says what to do first. Homer never pays and
never writes to a real mover. The only number it suggests is the one on the federal record.
**Not found**, **no number to look up** and **no answer** are three different sentences.
The household's records have no event for a check, so keeping one means sharing it as text.
A made-up mover with a fair paper and a hostile one is there to try, with a helper that
believes everything the paper says.

**Compare it by hand** stays inside the same screen, needs no connection, and is what opens
when the household's records can't. The person on the phone supplies a real company’s name
and number. Compare one party with an
[independent source](../architecture/shortlist.md#before-a-household-or-offer-exists).
If the office disputes the offer, Homer puts that ahead of matching details.
Closing the check leaves the move alone.

On the details step they can [paste one English listing](../architecture/shortlist.md#optional-listing-on-the-details-step)
from the regulator. They check the preview and choose whether to use
those details for blanks. A Washington permit marked canceled stays
visible even when the name and number match. A seller who offers to
move the goods but whose entry describes only arranging a move prompts
a separate check of the actual carrier. Switching languages keeps the
same decision. Changing the route or role clears the listing.

#### The Seattle shortlist

From Movers & agreements, try a referral or a few copied UTC rows. The list can start before
a PDF exists. Compare company names, public numbers, independent phone checks and the service
the regulator actually lists. Prepare the same request for each candidate. The message starts
without household details. Record a sent request, survey and follow-up as they happen. A
written offer gets its own record, with a link back to earlier questions. See
[the boundaries and rehearsal](../architecture/shortlist.md).

### 6. Quotes come to us
**Seattle branch.** A person can share a PDF, email with one supported plain body or selected
text from a participating app. They can also open a file or paste directly. Homer lists each
pending item, with a choice to review or discard it before creating a move. A message keeps
only recognized lines and payment word matches for review. Each decision about an offer,
reservation, date change or extra request is independent. A weekday without a week requires
an explicit calendar choice. See the [handoff decision](../architecture/decisions/0010-reviewed-incoming-items.md).

**Target journey**
**Shows**: "**We found 7 differences from your move inventory**": sectional missing; 18 boxes instead
of an estimated 34; long-carry fee unspecified; stairs excluded; possible destination shuttle;
valuation set to minimum released value; quote is nonbinding. Then **Before you sign**: estimated
realistic cost $5,400–6,300 vs quoted $4,280, ⚠️ high variance risk. Then **Questions to send this
mover**: one tap drafts a short email from the structured facts. Every exchange becomes negotiation
history.
**AI**: classify → extract terms with source spans → diff against the inventory → risk flags → draft.
**Writes**: `document.received`, `quote.extracted`, `quote.analyzed`, `message.drafted`, `message.sent`.

#### Two estimates with the same name

Jules shared the same PDF twice while waiting for the phone to find
a household. Neither copy has a destination. The last move and this
one both end in Bellevue. Jules recognizes the later pickup date,
checks the move reference and keeps the first PDF there. The second
copy stays in Shared items. When Jules opens it later, Homer can
check the saved original or restore missing bytes. It cannot remove
another pending copy just because the contents match.

A different company’s PDF is locked. Jules can ask for a readable
copy, enter the terms by hand or discard the pending copy. A warning
about the first company’s operating status still has a place in the
summary even with several failed imports. See the [offline save and
recovery checks](../architecture/importing-pdfs.md).

#### Check the figure against the page

A mover lists 4,850 lb, $4,850 and a packing credit of $300. In the quote card, touch
the total. Compare the whole printed price with the highlighted line and enter it if
the reading used pounds. Open the packing line and choose **Credit**. Check the
negative preview. A second household phone can fill in the missing line from the
original even if the suggestion exists only on the first. The comparison, questions
and planning scenario use the checked values. No edit can sign or rewrite the saved
agreement. When two people make different corrections offline, the card shows the
different entries and asks them to check the page. Add a missed line separately.
Check for duplicate fees before confirming the list. See [how evidence travels](../architecture/quote-figures.md).

An exact match on the first page can still require review. A later
price change or “Sin depósito” on a scan can withdraw an earlier total
or deposit. In [an earlier reading](../architecture/quote-figures.md#what-travels-to-another-phone),
check the complete written price and all its charges before using a
sum. A person on another phone can make that decision from the original
even without the first phone’s suggestions.

#### Check a list without starting a plan

A relative opens **Check charges → En español** on the portable file.
They paste a $5,000 charge, a $300 credit, $150 for fuel and the written
$4,850.01 total. They leave the hourly rate separate and mark the deposit
as a written zero. The difference is one cent. Read the question together.
Return just the total to a quote. Later, change only its deposit. The mover
name and piano instructions survive. The offer requires a fresh review.
When both stops were pasted in From, choose **Use both cities** or continue
with an open route. A canceled quote leaves setup unchanged.

On iPhone, a neighbor has only an email. In **More moving tools** they
open **Revisar los cargos** and work from the original in Spanish. They
leave out a duplicate, correct one amount, add the deposit separately
and compare the listed items with the total. They ask for the missing
$95 in writing. Closing the [temporary worksheet](../architecture/checking-a-written-price.md)
leaves no move, bill, payment or accepted price behind. They can open the
same check from **Money** in a move.

#### Read two offers together

In **Movers**, choose **Compare two offers**. A disputed payee on a
carrier’s call comes before any price comparison. Follow the record
number back to the original, including across substitutions. Compare
who takes custody, what the mover priced and how the full window fits
the building reservation. Swap versions without changing the plan.
A separate draft for each version leaves the other bid out. See the
[Seattle to Portland rehearsal](../architecture/offer-choices.md).

#### Ask three companies for the same work

Choose **Movers → Compare three offers**. On two of the documents,
different brokers name the same carrier. Read the call to that carrier
before looking at the prices. A $4,280 quote with a $650–$1,100 shuttle
could cost more than the $4,850 quote. On the third offer, three services
still need a price or written confirmation. Check the box counts and
delivery dates. Take two records into the detailed comparison, prepare
questions for just one office and return. The [three-offer example](../architecture/three-offers.md)
shows which checks still belong to an earlier version.

#### Compare the mover’s inventory

Open the offer and its count comparison. Choose **Read the mover’s list**
for a paste or spreadsheet export. For [an offer on paper](../testing/room-scan.md#check-an-estimate-on-paper),
put the item names and quantities in the picture together. Enter 4 dining
chairs and 18 boxes from the quantity column. Skip row numbers 77 and 78.
Leave the uncertain lamp unchecked. The guide keeps the picture beside
the offer text while you type. On iPhone you can also start with names
from a photo, a linked PDF or available checked rows. Check short counts first, decide
which room a repeated label belongs to and leave the rest unchecked.
Applying fills only blank fields. Save separately and review a correction
request without room or item names. A later proposal starts a fresh list.
See [the worked example](../architecture/compare-inventory.md).

### 7. Contract review becomes almost invisible
**Shows**: not "here's a summary of your 18-page agreement" but **What changed?** Price $4,850 → $5,220.
Pickup June 17 → June 17–19. Delivery represented as June 22–25; contract allows through July 2.
Coverage: default liability only. Cancellation: deposit becomes non-refundable June 10. Then
**Needs your attention**: three cards. The model may have parsed 14,000 words; the user shouldn't have to.
**AI**: extract terms with spans; diff against what was represented earlier.
**Writes**: `agreement.received`, `agreement.terms_extracted`, `commitment.added`.

#### Check an agreement on the Seattle branch

Open the earlier offer, then choose **Check a new agreement**. Keep the PDF in this
move on iOS or paste only the relevant lines on either platform. Correct the reader,
check the changed windows, look at the full loss protection and cancellation terms,
then decide whether to keep a proposal. **Draft a request for clarification** uses
the specific changes. A saved proposal leaves the original plan and payments alone.
See [the comparison and its limits](../architecture/check-an-agreement.md).

### 8. The move timeline
**Shows**: the app turns from a shopping product into an operations console:

```text
JUNE
 8     Inventory locked               ✓
 9     Mover selected                 ✓
10     Deposit deadline               ✓
12     Start packing                   ← NOW
15     Utilities transfer
16     Condition scan
17     Pickup
18–25  In transit
22     New-home utilities active
23–28  Expected delivery
```

#### Plan the packing

Open **How to pack this** for the on-device checklist. If a piece may need separate
care, open **Check before packing**. For six bowls that the family will pack,
choose **Review item details** and check the whole group. A private name and the
booked pickup are optional. Review the [item guide or editable box plan](../architecture/packing-replies.md)
before acting. Use the on-device planner for one room or the move if the service
is unavailable. Compare material suggestions with the estimates for loose pieces.
Only the resident can create the labels. Checking contents, loading and delivery
are separate actions.

#### Moving in a week or less

Kai has four days, one room list and a rented truck to arrange. Open
**Timeline**. Check transport and helpers, then building access and
Seattle parking. Checking a task brings up another preparation.
**Show in date order** brings back the suggested dates for all tasks.
An elevator on the wrong day or a recorded charge changes the next action.
[See the four-day walkthrough](../architecture/short-notice.md).

#### When the mover asks for Wednesday

A message arrives. “We need to shift pickup from Tuesday to Wednesday.”
Open **Review a date change**. If Tuesday is an exact match, Homer shows
both nearby Wednesdays. An earlier pickup might leave the resident without
a truck. A later one might put delivery before pickup. The elevator stays
reserved for Tuesday either way.

**Ask which date they meant** prepares a question without disclosing the
household’s schedule. After checking with the mover, choose a day or enter it
by hand. Select only the changes you want. Review the new conflicts and the
ones that remain. Ask to keep the existing dates or confirm the plan update.
Appointments stay on their original dates until you separately record a new
confirmation. Finish by updating any calendar copy.

Ari's housemate is working from a shared calendar. On the second morning of
a three-day pickup window, **Review calendar** on iPhone or **Export calendar**
in the guide still shows all three possible days. Ari sees the same titles
and dates the housemate would see, checks sign timing for the right building
and leaves earlier reminders out. The [calendar file](../architecture/calendar-windows.md)
is separate from the move. Changing a date in Homer leaves an earlier import
in place until someone updates it in the calendar.

The [date review](../architecture/date-change.md) uses a bounded local
reader for English and Spanish change lines. Its decisions are deterministic.
On iPhone the reviewed dates become `move.booking_recorded` events. In the
guide they update the timeline and earlier dates in the next saved copy.

#### A place to load

On the Seattle branch, use **Plan Seattle parking** before opening a move or follow
a reminder for one end of the trip. Confirm city limits, what will arrive and the
kind of space. A container might need room days before pickup. The
[temporary worksheet](../architecture/seattle-curb.md) explains the city steps
in English or Spanish, checks Seattle time and leaves the plan unchanged. Recheck
the affected stop after changing the site, dates, method or selected mover.

#### Two homes, three dates

Ari gets the apartment keys Friday. The truck comes Sunday. The old
lease ends Wednesday. **New home utilities** and **Old home utilities**
each open a [checklist](../architecture/utility-days.md). Confirm the
electricity provider and the account holder separately. Check which
water, sewer and waste charges go through the building. Save each utility
date after review. The truck stays on Sunday.

An urgent call threatens to cut off the power. Hang up and look up the
provider independently. The pre-move tools include the Seattle number,
city links and questions to ask, even without a move. Nobody needs to
give Homer an account number. The provider confirms service.

#### Before exchanging the keys

Jules does a final check of the empty Seattle apartment. The floor is
marked and the shelf still blocks one window. The landlord has a copy
of the original checklist. **Rental walkthrough** helps Jules ask for
a replacement and record the floor, the blocked window and anything
left unchecked. A photo stays with Jules. The copy for another person
leaves descriptions out until Jules includes them.

At the next home a different check starts fresh. A second visit to
the same room can record a change. A missing cushion on the truck goes
on the delivery record. Neither the truck nor the key handoff sets a
deposit deadline. See the [decision and sources](../architecture/rental-walkthrough.md).

#### Leave the other household's mail alone

Sam is moving from Seattle to Bellevue. A sibling with the same last
name is staying. **Mail & address changes** helps Sam check individual
forwarding instructions. Sam contacts important senders directly,
saves those two general steps and downloads a new copy. The next time
Sam opens the copy, **Records** still needs attention. Nothing on the
timeline identifies another person, a specific sender or an agency.

A delayed handover changes both the day and the new home. The reminder
returns. Sam checks what happened to the original request before taking
any further action. A neighbor with an unexpected notice can reach
**Unexpected letter or charge?** directly without creating a move.
[See the decision and public sources](../architecture/address-changes.md).

#### Sleep before the truck arrives

Ren is leaving Seattle on Friday. The truck might get to Portland
on Monday. **Last look & first night** starts with a three-night plan
and room for a delay. Ren checks the bag before pickup, finds a phone
charger behind the kitchen door on the final pass, then uses **Tonight**
to check sleeping arrangements. Ren can open urgent mover help and
return to the unfinished list.

Completing **My bag** offers to mark just one task. The individual
answers disappear on closing. If delivery moves to Wednesday, the
bag reminder reopens. Supplies already purchased stay checked.
[Read the decisions and checks](../architecture/first-night.md).

### 9. Move day is a flight recorder
**User**: taps **Start pickup**. The app switches into move-day mode.
**Homer**: already knows the inventory and reconciles what's loaded (247 tracked · 243 confirmed ·
3 uncertain · 1 excluded). It prompts photos of valuable and damage-prone items, captures mover
paperwork, scans inventory tags, and timestamps arrival, loading start and end, driver and carrier,
truck identifier, paperwork, condition, exceptions, payments and requested extra charges. It works
offline.
The consumer gets what they almost never have: **a contemporaneous, machine-organized record of the
transaction.** It matters enormously when something goes wrong.
Use **Help at the truck** or **Ayuda en español** for a new charge,
late pickup, unrecognized crew, withheld shipment or payment problem. There is a
[public guide](../architecture/help-at-the-truck.md) even if no move
can open. A phone symbol opens it over a draft. Return to the draft,
record the request and confirm any payment separately.

#### When the crew doesn't arrive

Mari has 90 minutes before she has to clear the elevator. A text offers
a replacement crew in 40 minutes for a second deposit. She opens
**Find help** and types *missed pickup*. Her neighbor switches to
Spanish. They still have everything. They check who would collect it,
who would get paid and what happens to the first booking.

The crew needs an hour. The [pickup plan](../architecture/missed-pickup.md)
shows a 10-minute shortfall. Mari asks the building about a safe new
slot while keeping the original paperwork and messages. If a relative
weren't sure whether a box had already gone, the first question would
be where it is. The plan can't cancel, book, transfer money or change
the loading record.

#### When two people check the same load

Jules has a disputed payee and seven pieces to count. On **Truck** the
total comes first. The office disputed the offer, so Jules stops to call
back before handing anything over. **Check who arrived** helps compare
the truck and paperwork. **Charges, weight & delivery problems** holds
the question about the changed price.

Later, three of six chairs are here. One has a split leg. Two are
missing and one still needs checking. Jules opens the stage review and
jumps to the unchecked line. The family can add the last count without
closing delivery. If another phone's newer observations have reached
this iPhone, a [fresh review](../architecture/working-at-the-truck.md)
is required before a stage change. In the guide, switching from
**Pickup list** to **Delivery list** only changes the view.

Marta opens **Money**. She has paid $200 after refunds. The company
asked for another $2,400. The $34.50 she spent separately belongs in
other expenses. She uses **Check a bill**, then **See ledger** to read
the original entries. She can leave without recording a new payment.

On iPhone, choose **Truck → Crew, notes & files → Check the handoff
record** or open the same check from Issues. Keep a private reference before the truck leaves. When the next phone
syncs, compare the reference, review new checks and look at any gaps. Run a
separate check for local copies of photos and documents. Keep your originals.
A match cannot establish the time, person or cause of a loss. See
[the handoff decision](../architecture/decisions/0011-handoff-record.md).

#### Did my payment save?

Lee adds a $46 payment to the $250 already recorded. The phone saves the
entry but can’t show the updated total. **Payment entry saved** offers
**Reload move**. Lee can still reach public help. Reloading again reads
the log without recording another payment. Back in **Money**, Lee checks
the $296 total against both receipts. The $2,400 extra request stays
separate. [How the phone handles an interrupted read](../architecture/saved-change.md)
covers what happens if the move is still unavailable.

#### Check an earlier call

A revised offer names a different carrier. The crew is waiting and
Tess remembers a call about the payee. In **Before handoff or payment**,
Tess opens the carrier check, sees who was on that offer and finds
the original call. A new check begins with that exact party.
Tess compares the [carrier’s own paperwork with the independent
listing](../architecture/registration-review.md). Missing or conflicting
numbers leave the question open. An incomplete call can still be recorded.
Tess can
also open the later offer to check the replacement separately.
[Try both records](../architecture/disputed-call.md). A pending release
problem retains priority. Reviewing the call leaves the count, the
active plan and any recorded payment alone.

#### Check who arrived

Mina booked through a broker. The truck outside has a temporary sign and
the driver hands her different payment instructions. On the Seattle branch
open [**Check who arrived**](../architecture/arrival-check.md) from public
help or **Truck**. Compare the paperwork with the carrier’s markings.
Call the office at a number you found independently. An earlier denial
stays visible even if the story changes during the check.

For Diego, who rented his own truck, **I provided the truck** switches the
question to the helpers and the payee. Both households can check without
an account and close without leaving a note. From **Truck**, they can
review and keep a dated summary in the move.

#### Find the right carton

Search for a [piece, room or number](../architecture/find-a-box.md).
When two cartons have the same number, [match one to its record](../architecture/match-a-carton.md)
before recording a handoff. Renumbering a carton leaves its QR,
stickers and damage report attached. If the mugs are listed in two
places, [correct just the link you checked](../architecture/correct-a-box-link.md).
The other carton still needs a look.

On the portable guide, Kelly is checking
[a long inventory](../architecture/finding-pieces.md). The helper calls
out 007. The printed household tag belongs to a carton. The same number
on a mover sticker belongs to a lamp. The two searches have separate
labels and lead to their respective pieces. No action has recorded
delivery. When Kelly checks the lamp with **Delivery unchecked** on,
the list follows the next unchecked line.

#### Check a crew’s time

Start [a crew log](../architecture/crew-time.md) before setup or in the
crew section of **Truck**. An active clock stays in view above the tools. A single tap records what changed. A missed restart can go
between the break and drive later. Keep the original finish when correcting
a time. If two phones changed the log independently, read each version before
choosing which to carry forward.

When a bill arrives, compare time even without a price. Include only the
travel counted at this rate. An unresolved wait can widen the estimate.
Keep a private record, request an itemization or make a separate payment
entry. Reading the bill alone never moves money.

### 10. When reality deviates
The mover asks for another $2,400 and says the shipment took
1,700 cubic feet instead of 1,200. Lee checks the original written
terms and finds 1,240 ft³. The app can show the following from the
two documents and the records Lee chose to keep.

> **Additional request of $2,400**
> The recorded offer was $4,850 for 1,240 ft³. The request says
> 1,700 ft³, a difference of **+460 ft³**. The household list estimated
> 1,190–1,310 ft³ when Lee saved the terms. A new line of 85 ft³ was
> on the list when Lee logged the request, bringing the range to
> 1,275–1,395 ft³.

**Compare with the original inventory** on iPhone separates
[reported figures and the household list](../architecture/shipment-figures.md).
Saved order cannot show when the parties signed or whether the mover
already included the new line. A corrected count is a separate change.
If a unit is missing, the app says which comparison is still possible.
The portable guide can compare both documents. It does not know what
the household item list looked like on those dates.

Lee opens **Draft an itemization request**. Only a deliberate choice
adds complete, paired household estimates. None of the shortcuts from
Home, Money or an issue includes household totals. Lee can ask about
rates, services, measurements, credits and approval, then inspect and
edit the text before deciding whether to share. Drafting does not send
a message, record a payment or accept a price change.

#### A new signature after loading starts

Lee hears the driver say “1,200” and sees 1,240 on the signed estimate.
Use the printed figure when comparing the papers. Write down the two
claims separately if safe. The new 1,700 would be 460 cubic feet more
than the printed number. That difference cannot tell Lee the weight,
whether a shelf was included, the amount due or who approved a change.

With the driver still there, Lee opens **The price went up → Check a new
estimate or extra charge**. The whole trip is interstate by truck.
Choose **Some of my things** and **A new form to sign**. The first
question asks what was on board when the change came up and what the
two parties agreed to before loading. Lee can switch to Spanish and
keep an English version for the driver. **Back one step** allows a
second check on **Cubic feet, weight or a bigger load**.

On an entirely Washington move the timing question concerns the
additional work. With a rental truck or an unclear carrier, choose
**Another situation or unsure**. No change of route or contract is
recorded. The [public check](../architecture/estimate-changes.md)
leaves the draft open. Logging the request, comparing a saved offer and
marking money as paid each require a separate decision.

#### A different weight at the truck

A carrier says 5,970 lb. Lee has no ticket yet. Open **Weight changed?**
from public help. First confirm the method, the whole trip, the terms and
what the carrier has communicated. Ask about timing before unloading,
without waiting for a calculation. If a reweigh may cost money, ask for
the cost first. If unloading has begun, ask for the records and the basis
for the billed weight.

With the paperwork in hand, choose **Check a weight ticket** from the
extra charge. Gross of 13,120 lb less matching tare of 8,150 lb gives
4,970 lb. The [comparison](../architecture/weight-tickets.md) distinguishes
the 1,000 lb difference on the bill from the 720 lb change since the
4,250 lb offer. Lee reviews a question and chooses whether to include
the numbers. A separate confirmation keeps one paperwork note. Find it
in **Activity** on iPhone or **Truck notes** in the guide. The original
offer, inventory, bill, request and payments stay intact.

#### A delivery problem on the Seattle branch

Choose **Record a delivery problem** before setup, at the truck or in Issues.
A resident whose delivery date passed can start with that fact alone. Choose one
version of the terms if available. Enter a requested amount, an offer of payment
and money actually paid independently. Prepare a question for the carrier.
Only include the updates and figures you want to disclose.

Jo is calling about a missed delivery. Under **Issues**, Jo chooses
[**Prepare for an agency call**](../architecture/agency-call.md)
on that report. The incident was on Monday even though Jo wrote it down
on Wednesday. Jo marks which papers are at hand, switches to Spanish
and checks which question to ask about a missing form. The checkmarks
go away on closing. A separate follow-up keeps the answer.

A [partial release](../architecture/delivery-problems.md) brings the truck
check back into focus. Check what actually arrived, including the condition
of each group. Keep the delivery report open as long as needed, even after
closing the move. You can resolve it separately from any claim for damage.

### 11. Arrival closes the custody loop
**User**: **Start delivery scan**, walking through again.
**Shows**: expected 247 · received 245 · potentially missing 2 · possible new damage 3, with
before/after evidence: "Dining table. Pickup: no visible corner damage. Delivery: possible impact
damage, upper-right edge." **Add to claim** builds a claim package: relevant contract terms, item
inventory, before and after photos, timestamps, declared and replacement values, correspondence,
chronology, requested remedy. The user signs off. Homer helps run the process and does not improvise
legal conclusions.
**Writes**: `delivery.reconciled`, `claim.opened`, `claim.item_added`, `claim.submitted`.

On the Seattle branch the [photo inspection](../architecture/photo-inspection.md)
lets a resident review two pictures before saving a report. The device can
point to a possible area of visual change. The resident makes and records
the observation, chooses what to include and handles any submission.

#### A written claim on the Seattle branch

Rosa expected six bowls. Four arrived, one with a chipped rim. She
first keeps the bowls and packaging, records **four received, one
damaged, two missing**, and photographs the damage. She also reports
a table. She can ask a question about either report on its own.

When she wants to make a specific payment request she opens
**Issues → Prepare a loss or damage claim**. She checks the whole trip
and identifies the carrier from the paperwork, confirms the shipment
number and chooses only those two losses. She enters a single $42.13
request for the bowls and $100.04 for the table. The letter asks for
$142.17. A separate $250 charge stays in Money. She reads it in Spanish,
checks the carrier's accepted language and switches to English to reread
the exact letter. The descriptions stay in her own words.

On iPhone she can add individual photos and pages to a
[reviewed copy](../architecture/loss-letter.md). The public guide
offers text and print. She keeps the originals, follows the carrier's
process herself and keeps proof of receipt. When she actually files,
she updates each relevant issue separately. Closing the worksheet
clears the temporary letter and leaves the records intact.

#### The camera came in the car

Jules leaves the camera and two lamps off the truck at pickup. At the
new home, Jules taps **Unpack and check** and searches for the camera.
It is on the counter. Jules confirms the camera came home separately.
The delivery count stays the same. One lamp is still with a friend,
so Jules leaves the pair unconfirmed.

Later, entering a sticker number brings up the lamps. With both here,
Jules enters two, checks the label and puts them in the reading room.
Home can offer them for the next move. Nothing has been added to the
mover’s receipt.

An earlier report says the rug was damaged at delivery, but the pickup
says the household kept it. **Review pickup** shows both records. Jules
checks the inventory and delivery paperwork before deciding whether
the rug belongs on the shipment. The repair amount and the original
report survive that decision. [Try the same move](../architecture/brought-home.md).

### 12. Welcome home: the House Genie reveal
**Shows**: "**Welcome home. We already organized your new household.**" Living room 31 items ·
Kitchen 82 · Bedroom 46 · Office 27 · Storage 61. Then, quietly: "We found 14 items that may have
warranties. 6 appliances with identifiable model numbers. 3 items that may benefit from scheduled
maintenance. Your moving inventory can also be the starting point for a home-insurance inventory."
**Continue with House Genie.**
The user realizes the moving app didn't end. Their digital household already exists.
**Writes**: `move.closed`. Items' location becomes the new home. Nothing is migrated: House Genie
reads the same ledger.

#### Find the first thing you need in Seattle

Kai’s kettle and six cups are listed in Box 2. The handoff puts the
carton on the room list. **Unpack and check** still shows seven
unchecked pieces. Search for **kettle**, compare the carton and check
one intact line. The kettle can move to a new room. The cups stay open
until counted. Search by either room later. A home reminder needs its
own choice. The [unpacking walkthrough](../architecture/unpacking-at-home.md)
covers a changed count, an ambiguous label and the separate paper-list
flow in the offline guide.

## The lifecycle

```text
             DISCOVERY
        "I'm going to move."
                 │
                 ▼
           MOVE CREATION
                 │
                 ▼
        HOUSEHOLD CAPTURE
      photos / inventory / needs
                 │
                 ▼
          MOVE PLANNING
      fit / storage / method / cost
                 │
                 ▼
          VENDOR MARKET
       find → vet → compare
                 │
                 ▼
          TRANSACTION
       quote → contract → pay
                 │
                 ▼
          ORCHESTRATION
       packing / dates / utilities
                 │
                 ▼
            MOVE DAY
        evidence / custody
                 │
                 ▼
          RECONCILIATION
       missing / damaged / cost
                 │
          ┌──────┴──────┐
          ▼             ▼
       CLEAN         PROBLEM
       CLOSE        RESOLUTION
          │       claim / dispute
          └──────┬──────┘
                 ▼
          NEW HOME STATE
                 │
                 ▼
           HOUSE GENIE
     maintain / insure / repair /
             document
                 │
                 ▼
             NEXT MOVE
```

The app is the consumer-side operating system for the whole transaction, and every stage makes the
next one better.
