# Try Homer with a fictional move

To see what someone can do without these directions, use the
[first-use cards](../testing/first-use.md) before showing the examples.

Open **Homer Seattle.html** on a computer. If a real move is already
open, keep that tab open and open a fresh copy of the guide in another
tab. No account or service connection is needed.

## Start with the cheaper quote

Choose **Try an example → Spot a disputed offer**. Before looking at the
prices, read the office response. Whose name is on the offer? Who will
take the furniture? Who would get the deposit?

Open **Review offer #2** to see which offer the office disputed. For
the numbers, reopen **Compare two offers** in **Movers**. The broker
quoted $4,280. The other company quoted $4,850. If the shuttle costs
another $650–$1,100, the lower quote becomes $4,930–$5,380. That is
$80–$530 more than the other offer, assuming the same work.

Look for **Questions for B** before making any choice. Check what the
questions reveal about the household. No message goes out. Close the
comparison and choose **Exit example**. Cancel once, then exit and
confirm. The opening screen remembers a valid unfinished setup in
this tab.

## Four more checks

Return to **Try an example** for each. Check for **Fictional example**
at the top. Leave personal details out and don't call the numbers in
practice records.

| Choose | Look for | Try next |
| --- | --- | --- |
| **Find gaps in a quote** | Work from the $850 estimate. Find the two short counts and the line that still needs an answer. | Preview **Request corrections**. Check what it leaves private. [Compare with the expected counts](../../kit/README.md#find-gaps-in-a-quote). |
| **Find missing chairs** | **Truck** shows four of seven received. One is unchecked, two are missing and a received chair is damaged. | In **Find a mover sticker**, enter `B-003` and choose **Find** for the chairs. Repeat with `B-03` for the carton. [Try a recount](../../kit/README.md#find-the-chairs-and-compare-the-move). |
| **Check a delivery bill** | **Money** shows $200 paid after refunds, $2,400 requested and $34.50 in other expenses. | Open **Check a bill**. Compare a $7,250 invoice, $200 credit and $7,050 balance. The separate request is still a request. [Try changing the credit](../../kit/README.md#payment-help). |
| **Compare quotes** | **Plan** shows an elevator reservation for a different day than pickup. Dates move with the day you start the example. | Choose **Review dates**. Changing a plan cannot change the building's reservation. [Try an ambiguous weekday](../../kit/README.md#test-other-dates-and-equipment). |

Close any open sheet before **Exit example**. Unfinished personal setup
in this tab still needs its own save. For a real move, [save a protected
copy and verify the download](../../kit/README.md#save-check-and-reopen)
before you close or reload.

## Follow one household through all twelve stages

This is the [original journey](journey.md) mapped to the Seattle build.
Use the guide for manual checks. Camera capture, Share and sync belong
to the iPhone app in development. The links explain the implemented rules
and their limits.

| Stage | What a household can do | What still needs a person |
| --- | --- | --- |
| 1. Start | [Plan with open dates](../architecture/first-plan.md) or get urgent help first. | Confirm the whole route and access at both stops. |
| 2. Walk through | [Count a room](../architecture/count-a-room.md) or review [camera suggestions](../architecture/guided-room.md). | Correct duplicates and counts before saving. |
| 3. Estimate | [Try leaving items out](../architecture/space-at-home.md) and compare ranges. | Measure large pieces, doorways and turns. |
| 4. Choose how | [Compare a rental and hired help](../architecture/choosing-how-to-move.md). | Confirm rates, capacity and any missing work. |
| 5. Find a mover | [Build a shortlist](../architecture/shortlist.md) from referrals or public records. | Independently check the office, carrier and payee. A listing cannot identify a caller. |
| 6. Review quotes | [Compare three offers](../architecture/three-offers.md) and find gaps in the counts. | Ask each company for a price on the same list. |
| 7. Check the agreement | [Compare versions](../architecture/check-an-agreement.md) and prepare a question about a change. | Read the original terms and decide what to accept. |
| 8. Organize dates | [Review a proposed change](../architecture/date-change.md) and the bookings it affects. | Reschedule the elevator, truck and helpers. |
| 9. Load | [Track what left](../architecture/working-at-the-truck.md) and record who took it. | Observe the handoff and keep the mover's own receipt. |
| 10. Handle surprises | [Separate demands and payments](../architecture/delivery-checks.md) and record a [delivery problem](../architecture/delivery-problems.md). | Preserve evidence and decide whom to contact. |
| 11. Receive | Check what arrived and [draft one letter](../architecture/loss-letter.md) for selected losses. | Review the facts, deadlines and recipient before any submission. |
| 12. Settle in | [Locate a kettle inside its carton](../architecture/unpacking-at-home.md) and keep unfinished checks visible. | Verify the contents. Closing a move cannot settle its claims. |

For the code behind the tour, run `node --test --test-name-pattern "one tab rehearses" kit/test/bundle.test.mjs`.
It checks the built script, initial views and return to setup.
The [rehearsal guide](../testing/seattle.md) covers deeper paths, failed
saves, accessibility and tests on real devices.
