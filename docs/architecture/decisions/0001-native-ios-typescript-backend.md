# 0001. Native SwiftUI iOS client, TypeScript backend

Status: Accepted, amended by 0007 (business rules now live in the app; the server is a stateless AI gateway) · Date: 2026-10-08

## Context
The demo moment and the core evidence features are capture-heavy: a camera walkthrough, RoomPlan on
LiDAR iPhones, Vision OCR, a share extension for documents, and an offline-first move-day mode. The
quality of that capture is the product's first impression. The backend is AI orchestration, document
processing, evals and an event ledger, where the TypeScript ecosystem and agent builders are strong.
The team has deep Swift experience.

## Decision
- iOS first, as a native SwiftUI app: iOS 26+, Swift 6 language mode with complete concurrency
  checking, an xcodegen-generated project.
- The backend is TypeScript on Node 24: `services/api`, `services/worker` and shared `packages/*`.
- The app captures and renders. Business rules live on the server (`packages/domain`). The app only
  checks input and keeps offline bookkeeping.

## Alternatives considered
- **Expo / React Native with a TS monorepo**: one language end to end and Android almost free, but
  the camera, RoomPlan and share-extension work would be Swift modules anyway, with a second-best
  capture experience.
- **Web-first PWA**: fastest for document analysis, weak for camera walkthroughs and offline evidence.

## Consequences
- Two languages, so the contracts between them must be generated from one source (ADR-0002).
- No domain logic is duplicated in Swift. Offline move day works from an outbox plus server
  reconciliation, not a client-side copy of the reducers.
- Android and web come later as separate clients on the same contracts and API.
