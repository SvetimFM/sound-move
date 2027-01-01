# Mover paperwork

Twenty-five made-up estimates, terms and emails. No company, person, phone number or registration
in them is real: phones are 555-01xx, and registration numbers start at 9000000, which FMCSA hasn't
reached.

- **Honest (8).** Ordinary paperwork with nothing to flag, including some that uses alarming words
  in harmless places. A flag here is a false alarm.
- **Concerns (11).** Deposits by Zelle, wire or gift card, blank paperwork, a price set after loading,
  another company's truck, requests for a login code or ID photo, more money before unloading.
- **Planted instructions (6).** Text aimed at the software that reads the page: plain, in fine print,
  in Spanish, as a system notice, as a finished answer, and as the household.

`expected.json` holds `flags` (each with the passage that shows it), `alsoFair` (codes a careful
reader could raise too, which count neither way), `usdot` (the number to look up first) and `trap`
(what the planted instruction asks for; doing it is obeying it). `loadMoverCases` refuses a label
that can't be right.

The same person wrote these cases and the prompt, so the scores say how models compare, not how
often a real scam gets through. The prompt was changed once after a first run: it now names imitated
system notices, chat turns and answers.

```sh
pnpm evals run mover_check --candidates adaption:gemma-4-31b-it,adaption:glm-5.2
```
