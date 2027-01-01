# 0013. Protecting and checking a Seattle guide copy

Proposed on 2026-12-27. Covers B271–B282 in the
release checks.

## A resident saves a move on a shared computer

The local HTML holds the only working copy until the resident saves it. A saved
move can contain dates, companies, spending limits, property lists, dispute notes,
the amount a family offered at a truck, crew times, earlier readings and bill
details. Tab closure, an interrupted browser
download and an old copy with the same filename all look similar until the resident
tries to open the record again.

Offer password protection first. Give the resident a separate plain-file choice
with a warning. Require a second tap to download the protected result. A person
can stop, switch to help or return to the move. A browser without the required
Web Crypto operations can still open and explicitly save plain JSON. A failed or
canceled protection never produces a plain file.

## The portable format

| Field | Required value |
| --- | --- |
| `format` | The literal string `homer.seattle/locked/1` |
| `salt` | 16 freshly generated random bytes |
| `nonce` | 12 freshly generated random bytes |
| `sealed` | Ciphertext immediately followed by the 16-byte authentication tag |

Use UTF-8 JSON and exactly these four fields. Encode the three byte fields with
standard padded base64. Reject duplicate names, alternate encodings, invalid
sizes, unsupported versions and extra settings. Bound the outer file to
4 MiB + 1,024 bytes and the inner move to 3 MiB. Parse only a complete
`homer.seattle/1` through `/10` report inside. An [inventory list](0018-taking-a-list.md)
has its own authenticated label and opens in a separate review. A book cannot specify an algorithm,
cost, URL or executable. The [schema](../../../schemas/common/SeattleProtectedCopy.schema.json)
describes the transport. Both readers also check the decoded data.

* Normalize the password to NFC and encode as UTF-8. Preserve spaces and case.
  Require 15 to 256 Unicode scalar values after normalization. Reject malformed
  text, controls, line and paragraph separators and strings made entirely of
  marks, space separators and format characters. Accept pasting and non-Latin
  scripts. Compare both entries on creation. See the
  [NIST password guidance](https://pages.nist.gov/800-63-4/sp800-63b.html)
  for usability considerations. A local file has different risks from a remote
  account and the length check cannot establish strength.
* Derive 32 bytes with PBKDF2-HMAC-SHA256, 600,000 iterations and the salt above.
  A fixed choice is available in browsers and on Apple platforms with no bundled
  cryptographic implementation. See [Web Crypto key derivation](https://developer.mozilla.org/en-US/docs/Web/API/SubtleCrypto/deriveKey),
  [PBKDF2 parameters](https://developer.mozilla.org/en-US/docs/Web/API/Pbkdf2Params)
  and [OWASP's PBKDF2 guidance](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html).
* Use AES-256-GCM with the nonce above and the exact UTF-8 bytes of the format
  string as additional authenticated data, without quotes or a terminator. Require
  authentication to succeed before decoding the book. Show the same error for
  a wrong password and failure to authenticate. Use nonextractable Web Crypto
  keys in the guide. iOS opens with CommonCrypto and CryptoKit. See
  [Web Crypto AES-GCM](https://developer.mozilla.org/en-US/docs/Web/API/AesGcmParams)
  and [Apple's AES.GCM](https://developer.apple.com/documentation/cryptokit/aes/gcm).
  A change in these settings needs a new version and compatibility tests.

## Checks and limits

The resident picks the actual download to compare against the last requested
bytes. Identity of the immutable book and equality of every byte both matter.
A renamed identical file works. Another save of the same move with a new salt
produces different bytes. An edit drops the receipt, even if an undo restores
the previous values. The warning stays after a blocked download or mismatched
file. Checking the download never imports a file, tests recall of a password
or promises the file will remain on disk.

`Open a copy` reads the selected bytes once. A protected file asks for the
password only after structural checks. A successful open leads to a preview
and a separate choice. A canceled preview preserves the current setup and work.
Reopened checks, budgets, costs, money and claims remain user reports. A
password cannot establish who wrote a report, prove a payment, validate a
carrier or identify the newest move. Keep the original evidence.

The native reader holds a bounded selection from Files, closes scoped access,
and does password work and validation off the main actor. It discards a result
after interruption or household change. The transaction checks for exactly one
active household and no retirement or wipe. Each approved import creates a new
move with fresh IDs. A fictional example cannot be imported on iOS. The copy
password provides no further protection to a preview or to records saved under
the household's own storage and sync settings.

Password entry is separate from account forms and ordinary FormData. A help
detour or background transition clears entry. Cancellation prevents late UI
actions. Native and browser libraries may finish work already in flight. No
password, hint or key goes to a Homer event, browser storage, sync, support
request or model. Memory clearing is best effort. Frameworks, browser history,
password managers, system clipboard, backups, file providers and screenshots
have independent behavior. The name indicates the file kind and may indicate a
demo. File size and operating-system dates are visible. A trusted device, a
trusted HTML build, a unique password and separate storage for the password
are essential. There is no server recovery. An unlocked screen, readable
exports, earlier copies and printouts remain separate exposures.

## Rehearsal and release

Use synthetic material and [the exercise](../../testing/ios-rehearsal.md#protected-file-exercise).
Run the commands from the repository root with pinned dependencies available.

```sh
node scripts/protected-copy-fixture.mjs | cmp - schemas/fixtures/SeattleProtectedCopy/known.json
node --test kit/test/locked.test.mjs kit/test/copies.test.mjs kit/test/bundle.test.mjs
swift test --package-path ios/Packages/HomerData --filter 'SeattleCopy|SeattleFile|SeattleGuide|SeattleCrew'
```

The first comparison reproduces the fixed **practice** file using Node's library
and known inputs. Normal saves always use fresh randomness. The suite also opens
archived guide exports on Apple platforms. The [version 6 practice file](../../../schemas/vectors/seattle-shifts-locked.json)
contains the [crew log example](../crew-time.md), a delivery report and the
optional earlier worksheets. The [rental walkthrough example](../../../schemas/vectors/seattle-rental-locked.json)
carries optional service dates with separate visits to the two homes.
Protected whole-move downloads retain the [rental descriptions and answers](../rental-walkthrough.md). The lock format remains version 1. The bundle test exercises the exact
shipped inline script with a small event adapter and verifies every named module
export. Check the target browser's file picker, real download, keyboard, print
preview and background transitions separately. Before public release obtain the
independent security review specified by the repository, repeat a real
browser-to-device round trip and review the fixed parameters against current guidance.
