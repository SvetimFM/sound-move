## What and why
<!-- Phase or fix round; link the brief in docs/briefs/ -->

## How it was verified
<!-- Commands run and their results -->

## Checklist
- [ ] AI output becomes state only through Proposals and the commit policy
- [ ] Every new committed fact carries provenance (document facts: a verified span)
- [ ] Schema changes: `pnpm codegen` run, fixtures added (valid and invalid); changed event payloads bump `schemaVersion` with an upcaster
- [ ] Events are committed only through the domain commit API and validated before commit; the gateway stores nothing
- [ ] New AI tasks have an eval; router changes cite eval results
- [ ] Docs describing changed behavior are updated
- [ ] Needs `security-reviewer`? (encryption or keys, App Attest or purchase verification, CloudKit sharing, class E data, telemetry, relays, data sent to model providers)
