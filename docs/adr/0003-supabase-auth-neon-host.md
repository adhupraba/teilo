# ADR-0003 — Supabase Auth and Neon-hosted PostgreSQL

## Status

Accepted — 2026-12-19

## Context

Teilo needs email/password plus native Google and Apple sign-in for a Flutter app, open-source
self-hostable components, and a free hosted path while the project has no budget. The owner chose
Supabase Auth for identity and PostgreSQL 19 for the server database. The hosted topology must
avoid a database that pauses in ways that break notifications, and the server must not become
coupled to one hosting vendor so self-hosters can point the unmodified app at their own server.
Design spec §4, §6.3 and §13 record these owner decisions.

## Decision

Use a split, provider-neutral hosted topology:

- **Supabase Auth (auth only).** Supabase Auth provides identity: email/password, email
  verification and reset, and native Google/Apple ID-token sign-in via the official Flutter SDK.
  The server verifies Supabase access tokens as JWTs using cached JWKS, issuer, audience and expiry
  checks, rejects anonymous-role tokens, and calls the Supabase Admin API server-side only to
  delete an identity for account deletion. Auth email uses Supabase SMTP (Resend free tier for the
  hosted project). The database schema, API and ledger do not depend on Supabase Auth tables.
- **Neon Free recommended for hosted PostgreSQL.** The recommended free hosted topology is Neon
  Free PostgreSQL (`DATABASE_URL` with `sslmode=require`, autoscaling capped at 0.25 CU, scale to
  zero after idle) plus a free Supabase project for Auth, with the Go server on a small always-on
  host. PostgreSQL 19 on Supabase, Neon, or a self-hosted Docker container are interchangeable for
  the database.
- **Server stays provider-neutral.** The API server interacts with PostgreSQL only through
  `DATABASE_URL`, with auth through issuer/JWKS/audience configuration and the Supabase Admin
  endpoint/keys, and publishes `auth.url` and the publishable key plus limits from `GET /v1/config`
  so the app can be pointed at a self-hosted server and Supabase project.
- **Self-hosting.** Docker Compose runs the server and database; Supabase Auth is external — a
  hosted project or documented self-hosted Supabase deployment.
- **Suspend-aware defaults.** Because free hosted databases can scale to zero and drop LISTEN
  sessions, the worker is notification-driven with lazy listener re-arm and no idle DB tickers,
  and remote push is optional when FCM credentials are not configured (ADR-0008).

## Consequences

- The project gets a free hosted identity and database path with open-source, self-hostable
  components and no managed-auth vendor lock-in in the server.
- Identity depends on Supabase Auth's JWT claims, Admin API and SMTP configuration; claim
  expectations and Admin deletion behaviour must be verified against the chosen project setup.
- Free-tier limits (Neon storage/CU-hours, Supabase project constraints, Resend quota) shape
  capacity and operational behaviour; self-hosters choose their own resources.
- Hosted compute can suspend while idle, so background timers are prohibited and notification
  delivery may wait for the next waking request; account anonymisation is immediate in the
  transaction while Supabase identity deletion retries via the worker.
- The app's server-address change flow must sign out and wipe local data before pointing at a
  different server/auth configuration.

## Alternatives considered

| Alternative | Why it was not chosen |
|---|---|
| Built-in auth in the Go server | Larger security surface (password reset, OAuth providers, token issuance) and the owner chose managed identity. |
| Logto | 50k tokens/month metering hurts a mobile client; self-hosting adds operational burden. |
| Zitadel | AGPL, 100 DAU free limit and a heavy deployment footprint. |
| Other hosted auth SaaS | Not open source and/or not self-hostable. |
| Neon Managed Better Auth | Managed-only, JavaScript-first and no Flutter SDK. |
| Supabase Free PostgreSQL for hosted data | 500 MB limit, pauses after a week idle and new cloud projects were still on PostgreSQL 17. |
| Always-on VPS database | Cost and operational maintenance; not compatible with the free-services-only constraint for the recommended hosted path. |

## Follow-ups

- Verify Supabase JWT claim details (`role`, `iss`, `aud`, `exp`) and publishable-key behaviour at
  implementation.
- Document the hosted setup and self-hosted Supabase path in self-hosting docs, including required
  environment values in `deploy/.env.example`.
