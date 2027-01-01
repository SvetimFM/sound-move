# Architecture overview

Homer has two ways to keep a move. The iPhone app stores household
records on the device and can sync a linked household. The Seattle
guide runs in a browser and keeps the working move in that tab. A
resident can take a selected inventory to the guide and bring a
reviewed move back to the app. A file exchange always leaves separate
copies. Neither client books a mover, pays a demand or files a claim.

## Shape

```text
                  Resident chooses a file
 iPhone                                         Offline guide
 SwiftUI  ─── protected inventory list ───────► Local HTML in a tab
          ◄──── reviewed whole move ──────────
    │                                                │
    ├─ Device database and files                     ├─ Save and check a copy
    ├─ Linked household → private CloudKit zone       └─ Print selected pages
    └─ Authorized request → gateway
                                 ├─ Task → model provider
                                 ├─ Registration lookup → FMCSA
                                 └─ Mover check → Swytchcode's rules → each step
```

The resident chooses each transfer separately. The offline guide can
open a public website when the resident follows a link. It sends no
move to the Homer gateway. Pausing Homer service requests on a phone
leaves [sync and external actions](decisions/0012-cloudkit-and-service-controls.md)
under their own controls. Deleting a record leaves separately downloaded or printed copies intact.

## Components

| Part | Role |
| --- | --- |
| [iPhone and Share extension](../../ios/) | SwiftUI surfaces, local capture, file intake, accessibility and explicit review. The app checks the household before accepting shared papers. |
| [HomerDomain](../../ios/Packages/HomerDomain) | Swift commands, projections, review decisions, estimates and eligibility rules. The app asks this layer which record and revision are current. |
| [HomerData](../../ios/Packages/HomerData) | SQLite via GRDB, local files, import transactions and CloudKit integration. [Account binding](account-bound-sync.md) protects the destination of a sync. |
| [HomerGateway](../../ios/Packages/HomerGateway) | Client for authorized online requests. |
| [Seattle guide](../../kit/) | Private planning, offline checks, bilingual help, documents and exchange files. [The build](../../kit/build.mjs) makes one HTML file. [Distribution](../../kit/distribute.py) checks the public copies. |
| [Gateway](../../services/gateway/) | Node, Hono and TypeScript. Checks authorization and request limits, runs analysis or a registry lookup, and returns results. It has operational logs and in-memory controls. It has no household database. A [mover check](mover-check.md) takes no step that Swytchcode's rules didn't allow. |
| [Contracts](../../schemas/) | [Code generation](../../tools/codegen/) produces Swift and TypeScript models and validation from JSON Schema. The guide checks portable input locally. [Shared examples](../../schemas/vectors/) test agreement between implementations. |
| [AI](../../packages/ai/) and [evaluations](../../packages/evals/) | Versioned tasks, model routing, adapters, verification, costs, example sets and scoring. |

See the decisions on [native iOS and TypeScript](decisions/0001-native-ios-typescript-backend.md),
[contracts](decisions/0002-json-schema-contracts.md) and
[the gateway](decisions/0007-icloud-record-stateless-gateway.md).
For current privacy and sync limits use
[the service controls](decisions/0012-cloudkit-and-service-controls.md) and
[privacy review](privacy-and-security.md).

## Flows

### Record a change

1. An editor carries the move and the facts the household reviewed.
   A command checks the current state before writing. Each accepted
   event includes its source, device and hybrid logical clock.
2. The store appends events and updates the projections in a transaction.
   If the next read fails, [reload the saved move](saved-change.md).
   Repeating the command could create a second payment or report.
3. For a linked household, the sync engine can upload records to its
   private zone. Cloud creation time is distinct from the device's
   reported time. Other devices apply records and rebuild affected
   projections. An offline device may still have the only copy.

### Move between phone and browser

1. Review the rooms, labels and quantities in a [selected list](decisions/0018-taking-a-list.md).
   Protect the file and check the download. It carries no delivery
   history. Another phone can also add reviewed lines to an existing move. The guide previews possible duplicates before adding lines.
2. Save a [whole move](decisions/0013-protected-seattle-copies.md)
   separately. A protected copy uses its own password. A readable
   copy requires an explicit choice. [Check the download](keeping-a-copy.md)
   against the open move before leaving the tab. A later edit needs a
   new save.
3. The phone checks the incoming shape, limits and references. The
   resident previews the contents and decides whether to import.
   Accepted records get fresh identifiers and references in a new move.
   Keep the source file and original evidence separately.
4. [Run the exchange](../testing/seattle.md#can-the-two-clients-exchange-work)
   with fictional records. The checks cover two separate saves, corrected
   information, quantities, a database restart and an attempted stale edit.

### Compare the offer with pickup and delivery

A [revised offer](offer-choices.md) can change a price, date or the
company taking custody. Keep the earlier terms available. A [public
listing](using-a-listing.md) cannot identify a caller. [Payments](receipt-links.md)
and requests for additional money stay separate. A crew note cannot
check off a carton. [Handoff records](decisions/0011-handoff-record.md)
help compare the move log and [local file availability](offline-files.md).

A [delivery problem](delivery-problems.md) owns its contacts and
outcomes. Numbers help a person find an entry. An action uses the
record ID. A correction remains effective even if the visible page
contains only newer calls. The resident reviews a draft or prepares
for an [agency call](agency-call.md) before deciding what to disclose.

## Where AI runs

People can enter records by hand. PDFKit and Vision read documents
on the phone. Importing a document and allowing service analysis are
separate choices. [Shared estimates](importing-pdfs.md) need an
intended household. A [booking request](ai-layer.md#booking-review) uses selected
lines. In a [live room walkthrough](live-walkthrough.md), the phone
checks the selected scope for the session. The [room review](guided-room.md)
keeps proposed items separate from accepted items.

Online tasks go through the [AI layer](ai-layer.md). The gateway
validates the input and checks the model's response. The app rechecks
proposals against local evidence and applies its
[commit policy](decisions/0004-ai-proposes-system-commits.md). Review
the actual provider terms and configuration before using live data.

## Environments and hosting

The [local build instructions](../guide.md#build-the-app) include a
separate simulator rehearsal with fictional services. The app's
[example settings](decisions/0019-example-settings.md) let someone
try manual workflows in Debug without configuring a Homer service. The offline
guide needs no deployment. The gateway has a local `pnpm dev` command under
`services/gateway`. Its [Fly configuration](../../services/gateway/fly.toml)
and [installation credentials](decisions/0008-app-attest-gateway-tokens.md)
are independent of CloudKit. Rate and spend limits are per instance.
A local build cannot attest to a deployment, entitlements, production
schema or provider performance. See [release checks](../testing/seattle.md).
