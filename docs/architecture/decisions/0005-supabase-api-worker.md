# 0005. Supabase for data; Node services for commands and jobs

Status: Superseded by 0007 · Date: 2026-10-08

## Context
We need Postgres (ledger and projections), auth with Sign in with Apple, private blob storage, realtime
updates to the app, and long-running AI jobs that share TypeScript packages with command handling.

## Decision
- **Supabase** provides Postgres, Auth, Storage and Realtime. Schema changes are SQL migrations through
  the Supabase CLI, and every table has RLS.
- The app **reads** projections through PostgREST under RLS and subscribes with Realtime. It **never
  writes** tables.
- **`services/api`** (Hono on Node 24) handles every write as a command: JWT verification, membership
  check, domain decision, an append-and-project transaction, job enqueue. It also issues signed upload
  URLs and receives webhooks.
- **`services/worker`** (Node 24) runs jobs from a Postgres-backed queue. The choice between `pgmq` and
  a `jobs` table with `FOR UPDATE SKIP LOCKED` is made in a Phase 1a ADR.
- Both services run on Fly.io. No Supabase Edge Functions for now.

## Alternatives considered
- **Supabase Edge Functions for commands**: the Deno runtime splits our shared TS packages and limits
  long jobs.
- **Cloudflare (Workers, D1, R2, Queues)**: cheap egress, but D1 is a weaker fit for relational
  projections and per-household isolation.
- **Clients writing tables directly under RLS**: bypasses domain validation and the event ledger.

## Consequences
- One TypeScript runtime for commands, jobs and evals.
- RLS stays mandatory as defense in depth, even though the api is the only writer.
- We operate two small services and their deploys.
