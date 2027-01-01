# Homer design system

The first UI layer builds on the native iOS Phase 1 flows. The confirmed direction is calm, clear
and protective: warm paper surfaces, forest accents, readable ink, and serif display headings.
Product context and principles live in `.impeccable.md`.

The [app icon](../testing/ios-resources.md#icon-and-asset-catalog) brings the two stages together.
A gable forms the top of a sealed carton. The default uses warm paper, pine and burnt orange tape.
Keep the original paths in `scripts/MakeHomerIcon.swift` in sync with all three appearances.

## Foundations

`ios/Homer/DesignSystem/HomerTheme.swift` owns semantic colors, spacing, typography, radii and
content width. Colors adapt to light/dark appearance. The asset catalog owns the global accent,
so native controls and the shared components use the same tint. Typography uses Dynamic Type
text styles with a system serif for display and section headings; no bundled font is required.

| Token | Purpose |
| --- | --- |
| `canvas`, `surface` | Warm screen background and contained content |
| `ink`, `secondaryInk` | Main and supporting text |
| `accent`, `accentSurface` | Actions, selection and the inventory entry point |
| `separator` | Quiet boundaries and disabled controls |
| `warning`, `danger` | Concerns requiring review; always accompanied by text or icons |
| `Space` | 8, 12, 20, 28 and 40 point spacing |
| `display`, `heading` | Scalable editorial hierarchy |
| `contentWidth` | 680 point reading width for onboarding and move home |
| `paper`, `paperInk` | Somebody else's paperwork, quoted. Stays paper-coloured in the dark |
| `stampStop`, `stampWait` | The stamp on a stopped or waiting step. Only ever on `paper` |

## Components

- `homerScreen()` applies canvas, ink and tint; use `scrollContentBackground(.hidden)` on lists/forms.
- `homerContent()` constrains reading width and applies page insets.
- `homerSurface()` groups related content with padding, a fine border and a rounded surface.
- `HomerSectionHeading` provides a heading accessibility trait and optional supporting copy.
- `HomerEyebrow` introduces short sections; do not use it for body copy.
- `HomerPrimaryButtonStyle` provides a full-width action with pressed and disabled states.
- `HomerEmptyState` explains the value of the next action, with a real button supplied by the caller.
- `InfoCard` combines a fact and supporting context into one accessibility element.

`HomerComponents.swift` includes a foundations preview. Feature views continue to call the existing
commands and domain policies; the design system contains presentation only.

## Applied flows

The first screen says what the app is for in one line, then offers three things in this
order: **Check a mover** before you pay, help for something **happening right now**, and
**Where are you moving?** to start a move. The first two work in English and Spanish and need
no move. Only the first card and the move card hold a filled button. Put the first
task and the create action together. Leave both stops and the date optional. Offer a city
pair only when accepting it will keep both state selections and any existing destination.
Quick records, saved files and an inbox with real items are available before starting.

### The mover check

There is one way in, `MoverCheckDoor`: from the first screen, from a saved quote, from the
movers desk and from moving help. It opens Homer's check. The by-hand comparison is a choice
inside it, and it is what opens when the household's records can't.

A receipt reads from top to bottom: what to do, the step a rule stopped, who they are on the
federal record with the one number to call, what to stop at, what to ask, and what Homer did.
The stopped step comes before the record because it is the reason to put the phone down.

- `TornPaper` holds the passage. The stamp lands on it once, with a spring and one firm tap.
  With Reduce Motion it fades in. At accessibility text sizes nothing is rotated or overlapped.
- A stamp always has its word and a symbol. Red means a rule caught something in the paper.
  The amber **Waiting for you** stamp means a step needs a person's yes, which is not an alarm.
- Every flag opens the paperwork at its passage, marked with bold, an underline and a bar.
- The strip saying **Made up for practice** stays on screen for as long as the mover is made up.
- The running screen shows what the phone has finished and what it waits for, and never a
  percentage, because the service answers once.
- Nothing is called a scam or safe. `MoverReceiptTests` holds that for every sentence.

A symbol name that doesn't exist draws nothing and gives no error. `SymbolNameTests` checks
every name written in the app.

### Move home and the rest

Move home presents route, timing, the next action and up to three concerns. The next
action can open list entry directly or ask for a room before photos or quick picks. Sync
status sits in the page so long messages can wrap. Rooms explain capture and review
before the first photo. Quote facts retain tap-to-source.
Capture and inventory review use the shared screen language, retaining existing review actions.
Photo tiles clip to their grid cells, and review actions stack with full labels and generous targets.
Source review scrolls so correction controls remain reachable with large text or a short viewport.

## Accessibility and validation

Use native navigation, pickers, forms and sheets. Allow multiline text and vertical growth; primary
actions are at least 52 points tall, address search actions at least 44 points. Selection includes
a checkmark and an accessibility selected trait. Decorative symbols are hidden where the same
information is spoken in text. No new motion is required to understand state changes.

Before shipping, inspect light/dark appearance and accessibility text sizes on a simulator and
device. Verify onboarding, room creation, photo capture, proposal review, PDF import and source
review. Keep estimates and provenance intact. Use the [Seattle rehearsal](../testing/ios-rehearsal.md)
for the current list import, mover, delivery and household paths. Its separate app identity
keeps synthetic data apart from the household store.

## Historical verification of the first UI layer

The results below predate the Seattle work. They describe the original foundations and
cannot establish current device, camera, accessibility or simulator behavior.

- Simulator builds pass, including a locally signed build for Keychain-backed demo fixtures.
- All 611 existing Swift package tests pass (contracts, data, domain and gateway).
- Inspected onboarding, populated move home, quotes, rooms, captures and inventory review on
  iPhone 17 Pro / iOS 26.1, plus dark appearance and the largest accessibility text size on onboarding.
- Checked token contrast mathematically: supporting text is 5.64:1 on the light surface and
  7.88:1 on the dark surface; warning text is 6.53:1 and 8.80:1 respectively. This is a token check,
  not a complete accessibility audit. VoiceOver and physical-device camera testing remain manual.

Use `--homer-fake-gateway --homer-seed-demo-quote-and-inventory` for synthetic populated screens.
The existing `--homer-screenshot-rooms`, `--homer-screenshot-captures`,
`--homer-screenshot-inventory-review` and `--homer-screenshot-quotes-section` flags select views.
`--homer-screenshot-onboarding` shows onboarding without removing an existing demo move. All
screenshot flags are DEBUG-only. Inventory review also needs `--homer-seed-demo-inventory-review`.

A question that decides what may leave the device is an alert, so the refusal is a button in
plain sight. iOS draws a confirmation dialog as a popover and leaves its Cancel button out.
