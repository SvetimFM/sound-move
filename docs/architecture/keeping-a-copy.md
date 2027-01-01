# Keeping a move on a shared computer

Rosa has two downloads with similar names and a different pickup date
in her open move. Jim has the old copy. Neither wants to lose the latest
work. The [steps in English and Spanish](../../kit/README.md#save-check-and-reopen)
start under **Find help → How Homer works** or **Buscar ayuda → Cómo funciona
Homer**. No one needs to type a file name or a password in the search.

## What counts as a saved move?

| The resident sees | What happened | What to do |
| --- | --- | --- |
| Setup in progress | The initial fields exist in the tab. A temporary public check stays separate. | Create the plan before trying to save it. |
| Changes in this tab | Work is in memory. | **Save copy**. |
| Ready | The protected bytes are prepared in memory. | Choose **Download protected copy**. |
| Not yet checked | Homer asked the browser to download this version. A request can be canceled or blocked. | Pick the downloaded JSON from the location where you intend to keep it. |
| Download matches | The chosen file has the exact bytes Homer offered for this version. | Keep the original HTML too. Check that you can reopen the JSON in another tab. Save again after edits. |
| Open this move? | The guide has read the chosen file. It shows a preview inside the current tab. | Check where it came from. Review the move, any differences and the paperwork before deciding. |
| Opened | The chosen file is now the active plan. | Check appointments, terms and companies again. |

A browser’s private window can still leave files on disk.
[Apple’s Safari guide](https://support.apple.com/guide/safari/browse-privately-ibrw1069/mac)
and [Mozilla’s Firefox guide](https://support.mozilla.org/en-US/kb/private-browsing-use-firefox-without-history)
explain this distinction. On a public computer keep an independent
copy somewhere you control before the session ends. The
[King County Library System computer FAQ](https://kcls.org/faq/computers-2/)
discusses session limits and options such as personal storage. Those
sources were reviewed December 29, 2026. Confirm local computer rules.
A particular library, browser or device may restrict local HTML,
password protection, downloads or removable media.

Use a trusted device whenever possible. Remove local downloads after
checking the independent copy. Clear the tab, close other copies of the
guide and end the session. Paper, exported reminders, browser or password
manager records and older downloads have separate lifetimes. The guide
cannot erase those for you. It cannot recover a lost password.

## Choosing between two copies

The comparison uses the move already in the tab as one column and the
chosen file as the other. It stacks each pair on small screens. It
prioritizes changes and keeps common values available. For a worked
example, compare the two Seattle-to-Bellevue fixtures in
[the review tests](../../kit/test/file-choices.test.mjs).

| Figure | Open example | Chosen file |
| --- | ---: | ---: |
| Price on selected offer | $4,850 | $1,700.15 |
| Payments less refunds | $200 | $300 |
| Extra amounts requested | $2,400 | $2,400 |
| Open issues | 1 | 3 |

The example records a $250 payment and a $50 refund. The $2,400 request
in each file is independent of the payments. Seeing the same demand twice
does not make it two debts. A date from a written offer is labeled as
such. A company dispute on an earlier version is still relevant when
reviewing the next one.

A matching summary cannot identify identical files or say which is
newer. The writer, device clock and file name are unverified. The
comparison covers selected fields and counts. Review the detailed
record too. The Spanish summary includes alert categories and money,
date, rental, utility, delivery and crew information. The full record
and saved-plan editor remain in English. Neither changes the language
of stored content.

**Keep current work** cancels. The resident can also check a pending
download or save the existing move. Both leave the incoming review, so
the incoming file must be chosen again. **Replace this tab** replaces
the in-memory move. Neither document is merged, overwritten or sent.
An unfinished setup has its own warning. A fresh company check, a
recorded payment and a request for a remedy all require their own
actions after opening.

## State and privacy

* [File views](../../kit/src/fileview.mjs) present local choices and a
  read-only comparison of existing move fields. [Language labels](../../kit/src/filewords.mjs)
  are UI state in the tab. Only known messages or a fixed fallback
  reach the file error area. A private parser or device error never
  becomes the message.
* [Save and verification](../../kit/src/copies.mjs) retain the
  [existing file format](decisions/0013-protected-seattle-copies.md).
  A plain download needs a separate choice and a separate confirmation.
  A prepared copy is bound to the exact move and one use. The selection
  made in the download check is compared to the requested bytes. It
  never opens the file as a move. A correct check cannot show whether
  someone remembers the password.
* [The application](../../kit/src/app.mjs) registers each file action
  against the screen that issued it. A language change reuses the
  authorization on the same step and moves the two live password
  controls into the translated sheet. There is no hidden password
  form or password text in the template. Switching language cannot
  initiate a download, refresh a check or accept a replacement.
* Closing the screen invalidates the active operation. Looking up
  urgent contacts clears both password fields and cancels a pending
  password or file check. The resident can check again. A late result
  cannot give an older copy the current move’s checked status.
* The file check and the warning about leaving are tied to a particular
  revision. An edit followed by a reversal still requires another save.
  Changing the language, canceling a preview or reading public guidance
  leaves them alone. A stale setup event cannot replace a move.

## How to repeat the checks

Standards B1787–1818
extend B271–282. The old tests used a bare setup submission to restart
after a move existed. They now check that it cannot replace the open
work, then explicitly confirm the reset and rerun the original sort
and checklist expectations. The file test harness now selects the
actual rendered buttons, including the emergency detour and reset,
and requires the **Cómo funciona Homer** entry in Spanish.

| Bars | Check |
| --- | --- |
| B1787–1796 | [Bundled interactions](../../kit/test/bundle.test.mjs) with partial setup, urgent help and a move already open. Switch languages with live password entries, at the prepared step, after a failed check and in review. Print during each sensitive step. |
| B1797–1803 | [Copy and interruption cases](../../kit/test/copies.test.mjs), [known-file cases](../../kit/test/locked.test.mjs) and paused reads in the compiled guide. A wrong file of equal length fails. An exact renamed copy passes. |
| B1804–1811 | 21 prior and current file fixtures plus a fresh setup and a fictional household. Check both summaries, dates, alerts, controls and unchanged serialization. Run the iPhone reader and copy session suites as a separate gate. |
| B1812–1816 | [Control adapter](../../kit/test/file-controls.mjs) checks events and issued control identities. It cannot establish rendering, password manager behavior or speech output. Rehearse on a real device. |
| B1817–1818 | Clean archive rebuild, ZIP inspection, bilingual walkthrough and remaining checks below. |

Test both languages in a 320 px window, at 200% text size, with a
hardware keyboard and VoiceOver. Inspect a narrow landscape window
while the on-screen keyboard is present. Confirm focus and reading
order across the language button, both fields, wrong password, retry,
urgent help and dismissal. Check a canceled download, a renamed
download and the exact saved file on a second device. Use fictional
records. In a compatible iPhone build, open both formats, inspect the
proposed new move and cancel once before accepting. Real transfers,
screen reader announcements and operating system prompts need direct
observation.
