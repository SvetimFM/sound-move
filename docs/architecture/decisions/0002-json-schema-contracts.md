# 0002. JSON Schema is the source of truth for cross-language contracts

Status: Accepted · Date: 2026-10-08

## Context
Swift (app) and TypeScript (backend) must agree on events, API bodies and projections. The AI layer
also needs schemas: providers' structured-output modes take JSON Schema, and the output must be
validated before anything becomes a Proposal. One definition should serve all three consumers.

## Decision
- Hand-written JSON Schema (draft 2020-12) in `schemas/`, limited to the subset in `schemas/README.md`.
- `tools/codegen` parses that subset into a language-neutral IR and emits TypeScript types
  (`packages/contracts`) and Swift `Codable` types (`ios/Packages/HomerContracts`). Ajv validates
  at runtime in TypeScript using the same schemas.
- Golden fixtures in `schemas/fixtures/` are validated in TypeScript and round-tripped in Swift.
- CI regenerates and fails on any diff.
- `ai/` schemas are passed to models as structured-output schemas. Their `description` fields are part
  of the model's instructions.

## Alternatives considered
- **Zod-first, exporting JSON Schema**: puts TypeScript first, while Swift and the models are equal
  consumers.
- **Protobuf**: a poor fit for LLM structured outputs and JSON-over-HTTP with PostgREST.
- **quicktype for Swift**: weak discriminated unions (trial decoding), unstable naming, no control over
  forward-compatible enums.

## Consequences
- We own a small codegen tool, so it needs its own tests.
- Schema authors work within a deliberately small subset: no `allOf`, no general `anyOf`, and only
  discriminated unions.
- Every property is required, and optional means nullable. That is verbose, but portable across model
  providers' strict modes and unambiguous in both languages.
