# Rehearse the Seattle move

The verification record covers the local build,
the original ten criteria and the checks still open.

Start with a fresh checkout or source archive. Use invented records and an
empty folder. Run from the repository root. The household journeys and
acceptance criteria describe expected
behavior and cases that should fail. A check below can cover parts of many
criteria. A passing test count cannot tell you which device and service
checks are still open.

The [acceptance index](acceptance.md) maps groups of criteria to the
relevant tests and a manual exercise. To check one case, run
`python3 -B scripts/check-acceptance.py B2223`. The example covers a
10-minute shortfall when the truck is late. Change the number to look up
any other requirement. After editing the plan, update its entry and
run the command without a number to check the index.

## Can I hand someone this blank guide?

Use Node 24+ and Python 3.10+ with the system time zone database. No install,
Git, gateway, model credentials or network request is needed for these checks.
Run either command. The second also checks the files you intend to give away.

```sh
python3 -B scripts/check-seattle.py
python3 -B scripts/check-seattle.py --compare "/path/to/blank distribution"
```

The [checker](../../scripts/check-seattle.py) runs guide tests one file at
a time. It also does work beyond the Node suite.

- Check the order and links in the acceptance index. This verifies the
  references only. Native tests, service tests and manual reviews run separately.
- Regenerate the shared iPhone and TypeScript rules from guide sources,
  including the cleanout examples, in an empty folder. Compare the results
  with the checkout. Check all three quote readers against their generator.
- Recalculate the curb, hourly, crew and single-article examples. Check the
  protected whole-move and inventory examples byte for byte. Export a sample
  calendar and challenge the separate reader with ten malformed variants.
- Build the main guide, both cleanout pages and the housing page. Check that
  the two worksheets and the housing and phone guides match the reviewed
  public files. Check the downloads with and without script execution.
  Rehearse packing and rejecting an altered publication. Report SHA-256
  digests. The temporary products are removed when the checker exits.

With `--compare`, point to a folder containing `Homer Seattle.html`,
`King County cleanout.html`, `Residuos en King County.html`,
`Rent help - Seattle and King County.html` and `Homer Seattle.zip`.
The checker reads only those named files in that folder. Each page must match
the current source. Each kit entry must have the expected name, metadata
and contents. Different versions of a compression library can encode the
same entries differently. The [kit](../../kit/README.md) has exactly six
entries. They are the start sheet, the HTML, both blank worksheets and
both bilingual handouts. The handouts should be readable with just a
PDF viewer. Check that page 2 of each opens in Spanish. Hand out the
blank ZIP or a single reviewed page. Keep saved plans, filled worksheets, browser
downloads, simulator folders, credentials and source history separate.

For an optional [second HTML parser](guide-controls.md#four-questions-before-paying--b24892500),
use Python with html5lib 1.1. The [script](../../scripts/check-guide-html.py)
also recognizes an existing copy bundled with some versions of pip.
It makes no installation or network request. Omit `--compare` to use
freshly built pages only.

```sh
python3 -B scripts/check-guide-html.py --compare "/path/to/blank distribution"
```

For [B2501–2508](king-county-notice.md), build the separate language
review files and add `--notice output/review` to the parser command.
Check both the phone line and the questions to ask before traveling.
These drafts are outside the household kit.

The Node tests use the generated inline script, Web Crypto and a test adapter
for browser controls. Also open the actual download in a browser. Try a file
URL, no network, blocked script permission, large text, narrow width,
keyboard navigation and the screen reader. Open the worksheets in the PDF
reader people will use. Save a filled practice copy under a new name,
reopen and print it. Follow the [paper procedure](../../kit/paper/README.md)
before approving a change to any blank. [Read every PDF stream](../../kit/paper/README.md#test-in-a-second-reader).
Check all three Apple saves per language in a second reader. Confirm
the X on the chair's row, then clear the mark for the books and check
both rows again. A reader may recover the amounts while reporting
problems with embedded fonts. Confirm current agency instructions,
availability and translations before distribution.

For B2269–2300 open the phone PDF from the start page, Files, truck
help and the HTML with scripting off. Check the same file in both
languages. Try a failed download while a private delivery note is
unfinished. Retry, return and save the note. Verify that a pending
household download is still pending and the public PDF cannot pass
as the household file. Run `node --test kit/test/phone-guide.test.mjs`
for the script cases and follow the [reader checks](../../kit/paper/README.md#moving-day-on-a-phone)
in airplane mode.

### Repeat the examples in Apple’s JavaScript engine

On a Mac with Node 24+ and a Swift 6 compiler, run the optional
[guide check](../../scripts/check-guide-engine.mjs) in a trusted
checkout. Without `--compare` it uses the local build alone. With
that option it first compares the given file byte for byte. Only
the locally built script runs.

```sh
node scripts/check-guide-engine.mjs --compare "/path/to/Homer Seattle.html"
```

The [Swift host](../../scripts/GuideEngineCheck.swift) creates a
[JavaScriptCore context](https://developer.apple.com/documentation/javascriptcore/jscontext)
for each of four time zones. The check compares the January 2024
offset reported inside the engine with the expected value. It tries
the disputed offer, $850 count comparison, missing chairs, bill and
elevator examples, opening
Spanish truck help and exporting calendar text around leap day.
It follows two photo marks added to two existing chairs, four rotations
of a list, and typing a six-piece inventory through review, saving and
reopening in both languages. Canvas drawing and decoding still need a
browser. It checks a Spanish comparison of 18 equal requests and the text
prepared for two print jobs with different status selections.
It also replays [439 questions](../../schemas/vectors/before-hiring.json)
per zone, including everyday requests that should never suggest an
emergency. It checks the warning signs and link in both languages.
It exercises the [ID fallback](../architecture/calendar-windows.md#when-a-browser-cannot-issue-ids)
with a fixed sequence of test bytes.

The buttons and forms are test doubles. The check supplies only
enough browser features to run those examples. It cannot verify
rendering, the accessibility tree, Web Crypto, file downloads,
printing or calendar import. Keep the browser and paper exercises.

## Can the two clients exchange work?

On macOS 26+ use Xcode 26+, Swift 6.2+, Node 24+, Python 3 and Poppler’s
`pdftoppm`. SwiftPM needs its pinned dependencies or access to the package
registry. No personal move, iPhone, printer, camera or connected account
is needed. Set `HOMER_BUILD_ROOT` to a scratch directory if desired.

```sh
python3 -B scripts/check-handoffs.py
```

The [handoff checks](../../scripts/check-handoffs.py) run serially. They put
each generated file in a new temporary directory. With existing package
binaries built from **the exact current code**, `--skip-build` skips
recompilation. `--swift-arg=--skip-update` can reuse a populated dependency
cache. A fresh build is the default.

The list and delivery checks run with both ways the guide can create
a record ID. They share one fictional phone list. The second pass
uses the browser’s random bytes and the same password protection.
Each pass writes and verifies its own two files. The Apple packages
must read all four and leave every file unchanged. The runner compares
input checksums to distinguish the new files from the built-in examples.
Run `python3 -B scripts/test_handoffs.py` to check that it also rejects
missing, repeated, stale or swapped results.

A second rehearsal starts with [a supplied room scan](../../ios/Packages/HomerData/Tests/HomerDataTests/SurveyExchangeTests.swift).
It corrects a chair group to six and reviews the group size, leaves a
table unfinished and adds a lamp by hand. The phone exports selected
item names and keeps the room name private. The assembled guide checks
a new $850 offer and saves a protected move. The phone opens that file
as another move. Both readers identify their exact inputs so a fallback
to a static example cannot pass the live file exchange. This is a
software rehearsal with fictional data. It exercises no camera,
clipboard, device transfer or browser download.

[Try the two requests](../architecture/delivery-checks.md#two-requests-at-the-same-price)
from this exercise. Check **Requests needing follow-up** beside the
ledger and in the new file, including the Spanish preview. Check
Charge 1 in Issues and look for Charge 2 on paper. Reprint with
status off. The earlier withdrawal must stay in the move.

| Check | Evidence | Still needs observation |
| --- | --- | --- |
| [Dates](../architecture/calendar-windows.md) | Two all-day exports with repeated windows, private labels and 14 events apiece. Ten malformed controls per file. | Import in Calendar across time zones, local alerts and duplicate imports. |
| [Photos](../architecture/photo-inspection.md) | 54 known localized patches, 54 lighting and motion controls, 54 unrelated rotated textures. | Real framing, permission changes, orientation, exposure, glare and the resident’s judgment. |
| [Cartons](../architecture/helper-handout.md) | Read back the expected box ID from English and Spanish PDF pixels at 144 and 216 dpi. | Printed labels on a real box, camera focus and changing custody. |
| [Inventory](../architecture/decisions/0018-taking-a-list.md) | Apple packages protect a fresh file. The actual guide script opens it, requires review and saves a whole move. Apple packages open that move, replay into a fresh SQLite household and compare counts and repeated labels with the original list. | Files provider, password manager, cancellation and actual downloads on both devices. |
| [Delivery](../architecture/decisions/0018-taking-a-list.md#bring-back-a-later-delivery-record) | The shipped page edits the first move and verifies a second download. The phone packages read each copy. Thirteen issues, two identical demands, one correction, a second outcome and all ten contacts survive. A later phone edit invalidates a pending change. | Compare the two filenames and status summaries before importing. Check that the intended copy remains accessible at the destination. |

## Can we run the app and services?

Use pnpm 9 and XcodeGen in addition to the tools above. Run the following
in a disposable checkout. Code generation updates files. Compare the result
with source control before moving on. A clean generation includes previously
untracked files.

```sh
pnpm install --frozen-lockfile
pnpm codegen
git status --short
pnpm check
pnpm ios:test
test -f ios/Config/Secrets.xcconfig || cp ios/Config/Secrets.example.xcconfig ios/Config/Secrets.xcconfig
pnpm ios:project
python3 -B scripts/check-ios-resources.py
python3 -B scripts/test_ios_resources.py
pnpm ios:build
pnpm ios:rehearse build-for-testing
```

For a source ZIP, compare the generated files with a second clean extraction.
For a restricted Node environment, use `node --import tsx tools/codegen/src/cli.ts`
to run the same generator without the tsx command server. If machine capacity
is limited, run one package at a time. Keep full-suite results separate from
filtered passes.

```sh
pnpm exec biome check .
pnpm -r --workspace-concurrency=1 run typecheck
pnpm -r --no-bail --workspace-concurrency=1 run test --maxWorkers=1
swift scripts/check-share-rule.swift
for pkg in ios/Packages/*/; do
  swift test --package-path "$pkg" -j 1 --no-parallel || exit 1
done
```

The synthetic model path is a separate check. Use a scratch checkout to avoid
replacing an existing report. This command uses a fake response and no provider key.

```sh
ADAPTION_API_KEY='' ANTHROPIC_API_KEY='' node --import tsx packages/evals/src/cli.ts run extract_quote --candidates fake:smoke-1
```

Review the report disclosure. A replay cannot establish the accuracy of a live model or authorize private data use.

The [command checks](../../packages/evals/test/run-command.test.ts)
exercise all eight tasks with an intercepted provider and temporary
folders. The [selection table](../architecture/ai-layer.md#evals)
explains which unqualified commands can send private cases if a key
is present. Use the explicit scripted flag for practice.

```sh
pnpm --filter @homer/evals run test --maxWorkers=1 test/run-command.test.ts
```

Use the [resource checks](ios-resources.md) on the actual Release product,
including its Share extension. Inspect the [rehearsal product](ios-resources.md#rehearsal-product)
beside its test runner. Build-for-testing still leaves every UI assertion
to run.

### Try a fresh gateway setup

Keep personal settings out of this checkout. Test the [example configuration](../architecture/decisions/0019-example-settings.md)
with the package checks below. They do not start the service. The
TypeScript tests read only the checked-in templates and pass example
values directly to the settings reader.

```sh
pnpm --filter @homer/gateway run test --maxWorkers=1 test/env.test.ts
swift test --package-path ios/Packages/HomerData -j 1 --no-parallel --filter OnlineToolsTests
swift test --package-path ios/Packages/HomerGateway -j 1 --no-parallel --filter AppServiceConfigurationTests
swift test --package-path ios/Packages/HomerGateway -c release -j 1 --no-parallel --filter AppServiceConfigurationTests
```

On a spare simulator, open the ordinary Debug app with the unedited
example and fictional data. Confirm the person can keep a manual move
and compare offers. Check that a PDF offers local reading. The
online analysis, lookup, walkthrough and retry controls should be
unavailable. Confirm no attempt is used when reopening an earlier
allowed PDF. Pause or revoke it in Privacy. Inspect client calls in
Xcode. These actions should start neither authentication nor a service
request. Repeat with a separately configured test gateway and synthetic responses,
including denied permission, a pause and an interrupted request.
The practice target uses stand-ins and cannot check real connectivity.

### Check the Mac separately

If storage, image or recognition tests fail, run the
[small host check](../../scripts/check-mac-services.swift) from the
same terminal. It uses Apple frameworks without linking Homer.
It takes no arguments and returns a failure status if any check fails.

```sh
swift scripts/check-mac-services.swift
```

- Two Keychain queries use fresh random service and account names.
  Expect item not found. They do not add or remove items or request
  password data. A successful negative lookup tells us nothing about
  writing a key or handling a conflict. Apple documents [differences
  between Mac and iOS Keychain behavior](https://developer.apple.com/documentation/technotes/tn3137-on-mac-keychains).
- A new temporary folder gets the [backup exclusion flag](https://developer.apple.com/documentation/foundation/urlresourcekey/isexcludedfrombackupkey).
  Read it from a new URL before and after a file rename. The script
  removes its folder. This measures the reported flag only.
- A bitmap of two invented words goes to the JPEG and HEIC encoders
  in memory. Check [finalization](https://developer.apple.com/documentation/ImageIO/CGImageDestinationFinalize%28_%3A%29)
  and read the dimensions back. Vision receives the original bitmap
  directly. There is no document parser or PDF rasterizer in this path.

Repeat on a normally configured Mac and keep the operating system,
toolchain, exit status and failed checks with the test results. Do not
change the app's storage policy or mark a test passed based on this
diagnostic.

## What should a household be able to do?

Choose a spare iPhone simulator with `HOMER_UI_DEVICE` before running
the [simulator rehearsal](ios-rehearsal.md). Start with
[`pnpm ios:rehearse move`](ios-rehearsal.md#check-the-ten-release-criteria-first)
for twelve cases. The normal single-device run, `pnpm ios:rehearse`,
skips tablet rotation on a phone. To check all current methods, preview
`pnpm ios:rehearse pair-list` and run the [phone and tablet groups](ios-rehearsal.md#cover-the-iphone-and-ipad-together)
on two dedicated simulators. All three runs use fictional services and
a separate container. On signed devices
check storage, deletion and sharing again with dedicated test accounts.
Try each journey manually with the network unavailable, then after a cold
start. Test at a large text size and with VoiceOver. Record the screen,
action, expected result and actual result with the commit and OS.

| Moment | Working example and failure to catch | Follow-up |
| --- | --- | --- |
| Start or get help | Jules has no date or move yet. Reach urgent help before setup in both languages. Search without giving an address. Do not certify a business or determine a legal outcome. | [First minute](ios-rehearsal.md#the-first-minute-in-seattle), [rent help](ios-rehearsal.md#rent-and-housing-help) |
| Inventory | Sam counts six chairs and a linked carton. Correct a quantity, exclude an uncertain line and check the same list from another device. A scan or an old sticker cannot establish a count. | [Room review](ios-rehearsal.md#guided-room-review), [inventory exchange](ios-rehearsal.md#take-a-list-to-a-computer) |
| Long list | Kelly has 247 entries and a sticker on Item 173. Find 007 as a household tag and a mover sticker. Check a group, review a changed count and print all moving pieces from a filter with no results. | [Portable guide](../architecture/finding-pieces.md#rehearse-with-a-keyboard-and-phone), [control review](guide-controls.md) |
| Downsizing | Alma considers leaving three groups out of her studio move. Try another bedroom count, put one group back, review each remaining choice and restore the last group. | [Space trial](ios-rehearsal.md#try-a-smaller-load), [portable example](../architecture/space-at-home.md#work-the-studio-example) |
| Compare offers | Ann checks a quote, changed carrier, revised estimate, deposit and contradictory phone call. Verify the specific source and party, with a missing comparison left open. | [Two numbers](ios-rehearsal.md#two-phone-numbers), [payee](ios-rehearsal.md#two-offers-and-a-disputed-payee), [earlier deposit](ios-rehearsal.md#deposit-on-an-earlier-version), [three offers](ios-rehearsal.md#read-three-offers) |
| Plan and pack | Kai has four days. Choose a truck, change pickup around an existing booking, pack four of six mugs, set one group aside and prepare a helper copy. | [Four days](ios-rehearsal.md#four-days-before-pickup), [partial carton](ios-rehearsal.md#pack-four-of-six-mugs), [one helper](ios-rehearsal.md#one-carton-for-a-helper) |
| Missed pickup | Mari has 90 minutes of access, 40 to wait and 60 to load. Check the 10-minute shortfall, a partial handoff, payment pressure and a private draft. | [Bilingual pickup rehearsal](ios-rehearsal.md#late-or-missed-pickup) |
| At the truck | Lee checks who arrived and records an additional $2,400 demand. Compare the estimate, weight and elapsed time. Verify that neither a demand nor a disputed deposit becomes a payment. | [Crew and vehicle](ios-rehearsal.md#crew-and-vehicle), [estimate](ios-rehearsal.md#a-new-estimate-at-the-truck), [crew time](ios-rehearsal.md#crew-time-exercise) |
| Interrupted save | Lee records a new payment. A failed read must leave one receipt. Try two reloads, a cold start and a genuine second payment. | [Saved on this device](ios-rehearsal.md#saved-on-this-device) |
| Delivery and a missing carton | Keep unloaded, unchecked, carried separately, missing and damaged pieces distinct. Recover a missing carton after a letter was prepared. Keep history, recheck open losses and never send automatically. | [Open handoff](ios-rehearsal.md#reviewing-a-handoff-with-work-left), [multi-loss claim](ios-rehearsal.md#one-claim-about-several-losses) |
| After the move | Pat locates an item inside a carton, checks a piece carried by car, gets through the night and follows up on mail. Closing a move cannot certify delivery or settle a claim. | [Inside a carton](ios-rehearsal.md#inside-a-carton), [first night](ios-rehearsal.md#last-look-and-first-night), [mail](ios-rehearsal.md#mail-and-address-changes) |
| After a partial delivery | Find Report 1 while another delay has the same heading. Keep the corrected account visible, compare with the original and draft questions for a call without revealing unselected notes. | [Call](ios-rehearsal.md#b23532388--prepare-for-an-agency-call), [two reports](ios-rehearsal.md#b24052420--two-reports-with-the-same-title), [search](ios-rehearsal.md#b24212452--find-a-report) |

## Record failures as well as passes

A regression comparison needs both checkouts on the same host and toolchain
with separate build directories. Run the unfiltered command on each. Compare
the failing test names, assertions and environmental errors. A prior failure
is still a failure. If you rerun a subset, keep the full result and report
the reason for each omission. Do not change expected values because a machine
cannot supply Keychain, HEIC, backup attributes, OCR, a loopback socket or a
simulator.

Check the [release controls](ios-rehearsal.md#release-checks-to-record-separately)
and [privacy boundaries](../architecture/privacy-and-security.md) before using
live credentials or private moves. Scope tests of the gateway separately
from signing, App Attest, account changes, CloudKit, service authorization,
model evaluation, translations, accessibility and security review. A local
rehearsal cannot clear those release decisions.
