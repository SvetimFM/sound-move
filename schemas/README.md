# Schemas

`schemas/` is the single source of truth for every shape that crosses a boundary: events in the
household log (synced between devices), app ↔ gateway requests and responses, and AI task outputs
(ADR-0002). TypeScript and Swift types
are generated from it with `pnpm codegen`. Never hand-edit generated files: change the schema and
regenerate.

## Layout

```text
schemas/
  common/      shared value types: Money, ranges, Provenance, Actor, Address, DateWindow…
  events/      one file per event payload, plus HomerEvent (the union) and EventEnvelope
  ai/          task inputs and outputs; outputs are also sent to models as structured-output schemas
  gateway/     gateway request and response envelopes
  fixtures/<TypeName>/*.json           valid instances
  fixtures/<TypeName>/invalid/*.json   instances that must fail validation (TS tests)
  fixtures/<TypeName>/v<N>/*.json      raw older event versions, used to test upcasters
```

## Rules

The codegen enforces these and fails with the file and JSON pointer on anything else.

1. **Draft 2020-12, one named type per file**: `<dir>/<TypeName>.schema.json`.
2. **`$id` mirrors the path**: `https://homer.invalid/schemas/<dir>/<TypeName>.schema.json`. The
   `.invalid` TLD marks it as an identifier, not a URL. `$ref` uses relative paths:
   `"../common/Money.schema.json"`.
3. **`title` is the type name**: PascalCase, unique across all schemas, and the generated name in both
   languages.
4. **`description` is required on every type and every property.** It becomes a doc comment, and in
   `ai/` schemas it is part of the model's instructions, so write it for both a developer and a model.
5. **Objects** declare `"type": "object"` and `"additionalProperties": false`, and list **every**
   property in `required`. Optional values are **nullable, not absent**: `"type": ["string", "null"]`
   or `"anyOf": [{ "$ref": "…" }, { "type": "null" }]`. This is portable across providers' strict
   structured-output modes and maps to `T?` in Swift and `T | null` in TypeScript.
6. **Maps**: an object with no `properties` and `"additionalProperties": <schema>` becomes
   `Record<string, T>` or `[String: T]`. Use sparingly.
7. **Scalars**: `string`, `integer` (64-bit), `number` (double), `boolean`. String formats: `uuid`,
   `date-time` (UTC ISO-8601 with millisecond precision, e.g. `2026-06-17T09:30:00.842Z`; encoders
   always write three fractional digits, decoders also accept whole seconds), `date` (`YYYY-MM-DD`),
   `uri`, `email`. Generated Swift encoders use lowercase UUIDs in fields, arrays and maps.
   Previously encoded uppercase UUIDs in event arrays still decode. The portable move file uses
   one lowercase spelling for both record IDs and their references.
8. **Enums** are string `enum`s with lower_snake_case values. A reused enum gets its own file. An inline
   enum is named `<ParentTitle><PropertyName>` (e.g. `Actor.kind` → `ActorKind`). Generated Swift enums
   decode values they don't know to `.unrecognized(String)`, so an older app survives data written by
   a newer one.
   `unrecognized` is reserved and can't be an enum value, and two values that map to the same Swift
   case name are an error.
9. **Unions** must be discriminated: `oneOf` of `$ref`s plus `"discriminator": { "propertyName": "type" }`,
   where every member has `"type": { "const": "<value>" }` and lists `type` in `required`. Event
   discriminators are dotted (`move.created`); others are lower_snake_case. Swift gets an enum with one
   case per member plus `.unrecognized(type:raw:)`; TypeScript gets a union type.
10. **Allowed validation keywords**: `minimum`, `maximum`, `exclusiveMinimum`, `exclusiveMaximum`,
    `minLength`, `maxLength`, `pattern`, `minItems`, `maxItems`, `uniqueItems`.
    **Not allowed**: `allOf`, `anyOf` other than the nullable form, `if`/`then`/`else`, `not`,
    `patternProperties`, `dependentSchemas`, `unevaluated*`, `prefixItems`, `$defs` (use one file per type).
    Patterns use explicit ASCII character classes; `\d`, `\w`, `\s` and `\b` are rejected because
    Swift and JavaScript interpret them differently.
11. **Naming**: camelCase properties. Units go in the name: `amountCents` (with `currency`),
    `volumeCuFt`, `weightLb`, `distanceMi`, `durationMin`. Instants end in `At` (`date-time`); calendar
    dates end in `On` (`date`, in the home's timezone). The codegen enforces camelCase and the
    `At`/`On` suffixes; unit suffixes are checked in review.
12. **Money** is always `Money { amountCents, currency }`. **Estimates** are always ranges
    (`VolumeRange`, and the same pattern for other units) with `confidence` and `method`.

## Validation in each language

- **TypeScript**: Ajv enforces everything in the schema. The gateway validates every task input it
  receives and every output it returns.
- **Swift, reading**: decoding checks structure, types and formats (`uuid`, `date-time`, `date`) but
  not value constraints. Events written by a newer app version still load in an older one.
- **Swift, writing**: every generated type has a `validate()` that checks every constraint (`minimum`,
  `pattern`, `minItems` and the rest). The app calls it on every event before committing. Strict on
  write, lenient on read.

## Events

- `EventEnvelope` wraps every event; field meanings are in `docs/architecture/domain-model.md`.
- `HomerEvent` is the discriminated union of all event payloads, keyed on `type`.
- Until the first App Store release, change payloads in place and update the fixtures.
- After release, **never change a released event payload in place.** Bump `schemaVersion`, add an
  upcaster in the app's domain package, and keep the old shape as fixtures in `fixtures/<Type>/v<N>/`.

## Workflow

1. Add or edit `schemas/**/<TypeName>.schema.json` and at least one fixture in `fixtures/<TypeName>/`.
   Add invalid fixtures for any rule the schema is meant to enforce.
2. Run `pnpm codegen`. It regenerates `packages/contracts/src/generated/` and
   `ios/Packages/HomerContracts/Sources/HomerContracts/Generated/`, and copies fixtures for the
   Swift tests.
3. Run `pnpm check` and `pnpm ios:test`.
4. Commit the schema, the generated code and the fixtures together. CI fails on drift.
